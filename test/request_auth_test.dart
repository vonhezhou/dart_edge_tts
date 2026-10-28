import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/network/request_auth.dart';
import 'package:dart_edge_tts/src/utils/clock_skew_manager.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final skew = ClockSkewManager.clockSkewSeconds;
    addTearDown(() => ClockSkewManager.clockSkewSeconds = skew);
  });
  HttpException forbidden(Map<String, String> headers) => HttpException(
    message: 'Forbidden',
    headers: headers,
    uri: Uri.parse('https://example.invalid'),
    statusCode: 403,
  );

  test(
    'a repeated 403 is attempted twice and preserves the final failure',
    () async {
      var calls = 0;
      final failure = forbidden({'Date': 'Tue, 14 Nov 2023 22:13:20 GMT'});
      await expectLater(
        RequestAuth.withClockSkewRetry(() async {
          calls++;
          throw failure;
        }),
        throwsA(same(failure)),
      );
      expect(calls, 2);
    },
  );

  for (final headers in [
    <String, String>{},
    {'date': 'invalid date'},
  ]) {
    test(
      '403 without a usable server date cannot silently retry: $headers',
      () async {
        var calls = 0;
        final before = ClockSkewManager.clockSkewSeconds;
        await expectLater(
          RequestAuth.withClockSkewRetry(() async {
            calls++;
            throw forbidden(headers);
          }),
          throwsA(isA<SkewAdjustmentError>()),
        );
        expect(calls, 1);
        expect(ClockSkewManager.clockSkewSeconds, before);
      },
    );
  }

  test('non-HTTP failures pass through without a retry', () async {
    final failure = StateError('not a network response');
    var calls = 0;
    await expectLater(
      RequestAuth.withClockSkewRetry(() async {
        calls++;
        throw failure;
      }),
      throwsA(same(failure)),
    );
    expect(calls, 1);
  });
}
