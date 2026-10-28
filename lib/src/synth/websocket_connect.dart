import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dart_edge_tts/exceptions.dart' as tts;

/// Preserve Edge's HTTP header spelling and expose failed handshake headers so
/// callers can correct clock skew before retrying a 403.
Future<WebSocket> connectWebSocket(
  Uri uri,
  Map<String, String> headers,
  Duration timeout, {
  HttpClient? httpClient,
}) async {
  final client = httpClient ?? (HttpClient()..connectionTimeout = timeout);
  Socket? socket;
  var upgraded = false;
  try {
    final nonce = base64Encode(
      List.generate(16, (_) => Random.secure().nextInt(256)),
    );
    final request = await client
        .getUrl(
          uri.replace(
            scheme: uri.scheme == 'wss' ? 'https' : 'http',
            port: uri.hasPort ? uri.port : (uri.scheme == 'wss' ? 443 : 80),
          ),
        )
        .timeout(timeout);
    request.followRedirects = false;
    for (final entry in {
      ...headers,
      'Connection': 'Upgrade',
      'Upgrade': 'websocket',
      'Sec-WebSocket-Key': nonce,
      'Sec-WebSocket-Version': '13',
    }.entries) {
      request.headers.set(entry.key, entry.value, preserveHeaderCase: true);
    }
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.switchingProtocols) {
      final responseHeaders = <String, String>{};
      response.headers.forEach(
        (key, values) => responseHeaders[key] = values.join(', '),
      );
      await response.drain<void>().timeout(timeout);
      throw tts.HttpException(
        message: 'WebSocket handshake failed: HTTP ${response.statusCode}',
        headers: responseHeaders,
        uri: uri,
        statusCode: response.statusCode,
      );
    }
    final expected = base64Encode(
      sha1
          .convert(ascii.encode('${nonce}258EAFA5-E914-47DA-95CA-C5AB0DC85B11'))
          .bytes,
    );
    if (response.headers.value('Sec-WebSocket-Accept') != expected ||
        response.headers.value('Upgrade')?.toLowerCase() != 'websocket' ||
        !(response.headers.value('Connection') ?? '')
            .toLowerCase()
            .split(',')
            .any((v) => v.trim() == 'upgrade')) {
      throw const WebSocketException('Invalid WebSocket upgrade response');
    }
    socket = await response.detachSocket().timeout(timeout);
    final websocket = WebSocket.fromUpgradedSocket(
      socket,
      serverSide: false,
      compression: CompressionOptions.compressionOff,
    );
    upgraded = true;
    return websocket;
  } finally {
    if (!upgraded) socket?.destroy();
    client.close(force: !upgraded);
  }
}
