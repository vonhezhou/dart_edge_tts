import 'dart:typed_data';

import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/session/tts_session.dart';
import 'package:dart_edge_tts/src/session/tts_file_writer.dart';

import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/synth/synthesis_task.dart';
import 'package:dart_edge_tts/src/synth/synth_client.dart';
import 'package:dart_edge_tts/src/synth/idle_connection.dart';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:dart_edge_tts/src/voice/voice_api.dart';
import 'package:dart_edge_tts/src/voice/voice_catalog.dart';
import 'package:dart_edge_tts/src/session/synthesis_session.dart';
import 'package:http/http.dart' as http;

class EdgeTts {
  final VoiceCatalog _voices;
  late final _idle = IdleConnection(options.connectionIdleTimeout);

  final SynthConnection Function(TtsUtterance) _connectionFactory;
  final TtsClientOptions options;
  final Set<TtsSession> _sessions = {};
  bool _closed = false;
  Future<void>? _closing;

  /// A supplied HTTP client is owned and closed by the caller.
  EdgeTts({
    http.Client? httpClient,
    TtsClientOptions options = const TtsClientOptions(),
  }) : this._(
         httpClient: httpClient,
         options: options,
         connectionFactory: (_) =>
             SynthClient(connectTimeout: options.connectTimeout),
       );

  EdgeTts._({
    http.Client? httpClient,
    required this.options,
    required SynthConnection Function(TtsUtterance) connectionFactory,
  }) : _voices = VoiceCatalog(() => VoiceApi.fetchVoices(client: httpClient)),
       _connectionFactory = connectionFactory {
    options.validate();
  }

  /// Returns an immutable snapshot of voices available to this client.
  Future<List<Voice>> listVoices({bool refresh = false}) async {
    _ensureOpen();
    final voices = await _voices.list(refresh: refresh);
    _ensureOpen();
    return voices;
  }

  TtsSession createSession({
    required Voice voice,
    TtsOptions options = const TtsOptions(),
    int maxPendingUtterances = 8,
    TtsInterruptionStrategy? interruptionStrategy,
  }) {
    _ensureOpen();
    options.validate();
    if (!_voices.contains(voice)) {
      throw ArgumentError(
        'Select a Voice returned by this client.listVoices()',
      );
    }
    final session = SynthesisSession(
      maxPendingUtterances: maxPendingUtterances,
      interruptionStrategy: interruptionStrategy,
      onClose: _sessions.remove,
      createTask: (utterance, onAudio, onBoundary) {
        final transport = _idle.take(options.boundaryType);
        return SynthesisTask(
          utterance: utterance,
          voice: voice,
          options: options,
          clientOptions: this.options,
          connection: transport?.$1 ?? _connectionFactory(utterance),
          subscription: transport?.$2,
          idle: _idle,
          onAudio: onAudio,
          onBoundary: onBoundary,
        );
      },
    );
    _sessions.add(session);
    return session;
  }

  /// Single-utterance streaming; subscription cancellation cancels synthesis.
  Stream<TtsEvent> stream(
    TtsUtterance utterance, {
    required Voice voice,
    TtsOptions options = const TtsOptions(),
  }) async* {
    final session = createSession(voice: voice, options: options);
    try {
      await session.add(utterance);
      session.finishInput();
      yield* session.events;
    } finally {
      await session.cancel();
    }
  }

  Future<TtsAudio> synthesize(
    TtsUtterance utterance, {
    required Voice voice,
    TtsOptions options = const TtsOptions(),
  }) async {
    final bytes = BytesBuilder(copy: false);
    final boundaries = <TtsBoundary>[];
    await for (final event in stream(
      utterance,
      voice: voice,
      options: options,
    )) {
      if (event is TtsAudioChunk) bytes.add(event.bytes);
      if (event is TtsBoundary) boundaries.add(event);
      if (event is TtsUtteranceCancelled) {
        throw TtsSynthesisException(
          utterance.id,
          StateError('Synthesis was cancelled'),
        );
      }
    }
    final audio = bytes.takeBytes();
    if (audio.isEmpty) {
      throw TtsSynthesisException(
        utterance.id,
        StateError('No audio received'),
      );
    }
    return TtsAudio(
      utteranceId: utterance.id,
      bytes: audio,
      boundaries: boundaries,
    );
  }

  /// Writes incrementally to temporary files, then publishes the completed files.
  Future<void> save(
    TtsUtterance utterance, {
    required Voice voice,
    required String audioPath,
    String? subtitlesPath,
    TtsOptions options = const TtsOptions(),
  }) => writeTtsFiles(
    stream(utterance, voice: voice, options: options),
    utterance,
    audioPath: audioPath,
    subtitlesPath: subtitlesPath,
  );

  /// Cancels all sessions. A closed client cannot be reused.
  Future<void> close() => _closing ??= _closeClient();

  Future<void> _closeClient() async {
    _closed = true;
    await Future.wait([
      _idle.close(),
      for (final session in _sessions.toList()) session.cancel(),
    ]);
  }

  void _ensureOpen() {
    if (_closed) throw StateError('EdgeTts is closed');
  }
}

/// Internal integration-test hook; intentionally excluded from package exports.
EdgeTts createEdgeTtsForTesting({
  http.Client? httpClient,
  TtsClientOptions options = const TtsClientOptions(),
  required SynthConnection Function(TtsUtterance) connectionFactory,
}) => EdgeTts._(
  httpClient: httpClient,
  options: options,
  connectionFactory: connectionFactory,
);
