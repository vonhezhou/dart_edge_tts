import 'dart:convert';

import 'package:dart_edge_tts/src/synth/message_parser.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/utils/ssml_utils.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:test/test.dart';

void main() {
  test('speech.config and SSML use CRLF without stray LF in headers', () {
    final config = createSpeechConfigSsml(BoundaryType.sentence);
    final split = config.indexOf('\r\n\r\n');
    expect(split, greaterThan(0));
    expect(
      config.substring(0, split).replaceAll('\r\n', ''),
      isNot(contains('\n')),
    );
    final body = jsonDecode(config.substring(split + 4)) as Map;
    expect(
      body['context']['synthesis']['audio']['outputFormat'],
      'audio-24khz-48kbitrate-mono-mp3',
    );
    final ssml = createSynthSsml(
      voiceName: 'test',
      pitch: '0%',
      rate: '1.00',
      volume: '100',
      text: '你好',
    );
    final header = ssml.split('\r\n\r\n').first;
    expect(header.replaceAll('\r\n', ''), isNot(contains('\n')));
    expect(header, matches(r'X-RequestId:[a-f0-9]{32}\r\n'));
  });

  test('IDs and MUID cookies match upstream wire format', () {
    expect(uuidV4Str(), matches(r'^[a-f0-9]{32}$'));
    expect(headersWithMuid({})['Cookie'], matches(r'^muid=[A-F0-9]{32};$'));
  });

  test('response headers may contain colons inside their values', () {
    final (headers, _) = MessageParser().parseTextMessages(
      'Path:turn.start\r\nX-Timestamp:Wed Oct 28 00:46:12 GMT\r\n\r\n{}',
    );
    expect(headers['X-Timestamp'], 'Wed Oct 28 00:46:12 GMT');
  });
}
