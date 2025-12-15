import 'dart:convert';
import 'dart:io';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:logging/logging.dart';

const testString = """The quick brown fox jumps over the lazy dog. 
混沌未分天地乱，茫茫渺渺无人见。 自从盘古破鸿蒙，开辟从兹清浊辨。 覆载群生仰至仁，发明万物皆为善。 欲知造化会元功，须看《西游释厄传》。
The quick brown fox jumps over the lazy dog.
我说"1<2" & 3>0，对吧？
Whether the weather be fine or whether the weather be not.
Whether the weather be cold or whether the weather be hot.
We'll weather the weather whether we like it or not.
季姬寂，集鸡，鸡即棘鸡。棘鸡饥叽，季姬及箕稷济鸡。鸡既济，跻姬笈，季姬忌，急咭鸡，鸡急，继圾几，季姬急，即籍箕击鸡，箕疾击几伎，伎即齑，鸡叽集几基，季姬急极屐击鸡，鸡既殛，季姬激，即记《季姬击鸡记》。
なまむぎ　なまごめ　なまたまご
간장공장 공장장은 강공장장이고된장공장 공장장은 공공장장이다
Cinq chiens chassent six chats.
На дворе-трава, на траве-дрова. Не руби дрова на траве-двора.
""";

void main() async {
  Logger.root.level = Level.ALL;
  final logFilePath =
      Platform.script.resolve("example_out").toFilePath() +
      "${Platform.pathSeparator}log.txt";
  await File(logFilePath).create(recursive: true);
  final logFile = File(logFilePath).openWrite();
  Logger.root.onRecord.listen(
    (record) {
      final logStr = '${record.level.name}: ${record.time}: ${record.message}';
      logFile.writeln(logStr);
      print(logStr);
    },
    onDone: () async {
      await logFile.close();
    },
  );

  final dir = Directory(Platform.script.resolve("example_out").toFilePath());
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }

  final client = EdgeTts();

  await client.init();

  try {
    await tryGenMp3(client);
  } catch (e) {
    Logger.root.severe('Error: $e');
  }

  await client.dispose();
}

Future<void> tryGenMp3(EdgeTts client) async {
  Voice? voice;
  final voices = await client.getVoices();
  for (var ii in voices) {
    if (ii.shortName.toLowerCase().contains("multilingualneural")) {
      voice = ii;
      break;
    }
  }
  voice ??= await client.getDefaultVoice();

  var wavFilePath = Platform.script.resolve("example_out/test.mp3");
  var lrcFilePath = Platform.script.resolve("example_out/test.lrc");
  final fileSynthCallback = FileSynthCallback(
    audio: File(wavFilePath.toFilePath()).openWrite(),
    lrc: File(lrcFilePath.toFilePath()).openWrite(),
  );

  /// use case 1
  final stream1 = client.synthText(
    request: SynthRequest(
      utteranceId: '1',
      text: testString,
      voice: voice!.name,
    ),
    callback: fileSynthCallback,
  );
  await stream1.synth();

  /// use case 2
  final stream2 = client.synthText(
    request: SynthRequest(
      utteranceId: '2',
      text: """Your original import import 'web.dart' if (dart.library.io) 
        "native.dart" has an implicit behavior.""",
      voice: voice.name,
    ),
    callback: fileSynthCallback,
  );
  await stream2.synth();
  await fileSynthCallback.close();
}

Future<void> fetchVoiceList() async {
  final voicesManager = EdgeTts();
  final voices = await voicesManager.getVoices();
  print('voices: ${voices.length}');

  var voiceListFilePath = Platform.script.resolve("example_out/voice.json");
  final voiceListFile = File(voiceListFilePath.toFilePath()).openWrite();
  voiceListFile.write(json.encode(voices));
  await voiceListFile.close();
}
