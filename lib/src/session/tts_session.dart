import 'package:dart_edge_tts/src/session/tts_models.dart';

/// A single-consumer, ordered synthesis queue. Subscribe before awaiting adds
/// that can fill the queue. [done] means production has stopped, not playback.
abstract interface class TtsSession {
  /// Pending input capacity, excluding the active utterance.
  int get maxPendingUtterances;

  /// Single-subscription output. Cancelling it cancels this session; pausing
  /// it pauses transport delivery and starting new utterances.
  Stream<TtsEvent> get events;

  /// Completes after production and active transport cleanup, not playback.
  Future<void> get done;

  /// Waits for admission, not synthesis. IDs must remain unique for the session.
  /// A flush clears pending text; its explicit interruption policy overrides the
  /// session strategy. Producers awaiting capacity are invalidated by a flush.
  Future<void> add(
    TtsUtterance utterance, {
    TtsQueueMode queueMode = TtsQueueMode.add,
    TtsInterruptionPolicy? interruptionPolicy,
  });

  /// Reject new text and drain input already accepted.
  void finishInput();

  /// Stop production, discard queued input and await transport release.
  Future<void> cancel();
}
