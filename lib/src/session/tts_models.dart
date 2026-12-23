import 'dart:typed_data';

enum BoundaryType { sentence, word }

/// Input owned by the caller. Events carry its ID rather than its full text.
class TtsUtterance {
  final String id;
  final String text;

  TtsUtterance({required this.id, required this.text}) {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Must not be empty');
    }
    if (text.trim().isEmpty) {
      throw ArgumentError.value(text, 'text', 'Must not be empty');
    }
  }
}

class TtsOptions {
  final double rate;
  final double volume;
  final double pitch;
  final BoundaryType boundaryType;

  const TtsOptions({
    this.rate = 1,
    this.volume = 1,
    this.pitch = 1,
    this.boundaryType = BoundaryType.sentence,
  });

  void validate() {
    for (final (name, value, min, max) in [
      ('rate', rate, 0.5, 2.0),
      ('volume', volume, 0.0, 1.0),
      ('pitch', pitch, 0.5, 1.5),
    ]) {
      if (!value.isFinite || value < min || value > max) {
        throw ArgumentError.value(value, name, 'Must be between $min and $max');
      }
    }
  }
}

class TtsClientOptions {
  /// Set to zero to close the WebSocket after each utterance.
  final Duration connectionIdleTimeout;
  final Duration connectTimeout;
  final int maxRetries;
  final Duration retryDelay;

  const TtsClientOptions({
    this.connectionIdleTimeout = const Duration(seconds: 5),
    this.connectTimeout = const Duration(seconds: 10),
    this.maxRetries = 3,
    this.retryDelay = const Duration(milliseconds: 100),
  });

  void validate() {
    if (connectionIdleTimeout.isNegative) {
      throw ArgumentError('connectionIdleTimeout must not be negative');
    }
    if (connectTimeout <= Duration.zero) {
      throw ArgumentError('connectTimeout must be positive');
    }
    if (maxRetries < 0) throw ArgumentError('maxRetries must not be negative');
    if (retryDelay < Duration.zero) {
      throw ArgumentError('retryDelay must not be negative');
    }
  }
}

enum TtsQueueMode { add, flush }

/// Controls synthesis. Playback buffers must apply the corresponding reset too.
enum TtsInterruptionPolicy { immediate, finishCurrent }

class TtsInterruptionContext {
  final String incomingUtteranceId;
  final String? activeUtteranceId;
  final bool audioStarted;
  const TtsInterruptionContext({
    required this.incomingUtteranceId,
    required this.activeUtteranceId,
    required this.audioStarted,
  });
}

typedef TtsInterruptionStrategy =
    TtsInterruptionPolicy Function(TtsInterruptionContext context);

/// UTF-16 code-unit offsets, as used by String.substring(start, end).
class TtsTextRange {
  final int start;
  final int end;
  const TtsTextRange(this.start, this.end);
}

sealed class TtsEvent {
  final String utteranceId;
  const TtsEvent(this.utteranceId);
}

final class TtsUtteranceStarted extends TtsEvent {
  const TtsUtteranceStarted(super.utteranceId);
}

final class TtsAudioChunk extends TtsEvent {
  final Uint8List bytes;
  TtsAudioChunk(super.utteranceId, this.bytes);
}

final class TtsBoundary extends TtsEvent {
  final TtsTextRange range;
  final Duration offset;
  final Duration duration;
  final BoundaryType type;
  const TtsBoundary(
    super.utteranceId, {
    required this.range,
    required this.offset,
    required this.duration,
    required this.type,
  });
}

final class TtsUtteranceCompleted extends TtsEvent {
  const TtsUtteranceCompleted(super.utteranceId);
}

final class TtsUtteranceCancelled extends TtsEvent {
  const TtsUtteranceCancelled(super.utteranceId);
}

/// Tells a player to discard stale buffered audio, including already completed
/// utterances. [utteranceId] is the incoming replacement, not a cancelled ID.
final class TtsQueueFlushed extends TtsEvent {
  final TtsInterruptionPolicy policy;
  final String? retainedUtteranceId;
  const TtsQueueFlushed(
    super.utteranceId, {
    required this.policy,
    this.retainedUtteranceId,
  });
}

class TtsAudio {
  final String utteranceId;
  final Uint8List bytes;
  final List<TtsBoundary> boundaries;
  String get mimeType => 'audio/mpeg';
  int get sampleRate => 24000;
  int get channels => 1;
  TtsAudio({
    required this.utteranceId,
    required this.bytes,
    required List<TtsBoundary> boundaries,
  }) : boundaries = List.unmodifiable(boundaries);
}

class TtsSynthesisException implements Exception {
  final String utteranceId;
  final Object cause;
  const TtsSynthesisException(this.utteranceId, this.cause);
  @override
  String toString() => 'TtsSynthesisException($utteranceId): $cause';
}

/// An add waiting for capacity was superseded before it was accepted.
class TtsQueueClearedException implements Exception {
  final String utteranceId;
  const TtsQueueClearedException(this.utteranceId);
  @override
  String toString() => 'Pending add superseded: $utteranceId';
}
