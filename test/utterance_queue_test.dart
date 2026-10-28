import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/session/utterance_queue.dart';
import 'package:test/test.dart';

TtsUtterance input(String id) => TtsUtterance(id: id, text: id);
Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  test(
    'multiple producers wait for capacity and are admitted in order',
    () async {
      final queue = UtteranceQueue(1);
      await queue.add(input('a'));
      final accepted = <String>[];
      final b = queue.add(input('b')).then((_) => accepted.add('b'));
      final c = queue.add(input('c')).then((_) => accepted.add('c'));
      await settle();
      expect(accepted, isEmpty);
      expect(queue.take().id, 'a');
      await b;
      expect(accepted, ['b']);
      expect(queue.take().id, 'b');
      await c;
      expect(queue.take().id, 'c');
      expect(queue.isEmpty, isTrue);
    },
  );

  test(
    'flush rejects all waiting producers instead of resurrecting old input',
    () async {
      final queue = UtteranceQueue(1);
      await queue.add(input('a'));
      final b = expectLater(
        queue.add(input('b')),
        throwsA(isA<TtsQueueClearedException>()),
      );
      final c = expectLater(
        queue.add(input('c')),
        throwsA(isA<TtsQueueClearedException>()),
      );
      expect(queue.clear().map((u) => u.id), ['a']);
      await queue.add(input('jump'));
      await Future.wait([b, c]);
      expect(queue.take().id, 'jump');
      expect(queue.isEmpty, isTrue);
      await expectLater(queue.add(input('b')), throwsArgumentError);
    },
  );

  test(
    'finish rejects blocked and new producers but preserves accepted input',
    () async {
      final queue = UtteranceQueue(1);
      await queue.add(input('a'));
      final rejected = expectLater(queue.add(input('b')), throwsStateError);
      queue.finish();
      await rejected;
      await expectLater(queue.add(input('new')), throwsStateError);
      expect(queue.take().id, 'a');
      expect(queue.isEmpty, isTrue);
    },
  );

  test(
    'flushing after take still invalidates producers awaiting their wakeup',
    () async {
      final queue = UtteranceQueue(1);
      await queue.add(input('a'));
      final rejected = expectLater(
        queue.add(input('old')),
        throwsA(isA<TtsQueueClearedException>()),
      );
      queue.take();
      expect(queue.clear(), isEmpty);
      await queue.add(input('new'));
      await rejected;
      expect(queue.take().id, 'new');
    },
  );
}
