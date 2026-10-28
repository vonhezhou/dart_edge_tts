/// Coordinates text chunks, transport messages, retries and cancellation.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/synth/message_parser.dart';
import 'package:dart_edge_tts/src/synth/speech_boundary.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:dart_edge_tts/src/utils/cancellable_delay_future.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';

/// Runs one utterance, throws synthesis failures, and supports cancellation.
/// This engine is internal; callers use EdgeTts and TtsSession.
class SynthesisTask {
  final TtsUtterance utterance;
  final Voice voice;
  final TtsOptions options;
  final TtsClientOptions clientOptions;
  final void Function(List<int>) onAudio;
  final void Function(SpeechBoundary) onBoundary;

  final Queue<String> _texts;
  final SynthConnection _connection;
  final _messageParser = MessageParser();
  final _retryDelay = CancellableDelayedFuture();

  StreamSubscription<dynamic>? _subscription;
  Completer<void>? _chunkCompletion;
  int _chunkAudioBytes = 0;
  bool _paused = false;
  bool _stopped = false;
  bool _finished = false;
  Future<void>? _runFuture;
  Future<void>? _stopFuture;
  Future<void>? _disconnecting;

  SynthesisTask({
    required this.utterance,
    required this.voice,
    required this.options,
    required this.clientOptions,
    required this.onAudio,
    required this.onBoundary,
    required SynthConnection connection,
  }) : _connection = connection,
       _texts = Queue.of(splitText(utterance.text));

  /// Pauses transport delivery when a session consumer applies backpressure.
  void pause() {
    _paused = true;
    _subscription?.pause();
  }

  void resume() {
    _paused = false;
    _subscription?.resume();
  }

  /// Cancel pending work and release its transport.
  Future<void> stop() => _stopFuture ??= _stop();

  Future<void> _stop() async {
    if (_finished) return;
    _stopped = true;
    _texts.clear();
    _retryDelay.cancel();
    _completeChunk();
    await _disconnect();
    // A cancelled connect may still be unwinding. Do not report shutdown until
    // the task's own finally block has also released the transport.
    try {
      await _runFuture;
    } catch (_) {
      // The run future reports synthesis failures to its original caller.
    }
  }

  Future<void> run() => _runFuture ??= _run();

  Future<void> _run() async {
    if (_stopped) return;
    try {
      while (!_stopped && _texts.isNotEmpty) {
        await _synthesizeWithRetry(_texts.first);
        if (!_stopped) _texts.removeFirst();
      }
    } catch (_) {
      if (!_stopped) rethrow;
    } finally {
      _texts.clear();
      try {
        await _disconnect();
      } finally {
        _finished = true;
      }
    }
  }

  Future<void> _synthesizeWithRetry(String text) async {
    var retries = 0;
    while (!_stopped) {
      try {
        await _synthesizeChunk(text);
        return;
      } catch (error) {
        await _disconnect();
        if (_stopped) return;
        // Never replay audio that has already been delivered to the caller.
        if (_chunkAudioBytes > 0 ||
            retries >= clientOptions.maxRetries ||
            clientOptions.retryDelay <= Duration.zero ||
            !_canRetry(error)) {
          rethrow;
        }
        retries++;
        if (!await _retryDelay.wait(waitDuration: clientOptions.retryDelay)) {
          return;
        }
      }
    }
  }

  Future<void> _synthesizeChunk(String text) async {
    _chunkAudioBytes = 0;
    await _connect();
    if (_stopped) return;
    final completion = Completer<void>();
    _chunkCompletion = completion;
    try {
      _connection.sendText(escapedText: text, voice: voice, options: options);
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
    if (_paused) _subscription!.pause();
    _connection.sendSpeechConfig(options.boundaryType);
  }

  Future<void> _disconnect() => _disconnecting ??= _releaseTransport();

  Future<void> _releaseTransport() async {
    try {
      final subscription = _subscription;
      _subscription = null;
      await subscription?.cancel();
      await _connection.disconnect();
    } finally {
      _disconnecting = null;
    }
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
        final (headers, metadata) = _messageParser.parseTextMessages(message);
        for (final boundary in metadata) {
          onBoundary(boundary);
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
          onAudio(audio.data);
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
}
