import 'package:dart_edge_tts/src/session/tts_models.dart';

/// Decoded protocol metadata; only ranges are exposed in public session events.
class SpeechBoundary {
  final BoundaryType type;
  final int durationUs;
  final int offsetUs;
  final String text;
  const SpeechBoundary({
    required this.type,
    required this.durationUs,
    required this.offsetUs,
    required this.text,
  });
}
