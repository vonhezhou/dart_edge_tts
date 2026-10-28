import 'package:dart_edge_tts/src/models/voice.dart';

/// Immutable snapshots, concurrent refresh coalescing and stable voice identity.
class VoiceCatalog {
  final Future<List<Voice>> Function() _fetch;
  List<Voice>? _voices;
  Set<String> _names = {};
  Future<List<Voice>>? _refresh;

  VoiceCatalog(Future<List<Voice>> Function() fetch) : _fetch = fetch;

  bool contains(Voice voice) => _names.contains(voice.name);

  Future<List<Voice>> list({bool refresh = false}) {
    if (_refresh case final pending?) return pending;
    if (!refresh && _voices != null) return Future.value(_voices!);
    return _refresh = _load();
  }

  Future<List<Voice>> _load() async {
    try {
      final voices = List<Voice>.unmodifiable(
        await Future<List<Voice>>.sync(_fetch),
      );
      _names = voices.map((voice) => voice.name).toSet();
      _voices = voices;
      return voices;
    } finally {
      _refresh = null;
    }
  }
}
