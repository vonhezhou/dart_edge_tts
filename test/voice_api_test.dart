import 'dart:async';
import 'dart:convert';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/utils/clock_skew_manager.dart';
import 'package:dart_edge_tts/src/voice/voice_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

Map<String, dynamic> voiceJson(String shortName) => {
  'Name': 'Microsoft Server Speech Text to Speech Voice ($shortName)',
  'ShortName': shortName,
  'Locale': 'zh-CN',
  'Gender': 'Female',
  'Status': 'GA',
};
http.Response voiceResponse([String name = 'zh-CN-XiaoxiaoNeural']) =>
    http.Response(jsonEncode([voiceJson(name)]), 200);

void main() {
  test('403 retries once with a fresh authenticated request', () async {
    final skew = ClockSkewManager.clockSkewSeconds;
    addTearDown(() => ClockSkewManager.clockSkewSeconds = skew);
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (requests.length == 1) {
        return http.Response(
          '',
          403,
          headers: {'date': 'Tue, 14 Nov 2023 22:13:20 GMT'},
        );
      }
      return voiceResponse();
    });
    final voices = await VoiceApi.fetchVoices(client: client);
    expect(voices.single.shortName, 'zh-CN-XiaoxiaoNeural');
    expect(requests, hasLength(2));
    expect(
      requests.last.url.queryParameters['Sec-MS-GEC-Version'],
      startsWith('2-'),
    );
    expect(
      requests.first.url.queryParameters['Sec-MS-GEC'],
      isNot(requests.last.url.queryParameters['Sec-MS-GEC']),
    );
  });

  test('non-403 failures are not retried', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('', 500);
    });
    await expectLater(
      VoiceApi.fetchVoices(client: client),
      throwsA(isA<HttpException>()),
    );
    expect(calls, 1);
  });

  test(
    'concurrent initialization and refresh share a single request',
    () async {
      var calls = 0;
      var response = Completer<http.Response>();
      final client = EdgeTts(
        httpClient: MockClient((_) {
          calls++;
          return response.future;
        }),
      );
      final first = client.init();
      final second = client.getVoices(refresh: true);
      response.complete(voiceResponse());
      await first;
      expect(await second, hasLength(1));
      await client.getVoices();
      expect(calls, 1);
      response = Completer<http.Response>();
      final refresh = client.getVoices(refresh: true);
      final concurrent = client.getVoices();
      response.complete(voiceResponse('zh-CN-YunxiNeural'));
      expect((await refresh).single.shortName, 'zh-CN-YunxiNeural');
      expect((await concurrent).single.shortName, 'zh-CN-YunxiNeural');
      expect(calls, 2);
      await client.dispose();
    },
  );

  test(
    'failed initialization can be retried and failed refresh preserves cache',
    () async {
      var calls = 0;
      final client = EdgeTts(
        httpClient: MockClient((_) async {
          calls++;
          return calls == 2 ? voiceResponse() : http.Response('', 500);
        }),
      );
      await expectLater(client.init(), throwsA(isA<HttpException>()));
      await client.init();
      expect(calls, 2);
      await expectLater(
        client.getVoices(refresh: true),
        throwsA(isA<HttpException>()),
      );
      expect(
        (await client.getVoices()).single.shortName,
        'zh-CN-XiaoxiaoNeural',
      );
      expect(calls, 3);
      await client.dispose();
    },
  );

  test('malformed voice records surface a schema error', () async {
    final client = MockClient((_) async => http.Response('[{}]', 200));
    await expectLater(
      VoiceApi.fetchVoices(client: client),
      throwsA(isA<TypeError>()),
    );
  });
}
