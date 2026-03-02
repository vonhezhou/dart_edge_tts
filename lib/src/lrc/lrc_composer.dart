/// A tiny library for composing SRT files.
library;

import 'dart:core';

/// Subtitle data model
class LrcLine {
  final int? index;
  final Duration start;
  final Duration end;
  final String content;

  const LrcLine({
    this.index,
    required this.start,
    required this.end,
    required this.content,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LrcLine &&
          runtimeType == other.runtimeType &&
          index == other.index &&
          start == other.start &&
          end == other.end &&
          content == other.content;

  @override
  int get hashCode =>
      index.hashCode ^ start.hashCode ^ end.hashCode ^ content.hashCode;

  /// Convert the current Subtitle to an SRT block.
  String toSrt({String eol = "\\n"}) {
    final outputContent = _makeLegalContent(content);
    final formattedContent = eol != "\\n"
        ? outputContent.replaceAll("\\n", eol)
        : outputContent;

    return '${index ?? 0}$eol${_durationToSrtTimestamp(start)} --> ${_durationToSrtTimestamp(end)}$eol$formattedContent$eol$eol';
  }

  /// Remove illegal content from a content block.
  String _makeLegalContent(String content) {
    // Remove multiple newlines and trim leading/trailing newlines
    if (content.isNotEmpty &&
        content[0] != '\\n' &&
        !content.contains('\\n\\n')) {
      return content;
    }

    final legalContent = content.replaceAll(RegExp(r'\\n\\n+'), '\\n').trim();
    return legalContent;
  }

  /// Convert a Duration to an SRT timestamp.
  String _durationToSrtTimestamp(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    final milliseconds = duration.inMilliseconds.remainder(1000);

    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')},${milliseconds.toString().padLeft(3, '0')}';
  }
}

/// Compose SRT content from subtitles
String composeLrc(
  List<LrcLine> subtitles, {
  bool reindex = true,
  int startIndex = 1,
  String eol = "\n",
}) {
  if (reindex) {
    subtitles = _sortAndReindex(subtitles, startIndex: startIndex);
  }

  return subtitles.map((subtitle) => subtitle.toSrt(eol: eol)).join('');
}

/// Sort and reindex subtitles
List<LrcLine> _sortAndReindex(List<LrcLine> subtitles, {int startIndex = 1}) {
  // Sort by start time
  subtitles.sort((a, b) => a.start.compareTo(b.start));

  // Reindex
  for (var i = 0; i < subtitles.length; i++) {
    subtitles[i] = LrcLine(
      index: startIndex + i,
      start: subtitles[i].start,
      end: subtitles[i].end,
      content: subtitles[i].content,
    );
  }

  return subtitles;
}
