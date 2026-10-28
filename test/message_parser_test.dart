import 'dart:convert';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/synth/message_parser.dart';
import 'package:test/test.dart';

List<int> frame(String headers, [List<int> data = const []]) {
  final bytes = ascii.encode(headers);
  return [bytes.length >> 8, bytes.length & 255, ...bytes, ...data];
}

String metadata(List<Map<String, dynamic>> items) =>
    'Path:audio.metadata\r\n\r\n${jsonEncode({'Metadata': items})}';
Map<String, dynamic> boundary(
  String text, {
  String type = 'WordBoundary',
  int offset = 0,
  int duration = 1000000,
}) => {
  'Type': type,
  'Data': {
    'Offset': offset,
    'Duration': duration,
    'text': {'Text': text, 'Length': text.length, 'BoundaryType': type},
  },
};

void main() {
  Matcher getProtocolError() => isA<EdgeTTSException>().having(
    (e) => e.code,
    'code',
    EdgeTtsErrorCode.unknownServerResponse,
  );

  test('binary headers are excluded from the exact returned audio payload', () {
    final data = [0, 255, 128, 1];
    final (headers, audio) = MessageParser().parseBinaryMessage(
      frame('Path:audio\r\nContent-Type:audio/mpeg\r\nX-Test:a:b\r\n', data),
    );
    expect(audio!.data, data);
    expect(headers['X-Test'], 'a:b');
  });

  test('empty termination frame without Content-Type is accepted', () {
    final (_, audio) = MessageParser().parseBinaryMessage(
      frame('Path:audio\r\n'),
    );
    expect(audio, isNull);
  });

  final malformed = <String, List<int>>{
    'missing length': [],
    'truncated length': [0],
    'oversized header': [0, 20, 1],
    'wrong path': frame('Path:metadata\r\n', [1]),
    'wrong content type': frame('Path:audio\r\nContent-Type:text/plain\r\n', [
      1,
    ]),
    'payload without content type': frame('Path:audio\r\n', [1]),
    'missing MPEG payload': frame('Path:audio\r\nContent-Type:audio/mpeg\r\n'),
    'malformed header': frame('Path\r\n', [1]),
  };
  for (final entry in malformed.entries) {
    test('rejects binary frame: ${entry.key}', () {
      expect(
        () => MessageParser().parseBinaryMessage(entry.value),
        throwsA(getProtocolError()),
      );
    });
  }

  test(
    'all known boundaries retain type, XML text and 100ns timing conversion',
    () {
      final (_, items) = MessageParser().parseTextMessages(
        metadata([
          boundary('A &amp; B', offset: 1234500, duration: 2345600),
          boundary('句子。', type: 'SentenceBoundary', offset: 4000000),
        ]),
      );
      expect(items.map((b) => b.type), [
        BoundaryType.word,
        BoundaryType.sentence,
      ]);
      expect(items.first.text, 'A & B');
      expect(items.first.offsetUs, 123450);
      expect(items.first.durationUs, 234560);
    },
  );

  test('unknown metadata is skipped when a supported boundary is present', () {
    final (_, items) = MessageParser().parseTextMessages(
      metadata([boundary('ignored', type: 'SessionEnd'), boundary('valid')]),
    );
    expect(items.single.text, 'valid');
  });

  test('metadata with no usable boundary is rejected', () {
    for (final items in [
      <Map<String, dynamic>>[],
      [boundary('unknown', type: 'SessionEnd')],
    ]) {
      expect(
        () => MessageParser().parseTextMessages(metadata(items)),
        throwsA(getProtocolError()),
      );
    }
  });

  test('chunk compensation is monotonic and reset clears all timing state', () {
    final parser = MessageParser();
    final (_, first) = parser.parseTextMessages(
      metadata([boundary('first', offset: 1000000, duration: 2000000)]),
    );
    parser.parseTextMessages('Path:turn.end\r\n\r\n');
    final (_, second) = parser.parseTextMessages(
      metadata([boundary('second')]),
    );
    expect(
      second.single.offsetUs,
      greaterThanOrEqualTo(first.single.offsetUs + first.single.durationUs),
    );
    parser.resetOffsetCompensation();
    final (_, reset) = parser.parseTextMessages(metadata([boundary('reset')]));
    expect(reset.single.offsetUs, 0);
  });

  test('malformed metadata fails without changing existing timing state', () {
    final parser = MessageParser();
    parser.parseTextMessages(metadata([boundary('valid', offset: 1000000)]));
    final previous = parser.lastDurationOffsetUs;
    expect(
      () => parser.parseTextMessages('Path:audio.metadata\r\n\r\ninvalid JSON'),
      throwsFormatException,
    );
    expect(parser.lastDurationOffsetUs, previous);
    expect(
      () => parser.parseTextMessages('Path:unknown\r\n\r\n'),
      throwsA(getProtocolError()),
    );
  });
  test('metadata JSON may contain blank lines after the header separator', () {
    final body = jsonEncode({
      'Metadata': [boundary('valid')],
    }).replaceFirst('{', '{\r\n\r\n');
    final (_, items) = MessageParser().parseTextMessages(
      'Path:audio.metadata\r\n\r\n$body',
    );
    expect(items.single.text, 'valid');
  });

  test('metadata without a header/body separator is a protocol error', () {
    expect(
      () => MessageParser().parseTextMessages('Path:audio.metadata'),
      throwsA(getProtocolError()),
    );
  });
}
