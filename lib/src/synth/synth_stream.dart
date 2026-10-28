/// Communicate with the service. Only the Communicate class should be used by
/// end-users. The other classes and functions are for internal use only.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/synth/message_parser.dart';
import 'package:dart_edge_tts/src/synth/synth_callback.dart';
import 'package:dart_edge_tts/src/synth/synth_client.dart';
import 'package:dart_edge_tts/src/synth/synth_request.dart';
import 'package:dart_edge_tts/src/utils/cancellable_delay_future.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:logging/logging.dart';

final _logger = Logger('TtsManager.dart');

abstract class SynthStreamDelegate {
  Future<Voice?> fetchDefaultVoice();

  void onSynthClose(SynthStream request);
}

/// Communicate with the service.
class SynthStream {
  static const kDefaultVoiceNameUnsafe =
      "Microsoft Server Speech Text to Speech Voice (zh-CN, XiaochenNeural)";

  final int id;

  final SynthStreamDelegate delegate;
  final SynthRequest request;
  final SynthCallback synthCallback;

  final _texts = Queue<String>();

  final SynthClient _communicator;

  final _messageParser = MessageParser();

  var _textChunkCompleter = Completer<void>();

  final _retryDelayFuture = CancellableDelayedFuture();

  var _chunkAudioBytes = 0;

  var _stopGuard = false;
  var _runGuard = false;

  SynthStream({
    required this.id,
    required this.delegate,
    required this.request,
    required this.synthCallback,
    required String? proxy,
  }) : _communicator = SynthClient() {
    _texts.addAll(splitText(request.text));
  }

  Future<void> stop() async {
    if (_stopGuard) {
      return;
    }
    _stopGuard = true;

    await _stopImpl();
  }

  /// Whether there are text to be synthesized.
  bool get pending => _texts.isNotEmpty;

  /// reset timeline to 0
  ///
  /// locally keep timeline offset, so that even if reconnection happens,
  /// client can keep the metadata timeline monotonically increasing
  /// for all the text in the queue.
  /// reset this if this is not required, e.g. tts speak
  void resetTimelineOffset() {
    _messageParser.resetOffsetCompensation();
  }

  /// current timeline offset in microseconds
  int get currentTimelineOffsetUs => _messageParser.lastDurationOffsetUs;

  /// start synthesize the text in the queue
  Future<void> synth() async {
    if (kLogLevel <= Level.FINE) {
      _logger.fine('Starting TTS stream for ${_texts.length} text chunks');
    }

    if (_stopGuard) {
      return;
    }

    if (_runGuard) {
      return;
    }
    _runGuard = true;

    int retryCount = 0;
    try {
      _onTextSynthStart();
      while (_texts.isNotEmpty) {
        final textChunk = _texts.first;

        try {
          // Initialize a single connection for all chunks
          await _synthSubstring(textChunk);
          _texts.removeFirst();
        } catch (e) {
          if (retryCount < request.maxRetries &&
              request.retryDelay > Duration.zero &&
              await _retrySend(e, textChunk)) {
            await _retryDelayFuture.wait(waitDuration: request.retryDelay);
            retryCount += 1;
            continue;
          }

          await _disconnect();
          rethrow;
        }
      }

      if (_texts.isEmpty) {
        _onTextSynthComplete();
        await _stopImpl();
      }
    } catch (e) {
      synthCallback.onError(e, request.utteranceId);
    } finally {
      _runGuard = false;
      // Ensure connection is closed when done
      await _disconnect();
    }

    if (kLogLevel <= Level.FINE) {
      _logger.fine('TTS stream completed successfully');
    }
  }

  Future<void> _stopImpl() async {
    _runGuard = false;
    delegate.onSynthClose(this);

    final isPending = _texts.isNotEmpty;

    _texts.clear();
    _retryDelayFuture.cancel();
    if (!_textChunkCompleter.isCompleted) {
      _textChunkCompleter.complete();
    }

    await _disconnect();
    if (isPending) {
      _onTextSynthCancel();
    }
  }

  Future<void> _synthSubstring(String textChunk) async {
    // Initialize a single connection for all chunks
    await _connect();

    var voiceName = request.voice;
    if (voiceName.isEmpty) {
      final defaultVoice = await delegate.fetchDefaultVoice();
      voiceName = defaultVoice?.name ?? kDefaultVoiceNameUnsafe;
    }

    if (_textChunkCompleter.isCompleted) {
      _textChunkCompleter = Completer<void>();
    }

    _chunkAudioBytes = 0;
    _communicator.sendSynthRequest(
      voiceName: voiceName,
      synthReq: request,
      text: textChunk,
    );

    if (!_textChunkCompleter.isCompleted) {
      await _textChunkCompleter.future;
    }
  }

  Future<void> _connect() async {
    if (_communicator.isConnected) return;

    await _communicator.connect();
    _communicator.messageStream.listen(
      _handleStreamMessage,
      onError: _handleStreamError,
      onDone: _handleStreamDone,
    );

    // Send command request
    _communicator.sendSpeechConfig(boundaryType: request.boundaryType);
  }

  Future<void> _disconnect() async {
    if (!_communicator.isConnected) return;

    await _communicator.disconnect();
  }

  Future<bool> _retrySend(Object e, String textChunk) async {
    if (e is EdgeTTSException && e.code == EdgeTtsErrorCode.networkTimeout) {
      return true;
    }

    if (e is WebsocketCloseException) {
      if (e.closeCode == null ||
          e.closeCode == WebSocketStatus.normalClosure ||
          e.closeCode == WebSocketStatus.abnormalClosure ||
          e.closeCode == WebSocketStatus.noStatusReceived) {
        return true;
      }
    }

    return false;
  }

  /// Handle incoming messages when reusing connection
  void _handleStreamMessage(dynamic message) {
    if (message is String) {
      // Handle text messages (metadata)
      Map<String, String>? headers;
      TtsMetaData? chunk;
      try {
        (headers, chunk) = _messageParser.parseTextMessage(message);
      } catch (e) {
        synthCallback.onError(e, request.utteranceId);
        if (!_textChunkCompleter.isCompleted) {
          _textChunkCompleter.completeError(e);
        }
        return;
      }

      if (chunk != null) {
        synthCallback.onRageStart(chunk, request.utteranceId);
      }

      // Check for turn.end signal
      if (headers['Path'] == "turn.end") {
        assert(chunk == null);
        _logger.info('Received turn.end signal');
        if (!_textChunkCompleter.isCompleted) {
          if (_chunkAudioBytes == 0) {
            _textChunkCompleter.completeError(
              const EdgeTTSException(
                EdgeTtsErrorCode.unknownServerResponse,
                'No audio was received from the service.',
              ),
            );
          } else {
            _textChunkCompleter.complete();
          }
        }
        return;
      }
    } else if (message is List<int>) {
      // Handle binary messages (audio)
      TtsAudioData? chunk;
      try {
        (_, chunk) = _messageParser.parseBinaryMessage(message);
      } catch (e) {
        synthCallback.onError(e, request.utteranceId);
        if (!_textChunkCompleter.isCompleted) {
          _textChunkCompleter.completeError(e);
        }
        return;
      }

      if (chunk != null) {
        _chunkAudioBytes += chunk.data.length;
        synthCallback.onAudioData(chunk.data, request.utteranceId);
      }
    } else {
      _logger.warning("Unknown message ${message.runtimeType}: $message");
    }
  }

  void _handleStreamError(dynamic error) {
    _logger.severe(
      'WebSocket stream error(${_communicator.closeCode}): $error, pending ${_texts.length} text parts',
    );

    if (!_textChunkCompleter.isCompleted) {
      _textChunkCompleter.completeError(error);
    }
  }

  void _handleStreamDone() {
    _logger.info(
      'WebSocket stream closed(${_communicator.closeCode}), pending ${_texts.length} text parts',
    );

    if (!_textChunkCompleter.isCompleted) {
      final websocketClose = WebsocketCloseException(
        _communicator.closeCode,
        _communicator.closeReason,
      );

      _textChunkCompleter.completeError(websocketClose);
    }
  }

  void _onTextSynthCancel() {
    synthCallback.onDone(request.utteranceId);
  }

  void _onTextSynthComplete() {
    synthCallback.onDone(request.utteranceId);
  }

  void _onTextSynthStart() {
    synthCallback.onStart(request.utteranceId);
  }
}
