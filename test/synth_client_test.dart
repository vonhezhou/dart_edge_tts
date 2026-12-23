import 'dart:async';
import 'dart:convert';
import 'dart:io' hide HttpException;

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/synth/idle_connection.dart';
import 'package:dart_edge_tts/src/synth/synthesis_task.dart';
import 'package:dart_edge_tts/src/synth/synth_client.dart';
import 'package:dart_edge_tts/src/utils/clock_skew_manager.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  final sockets = <WebSocket>[];
  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final skew = ClockSkewManager.clockSkewSeconds;
    addTearDown(() => ClockSkewManager.clockSkewSeconds = skew);
  });
  tearDown(() async {
    for (final socket in sockets) {
      await socket.close();
    }
    sockets.clear();
    await server.close(force: true);
  });
  SynthClient create({Duration timeout = const Duration(seconds: 2)}) =>
      SynthClient(
        endpoint: Uri.parse('ws://127.0.0.1:${server.port}/tts?token=test'),
        connectTimeout: timeout,
      );
  Future<WebSocket> upgrade(HttpRequest request) async {
    final socket = await WebSocketTransformer.upgrade(request);
    sockets.add(socket);
    return socket;
  }

  test(
    'two turns share one single-subscription socket and one config',
    () async {
      var configs = 0, turns = 0;
      server.listen((request) async {
        final socket = await upgrade(request);
        socket.listen((message) {
          if ((message as String).contains('Path:speech.config')) {
            configs++;
          } else if (message.contains('Path:ssml')) {
            final header = ascii.encode(
              'Path:audio\r\nContent-Type:audio/mpeg\r\n',
            );
            socket.add([0, header.length, ...header, ++turns]);
            socket.add('Path:turn.end\r\n\r\n');
          }
        });
      });
      final idle = IdleConnection(const Duration(seconds: 5));
      addTearDown(idle.close);
      for (var i = 1; i <= 2; i++) {
        final transport = idle.take(BoundaryType.sentence);
        final bytes = <int>[];
        await SynthesisTask(
          utterance: TtsUtterance(id: '$i', text: 'hello'),
          voice: Voice(
            name: 'test',
            shortName: 'test',
            locale: 'en-US',
            gender: 'Female',
            status: 'GA',
          ),
          options: const TtsOptions(),
          clientOptions: const TtsClientOptions(maxRetries: 0),
          connection: transport?.$1 ?? create(),
          subscription: transport?.$2,
          idle: idle,
          onAudio: bytes.addAll,
          onBoundary: (_) {},
        ).run();
        expect(bytes, [i]);
      }
      expect(sockets, hasLength(1));
      expect(configs, 1);
    },
  );

  test(
    'connect, send, disconnect and reconnect use actual WebSocket frames',
    () async {
      var connections = 0;
      server.listen((request) async {
        connections++;
        final socket = await upgrade(request);
        socket.listen((message) => socket.add('echo:$message'));
      });
      final client = create();
      addTearDown(client.disconnect);
      expect(() => client.sendMessage('early'), throwsStateError);
      expect(() => client.messageStream, throwsStateError);
      await client.disconnect();
      for (var i = 0; i < 2; i++) {
        await client.connect();
        await client.connect();
        expect(client.isConnected, isTrue);
        final echoed = client.messageStream.first;
        client.sendMessage('hello-$i');
        expect(await echoed, 'echo:hello-$i');
        await client.disconnect();
        await client.disconnect();
        expect(client.isConnected, isFalse);
      }
      expect(connections, 2);
    },
  );

  test(
    'remote closure allows reconnecting and exposes the close code',
    () async {
      var connections = 0;
      server.listen((request) async {
        connections++;
        await upgrade(request);
      });
      final client = create();
      addTearDown(client.disconnect);
      await client.connect();
      final closed = client.messageStream.drain<void>();
      await sockets.single.close(1000, 'finished');
      await closed;
      expect(client.isConnected, isFalse);
      expect(client.closeCode, 1000);
      await client.connect();
      client.messageStream.listen((_) {});
      expect(connections, 2);
    },
  );

  test('403 corrects clock skew and rebuilds authentication once', () async {
    final requests = <HttpRequest>[];
    server.listen((request) async {
      requests.add(request);
      if (requests.length == 1) {
        request.response.statusCode = 403;
        request.response.headers.set('Date', 'Tue, 14 Nov 2023 22:13:20 GMT');
        await request.response.close();
      } else {
        await upgrade(request);
      }
    });
    final client = create();
    addTearDown(client.disconnect);
    await client.connect();
    client.messageStream.listen((_) {});
    expect(requests, hasLength(2));
    expect(requests.first.uri.queryParameters['token'], 'test');
    expect(
      requests.first.uri.queryParameters['Sec-MS-GEC'],
      isNot(requests.last.uri.queryParameters['Sec-MS-GEC']),
    );
    expect(
      requests.last.uri.queryParameters['Sec-MS-GEC-Version'],
      startsWith('2-'),
    );
    expect(ClockSkewManager.getUnixTimestamp(), closeTo(1700000000, 3));
  });

  test('a second 403 is returned rather than retried indefinitely', () async {
    var requests = 0;
    server.listen((request) async {
      requests++;
      request.response.statusCode = 403;
      request.response.headers.set('Date', 'Tue, 14 Nov 2023 22:13:20 GMT');
      await request.response.close();
    });
    final client = create();
    await expectLater(
      client.connect(),
      throwsA(isA<HttpException>().having((e) => e.statusCode, 'status', 403)),
    );
    expect(requests, 2);
    expect(client.isConnected, isFalse);
  });

  test(
    'stalled handshake becomes a typed timeout and releases the client',
    () async {
      server.listen((_) {});
      final client = create(timeout: const Duration(milliseconds: 100));
      await expectLater(
        client.connect(),
        throwsA(
          isA<EdgeTTSException>().having(
            (e) => e.code,
            'code',
            EdgeTtsErrorCode.networkTimeout,
          ),
        ),
      );
      expect(client.isConnected, isFalse);
      await client.disconnect();
    },
  );

  test('disconnect interrupts an in-progress handshake', () async {
    final received = Completer<void>();
    server.listen((_) => received.complete());
    final client = create();
    final failed = expectLater(client.connect(), throwsA(isA<Exception>()));
    await received.future;
    await client.disconnect();
    await failed;
    expect(client.isConnected, isFalse);
  });

  test('an invalid upgrade becomes a typed network error', () async {
    server.listen((request) async {
      request.response.statusCode = 101;
      request.response.headers.set('Upgrade', 'websocket');
      request.response.headers.set('Connection', 'Upgrade');
      request.response.headers.set('Sec-WebSocket-Accept', 'invalid');
      await request.response.close();
    });
    final client = create();
    await expectLater(
      client.connect(),
      throwsA(
        isA<EdgeTTSException>().having(
          (e) => e.code,
          'code',
          EdgeTtsErrorCode.network,
        ),
      ),
    );
    expect(client.isConnected, isFalse);
  });
}
