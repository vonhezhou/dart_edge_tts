import 'dart:async';
import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:dart_edge_tts/src/voice/voice_catalog.dart';
import 'package:test/test.dart';

Voice voice(String name) => Voice(
  name: name,
  shortName: name,
  locale: 'en-US',
  gender: 'Female',
  status: 'GA',
);

void main() {
  test('an empty catalog is cached until explicitly refreshed', () async {
    var calls = 0;
    final catalog = VoiceCatalog(() async {
      calls++;
      return [];
    });
    expect(await catalog.list(), isEmpty);
    await catalog.list();
    expect(calls, 1);
    await catalog.list(refresh: true);
    expect(calls, 2);
  });

  test(
    'refresh is shared and snapshots cannot be changed by loader or caller',
    () async {
      var calls = 0;
      final response = Completer<List<Voice>>();
      final catalog = VoiceCatalog(() {
        calls++;
        return response.future;
      });
      final first = catalog.list();
      final refresh = catalog.list(refresh: true);
      final source = [voice('a')];
      response.complete(source);
      final snapshot = await first;
      expect(await refresh, same(snapshot));
      expect(calls, 1);
      source.clear();
      expect(snapshot, hasLength(1));
      expect(() => snapshot.clear(), throwsUnsupportedError);
      expect(catalog.contains(voice('a')), isTrue);
    },
  );

  test(
    'failed refresh preserves snapshot and stable-name membership',
    () async {
      var calls = 0;
      final catalog = VoiceCatalog(() async {
        calls++;
        if (calls == 2) throw StateError('offline');
        return [voice(calls == 1 ? 'a' : 'b')];
      });
      final original = await catalog.list();
      await expectLater(catalog.list(refresh: true), throwsStateError);
      expect(await catalog.list(), same(original));
      expect(catalog.contains(voice('a')), isTrue);
      await catalog.list(refresh: true);
      expect(catalog.contains(voice('a')), isFalse);
      expect(catalog.contains(voice('b')), isTrue);
      expect(original.single.name, 'a');
    },
  );

  test(
    'a synchronous loader failure does not poison future refreshes',
    () async {
      var calls = 0;
      final catalog = VoiceCatalog(() {
        if (++calls == 1) throw StateError('failure before returning a Future');
        return Future.value([voice('a')]);
      });
      await expectLater(catalog.list(), throwsStateError);
      expect((await catalog.list()).single.name, 'a');
      expect(calls, 2);
    },
  );
}
