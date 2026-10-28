import 'dart:typed_data';

import 'package:dart_edge_tts/src/session/boundary_mapper.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/synth/speech_boundary.dart';
import 'package:dart_edge_tts/src/synth/synthesis_task.dart';

/// Per-utterance event conversion and cancellation filtering. Does not schedule.
class UtteranceEvents {
  final TtsUtterance utterance;
  final bool Function() _isOpen;
  final void Function(TtsEvent) _emit;
  late final BoundaryMapper _mapper = BoundaryMapper(utterance.text);
  SynthesisTask? task;
  bool cancelled = false;
  bool audioStarted = false;

  UtteranceEvents(
    this.utterance, {
    required bool Function() isOpen,
    required void Function(TtsEvent) emit,
  }) : _isOpen = isOpen,
       _emit = emit;

  bool get _accept => _isOpen() && !cancelled;

  void audio(List<int> bytes) {
    if (!_accept) return;
    audioStarted = true;
    _emit(TtsAudioChunk(utterance.id, Uint8List.fromList(bytes)));
  }

  void boundary(SpeechBoundary boundary) {
    if (!_accept) return;
    _emit(
      TtsBoundary(
        utterance.id,
        range: _mapper.locate(boundary.text),
        offset: Duration(microseconds: boundary.offsetUs),
        duration: Duration(microseconds: boundary.durationUs),
        type: boundary.type,
      ),
    );
  }
}
