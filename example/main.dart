import 'package:dart_edge_tts/dart_edge_tts.dart';

Future<void> main() async {
  final tts = EdgeTts();
  try {
    final voice = (await tts.listVoices()).firstWhere(
      (voice) => voice.shortName == 'zh-CN-XiaoxiaoNeural',
    );
    final utterance = TtsUtterance(id: 'hello', text: '你好，这是新的语音合成接口。');
    final audio = await tts.synthesize(utterance, voice: voice);
    print(
      '${audio.utteranceId}: ${audio.bytes.length} bytes (${audio.mimeType})',
    );
    await tts.save(
      utterance,
      voice: voice,
      audioPath: 'build/example/hello.mp3',
      subtitlesPath: 'build/example/hello.srt',
    );
  } finally {
    await tts.close();
  }
}
