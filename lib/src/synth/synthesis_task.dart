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
import 'package:dart_edge_tts/src/synth/idle_connection.dart';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:dart_edge_tts/src/utils/cancellable_delay_future.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:logging/logging.dart';

final _logger = Logger('SynthesisTask');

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
  final IdleConnection? _idle;
  final _clock = Stopwatch();
  bool _accepted = false;
  bool _reused = false;
  final _messageParser = MessageParser();
  final _retryDelay = CancellableDelayedFuture();

  StreamSubscription<dynamic>? _subscription;
  Completer<void>? _chunkCompletion;
  int _chunkAudioBytes = 0;
  final _pendingBoundaries = <SpeechBoundary>[];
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
    IdleConnection? idle,
    StreamSubscription<dynamic>? subscription,
  }) : _connection = connection,
       _idle = idle,
       _subscription = subscription,
       _texts = Queue.of(splitText(utterance.text)) {
    if (subscription != null) {
      _bind(subscription);
      _logger.info('Reusing idle WebSocket');
    }
  }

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
    var completed = false;
    try {
      while (!_stopped && _texts.isNotEmpty) {
        await _synthesizeWithRetry(_texts.first);
        if (!_stopped) _texts.removeFirst();
      }
      completed = !_stopped;
    } catch (_) {
      if (!_stopped) rethrow;
    } finally {
      _texts.clear();
      try {
        final subscription = _subscription;
        if (completed &&
            subscription != null &&
            (_idle?.offer((_connection, subscription), options.boundaryType) ??
                false)) {
          _subscription = null;
        } else {
          await _disconnect();
        }
      } finally {
        _finished = true;
      }
    }
  }

  Future<void> _synthesizeWithRetry(String text) async {
    final previousEnd = _messageParser.lastDurationOffsetUs;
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
        _messageParser.lastDurationOffsetUs = previousEnd;
        // 连续首包前断连时退避，首次重试仍保持原来的响应速度。
        final delay = error is WebsocketCloseException && _accepted
            ? clientOptions.retryDelay * (1 << retries.clamp(0, 2))
            : clientOptions.retryDelay;
        retries++;
        if (error is WebsocketCloseException) {
          _logger.info(
            'WebSocket ${error.closeCode} closed before audio, '
            'retry $retries/${clientOptions.maxRetries} in ${delay.inMilliseconds}ms',
          );
        }
        if (!await _retryDelay.wait(waitDuration: delay)) {
          return;
        }
      }
    }
  }

  Future<void> _synthesizeChunk(String text) async {
    _chunkAudioBytes = 0;
    _accepted = false;
    _reused = _connection.isConnected;
    _clock
      ..reset()
      ..start();
    if (!_reused) await _connect();
    if (_stopped) return;
    final completion = Completer<void>();
    _chunkCompletion = completion;
    try {
      _connection.sendText(escapedText: text, voice: voice, options: options);
      await completion.future;
    } finally {
      _chunkCompletion = null;
      _pendingBoundaries.clear();
    }
  }

  Future<void> _connect() async {
    await _disconnect();
    if (_stopped) return;
    await _connection.connect();
    if (_stopped) {
      await _connection.disconnect();
      return;
    }
    final subscription = _connection.messageStream.listen(null);
    _subscription = subscription;
    _bind(subscription);
    if (_paused) subscription.pause();
    _connection.sendSpeechConfig(options.boundaryType);
  }

  void _bind(StreamSubscription<dynamic> subscription) {
    subscription
      ..onData(_handleMessage)
      ..onError((Object error) => _completeChunk(error: error))
      ..onDone(() {
        _logger.info(
          'WebSocket ${_connection.closeCode} closed after ${_clock.elapsedMilliseconds}ms '
          '(accepted=$_accepted, reused=$_reused, bytes=$_chunkAudioBytes)',
        );
        _completeChunk(
          error: WebsocketCloseException(
            _connection.closeCode,
            _connection.closeReason,
          ),
        );
      });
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
    if (error is! WebsocketCloseException) return false;
    // dart:io 也可能将底层连接重置映射为无原因的 1002。
    if (error.closeCode == WebSocketStatus.protocolError) {
      return (error.closeReason?.isEmpty ?? true) && (_accepted || _reused);
    }
    return const [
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
        if (const {
          'turn.start',
          'response',
          'audio.metadata',
        }.contains(headers['Path'])) {
          _accepted = true;
        }
        // 首包前的字幕可能随重连重新下发，先不要推进调用方的文本游标。
        if (_chunkAudioBytes == 0) {
          _pendingBoundaries.addAll(metadata);
        } else {
          metadata.forEach(onBoundary);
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
          if (_chunkAudioBytes == 0) {
            _logger.info(
              'First audio after ${_clock.elapsedMilliseconds}ms (reused=$_reused)',
            );
            _pendingBoundaries.forEach(onBoundary);
            _pendingBoundaries.clear();
          }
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
