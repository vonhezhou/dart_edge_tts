import 'dart:async';

import 'package:dart_edge_tts/src/session/tts_session.dart';
import 'package:dart_edge_tts/src/session/utterance_queue.dart';
import 'package:dart_edge_tts/src/session/utterance_events.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/synth/speech_boundary.dart';
import 'package:dart_edge_tts/src/synth/synthesis_task.dart';

typedef SynthesisTaskFactory =
    SynthesisTask Function(
      TtsUtterance utterance,
      void Function(List<int>) onAudio,
      void Function(SpeechBoundary) onBoundary,
    );

/// Internal session implementation, created by EdgeTts.createSession().
class SynthesisSession implements TtsSession {
  @override
  int get maxPendingUtterances => _queue.capacity;
  final SynthesisTaskFactory _createTask;
  final TtsInterruptionStrategy? _strategy;
  final void Function(TtsSession) _onClose;
  final UtteranceQueue _queue;
  final Completer<void> _done = Completer<void>();
  late final StreamController<TtsEvent> _events;
  UtteranceEvents? _active;
  bool _listening = false, _paused = false, _pumping = false;
  bool _closed = false;
  Future<void>? _cancellation;

  SynthesisSession({
    required SynthesisTaskFactory createTask,
    required void Function(TtsSession) onClose,
    int maxPendingUtterances = 8,
    TtsInterruptionStrategy? interruptionStrategy,
  }) : _queue = UtteranceQueue(maxPendingUtterances),
       _createTask = createTask,
       _onClose = onClose,
       _strategy = interruptionStrategy {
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
    _queue.checkCanAdd(utterance.id);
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
    if (policy != null) _flush(utterance.id, policy);
    await _queue.add(utterance);
    _kick();
  }

  @override
  void finishInput() {
    if (_closed || !_queue.accepting) return;
    _queue.finish();
    _kick();
    _completeIfDrained();
  }

  /// Cancellation is a normal end. No further audio is emitted after this call.
  @override
  Future<void> cancel() => _cancellation ??= _cancel();

  Future<void> _cancel() async {
    if (_closed) return;
    _queue.finish();
    _cancelQueued();
    final active = _active;
    if (active != null && !active.cancelled) {
      active.cancelled = true;
      _emit(TtsUtteranceCancelled(active.utterance.id));
    }
    final cleanup = active?.task?.stop() ?? Future<void>.value();
    _close(cleanup: cleanup);
    await cleanup;
  }

  void _flush(String incomingId, TtsInterruptionPolicy policy) {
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
  }

  void _cancelQueued() {
    for (final utterance in _queue.clear()) {
      _emit(TtsUtteranceCancelled(utterance.id));
    }
  }

  void _kick() {
    if (_pumping || !_listening || _paused || _closed || _queue.isEmpty) return;
    _pumping = true;
    unawaited(_pump());
  }

  Future<void> _pump() async {
    try {
      while (!_closed && !_paused && _queue.isNotEmpty) {
        final active = UtteranceEvents(
          _queue.take(),
          isOpen: () => !_closed,
          emit: _emit,
        );
        _active = active;
        try {
          final task = _createTask(
            active.utterance,
            active.audio,
            active.boundary,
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

  void _completeIfDrained() {
    if (!_queue.accepting && !_pumping && _queue.isEmpty && !_closed) _close();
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

  void _close({Object? error, StackTrace? stack, Future<void>? cleanup}) {
    if (_closed) return;
    _closed = true;
    _queue.finish();
    unawaited(_events.close());
    if (cleanup == null) {
      _finishClose(error, stack);
    } else {
      unawaited(
        cleanup.then<void>(
          (_) => _finishClose(error, stack),
          onError: (Object failure, StackTrace trace) =>
              _finishClose(failure, trace),
        ),
      );
    }
  }

  void _finishClose(Object? error, StackTrace? stack) {
    _onClose(this);
    if (error == null) {
      _done.complete();
    } else {
      _done.completeError(error, stack);
    }
  }
}
