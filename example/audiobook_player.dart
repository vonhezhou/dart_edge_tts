import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:dart_edge_tts/dart_edge_tts.dart';

/// CLI reference player: each completed utterance is an MP3 playlist item.
/// Production apps can replace this with a streaming decoder/audio sink.
/// Files are streamed to disk; at most two completed items await playback.
class AudiobookPlayer {
  final Directory output;
  final bool noPlay;
  final String executable;
  final Future<Process> Function(String, List<String>) _startProcess;
  final Queue<(String, File)> _ready = Queue();
  final Map<String, (File, RandomAccessFile)> _writing = {};
  final _done = Completer<void>();
  StreamSubscription<TtsEvent>? _subscription;
  Process? _process;
  String? _playingId;
  bool _worker = false, _paused = false, _inputDone = false, _closed = false;
  bool _resetBarrier = false;
  TtsInterruptionPolicy? _pendingResetPolicy;
  int _playGeneration = 0, _fileIndex = 0;

  AudiobookPlayer({
    required this.output,
    this.noPlay = false,
    String? executable,
    Future<Process> Function(String, List<String>)? startProcess,
  }) : executable = executable ?? (Platform.isMacOS ? 'afplay' : 'ffplay'),
       _startProcess = startProcess ?? Process.start {
    output.createSync(recursive: true);
    unawaited(
      _done.future.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
  }

  Future<void> get done => _done.future;

  void attach(TtsSession session) {
    _subscription = session.events.listen(
      _handle,
      onError: (Object error, StackTrace stack) {
        _fail(error, stack);
        unawaited(session.cancel());
      },
      onDone: () {
        _inputDone = true;
        _checkDone();
      },
    );
  }

  /// Call before add(flush). A paused subscription cannot deliver reset events
  /// promptly; this out-of-band signal stops playback and resumes event delivery.
  void prepareReset(TtsInterruptionPolicy policy) {
    _resetBarrier = true;
    _pendingResetPolicy = policy;
    if (policy == TtsInterruptionPolicy.immediate) {
      _playGeneration++;
      _process?.kill();
    }
    _resume();
  }

  void _handle(TtsEvent event) {
    if (_closed) return;
    try {
      if (event is TtsQueueFlushed) {
        _resetBarrier = false;
        if (event.policy == TtsInterruptionPolicy.immediate) {
          _playGeneration++;
          _process?.kill();
        }
        _ready.removeWhere((item) => item.$1 != event.retainedUtteranceId);
        for (final id in _writing.keys.toList()) {
          if (id != event.retainedUtteranceId) _discard(id);
        }
        print(
          'Reset: ${event.policy.name}, retained synthesis: ${event.retainedUtteranceId}',
        );
        _kick();
      } else if (_resetBarrier &&
          _pendingResetPolicy == TtsInterruptionPolicy.immediate) {
        // Ignore old audio already buffered in the event stream until its flush marker.
        return;
      } else if (event is TtsUtteranceStarted) {
        final file = File('${output.path}/${++_fileIndex}.mp3');
        _writing[event.utteranceId] = (
          file,
          file.openSync(mode: FileMode.write),
        );
      } else if (event is TtsAudioChunk) {
        _writing[event.utteranceId]?.$2.writeFromSync(event.bytes);
      } else if (event is TtsUtteranceCompleted) {
        final item = _writing.remove(event.utteranceId);
        if (item != null) {
          item.$2.closeSync();
          _ready.add((event.utteranceId, item.$1));
          _kick();
          if (_ready.length >= 2 && !_paused && !_resetBarrier) {
            _paused = true;
            _subscription?.pause();
          }
        }
      } else if (event is TtsUtteranceCancelled) {
        _discard(event.utteranceId);
      }
    } catch (error, stack) {
      _fail(error, stack);
    }
  }

  void _discard(String id) {
    final item = _writing.remove(id);
    if (item == null) return;
    item.$2.closeSync();
    if (item.$1.existsSync()) item.$1.deleteSync();
  }

  void _resume() {
    if (!_paused) return;
    _paused = false;
    _subscription?.resume();
  }

  void _kick() {
    if (_worker || _closed || _resetBarrier || _ready.isEmpty) return;
    _worker = true;
    unawaited(_play());
  }

  Future<void> _play() async {
    try {
      while (!_closed && !_resetBarrier && _ready.isNotEmpty) {
        final (id, file) = _ready.removeFirst();
        _playingId = id;
        _resume();
        final generation = _playGeneration;
        print('${noPlay ? "Saved" : "Playing"}: $id (${file.path})');
        if (!noPlay) {
          final args = executable.split(Platform.pathSeparator).last == 'ffplay'
              ? ['-nodisp', '-autoexit', '-loglevel', 'error', file.path]
              : [file.path];
          final process = await _startProcess(executable, args);
          _process = process;
          final stderr = process.stderr
              .transform(const SystemEncoding().decoder)
              .join();
          unawaited(process.stdout.drain<void>());
          if (_closed || generation != _playGeneration) process.kill();
          final code = await process.exitCode;
          final error = await stderr;
          _process = null;
          if (code != 0 && !_closed && generation == _playGeneration) {
            throw StateError('Player failed ($code): $error');
          }
        }
        _playingId = null;
      }
    } catch (error, stack) {
      _fail(error, stack);
    } finally {
      _playingId = null;
      _worker = false;
      _checkDone();
      _kick();
    }
  }

  void _checkDone() {
    if (_inputDone && !_worker && _ready.isEmpty && !_done.isCompleted) {
      _done.complete();
    }
  }

  void _fail(Object error, StackTrace stack) {
    if (!_done.isCompleted) _done.completeError(error, stack);
    unawaited(close());
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _playingId = null;
    _playGeneration++;
    _process?.kill();
    _ready.clear();
    for (final id in _writing.keys.toList()) {
      _discard(id);
    }
    await _subscription?.cancel();
    if (!_done.isCompleted) _done.complete();
  }

  String? get playingUtteranceId => _playingId;
}
