import 'dart:async';

class CancellableDelayedFuture {
  CancellableDelayedFuture();

  Timer? _timer;
  Completer<bool>? _completer;

  Future<bool> wait({required Duration waitDuration}) async {
    _timer?.cancel();
    if (_completer == null || _completer!.isCompleted) {
      _completer = Completer<bool>();
    }
    _timer = Timer(waitDuration, _complete);
    return _completer!.future;
  }

  /// 提前结束（取消计时并立即完成 future）
  void cancel() {
    if (_completer == null || _completer!.isCompleted) {
      return;
    }

    _timer?.cancel();
    _timer = null;
    _completer?.complete(false);
    _completer = null;
  }

  void _complete() {
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.complete(true);
    }
  }
}
