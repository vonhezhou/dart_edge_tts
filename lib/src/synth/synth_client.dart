import 'dart:async';
import 'dart:io' hide HttpException;

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/synth/synth_api.dart';
import 'package:dart_edge_tts/src/synth/websocket_connect.dart';
import 'package:dart_edge_tts/src/utils/clock_skew_manager.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:logging/logging.dart';

final _logger = Logger('WebSocketClient');

/// WebSocket通信处理类，负责建立和管理与TTS服务的连接
class SynthClient with SynthApi {
  final Duration connectTimeout;
  late WebSocket _socket;
  bool _isConnected = false;

  SynthClient({this.connectTimeout = const Duration(seconds: 10)});

  /// 建立WebSocket连接
  Future<void> connect() async {
    if (_isConnected) {
      return;
    }

    Future<WebSocket> open() {
      final url = Uri.parse(Constants.wssUrl()).replace(
        queryParameters: {
          ...Uri.parse(Constants.wssUrl()).queryParameters,
          'ConnectionId': uuidV4Str(),
          'Sec-MS-GEC': ClockSkewManager.generateSecMsGec(),
          'Sec-MS-GEC-Version': Constants.secMsGecVersion,
        },
      );
      return connectWebSocket(
        url,
        headersWithMuid(Constants.wssHeaders),
        connectTimeout,
      );
    }

    try {
      try {
        _socket = await open();
      } on HttpException catch (e) {
        if (e.statusCode != 403) rethrow;
        ClockSkewManager.handleClientResponseError(e);
        _socket = await open();
      }

      _isConnected = true;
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

  /// 断开WebSocket连接
  Future<void> disconnect() async {
    if (!_isConnected) {
      return;
    }

    try {
      await _socket.close(WebSocketStatus.normalClosure);
      _logger.info('WebSocket connection closed');
    } catch (e) {
      _logger.severe('Error closing WebSocket: $e');
    } finally {
      _isConnected = false;
    }
  }

  @override
  void sendMessage(String message) {
    if (!_isConnected) {
      throw StateError('WebSocket is not connected');
    }

    try {
      _socket.add(message);
    } catch (e) {
      _logger.severe('Error sending message: $e');
      rethrow;
    }
  }

  Stream get messageStream => _socket;

  /// 检查是否已连接
  bool get isConnected => _isConnected;

  /// 获取关闭代码
  int? get closeCode => _socket.closeCode;

  /// 获取关闭原因
  String? get closeReason => _socket.closeReason;
}
