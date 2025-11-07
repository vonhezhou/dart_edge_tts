import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/utils/ssml_utils.dart';

mixin SynthApi {
  void sendMessage(String message);

  void sendSpeechConfig({required BoundaryType boundaryType}) {
    sendMessage(createSpeechConfigSsml(boundaryType));
  }

  void sendSynthRequest({
    required String text,
    required String voiceName,
    required SynthRequest synthReq,
  }) {
    sendMessage(
      createSynthSsml(
        voiceName: voiceName.isNotEmpty ? voiceName : synthReq.voice,
        pitch: synthReq.pitchStr,
        rate: synthReq.rateStr,
        volume: synthReq.volumeStr,
        text: text,
      ),
    );
  }
}
