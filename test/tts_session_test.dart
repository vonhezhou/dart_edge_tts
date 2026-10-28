import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/session/boundary_mapper.dart';
import 'package:dart_edge_tts/src/edge_tts.dart' show createEdgeTtsForTesting;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'support/fake_connection.dart';

class ClientFixture {
  final connections = <FakeConnection>[];
  final requests = <TtsUtterance>[];
  void Function(FakeConnection connection, TtsUtterance utterance)? respond;
  late final EdgeTts client;

  ClientFixture() {
    client = createEdgeTtsForTesting(
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode([
            {
              'Name':
                  'Microsoft Server Speech Text to Speech Voice (zh-CN, XiaoxiaoNeural)',
              'ShortName': 'zh-CN-XiaoxiaoNeural',
              'Locale': 'zh-CN',
              'Gender': 'Female',
              'Status': 'GA',
            },
          ]),
          200,
        ),
      ),
      connectionFactory: (utterance) {
        requests.add(utterance);
        final connection = FakeConnection();
        connections.add(connection);
        connection.onRequest = (c) => respond?.call(c, utterance);
        return connection;
      },
    );
  }
}

void boundary(FakeConnection connection, String text, {int offset = 0}) {
  connection.controller!.add(
    'Path:audio.metadata\r\n\r\n${jsonEncode({
      'Metadata': [
        {
          'Type': 'SentenceBoundary',
          'Data': {
            'Offset': offset,
            'Duration': 1000000,
            'text': {'Text': text, 'Length': text.length, 'BoundaryType': 'SentenceBoundary'},
          },
        },
      ],
    })}',
  );
}

Future<void> settle() => Future<void>.delayed(Duration.zero);
TtsUtterance input(String id) => TtsUtterance(id: id, text: 'Text for $id');

void main() {
  late EdgeTts client;
  late ClientFixture fixture;
  late Voice voice;
  setUp(() async {
    fixture = ClientFixture();
    client = fixture.client;
    voice = (await client.listVoices()).single;
  });
  tearDown(() => client.close());

  test(
    'Voice objects are checked against loaded catalog and snapshots are immutable',
    () async {
      final voices = await client.listVoices();
      expect(() => voices.clear(), throwsUnsupportedError);
      final unlisted = Voice(
        name: 'fake',
        shortName: 'fake',
        locale: 'en-US',
        gender: 'Male',
        status: 'GA',
      );
      expect(() => client.createSession(voice: unlisted), throwsArgumentError);
      final refreshed = (await client.listVoices(refresh: true)).single;
      expect(identical(voice, refreshed), isFalse);
      final session = client.createSession(voice: voice);
      await session.cancel();
    },
  );

  test(
    'synthesize preserves ID, options, Voice and boundary ranges without full text',
    () async {
      const text = '你好 & <世界> 😀。';
      fixture.respond = (c, _) {
        boundary(c, '你好 &amp; &lt;世界&gt; 😀。');
        c.finish();
      };
      final result = await client.synthesize(
        TtsUtterance(id: 'page-1', text: text),
        voice: voice,
        options: const TtsOptions(rate: 1.2, volume: 0.7),
      );
      expect(result.utteranceId, 'page-1');
      expect(result.bytes, [1, 2, 3]);
      expect(result.mimeType, 'audio/mpeg');
      expect(result.boundaries.single.range.start, 0);
      expect(result.boundaries.single.range.end, text.length);
      expect(
        result.boundaries.single.duration,
        const Duration(milliseconds: 100),
      );
      expect(fixture.connections.single.voice!.name, voice.name);
      expect(fixture.connections.single.options!.rate, 1.2);
      expect(fixture.connections.single.options!.volume, 0.7);
    },
  );

  test(
    'idle sessions accept delayed text and preserve ordering until input finishes',
    () async {
      fixture.respond = (c, _) => c.finish();
      final session = client.createSession(voice: voice);
      final events = <TtsEvent>[];
      final finished = session.events.listen(events.add).asFuture<void>();
      await session.add(input('a'));
      await settle();
      expect(
        events.whereType<TtsUtteranceCompleted>().map((e) => e.utteranceId),
        ['a'],
      );
      await session.add(input('b'));
      session.finishInput();
      await finished;
      await session.done;
      expect(
        events.whereType<TtsUtteranceStarted>().map((e) => e.utteranceId),
        ['a', 'b'],
      );
      expect(events.whereType<TtsAudioChunk>().map((e) => e.utteranceId), [
        'a',
        'b',
      ]);
    },
  );

  test(
    'immediate flush cancels active and queued text and rejects stale audio',
    () async {
      fixture.respond = (c, r) {
        if (r.id != 'a') c.finish();
      };
      final session = client.createSession(voice: voice);
      final events = <TtsEvent>[];
      final finished = session.events.listen(events.add).asFuture<void>();
      await session.add(input('a'));
      await settle();
      final old = fixture.connections.single;
      // Buffered events racing with flush must be filtered, even before stop finishes.
      await session.add(input('b'));
      final reset = session.add(input('jump'), queueMode: TtsQueueMode.flush);
      old.finish(); // Arrives after the reset has synchronously invalidated a.
      await reset;
      session.finishInput();
      await finished;
      expect(events.whereType<TtsAudioChunk>().map((e) => e.utteranceId), [
        'jump',
      ]);
      expect(
        events
            .whereType<TtsUtteranceCancelled>()
            .map((e) => e.utteranceId)
            .toSet(),
        {'a', 'b'},
      );
      expect(
        events.whereType<TtsUtteranceCompleted>().map((e) => e.utteranceId),
        ['jump'],
      );
      expect(fixture.requests.map((r) => r.id), ['a', 'jump']);
      expect(
        events.whereType<TtsQueueFlushed>().single.policy,
        TtsInterruptionPolicy.immediate,
      );
    },
  );

  test(
    'finishCurrent drops pending text but completes active before replacement',
    () async {
      fixture.respond = (c, r) {
        if (r.id != 'a') c.finish();
      };
      final session = client.createSession(voice: voice);
      final events = <TtsEvent>[];
      final finished = session.events.listen(events.add).asFuture<void>();
      await session.add(input('a'));
      await settle();
      await session.add(input('b'));
      await session.add(
        input('jump'),
        queueMode: TtsQueueMode.flush,
        interruptionPolicy: TtsInterruptionPolicy.finishCurrent,
      );
      expect(fixture.requests, hasLength(1));
      fixture.connections.first.finish();
      session.finishInput();
      await finished;
      expect(
        events.whereType<TtsUtteranceCompleted>().map((e) => e.utteranceId),
        ['a', 'jump'],
      );
      expect(
        events.whereType<TtsUtteranceCancelled>().map((e) => e.utteranceId),
        ['b'],
      );
      expect(
        events.whereType<TtsQueueFlushed>().single.retainedUtteranceId,
        'a',
      );
    },
  );

  test(
    'custom strategy receives IDs and audio state and per-add override takes priority',
    () async {
      final contexts = <TtsInterruptionContext>[];
      final session = client.createSession(
        voice: voice,
        interruptionStrategy: (context) {
          contexts.add(context);
          return TtsInterruptionPolicy.finishCurrent;
        },
      );
      final events = <TtsEvent>[];
      final finished = session.events.listen(events.add).asFuture<void>();
      await session.add(input('a'));
      await settle();
      final c = fixture.connections.single;
      final header = ascii.encode('Path:audio\r\nContent-Type:audio/mpeg\r\n');
      c.controller!.add([0, header.length, ...header, 1]);
      await settle();
      await session.add(input('b'), queueMode: TtsQueueMode.flush);
      expect(contexts.single.activeUtteranceId, 'a');
      expect(contexts.single.audioStarted, isTrue);
      expect(contexts.single.incomingUtteranceId, 'b');
      await session.add(
        input('c'),
        queueMode: TtsQueueMode.flush,
        interruptionPolicy: TtsInterruptionPolicy.immediate,
      );
      expect(contexts, hasLength(1));
      await session.cancel();
      await finished;
      expect(events.whereType<TtsQueueFlushed>().map((e) => e.policy), [
        TtsInterruptionPolicy.finishCurrent,
        TtsInterruptionPolicy.immediate,
      ]);
    },
  );

  test(
    'bounded queue waits for capacity and flush invalidates waiting adds',
    () async {
      final session = client.createSession(
        voice: voice,
        maxPendingUtterances: 1,
      );
      await session.add(input('a'));
      var accepted = false;
      final waiting = session.add(input('b')).then((_) => accepted = true);
      final rejected = expectLater(
        waiting,
        throwsA(isA<TtsQueueClearedException>()),
      );
      await settle();
      expect(accepted, isFalse);
      await session.add(input('c'), queueMode: TtsQueueMode.flush);
      await rejected;
      fixture.respond = (c, _) => c.finish();
      session.finishInput();
      final events = await session.events.toList();
      expect(
        events.whereType<TtsUtteranceStarted>().map((e) => e.utteranceId),
        ['c'],
      );
    },
  );

  test('queue capacity becomes available when the consumer starts', () async {
    fixture.respond = (c, _) => c.finish();
    final session = client.createSession(voice: voice, maxPendingUtterances: 1);
    await session.add(input('a'));
    final waiting = session.add(input('b'));
    final finished = session.events.drain<void>();
    await waiting;
    session.finishInput();
    await finished;
    expect(fixture.requests.map((r) => r.id), ['a', 'b']);
  });

  test(
    'paused consumers stop transport delivery and resume without loss',
    () async {
      fixture.respond = (c, _) => c.finish();
      final session = client.createSession(voice: voice);
      final events = <TtsEvent>[];
      final sub = session.events.listen(events.add);
      sub.pause();
      await session.add(input('a'));
      await settle();
      expect(fixture.requests, isEmpty);
      sub.resume();
      session.finishInput();
      await sub.asFuture<void>();
      expect(events.whereType<TtsAudioChunk>(), hasLength(1));
    },
  );

  test(
    'duplicate IDs, invalid options and additions after finish are rejected',
    () async {
      expect(() => TtsUtterance(id: '', text: 'hello'), throwsArgumentError);
      expect(() => TtsUtterance(id: 'id', text: ' '), throwsArgumentError);
      expect(
        () => client.createSession(
          voice: voice,
          options: const TtsOptions(rate: 3),
        ),
        throwsArgumentError,
      );
      expect(
        () => client.createSession(voice: voice, maxPendingUtterances: 0),
        throwsArgumentError,
      );
      final session = client.createSession(voice: voice);
      await session.add(input('a'));
      await expectLater(session.add(input('a')), throwsArgumentError);
      await expectLater(
        session.add(
          input('b'),
          interruptionPolicy: TtsInterruptionPolicy.immediate,
        ),
        throwsArgumentError,
      );
      session.finishInput();
      await expectLater(session.add(input('c')), throwsStateError);
      await session.cancel();
    },
  );

  test(
    'errors carry the input ID on events and done and stop later text',
    () async {
      fixture.respond = (c, _) => c.finish(audio: false);
      final session = client.createSession(voice: voice);
      final errors = <Object>[];
      final events = <TtsEvent>[];
      final streamDone = Completer<void>();
      session.events.listen(
        events.add,
        onError: errors.add,
        onDone: streamDone.complete,
      );
      await session.add(input('a'));
      await session.add(input('b'));
      session.finishInput();
      await expectLater(
        session.done,
        throwsA(
          isA<TtsSynthesisException>().having((e) => e.utteranceId, 'id', 'a'),
        ),
      );
      await streamDone.future;
      expect(errors, hasLength(1));
      expect(fixture.requests, hasLength(1));
      expect(events.whereType<TtsUtteranceCancelled>().single.utteranceId, 'b');
    },
  );

  test('synthesize propagates errors through Future', () async {
    fixture.respond = (c, _) => c.finish(audio: false);
    await expectLater(
      client.synthesize(input('bad'), voice: voice),
      throwsA(
        isA<TtsSynthesisException>().having((e) => e.utteranceId, 'id', 'bad'),
      ),
    );
  });

  test(
    'cancel and client close release active sessions, including without listeners',
    () async {
      final session = client.createSession(voice: voice);
      final events = <TtsEvent>[];
      final finished = session.events.listen(events.add).asFuture<void>();
      await session.add(input('a'));
      await settle();
      final idle = client.createSession(voice: voice);
      await idle.add(input('idle'));
      await client.close();
      await finished;
      await idle.done;
      expect(events.whereType<TtsUtteranceCancelled>(), hasLength(1));
      expect(fixture.connections.every((c) => !c.isConnected), isTrue);
      expect(() => client.createSession(voice: voice), throwsStateError);
      await expectLater(client.listVoices(), throwsStateError);
    },
  );

  test('subscription cancellation stops synthesis', () async {
    final session = client.createSession(voice: voice);
    final sub = session.events.listen((_) {});
    await session.add(input('a'));
    await settle();
    await sub.cancel();
    await session.done;
    expect(fixture.connections.single.isConnected, isFalse);
  });

  test(
    'save writes audio and SRT and cleans temporary files on failure',
    () async {
      final dir = await Directory.systemTemp.createTemp('tts-session-test-');
      addTearDown(() => dir.delete(recursive: true));
      fixture.respond = (c, _) {
        boundary(c, 'Text for a');
        c.finish();
      };
      final path = '${dir.path}/audio.mp3';
      final srt = '${dir.path}/audio.srt';
      await client.save(
        input('a'),
        voice: voice,
        audioPath: path,
        subtitlesPath: srt,
      );
      expect(await File(path).readAsBytes(), [1, 2, 3]);
      expect(
        await File(srt).readAsString(),
        contains('00:00:00,000 --> 00:00:00,100\nText for a'),
      );
      fixture.respond = (c, _) => c.finish(audio: false);
      await expectLater(
        client.save(input('bad'), voice: voice, audioPath: path),
        throwsA(isA<TtsSynthesisException>()),
      );
      expect(await File(path).readAsBytes(), [1, 2, 3]);
      expect(dir.listSync(), hasLength(2));
      await expectLater(
        client.save(
          input('a'),
          voice: voice,
          audioPath: path,
          subtitlesPath: path,
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'boundary ranges use UTF-16 indices across repeats, escaping and long input',
    () {
      final text = 'a & <b> 😀。\u000b${'word ' * 1000}a & <b> 😀。';
      final mapper = BoundaryMapper(text);
      final first = mapper.locate('a & <b> 😀。');
      expect(text.substring(first.start, first.end), 'a & <b> 😀。');
      final middle = mapper.locate('word ' * 1000);
      expect(text.substring(middle.start, middle.end), 'word ' * 1000);
      final last = mapper.locate('a & <b> 😀。');
      expect(last.start, greaterThan(first.end));
      expect(last.end, text.length);
      expect(() => mapper.locate('missing'), throwsFormatException);
    },
  );
  test(
    'a metadata frame may contain multiple boundaries without losing ranges',
    () async {
      fixture.respond = (c, _) {
        c.controller!.add(
          'Path:audio.metadata\r\n\r\n${jsonEncode({
            'Metadata': ['Hello.', 'World.'].asMap().entries.map((entry) => {
              'Type': 'SentenceBoundary',
              'Data': {
                'Offset': entry.key * 1000000,
                'Duration': 1000000,
                'text': {'Text': entry.value, 'Length': entry.value.length, 'BoundaryType': 'SentenceBoundary'},
              },
            }).toList(),
          })}',
        );
        c.finish();
      };
      final audio = await client.synthesize(
        TtsUtterance(id: 'multi', text: 'Hello. World.'),
        voice: voice,
      );
      expect(audio.boundaries.map((b) => b.range.start), [0, 7]);
      expect(audio.boundaries.map((b) => b.range.end), [6, 13]);
    },
  );

  test(
    'a repeated flush does not resurrect an already cancelled active ID',
    () async {
      final session = client.createSession(voice: voice);
      final events = <TtsEvent>[];
      final finished = session.events.listen(events.add).asFuture<void>();
      await session.add(input('a'));
      await settle();
      final immediate = session.add(input('b'), queueMode: TtsQueueMode.flush);
      final smooth = session.add(
        input('c'),
        queueMode: TtsQueueMode.flush,
        interruptionPolicy: TtsInterruptionPolicy.finishCurrent,
      );
      await immediate;
      await smooth;
      await session.cancel();
      await finished;
      expect(
        events.whereType<TtsQueueFlushed>().last.retainedUtteranceId,
        isNull,
      );
      expect(
        events.whereType<TtsUtteranceCancelled>().where(
          (e) => e.utteranceId == 'a',
        ),
        hasLength(1),
      );
    },
  );

  test('cancel wakes producers waiting for queue capacity', () async {
    final session = client.createSession(voice: voice, maxPendingUtterances: 1);
    await session.add(input('a'));
    final rejected = expectLater(session.add(input('b')), throwsStateError);
    await session.cancel();
    await rejected;
    await session.done;
  });
}
