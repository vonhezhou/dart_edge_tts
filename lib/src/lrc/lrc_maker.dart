/// SubMaker module is used to generate subtitles from WordBoundary and SentenceBoundary events.
library;

import 'dart:core';

import 'package:dart_edge_tts/src/lrc/lrc_composer.dart';
import 'package:dart_edge_tts/src/synth/synth_callback.dart';

/// SubMaker is used to generate subtitles from WordBoundary and SentenceBoundary messages.
class LrcMaker {
  final List<LrcLine> cues = [];
  TtsBoundaryType? type;

  /// Feed a WordBoundary or SentenceBoundary message to the SubMaker object.
  void feed(TtsMetaData msg, {int offsetCompensationUs = 0}) {
    if (msg.type != TtsBoundaryType.wordBoundary &&
        msg.type != TtsBoundaryType.sentenceBoundary) {
      throw ArgumentError(
        "Invalid message type, expected 'WordBoundary' or 'SentenceBoundary'.",
      );
    }

    if (type == null) {
      type = msg.type;
    } else if (type != msg.type) {
      throw ArgumentError(
        "Expected message type '$type', but got '${msg.type}'.",
      );
    }

    cues.add(
      LrcLine(
        index: cues.length + 1,
        start: Duration(
          microseconds: (msg.offsetUs + offsetCompensationUs).round(),
        ),
        end: Duration(
          microseconds: (msg.offsetUs + offsetCompensationUs + msg.durationUs)
              .round(),
        ),
        content: msg.text,
      ),
    );
  }

  /// Get the SRT formatted subtitles from the SubMaker object.
  String getLrc() {
    return composeLrc(cues);
  }

  @override
  String toString() {
    return getLrc();
  }
}
