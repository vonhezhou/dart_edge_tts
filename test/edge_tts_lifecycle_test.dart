import 'dart:async';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'support/client_fixture.dart';

void main() {
  test(
    'cancel, done and client close wait for an active transport to release',
    () async {
      final fixture = ClientFixture();
      final client = fixture.client;
      final voice = (await client.listVoices()).single;
      final session = client.createSession(voice: voice);
      final events = session.events.toList();
      await session.add(input('a'));
      await settle();
      final releasing = Completer<void>();
      final release = Completer<void>();
      fixture.connections.single.beforeDisconnect = () {
        releasing.complete();
        return release.future;
      };
      var cancelled = false, closed = false, done = false;
      final cancellation = session.cancel().then((_) => cancelled = true);
      await releasing.future;
      final closure = client.close().then((_) => closed = true);
      final completion = session.done.then((_) => done = true);
      await settle();
      expect(cancelled, isFalse);
      expect(closed, isFalse);
      expect(done, isFalse);
      release.complete();
      await Future.wait([cancellation, closure, completion]);
      expect((await events).whereType<TtsUtteranceCancelled>(), hasLength(1));
      expect(cancelled && closed && done, isTrue);
    },
  );

  test('a pending catalog request cannot succeed after client close', () async {
    final response = Completer<http.Response>();
    final client = EdgeTts(httpClient: MockClient((_) => response.future));
    final rejected = expectLater(client.listVoices(), throwsStateError);
    await client.close();
    response.complete(http.Response('[]', 200));
    await rejected;
  });
}
