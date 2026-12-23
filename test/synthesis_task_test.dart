import 'dart:async';
import 'dart:convert';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/exceptions.dart' show WebsocketCloseException;
import 'package:dart_edge_tts/src/synth/synthesis_task.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:test/test.dart';

import 'support/fake_connection.dart';

void main() {
  late FakeConnection connection;
  late List<int> bytes;
  final voice = Voice(
    name: 'test',
    shortName: 'test',
    locale: 'en-US',
    gender: 'Female',
    status: 'GA',
  );
  setUp(() {
    connection = FakeConnection();
    bytes = [];
  });
  SynthesisTask create({
    String text = 'hello',
    int retries = 1,
    Duration retryDelay = const Duration(milliseconds: 1),
  }) => SynthesisTask(
    utterance: TtsUtterance(id: 'test', text: text),
    voice: voice,
    options: const TtsOptions(),
    clientOptions: TtsClientOptions(
      maxRetries: retries,
      retryDelay: retryDelay,
    ),
    connection: connection,
    onAudio: bytes.addAll,
    onBoundary: (_) {},
  );

  test(
    'success releases transport and repeated run cannot replay audio',
    () async {
      connection.onRequest = (c) => c.finish();
      final task = create();
      await task.run();
      await task.run();
      await task.stop();
      expect(bytes, [1, 2, 3]);
      expect(connection.isConnected, isFalse);
    },
  );

  test('malformed response throws and releases transport', () async {
    connection.onRequest = (c) => c.controller!.add('Path:unexpected\r\n\r\n');
    await expectLater(create().run(), throwsA(isA<EdgeTTSException>()));
    expect(connection.isConnected, isFalse);
  });

  test('empty audio throws', () async {
    connection.onRequest = (c) => c.finish(audio: false);
    await expectLater(create().run(), throwsA(isA<EdgeTTSException>()));
  });

  test(
    'retry reconnects with a fresh budget for each internal text chunk',
    () async {
      var sends = 0;
      connection.onRequest = (c) {
        sends++;
        if (sends.isOdd) {
          unawaited(c.controller!.close());
        } else {
          c.finish();
        }
      };
      final text = 'word ' * 1000;
      final chunks = splitText(text).length;
      expect(chunks, greaterThan(1));
      await create(text: text).run();
      expect(connection.attempts, chunks + 1);
      expect(sends, chunks * 2);
      expect(bytes.length, chunks * 3);
    },
  );

  test('fresh 1002 before service acceptance is not replayed', () async {
    connection.closeCode = 1002;
    connection.onRequest = (c) => unawaited(c.controller!.close());
    await expectLater(create().run(), throwsA(isA<WebsocketCloseException>()));
    expect(connection.attempts, 1);
  });

  test('unexplained 1002 respects the chunk retry budget', () async {
    connection.closeCode = 1002;
    connection.closeReason = '';
    connection.onRequest = (c) {
      c.controller!.add('Path:turn.start\r\n\r\n');
      unawaited(c.controller!.close());
    };
    await expectLater(
      create(retries: 2).run(),
      throwsA(
        isA<WebsocketCloseException>().having(
          (error) => error.closeCode,
          'code',
          1002,
        ),
      ),
    );
    expect(connection.attempts, 3);
  });

  test('accepted turns back off to four times the initial delay', () async {
    final delays = <Duration>[];
    connection.closeCode = 1002;
    connection.onRequest = (c) {
      if (c.attempts == 5) {
        c.finish();
      } else {
        c.controller!.add('Path:response\r\n\r\n');
        unawaited(c.controller!.close());
      }
    };
    await runZoned(
      () => create(retries: 4).run(),
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          delays.add(duration);
          return parent.createTimer(zone, Duration.zero, callback);
        },
      ),
    );
    expect(delays.map((delay) => delay.inMilliseconds), [1, 2, 4, 4]);
    expect(bytes, [1, 2, 3]);
  });

  test('1002 with a protocol reason is never retried', () async {
    connection.closeCode = 1002;
    connection.closeReason = 'bad frame';
    connection.onRequest = (c) {
      c.controller!.add('Path:turn.start\r\n\r\n');
      unawaited(c.controller!.close());
    };
    await expectLater(create().run(), throwsA(isA<WebsocketCloseException>()));
    expect(connection.attempts, 1);
  });

  for (final code in [1006, 1002]) {
    test('partial audio is not replayed after close $code', () async {
      connection.closeCode = code;
      connection.onRequest = (c) {
        c.controller!.add('Path:response\r\n\r\n');
        final header = ascii.encode(
          'Path:audio\r\nContent-Type:audio/mpeg\r\n',
        );
        c.controller!.add([
          header.length >> 8,
          header.length & 255,
          ...header,
          1,
        ]);
        unawaited(c.controller!.close());
      };
      await expectLater(
        create().run(),
        throwsA(isA<WebsocketCloseException>()),
      );
      expect(connection.attempts, 1);
      expect(bytes, [1]);
    });
  }

  test('stop during connection setup prevents sending', () async {
    final connecting = Completer<void>();
    final release = Completer<void>();
    connection.beforeConnect = () {
      connecting.complete();
      return release.future;
    };
    connection.onRequest = (_) => fail('Request sent after cancellation');
    final task = create();
    final synthesis = task.run();
    await connecting.future;
    final stopping = task.stop();
    release.complete();
    await stopping;
    await synthesis;
    expect(bytes, isEmpty);
    expect(connection.isConnected, isFalse);
  });

  test('retry limit terminates persistently closed connections', () async {
    connection.onRequest = (c) => unawaited(c.controller!.close());
    await expectLater(
      create(retries: 2).run(),
      throwsA(isA<WebsocketCloseException>()),
    );
    expect(connection.attempts, 3);
  });

  test('stop unblocks waiting for audio', () async {
    final sent = Completer<void>();
    connection.onRequest = (_) => sent.complete();
    final task = create();
    final synthesis = task.run();
    await sent.future;
    await task.stop();
    await synthesis;
    expect(bytes, isEmpty);
    expect(connection.isConnected, isFalse);
  });

  test('stop cancels a pending retry delay', () async {
    final sent = Completer<void>();
    connection.onRequest = (c) {
      sent.complete();
      unawaited(c.controller!.close());
    };
    final task = create(retryDelay: const Duration(hours: 1));
    final synthesis = task.run();
    await sent.future;
    await Future<void>.delayed(Duration.zero);
    await task.stop();
    await synthesis;
    expect(connection.attempts, 1);
  });
  test(
    'concurrent run callers share completion and do not start extra work',
    () async {
      final sent = Completer<void>();
      connection.onRequest = (_) => sent.complete();
      final task = create();
      final first = task.run();
      final second = task.run();
      expect(second, same(first));
      await sent.future;
      connection.finish();
      await Future.wait([first, second]);
      expect(connection.attempts, 1);
      expect(bytes, [1, 2, 3]);
    },
  );

  test(
    'repeated stop waits for existing cleanup and shares its future',
    () async {
      final releasing = Completer<void>();
      final release = Completer<void>();
      connection.beforeDisconnect = () {
        releasing.complete();
        return release.future;
      };
      connection.onRequest = (c) => c.finish();
      final task = create();
      final running = task.run();
      await releasing.future;
      var stopped = false;
      final first = task.stop();
      expect(task.stop(), same(first));
      final stopping = first.then((_) => stopped = true);
      await Future<void>.delayed(Duration.zero);
      expect(stopped, isFalse);
      release.complete();
      await running;
      await stopping;
      expect(stopped, isTrue);
    },
  );

  test('stop before run prevents opening a connection', () async {
    final task = create();
    await task.stop();
    await task.run();
    expect(connection.attempts, 0);
    expect(bytes, isEmpty);
  });
}
