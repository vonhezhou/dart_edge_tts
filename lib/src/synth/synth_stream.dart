/// Coordinates text chunks, transport messages, retries and cancellation.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/synth/message_parser.dart';
import 'package:dart_edge_tts/src/synth/synth_callback.dart';
import 'package:dart_edge_tts/src/synth/synth_client.dart';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:dart_edge_tts/src/synth/synth_request.dart';
import 'package:dart_edge_tts/src/utils/cancellable_delay_future.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';

abstract class SynthStreamDelegate {
  Future<Voice?> fetchDefaultVoice();
  void onSynthClose(SynthStream request);
}

class SynthStream {
  static const kDefaultVoiceNameUnsafe =
      'Microsoft Server Speech Text to Speech Voice (zh-CN, XiaochenNeural)';

  final int id;
  final SynthStreamDelegate delegate;
  final SynthRequest request;
  final SynthCallback synthCallback;

  final Queue<String> _texts;
  final SynthConnection _connection;
  final _messageParser = MessageParser();
  final _retryDelay = CancellableDelayedFuture();

  StreamSubscription<dynamic>? _subscription;
  Completer<void>? _chunkCompletion;
  int _chunkAudioBytes = 0;
  bool _running = false;
  bool _stopped = false;
  bool _finished = false;

  SynthStream({
    required this.id,
    required this.delegate,
    required this.request,
    required this.synthCallback,
    required String? proxy,
    SynthConnection? connection,
  }) : _connection = connection ?? SynthClient(),
       _texts = Queue.of(splitText(request.text));

  bool get pending => _texts.isNotEmpty;
  int get currentTimelineOffsetUs => _messageParser.lastDurationOffsetUs;

  void resetTimelineOffset() => _messageParser.resetOffsetCompensation();

  /// Cancel pending work and notify completion at most once.
  Future<void> stop() async {
    if (_stopped || _finished) return;
    _stopped = true;
    _texts.clear();
    _retryDelay.cancel();
    _completeChunk();
    try {
      await _disconnect();
    } finally {
      _finish();
    }
  }

  /// Synthesis errors are reported through [SynthCallback.onError].
  Future<void> synth() async {
    if (_running || _stopped || _finished) return;
    _running = true;
    try {
      synthCallback.onStart(request.utteranceId);
      final voice = request.voice.isNotEmpty
          ? request.voice
          : (await delegate.fetchDefaultVoice())?.name ??
                kDefaultVoiceNameUnsafe;
      while (!_stopped && _texts.isNotEmpty) {
        await _synthesizeWithRetry(_texts.first, voice);
        if (!_stopped) _texts.removeFirst();
      }
      if (!_stopped) _finish();
    } catch (error) {
      if (!_stopped) {
        _finish(error: error);
      }
    } finally {
      _running = false;
      await _disconnect();
    }
  }

  Future<void> _synthesizeWithRetry(String text, String voice) async {
    var retries = 0;
    while (!_stopped) {
      try {
        await _synthesizeChunk(text, voice);
        return;
      } catch (error) {
        await _disconnect();
        if (_stopped) return;
        // Never replay audio that has already been delivered to the caller.
        if (_chunkAudioBytes > 0 ||
            retries >= request.maxRetries ||
            request.retryDelay <= Duration.zero ||
            !_canRetry(error)) {
          rethrow;
        }
        retries++;
        if (!await _retryDelay.wait(waitDuration: request.retryDelay)) return;
      }
    }
  }

  Future<void> _synthesizeChunk(String text, String voice) async {
    _chunkAudioBytes = 0;
    await _connect();
    if (_stopped) return;
    final completion = Completer<void>();
    _chunkCompletion = completion;
    try {
      _connection.sendSynthRequest(
        voiceName: voice,
        synthReq: request,
        text: text,
      );
      await completion.future;
    } finally {
      _chunkCompletion = null;
    }
  }

  Future<void> _connect() async {
    if (_connection.isConnected) return;
    await _disconnect();
    await _connection.connect();
    if (_stopped) {
      await _connection.disconnect();
      return;
    }
    _subscription = _connection.messageStream.listen(
      _handleMessage,
      onError: (Object error) => _completeChunk(error: error),
      onDone: () => _completeChunk(
        error: WebsocketCloseException(
          _connection.closeCode,
          _connection.closeReason,
        ),
      ),
    );
    _connection.sendSpeechConfig(boundaryType: request.boundaryType);
  }

  Future<void> _disconnect() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    await _connection.disconnect();
  }

  bool _canRetry(Object error) {
    if (error is EdgeTTSException) {
      return error.code == EdgeTtsErrorCode.networkTimeout;
    }
    return error is WebsocketCloseException &&
        [
          null,
          WebSocketStatus.normalClosure,
          WebSocketStatus.abnormalClosure,
          WebSocketStatus.noStatusReceived,
        ].contains(error.closeCode);
  }

  void _handleMessage(dynamic message) {
    if (_stopped || _finished) return;
    try {
      if (message is String) {
        final (headers, metadata) = _messageParser.parseTextMessage(message);
        if (metadata != null) {
          synthCallback.onRageStart(metadata, request.utteranceId);
        }
        if (headers['Path'] == 'turn.end') {
          _completeChunk(
            error: _chunkAudioBytes == 0
                ? const EdgeTTSException(
                    EdgeTtsErrorCode.unknownServerResponse,
                    'No audio was received from the service.',
                  )
                : null,
          );
        }
      } else if (message is List<int>) {
        final (_, audio) = _messageParser.parseBinaryMessage(message);
        if (audio != null) {
          _chunkAudioBytes += audio.data.length;
          synthCallback.onAudioData(audio.data, request.utteranceId);
        }
      } else {
        throw const EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          'Unsupported WebSocket message type.',
        );
      }
    } catch (error) {
      _completeChunk(error: error);
    }
  }

  void _completeChunk({Object? error}) {
    final completion = _chunkCompletion;
    if (completion == null || completion.isCompleted) return;
    if (error == null) {
      completion.complete();
    } else {
      completion.completeError(error);
    }
  }

  void _finish({Object? error}) {
    if (_finished) return;
    _finished = true;
    _texts.clear();
    delegate.onSynthClose(this);
    if (error != null) {
      synthCallback.onError(error, request.utteranceId);
    } else {
      synthCallback.onDone(request.utteranceId);
    }
  }
}
