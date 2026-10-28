import 'dart:async';
import 'dart:convert';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:test/test.dart';

class FakeConnection extends SynthConnection {
  StreamController<dynamic>? controller;
  void Function(FakeConnection)? onRequest;
  Future<void> Function()? beforeConnect;
  int attempts = 0;
  @override
  bool isConnected = false;
  @override
  int? closeCode = 1006;
  @override
  String? closeReason;
  @override
  Stream<dynamic> get messageStream => controller!.stream;
  @override
  Future<void> connect() async {
    attempts++;
    await beforeConnect?.call();
    controller = StreamController<dynamic>.broadcast();
    isConnected = true;
  }

  @override
  Future<void> disconnect() async {
    isConnected = false;
    await controller?.close();
  }

  @override
  void sendMessage(String message) {
    if (message.contains('Path:ssml')) onRequest?.call(this);
  }

  void finish({bool audio = true}) {
    if (audio) {
      final header = ascii.encode('Path:audio\r\nContent-Type:audio/mpeg\r\n');
      controller!.add([
        header.length >> 8,
        header.length & 255,
        ...header,
        1,
        2,
        3,
      ]);
    }
    controller!.add('Path:turn.end\r\n\r\n');
  }
}

class Delegate implements SynthStreamDelegate {
  int closed = 0;
  @override
  Future<Voice?> fetchDefaultVoice() async => null;
  @override
  void onSynthClose(SynthStream request) => closed++;
}

class Callback implements SynthCallback {
  final errors = <Object>[];
  final bytes = <int>[];
  int starts = 0, dones = 0;
  @override
  void onStart(String utteranceId) => starts++;
  @override
  void onDone(String utteranceId) => dones++;
  @override
  void onError(Object error, String utteranceId) => errors.add(error);
  @override
  void onAudioData(List<int> buffer, String utteranceId) =>
      bytes.addAll(buffer);
  @override
  void onRageStart(TtsMetaData metaData, String utteranceId) {}
}

void main() {
  late FakeConnection connection;
  late Delegate delegate;
  late Callback callback;
  setUp(() {
    connection = FakeConnection();
    delegate = Delegate();
    callback = Callback();
  });
  SynthStream create({String text = 'hello', int retries = 1}) => SynthStream(
    id: 1,
    delegate: delegate,
    synthCallback: callback,
    proxy: null,
    connection: connection,
    request: SynthRequest(
      utteranceId: 'test',
      text: text,
      voice: 'test',
      maxRetries: retries,
      retryDelay: const Duration(milliseconds: 1),
    ),
  );

  test(
    'success, repeated synth and stop deliver one terminal callback',
    () async {
      connection.onRequest = (c) => c.finish();
      final stream = create();
      await stream.synth();
      await stream.synth();
      await stream.stop();
      expect(callback.bytes, [1, 2, 3]);
      expect(callback.starts, 1);
      expect(callback.dones, 1);
      expect(callback.errors, isEmpty);
      expect(delegate.closed, 1);
      expect(connection.isConnected, isFalse);
    },
  );

  test('malformed response reports one error and releases resources', () async {
    connection.onRequest = (c) => c.controller!.add('Path:unexpected\r\n\r\n');
    final stream = create();
    await stream.synth();
    await stream.stop();
    expect(callback.errors, hasLength(1));
    expect(callback.dones, 0);
    expect(delegate.closed, 1);
    expect(stream.pending, isFalse);
    expect(connection.isConnected, isFalse);
  });

  test('empty audio is an error', () async {
    connection.onRequest = (c) => c.finish(audio: false);
    await create().synth();
    expect(callback.errors, hasLength(1));
    expect(callback.errors.single, isA<EdgeTTSException>());
    expect(callback.dones, 0);
  });

  test(
    'retry reconnects and resets retry budget for each text chunk',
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
      await create(text: text).synth();
      expect(connection.attempts, chunks + 1);
      expect(sends, chunks * 2);
      expect(callback.errors, isEmpty);
      expect(callback.bytes.length, chunks * 3);
      expect(callback.dones, 1);
    },
  );

  test('partially delivered audio is never replayed on retry', () async {
    connection.onRequest = (c) {
      final header = ascii.encode('Path:audio\r\nContent-Type:audio/mpeg\r\n');
      c.controller!.add([
        header.length >> 8,
        header.length & 255,
        ...header,
        1,
      ]);
      unawaited(c.controller!.close());
    };
    await create().synth();
    expect(connection.attempts, 1);
    expect(callback.bytes, [1]);
    expect(callback.errors, hasLength(1));
  });

  test(
    'stop during connection setup prevents sending and finishes once',
    () async {
      final connecting = Completer<void>();
      final release = Completer<void>();
      connection.beforeConnect = () {
        connecting.complete();
        return release.future;
      };
      connection.onRequest = (_) => fail('Request sent after cancellation');
      final stream = create();
      final synthesis = stream.synth();
      await connecting.future;
      await stream.stop();
      release.complete();
      await synthesis;
      expect(callback.errors, isEmpty);
      expect(callback.dones, 1);
      expect(delegate.closed, 1);
      expect(connection.isConnected, isFalse);
    },
  );

  test('retry limit terminates a persistently closed connection', () async {
    connection.onRequest = (c) => unawaited(c.controller!.close());
    await create(retries: 2).synth();
    expect(connection.attempts, 3);
    expect(callback.errors, hasLength(1));
    expect(callback.dones, 0);
    expect(delegate.closed, 1);
  });

  test('stop while waiting for audio unblocks synthesis', () async {
    final sent = Completer<void>();
    connection.onRequest = (_) => sent.complete();
    final stream = create();
    final synthesis = stream.synth();
    await sent.future;
    await stream.stop();
    await synthesis;
    expect(callback.errors, isEmpty);
    expect(callback.dones, 1);
    expect(delegate.closed, 1);
  });

  test('stop cancels a pending retry delay', () async {
    final sent = Completer<void>();
    connection.onRequest = (c) {
      sent.complete();
      unawaited(c.controller!.close());
    };
    final stream = SynthStream(
      id: 1,
      delegate: delegate,
      synthCallback: callback,
      proxy: null,
      connection: connection,
      request: SynthRequest(
        utteranceId: 'test',
        text: 'hello',
        voice: 'test',
        retryDelay: const Duration(hours: 1),
      ),
    );
    final synthesis = stream.synth();
    await sent.future;
    // Drain closure and retry setup microtasks before canceling the timer.
    await Future<void>.delayed(Duration.zero);
    await stream.stop();
    await synthesis;
    expect(connection.attempts, 1);
    expect(callback.errors, isEmpty);
    expect(callback.dones, 1);
  });

  test('dispose cancels a stream even if init was never called', () async {
    final client = EdgeTts();
    client.synthText(
      request: SynthRequest(utteranceId: 'test', text: 'hello'),
      callback: callback,
    );
    await client.dispose();
    expect(callback.dones, 1);
  });

  test('copyWith preserves and permits overriding retry settings', () {
    final request = SynthRequest(
      utteranceId: 'test',
      text: 'hello',
      maxRetries: 7,
      retryDelay: const Duration(seconds: 3),
    );
    expect(request.copyWith(text: 'new').maxRetries, 7);
    expect(
      request.copyWith(text: 'new').retryDelay,
      const Duration(seconds: 3),
    );
    expect(request.copyWith(maxRetries: 2).maxRetries, 2);
  });
}
