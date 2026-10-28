/// Internal SRT cue; public callers use TtsBoundary and EdgeTts.save().
class SubtitleCue {
  final Duration start;
  final Duration end;
  final String content;
  const SubtitleCue({
    required this.start,
    required this.end,
    required this.content,
  });
}

String _timestamp(Duration duration) {
  final hours = duration.inHours.toString().padLeft(2, '0');
  final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  final milliseconds = duration.inMilliseconds
      .remainder(1000)
      .toString()
      .padLeft(3, '0');
  return '$hours:$minutes:$seconds,$milliseconds';
}

String composeSrt(Iterable<SubtitleCue> cues) {
  final sorted = cues.toList()..sort((a, b) => a.start.compareTo(b.start));
  final output = StringBuffer();
  for (var i = 0; i < sorted.length; i++) {
    final cue = sorted[i];
    final content = cue.content
        .replaceAll(RegExp(r'\r\n?'), '\n')
        .replaceAll(RegExp(r'\n\s*\n'), '\n')
        .trim();
    output
      ..writeln(i + 1)
      ..writeln('${_timestamp(cue.start)} --> ${_timestamp(cue.end)}')
      ..writeln(content)
      ..writeln();
  }
  return output.toString();
}
