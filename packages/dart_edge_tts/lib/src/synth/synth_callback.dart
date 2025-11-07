enum TtsBoundaryType {
  /// word boundary
  wordBoundary,

  /// sentence boundary
  sentenceBoundary,
}

class TtsMetaData {
  /// [type] The type of spoken text.
  final TtsBoundaryType type;

  /// [durationUs] The duration of the spoken text in microseconds.
  final int durationUs;

  /// [offsetUs] The offset of the spoken text in microseconds.
  /// NOTE: [offsetUs] is reset for every synth requests
  ///
  /// e.g. offsetUs=3000000, text="Hello" means at 3s of the returned audio,
  /// it's about to spoke "Hello".
  final int offsetUs;

  /// [text] the word or a sentence base on [type] being spoken.
  final String text;

  const TtsMetaData({
    required this.type,
    required this.durationUs,
    required this.offsetUs,
    required this.text,
  });
}

/// A callback to return speech data synthesized by a text to speech engine.
/// streaming audio is provided by calling [onStart],
/// then [onAudioData] until all audio has been provided,
/// then finally [onDone].
/// [onError] can be called at any stage in the synthesis process to
/// indicate that an error has occurred,
/// but if the call is made after a call to [onDone], it might be discarded.
abstract class SynthCallback {
  /// called when the synthesis process starts.
  void onStart(String utteranceId);

  /// called when synthesized audio is ready for consumption.
  ///
  /// [buffer] The generated audio data in audio-24khz-48kbitrate-mono-mp3
  void onAudioData(List<int> buffer, String utteranceId);

  /// called to provide timing information about the spoken text.
  /// This information can be used by the client,
  /// e.g. to highlight ranges of the text while it is spoken.
  void onRageStart(TtsMetaData metaData, String utteranceId);

  /// called when an error occurs during the synthesis process.
  ///
  /// [error] The error that occurred.
  /// [EdgeTTSException] for tts exception
  /// [WebsocketCloseException] for websocket close before all text are synthed
  /// etc.
  void onError(Object error, String utteranceId);

  /// called when all the synthesized audio for a request
  /// has been passed to [onAudioData]
  void onDone(String utteranceId);
}
