import 'dart:async';
import 'dart:io' hide HttpException;

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:dart_edge_tts/src/network/request_auth.dart';
import 'package:dart_edge_tts/src/synth/websocket_connect.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:logging/logging.dart';

final _logger = Logger('WebSocketClient');

/// WebSocket通信处理类，负责建立和管理与TTS服务的连接
class SynthClient extends SynthConnection {
  final Duration connectTimeout;
  final Uri _endpoint;
  WebSocket? _socket;
  HttpClient? _connectingClient;
  int? _lastCloseCode;
  String? _lastCloseReason;

  /// Endpoint injection is internal and lets transport tests use loopback servers.
  SynthClient({
    this.connectTimeout = const Duration(seconds: 10),
    Uri? endpoint,
  }) : _endpoint = endpoint ?? Uri.parse(Constants.wssUrl());

  /// 建立WebSocket连接
  @override
  Future<void> connect() async {
    if (isConnected) {
      return;
    }

    Future<WebSocket> open() async {
      final url = RequestAuth.authenticate(
        _endpoint.toString(),
        parameters: {'ConnectionId': uuidV4Str()},
      );
      final client = HttpClient()..connectionTimeout = connectTimeout;
      _connectingClient = client;
      try {
        return await connectWebSocket(
          url,
          headersWithMuid(Constants.wssHeaders),
          connectTimeout,
          httpClient: client,
        );
      } finally {
        if (identical(_connectingClient, client)) _connectingClient = null;
      }
    }

    try {
      _socket = await RequestAuth.withClockSkewRetry(open);
      _logger.info('WebSocket connection established successfully');
    } on TimeoutException {
      _logger.severe('WebSocket connection timed out after $connectTimeout');
      throw EdgeTTSException(
        EdgeTtsErrorCode.networkTimeout,
        'WebSocket connection timed out after $connectTimeout',
      );
    } on WebSocketException catch (e) {
      _logger.severe('WebSocket connection error: $e');
      throw EdgeTTSException(
        EdgeTtsErrorCode.network,
        'WebSocket connection error: $e',
      );
    } catch (e) {
      _logger.severe('Failed to connect to WebSocket: $e');
      await disconnect();
      rethrow;
    }
  }

  /// Closing an idle or already-closed connection is harmless.
  @override
  Future<void> disconnect() async {
    _connectingClient?.close(force: true);
    _connectingClient = null;
    final socket = _socket;
    // A cancelled inbound subscription can leave WebSocket.readyState open even
    // after close() finishes. Drop our active reference before awaiting cleanup.
    _socket = null;
    if (socket == null) return;
    try {
      await socket.close(WebSocketStatus.normalClosure);
    } catch (error) {
      _logger.warning('Error closing WebSocket: $error');
    } finally {
      _lastCloseCode = socket.closeCode;
      _lastCloseReason = socket.closeReason;
    }
  }

  @override
  void sendMessage(String message) {
    if (!isConnected) {
      throw StateError('WebSocket is not connected');
    }

    try {
      _socket!.add(message);
    } catch (e) {
      _logger.severe('Error sending message: $e');
      rethrow;
    }
  }

  @override
  Stream<dynamic> get messageStream {
    final socket = _socket;
    if (socket == null) throw StateError('WebSocket has not been connected');
    return socket;
  }

  /// 检查是否已连接
  @override
  bool get isConnected => _socket?.readyState == WebSocket.open;

  /// 获取关闭代码
  @override
  int? get closeCode => _socket != null ? _socket!.closeCode : _lastCloseCode;

  /// 获取关闭原因
  @override
  String? get closeReason =>
      _socket != null ? _socket!.closeReason : _lastCloseReason;
}
