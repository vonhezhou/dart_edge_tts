import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';

/// Service metadata contains decoded text. Match it against the cleaned source,
/// not escaped SSML, preserving original UTF-16 indices across chunk boundaries.
class BoundaryMapper {
  final String _text;
  int _cursor = 0;
  BoundaryMapper(String text) : _text = removeIncompatibleCharacters(text);

  TtsTextRange locate(String boundaryText) {
    final start = _text.indexOf(boundaryText, _cursor);
    if (boundaryText.isEmpty || start < 0) {
      throw FormatException(
        'Speech boundary does not match the input at $_cursor',
      );
    }
    _cursor = start + boundaryText.length;
    return TtsTextRange(start, _cursor);
  }
}
