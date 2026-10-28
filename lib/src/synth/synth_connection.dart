import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/utils/ssml_utils.dart';

/// Internal transport boundary for synthesis and in-memory tests.
abstract class SynthConnection {
  Future<void> connect();
  Future<void> disconnect();
  Stream<dynamic> get messageStream;
  bool get isConnected;
  int? get closeCode;
  String? get closeReason;
  void sendMessage(String message);

  void sendSpeechConfig(BoundaryType boundaryType) =>
      sendMessage(createSpeechConfigSsml(boundaryType));

  void sendText({
    required String escapedText,
    required Voice voice,
    required TtsOptions options,
  }) => sendMessage(
    createSynthSsml(
      voiceName: voice.name,
      pitch: options.pitchStr,
      rate: options.rateStr,
      volume: options.volumeStr,
      text: escapedText,
    ),
  );
}
