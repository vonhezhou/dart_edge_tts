import 'package:dart_edge_tts/src/synth/synth_request.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';

extension SynthRequestExtension on SynthRequest {
  String get pitchStr => '${((pitch - 1.0) * 100.0).toInt()}%';
  String get rateStr => rate.toStringAsFixed(2);
  String get volumeStr => "${(volume * 100.0).toInt()}";
}

/// Create command request
String createSpeechConfigSsml(BoundaryType boundaryType) {
  final wd = boundaryType == BoundaryType.word ? "true" : "false";
  final sq = boundaryType == BoundaryType.sentence ? "true" : "false";

  return """
X-Timestamp:${jsStyleDateString()}\r\n
Content-Type:application/json; charset=utf-8\r\n
Path:speech.config\r\n\r\n
{"context":{"synthesis":{"audio":{"metadataoptions":{
"sentenceBoundaryEnabled":"$sq","wordBoundaryEnabled":"$wd"
},
"outputFormat":"audio-24khz-48kbitrate-mono-mp3"
}}}}\r\n
""";
}

/// Create SSML request
String createSynthSsml({
  required String voiceName,
  required String pitch,
  required String rate,
  required String volume,
  required String text,
}) {
  return _ssmlHeadersPlusData(
    requestId: uuidV4Str(),
    timestamp: jsStyleDateString(),
    ssml: _makeSynthSSML(
      voiceName: voiceName,
      pitch: pitch,
      rate: rate,
      volume: volume,
      escapedText: text,
    ),
  );
}

/// Generate SSML headers plus data
String _ssmlHeadersPlusData({
  required String requestId,
  required String timestamp,
  required String ssml,
}) {
  return """
X-RequestId:$requestId\r\n
Content-Type:application/ssml+xml\r\n
X-Timestamp:${timestamp}Z\r\n
Path:ssml\r\n\r\n
$ssml
""";
}

/// Create SSML string
String _makeSynthSSML({
  required String voiceName,
  required String pitch,
  required String rate,
  required String volume,
  required String escapedText,
}) {
  return """
<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' xml:lang='en-US'>
<voice name='$voiceName'>
<prosody pitch='$pitch' rate='$rate' volume='$volume'>
$escapedText
</prosody>
</voice>
</speak>
""";
}
