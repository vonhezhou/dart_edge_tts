import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:dart_edge_tts/src/session/boundary_mapper.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/synth/speech_boundary.dart';
import 'package:dart_edge_tts/src/synth/synthesis_task.dart';

typedef SynthesisTaskFactory =
    SynthesisTask Function(
      TtsUtterance utterance,
      void Function(List<int>) onAudio,
      void Function(SpeechBoundary) onBoundary,
    );

/// A single-consumer, ordered synthesis queue. Subscribe before awaiting adds
/// that can fill the queue. [done] means production has stopped, not playback.
abstract interface class TtsSession {
  int get maxPendingUtterances;
  Stream<TtsEvent> get events;
  Future<void> get done;
  Future<void> add(
    TtsUtterance utterance, {
    TtsQueueMode queueMode = TtsQueueMode.add,
    TtsInterruptionPolicy? interruptionPolicy,
  });
  void finishInput();
  Future<void> cancel();
}

/// Internal session implementation, created by EdgeTts.createSession().
class SynthesisSession implements TtsSession {
  @override
  final int maxPendingUtterances;
  final SynthesisTaskFactory _createTask;
  final TtsInterruptionStrategy? _strategy;
  final void Function(TtsSession) _onClose;
  final Queue<TtsUtterance> _queue = Queue();
  final Set<String> _ids = {};
  final Completer<void> _done = Completer<void>();
  late final StreamController<TtsEvent> _events;
  Completer<void> _changed = Completer<void>();
  _ActiveUtterance? _active;
  bool _listening = false, _paused = false, _pumping = false;
  bool _inputClosed = false, _closed = false;
  int _generation = 0;
  Future<void>? _cancellation;

  SynthesisSession({
    required SynthesisTaskFactory createTask,
    required void Function(TtsSession) onClose,
    this.maxPendingUtterances = 8,
    TtsInterruptionStrategy? interruptionStrategy,
  }) : _createTask = createTask,
       _onClose = onClose,
       _strategy = interruptionStrategy {
    if (maxPendingUtterances < 1) {
      throw ArgumentError('maxPendingUtterances must be positive');
    }
    // Listening to errors here prevents an unobserved done future from becoming
    // an uncaught error when the caller handles errors through events only.
    unawaited(
      _done.future.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
    _events = StreamController<TtsEvent>(
      onListen: () {
        _listening = true;
        _kick();
      },
      onPause: () {
        _paused = true;
        _active?.task?.pause();
      },
      onResume: () {
        _paused = false;
        _active?.task?.resume();
        _kick();
      },
      onCancel: () => cancel(),
    );
  }

  @override
  Stream<TtsEvent> get events => _events.stream;
  @override
  Future<void> get done => _done.future;

  /// Completes on admission, not synthesis. Waiting adds are invalidated by a
  /// later flush. IDs are unique for the entire session, including flushed IDs.
  @override
  Future<void> add(
    TtsUtterance utterance, {
    TtsQueueMode queueMode = TtsQueueMode.add,
    TtsInterruptionPolicy? interruptionPolicy,
  }) async {
    _ensureAccepting();
    if (_ids.contains(utterance.id)) {
      throw ArgumentError('Duplicate utteranceId: ${utterance.id}');
    }
    if (queueMode != TtsQueueMode.flush && interruptionPolicy != null) {
      throw ArgumentError('interruptionPolicy requires queueMode.flush');
    }
    TtsInterruptionPolicy? policy;
    if (queueMode == TtsQueueMode.flush) {
      policy =
          interruptionPolicy ??
          _strategy?.call(
            TtsInterruptionContext(
              incomingUtteranceId: utterance.id,
              activeUtteranceId: _active?.utterance.id,
              audioStarted: _active?.audioStarted ?? false,
            ),
          ) ??
          TtsInterruptionPolicy.immediate;
    }
    _ids.add(utterance.id);
    if (policy != null) _flush(utterance.id, policy);
    final generation = _generation;
    while (_queue.length >= maxPendingUtterances) {
      await _changed.future;
      _ensureAccepting();
      if (generation != _generation) {
        throw TtsQueueClearedException(utterance.id);
      }
    }
    _queue.add(utterance);
    _kick();
  }

  @override
  void finishInput() {
    if (_closed || _inputClosed) return;
    _inputClosed = true;
    _wake();
    _kick();
    _completeIfDrained();
  }

  /// Cancellation is a normal end. No further audio is emitted after this call.
  @override
  Future<void> cancel() => _cancellation ??= _cancel();

  Future<void> _cancel() async {
    if (_closed) return;
    _inputClosed = true;
    _generation++;
    _cancelQueued();
    final active = _active;
    if (active != null && !active.cancelled) {
      active.cancelled = true;
      _emit(TtsUtteranceCancelled(active.utterance.id));
    }
    _close();
    await active?.task?.stop();
  }

  void _ensureAccepting() {
    if (_closed || _inputClosed) {
      throw StateError('Session is no longer accepting text');
    }
  }

  void _flush(String incomingId, TtsInterruptionPolicy policy) {
    _generation++;
    final active = _active;
    final retained =
        policy == TtsInterruptionPolicy.finishCurrent &&
            active?.cancelled == false
        ? active?.utterance.id
        : null;
    _emit(
      TtsQueueFlushed(
        incomingId,
        policy: policy,
        retainedUtteranceId: retained,
      ),
    );
    _cancelQueued();
    if (active != null &&
        policy == TtsInterruptionPolicy.immediate &&
        !active.cancelled) {
      active.cancelled = true;
      _emit(TtsUtteranceCancelled(active.utterance.id));
      // stop sets the transport's stop guard synchronously, suppressing late data.
      unawaited(
        active.task!.stop().catchError((Object error, StackTrace stack) {
          _fail(active.utterance.id, error, stack);
        }),
      );
    }
    _wake();
  }

  void _cancelQueued() {
    while (_queue.isNotEmpty) {
      _emit(TtsUtteranceCancelled(_queue.removeFirst().id));
    }
    _wake();
  }

  void _wake() {
    final changed = _changed;
    _changed = Completer<void>();
    if (!changed.isCompleted) changed.complete();
  }

  void _kick() {
    if (_pumping || !_listening || _paused || _closed || _queue.isEmpty) return;
    _pumping = true;
    unawaited(_pump());
  }

  Future<void> _pump() async {
    try {
      while (!_closed && !_paused && _queue.isNotEmpty) {
        final active = _ActiveUtterance(_queue.removeFirst());
        _active = active;
        _wake();
        try {
          final task = _createTask(
            active.utterance,
            (bytes) => _handleAudio(active, bytes),
            (boundary) => _handleBoundary(active, boundary),
          );
          active.task = task;
          if (_paused) task.pause();
          _emit(TtsUtteranceStarted(active.utterance.id));
          await task.run();
          if (!_closed && !active.cancelled) {
            _emit(TtsUtteranceCompleted(active.utterance.id));
          }
        } catch (error, stack) {
          if (!active.cancelled && !_closed) {
            _fail(active.utterance.id, error, stack);
          }
        } finally {
          _active = null;
        }
      }
    } finally {
      _pumping = false;
      _completeIfDrained();
      _kick();
    }
  }

  void _handleAudio(_ActiveUtterance active, List<int> bytes) {
    if (_closed || active.cancelled) return;
    active.audioStarted = true;
    _emit(TtsAudioChunk(active.utterance.id, Uint8List.fromList(bytes)));
  }

  void _handleBoundary(_ActiveUtterance active, SpeechBoundary boundary) {
    if (_closed || active.cancelled) return;
    _emit(
      TtsBoundary(
        active.utterance.id,
        range: active.mapper.locate(boundary.text),
        offset: Duration(microseconds: boundary.offsetUs),
        duration: Duration(microseconds: boundary.durationUs),
        type: boundary.type,
      ),
    );
  }

  void _completeIfDrained() {
    if (_inputClosed && !_pumping && _queue.isEmpty && !_closed) _close();
  }

  void _emit(TtsEvent event) {
    if (!_closed) _events.add(event);
  }

  void _fail(String id, Object error, StackTrace stack) {
    if (_closed) return;
    final failure = error is TtsSynthesisException
        ? error
        : TtsSynthesisException(id, error);
    _events.addError(failure, stack);
    _cancelQueued();
    _close(error: failure, stack: stack);
  }

  void _close({Object? error, StackTrace? stack}) {
    if (_closed) return;
    _closed = true;
    _wake();
    unawaited(_events.close());
    _onClose(this);
    if (error == null) {
      _done.complete();
    } else {
      _done.completeError(error, stack);
    }
  }
}

class _ActiveUtterance {
  final TtsUtterance utterance;
  late final BoundaryMapper mapper = BoundaryMapper(utterance.text);
  SynthesisTask? task;
  bool cancelled = false, audioStarted = false;
  _ActiveUtterance(this.utterance);
}
