import 'dart:async';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:test/test.dart';

import 'support/client_fixture.dart';

void main() {
  late ClientFixture fixture;
  late EdgeTts client;
  late Voice voice;

  setUp(() async {
    fixture = ClientFixture(idleTimeout: const Duration(seconds: 5));
    client = fixture.client;
    voice = (await client.listVoices()).single;
    fixture.respond = (c, _) => c.finish();
  });
  tearDown(() => client.close());

  Future<TtsAudio> speak(
    String id, {
    BoundaryType type = BoundaryType.sentence,
  }) => client.synthesize(
    input(id),
    voice: voice,
    options: TtsOptions(boundaryType: type),
  );

  test('pause after turn.end cannot suspend a different session', () async {
    final session = client.createSession(voice: voice);
    final ended = Completer<void>();
    final subscription = session.events.listen((_) {});
    fixture.respond = (c, _) {
      c.controller!.stream.listen((frame) {
        if (!ended.isCompleted &&
            frame is String &&
            frame.contains('turn.end')) {
          subscription.pause();
          ended.complete();
        }
      });
      c.finish();
    };
    await session.add(input('a'));
    await ended.future;
    await settle();
    fixture.respond = (c, _) => c.finish();
    final result = await speak('b');
    subscription.resume();
    await session.cancel();
    expect(result.bytes, [1, 2, 3]);
    expect(fixture.connections.single.attempts, 1);
  });

  test(
    'sequential streams reuse transport but start a new subtitle timeline',
    () async {
      var id = 'a';
      fixture.respond = (c, _) {
        boundary(c, input(id).text);
        c.finish();
      };
      await speak(id);
      id = 'b';
      final result = await speak(id);
      expect(result.boundaries.single.offset, Duration.zero);
      expect(result.utteranceId, id);
      expect(fixture.connections.single.attempts, 1);
      fixture.respond = (c, _) => c.finish();
      await speak('c', type: BoundaryType.word);
      expect(fixture.connections, hasLength(2));
      expect(fixture.connections.last.isConnected, isFalse);
    },
  );

  test('concurrent streams do not share active sockets or audio', () async {
    await speak('warm');
    final sent = Completer<void>();
    fixture.respond = (c, _) => sent.complete();
    final pending = speak('pending');
    await sent.future;
    fixture.respond = (c, _) => c.finish();
    expect((await speak('other')).utteranceId, 'other');
    expect(fixture.connections, hasLength(2));
    fixture.connections.first.finish();
    expect((await pending).bytes, [1, 2, 3]);
    expect(fixture.connections.where((c) => c.isConnected), hasLength(1));
  });

  test('an idle socket closed remotely cannot be reused', () async {
    await speak('a');
    await fixture.connections.single.controller!.close();
    await speak('b');
    expect(fixture.connections, hasLength(2));
  });

  test('reset on first send after reuse rebuilds the transport once', () async {
    await speak('a');
    fixture.respond = (c, _) {
      if (c.attempts == 1) {
        c.closeCode = 1002;
        unawaited(c.controller!.close());
      } else {
        c.finish();
      }
    };
    expect((await speak('b')).bytes, [1, 2, 3]);
    expect(fixture.connections.single.attempts, 2);
  });

  test(
    'cancelling a borrowed socket cannot leak it to the next stream',
    () async {
      await speak('warm');
      final sent = Completer<void>();
      fixture.respond = (c, _) => sent.complete();
      final session = client.createSession(voice: voice);
      final events = session.events.toList();
      await session.add(input('cancel'));
      await sent.future;
      await session.cancel();
      expect((await events).whereType<TtsUtteranceCancelled>(), hasLength(1));
      expect(fixture.connections.single.isConnected, isFalse);
      fixture.respond = (c, _) => c.finish();
      await speak('next');
      expect(fixture.connections, hasLength(2));
    },
  );

  test(
    'close waits for outstanding idle eviction after an unexpected frame',
    () async {
      await speak('a');
      final idle = fixture.connections.single;
      final releasing = Completer<void>();
      final release = Completer<void>();
      idle.beforeDisconnect = () {
        releasing.complete();
        return release.future;
      };
      idle.finish();
      await releasing.future;
      await speak('b');
      expect(fixture.connections, hasLength(2));
      var closed = false;
      final closing = client.close().then((_) => closed = true);
      await settle();
      expect(closed, isFalse);
      release.complete();
      await closing;
      expect(fixture.connections.every((c) => !c.isConnected), isTrue);
    },
  );

  test('idle expiry closes the socket without another request', () async {
    final short = ClientFixture(idleTimeout: const Duration(milliseconds: 5));
    addTearDown(short.client.close);
    final expired = Completer<void>();
    short.respond = (c, _) {
      c.beforeDisconnect = () async => expired.complete();
      c.finish();
    };
    await short.client.synthesize(
      input('a'),
      voice: (await short.client.listVoices()).single,
    );
    await expired.future;
    expect(short.connections.single.isConnected, isFalse);
  });
}
