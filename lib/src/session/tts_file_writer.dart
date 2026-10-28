import 'dart:io';
import 'dart:async';

import 'package:dart_edge_tts/src/subtitles/srt_composer.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';

Future<void> writeTtsFiles(
  Stream<TtsEvent> events,
  TtsUtterance utterance, {
  required String audioPath,
  String? subtitlesPath,
}) async {
  if (subtitlesPath != null &&
      File(audioPath).absolute.path == File(subtitlesPath).absolute.path) {
    throw ArgumentError('Audio and subtitle paths must differ');
  }
  final suffix = '.${uuidV4Str()}.tmp';
  final audio = File('$audioPath$suffix');
  final subtitles = subtitlesPath == null
      ? null
      : File('$subtitlesPath$suffix');
  IOSink? sink;
  final boundaries = <TtsBoundary>[];
  var count = 0;
  try {
    await audio.parent.create(recursive: true);
    sink = audio.openWrite();
    // File-open errors may surface on done before the first flush awaits them.
    // Keep that future observed; flush/close still propagate the original error.
    unawaited(
      sink.done.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
    await for (final event in events) {
      if (event is TtsAudioChunk) {
        sink.add(event.bytes);
        count += event.bytes.length;
        await sink.flush();
      } else if (event is TtsBoundary && subtitles != null) {
        boundaries.add(event);
      } else if (event is TtsUtteranceCancelled) {
        throw TtsSynthesisException(
          utterance.id,
          StateError('Synthesis was cancelled'),
        );
      }
    }
    await sink.flush();
    final completedSink = sink;
    sink = null;
    await completedSink.close();
    if (count == 0) {
      throw TtsSynthesisException(
        utterance.id,
        StateError('No audio received'),
      );
    }
    if (subtitles != null) {
      await subtitles.parent.create(recursive: true);
      await subtitles.writeAsString(
        composeSrt(
          boundaries
              .map(
                (boundary) => SubtitleCue(
                  start: boundary.offset,
                  end: boundary.offset + boundary.duration,
                  content: utterance.text.substring(
                    boundary.range.start,
                    boundary.range.end,
                  ),
                ),
              )
              .toList(),
        ),
      );
    }
    await audio.rename(audioPath);
    if (subtitles != null) await subtitles.rename(subtitlesPath!);
  } finally {
    try {
      await sink?.close();
    } finally {
      if (await audio.exists()) await audio.delete();
      if (subtitles != null && await subtitles.exists()) {
        await subtitles.delete();
      }
    }
  }
}
