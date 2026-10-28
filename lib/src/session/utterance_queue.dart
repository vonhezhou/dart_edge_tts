import 'dart:async';
import 'dart:collection';

import 'package:dart_edge_tts/src/session/tts_models.dart';

/// Ordered admission with bounded pending input and generation-based flushes.
/// The active utterance belongs to the scheduler, not this queue.
class UtteranceQueue {
  final int capacity;
  final Queue<TtsUtterance> _pending = Queue();
  final Set<String> _ids = {};
  Completer<void> _changed = Completer<void>();
  bool _accepting = true;
  int _generation = 0;

  UtteranceQueue(this.capacity) {
    if (capacity < 1) throw ArgumentError('Queue capacity must be positive');
  }

  bool get isEmpty => _pending.isEmpty;
  bool get isNotEmpty => _pending.isNotEmpty;
  bool get accepting => _accepting;

  void checkCanAdd(String id) {
    if (!_accepting) throw StateError('Session is no longer accepting text');
    if (_ids.contains(id)) throw ArgumentError('Duplicate utteranceId: $id');
  }

  Future<void> add(TtsUtterance utterance) async {
    checkCanAdd(utterance.id);
    _ids.add(utterance.id);
    final generation = _generation;
    while (_pending.length >= capacity) {
      await _changed.future;
      if (!_accepting) throw StateError('Session is no longer accepting text');
      if (generation != _generation) {
        throw TtsQueueClearedException(utterance.id);
      }
    }
    _pending.add(utterance);
  }

  TtsUtterance take() {
    final utterance = _pending.removeFirst();
    _wake();
    return utterance;
  }

  /// Invalidate waiting producers too, even when no accepted input is pending.
  List<TtsUtterance> clear() {
    _generation++;
    final removed = _pending.toList();
    _pending.clear();
    _wake();
    return removed;
  }

  /// Stop admission while preserving already accepted input for draining.
  void finish() {
    _accepting = false;
    _wake();
  }

  void _wake() {
    final changed = _changed;
    _changed = Completer<void>();
    changed.complete();
  }
}
