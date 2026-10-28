import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_edge_tts/dart_edge_tts.dart';
import 'package:test/test.dart';

import '../example/audiobook_player.dart';

class InputSession implements TtsSession {
  late final controller = StreamController<TtsEvent>(onCancel: cancel);
  final _done = Completer<void>();
  bool cancelled = false;
  @override
  int get maxPendingUtterances => 8;
  @override
  Stream<TtsEvent> get events => controller.stream;
  @override
  Future<void> get done => _done.future;
  @override
  Future<void> cancel() async {
    if (cancelled) return;
    cancelled = true;
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> add(
    TtsUtterance utterance, {
    TtsQueueMode queueMode = TtsQueueMode.add,
    TtsInterruptionPolicy? interruptionPolicy,
  }) => throw UnsupportedError('Emit test events directly');
  @override
  void finishInput() {
    unawaited(controller.close());
  }

  void audio(String id, List<int> bytes) =>
      controller.add(TtsAudioChunk(id, Uint8List.fromList(bytes)));
  void utterance(String id, [List<int> bytes = const [1, 2, 3]]) {
    controller.add(TtsUtteranceStarted(id));
    audio(id, bytes);
    controller.add(TtsUtteranceCompleted(id));
  }
}

class ControlledProcess implements Process {
  final _exit = Completer<int>();
  bool killed = false;
  void finish([int code = 0]) {
    if (!_exit.isCompleted) _exit.complete(code);
  }

  @override
  Future<int> get exitCode => _exit.future;
  @override
  Stream<List<int>> get stdout => const Stream.empty();
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    finish(-15);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> settle() async {
  // Drain process startup, event delivery and stream resume microtasks.
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late Directory directory;
  late InputSession session;
  late AudiobookPlayer player;
  late List<ControlledProcess> processes;
  late List<List<int>> played;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('audiobook-test-');
    session = InputSession();
    processes = [];
    played = [];
    player = AudiobookPlayer(
      output: directory,
      executable: 'controlled-player',
      startProcess: (_, args) async {
        played.add(File(args.last).readAsBytesSync());
        final process = ControlledProcess();
        processes.add(process);
        return process;
      },
    );
    player.attach(session);
  });
  tearDown(() async {
    await player.close();
    await directory.delete(recursive: true);
  });

  test(
    'immediate jump releases paused input and drops already buffered old audio',
    () async {
      session.utterance('a', [1]);
      session.utterance('b', [2]);
      session.utterance('c', [3]);
      await settle();
      expect(session.controller.isPaused, isTrue);
      expect(played, [
        [1],
      ]);
      player.prepareReset(TtsInterruptionPolicy.immediate);
      session.controller.add(
        const TtsQueueFlushed('jump', policy: TtsInterruptionPolicy.immediate),
      );
      session.utterance('jump', [4]);
      session.finishInput();
      await settle();
      expect(processes.first.killed, isTrue);
      expect(played, [
        [1],
        [4],
      ]);
      processes.last.finish();
      await player.done;
    },
  );

  test(
    'smooth jump retains partial synthesis bytes and lets playback finish',
    () async {
      session.utterance('playing', [1]);
      session.controller.add(const TtsUtteranceStarted('retained'));
      session.audio('retained', [2]);
      await settle();
      player.prepareReset(TtsInterruptionPolicy.finishCurrent);
      session.audio('retained', [3]); // Buffered before the flush marker.
      session.controller.add(
        const TtsQueueFlushed(
          'jump',
          policy: TtsInterruptionPolicy.finishCurrent,
          retainedUtteranceId: 'retained',
        ),
      );
      session.audio('retained', [4]);
      session.controller.add(const TtsUtteranceCompleted('retained'));
      session.utterance('jump', [5]);
      session.finishInput();
      await settle();
      expect(processes.first.killed, isFalse);
      expect(played, [
        [1],
      ]);
      processes.first.finish();
      await settle();
      expect(played, [
        [1],
        [2, 3, 4],
      ]);
      processes[1].finish();
      await settle();
      expect(played.last, [5]);
      processes.last.finish();
      await player.done;
    },
  );

  test(
    'a process started after an immediate reset is killed rather than reused',
    () async {
      await player.close();
      session = InputSession();
      final spawning = Completer<Process>();
      var calls = 0;
      player = AudiobookPlayer(
        output: directory,
        executable: 'controlled-player',
        startProcess: (_, args) async {
          played.add(File(args.last).readAsBytesSync());
          if (++calls == 1) return spawning.future;
          final process = ControlledProcess();
          processes.add(process);
          return process;
        },
      );
      player.attach(session);
      session.utterance('old', [1]);
      await settle();
      player.prepareReset(TtsInterruptionPolicy.immediate);
      session.controller.add(
        const TtsQueueFlushed('new', policy: TtsInterruptionPolicy.immediate),
      );
      session.utterance('new', [2]);
      session.finishInput();
      final old = ControlledProcess();
      spawning.complete(old);
      await settle();
      expect(old.killed, isTrue);
      expect(played, [
        [1],
        [2],
      ]);
      processes.single.finish();
      await player.done;
    },
  );

  test(
    'failed playback propagates failure and cancels synthesis instead of playing ahead',
    () async {
      session.utterance('a');
      session.utterance('b');
      await settle();
      final rejected = expectLater(player.done, throwsStateError);
      processes.first.finish(2);
      await rejected;
      await settle();
      expect(session.cancelled, isTrue);
      expect(processes, hasLength(1));
      expect(player.playingUtteranceId, isNull);
    },
  );

  test(
    'upstream failure removes unfinished audio and reaches the caller',
    () async {
      final failure = StateError('synthesis failed');
      final rejected = expectLater(player.done, throwsA(same(failure)));
      session.controller.add(const TtsUtteranceStarted('partial'));
      session.audio('partial', [1, 2]);
      session.controller.addError(failure);
      await rejected;
      await settle();
      expect(directory.listSync(), isEmpty);
      expect(session.cancelled, isTrue);
    },
  );
}
