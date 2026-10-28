import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dart_edge_tts/exceptions.dart' as tts;
import 'package:dart_edge_tts/src/synth/websocket_connect.dart';
import 'package:test/test.dart';

void main() {
  Future<(Uri, Future<String>)> serve(
    String Function(String key) respond,
  ) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final uri = Uri.parse('ws://127.0.0.1:${server.port}/test');
    final received = server.first.then((socket) async {
      final raw = await socket.cast<List<int>>().transform(utf8.decoder).first;
      final key = RegExp(
        r'Sec-WebSocket-Key: ([^\r]+)',
      ).firstMatch(raw)!.group(1)!;
      socket.write(respond(key));
      await socket.flush();
      socket.destroy();
      await server.close();
      return raw;
    });
    return (uri, received);
  }

  test(
    'handshake preserves Edge header casing and validates upgrade',
    () async {
      final (uri, received) = await serve((key) {
        final accept = base64Encode(
          sha1
              .convert(
                ascii.encode('${key}258EAFA5-E914-47DA-95CA-C5AB0DC85B11'),
              )
              .bytes,
        );
        return 'HTTP/1.1 101 Switching Protocols\r\n'
            'Upgrade: websocket\r\nConnection: Upgrade\r\n'
            'Sec-WebSocket-Accept: $accept\r\n\r\n';
      });
      final socket = await connectWebSocket(uri, {
        'Origin': 'chrome-extension://test',
        'User-Agent': 'test',
      }, const Duration(seconds: 2));
      final raw = await received;
      expect(raw, contains('\r\nOrigin: chrome-extension://test\r\n'));
      expect(raw, contains('\r\nUser-Agent: test\r\n'));
      expect(raw, contains('\r\nSec-WebSocket-Version: 13\r\n'));
      socket.listen((_) {});
      await socket.close();
    },
  );

  test('403 exposes HTTP Date for clock correction', () async {
    final (uri, received) = await serve(
      (_) =>
          'HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n'
          'Date: Tue, 14 Nov 2023 22:13:20 GMT\r\nConnection: close\r\n\r\n',
    );
    await expectLater(
      connectWebSocket(uri, {}, const Duration(seconds: 2)),
      throwsA(
        isA<tts.HttpException>()
            .having((e) => e.statusCode, 'status', 403)
            .having(
              (e) => e.headers['date'],
              'date',
              'Tue, 14 Nov 2023 22:13:20 GMT',
            ),
      ),
    );
    await received;
  });

  test('rejects an invalid upgrade accept key', () async {
    final (uri, received) = await serve(
      (_) =>
          'HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n'
          'Connection: Upgrade\r\nSec-WebSocket-Accept: invalid\r\n\r\n',
    );
    await expectLater(
      connectWebSocket(uri, {}, const Duration(seconds: 2)),
      throwsA(isA<WebSocketException>()),
    );
    await received;
  });
  test('closing the handshake client interrupts a pending request', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final received = Completer<void>();
    server.listen((_) {
      if (!received.isCompleted) received.complete();
    });
    final client = HttpClient();
    final request = connectWebSocket(
      Uri.parse('ws://127.0.0.1:${server.port}/test'),
      {},
      const Duration(seconds: 5),
      httpClient: client,
    );
    final failed = expectLater(request, throwsA(isA<Exception>()));
    await received.future;
    client.close(force: true);
    await failed;
    await server.close(force: true);
  });
}
