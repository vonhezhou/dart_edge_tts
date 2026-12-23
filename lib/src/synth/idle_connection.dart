import 'dart:async';

import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:logging/logging.dart';

typedef ConnectedTransport = (SynthConnection, StreamSubscription<dynamic>);

/// 每个客户端只保留一个空闲连接。WebSocket 是单订阅流，借出时一起移交订阅。
class IdleConnection {
  final Duration timeout;
  ConnectedTransport? _idle;
  BoundaryType? _boundary;
  Timer? _timer;
  final _closing = <Future<void>>{};
  bool _closed = false;

  IdleConnection(this.timeout);

  ConnectedTransport? take(BoundaryType boundary) {
    final idle = _idle;
    if (idle == null || boundary != _boundary) return null;
    if (!idle.$1.isConnected) {
      _discard();
      return null;
    }
    _timer?.cancel();
    _idle = null;
    return idle;
  }

  bool offer(ConnectedTransport transport, BoundaryType boundary) {
    final (connection, subscription) = transport;
    if (_closed ||
        timeout == Duration.zero ||
        _idle != null ||
        !connection.isConnected) {
      return false;
    }
    _idle = transport;
    _boundary = boundary;
    // 空闲期不应再收到业务帧。丢弃异常连接，避免旧音频进入下一句。
    subscription
      ..onData((_) => _discard())
      ..onError((Object _) => _discard())
      ..onDone(_discard);
    _timer = Timer(timeout, _discard);
    // turn.end 到达后，旧消费者可能仍在处理最后一包。暂停只属于旧请求。
    if (subscription.isPaused) subscription.resume();
    return true;
  }

  void _discard() {
    final idle = _idle;
    if (idle == null) return;
    _idle = null;
    _timer?.cancel();
    final cleanup = _release(idle).catchError((Object error) {
      Logger('IdleConnection').warning('Idle WebSocket cleanup failed', error);
    });
    _closing.add(cleanup);
    unawaited(cleanup.whenComplete(() => _closing.remove(cleanup)));
  }

  Future<void> _release(ConnectedTransport idle) async {
    try {
      await idle.$2.cancel();
    } finally {
      await idle.$1.disconnect();
    }
  }

  Future<void> close() async {
    _closed = true;
    _discard();
    await Future.wait(_closing);
  }
}
