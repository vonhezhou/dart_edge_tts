import 'dart:io';
import 'dart:typed_data';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/session/tts_file_writer.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late String audioPath;
  final utterance = TtsUtterance(id: 'test', text: 'Hello');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tts-output-');
    audioPath = '${dir.path}/audio.mp3';
    await File(audioPath).writeAsString('existing');
  });
  tearDown(() => dir.delete(recursive: true));
  TtsAudioChunk audio() => TtsAudioChunk('test', Uint8List.fromList([1, 2, 3]));

  test(
    'cancellation after partial output preserves the existing file',
    () async {
      await expectLater(
        writeTtsFiles(
          Stream.fromIterable([audio(), const TtsUtteranceCancelled('test')]),
          utterance,
          audioPath: audioPath,
        ),
        throwsA(isA<TtsSynthesisException>()),
      );
      expect(await File(audioPath).readAsString(), 'existing');
      expect(dir.listSync(), hasLength(1));
    },
  );

  test(
    'stream failure is propagated and both temporary outputs are removed',
    () async {
      final failure = StateError('upstream failed');
      Stream<TtsEvent> events() async* {
        yield audio();
        throw failure;
      }

      await expectLater(
        writeTtsFiles(
          events(),
          utterance,
          audioPath: audioPath,
          subtitlesPath: '${dir.path}/audio.srt',
        ),
        throwsA(same(failure)),
      );
      expect(await File(audioPath).readAsString(), 'existing');
      expect(dir.listSync(), hasLength(1));
    },
  );

  test('subtitle generation failure does not publish the new audio', () async {
    await expectLater(
      writeTtsFiles(
        Stream.fromIterable([
          audio(),
          const TtsBoundary(
            'test',
            range: TtsTextRange(0, 99),
            offset: Duration.zero,
            duration: Duration(seconds: 1),
            type: BoundaryType.sentence,
          ),
        ]),
        utterance,
        audioPath: audioPath,
        subtitlesPath: '${dir.path}/audio.srt',
      ),
      throwsRangeError,
    );
    expect(await File(audioPath).readAsString(), 'existing');
    expect(dir.listSync(), hasLength(1));
  });

  test('asynchronous file-open failure has no unhandled sink error', () async {
    final invalidPath = '${dir.path}/${'a' * 300}.mp3';
    await expectLater(
      writeTtsFiles(Stream.value(audio()), utterance, audioPath: invalidPath),
      throwsA(isA<FileSystemException>()),
    );
    expect(dir.listSync(), hasLength(1));
  });
}
