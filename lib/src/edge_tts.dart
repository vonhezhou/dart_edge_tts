import 'dart:io';

import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/synth/synth_callback.dart';
import 'package:dart_edge_tts/src/synth/synth_request.dart';
import 'package:dart_edge_tts/src/synth/synth_stream.dart';
import 'package:dart_edge_tts/src/voice/voice_api.dart';
import 'package:logging/logging.dart';
import 'package:http/http.dart' as http;

final _logger = Logger('EdgeTTS');

class EdgeTts implements SynthStreamDelegate {
  final List<Voice> voices = [];

  final String? _proxy;

  bool _isStarted = false;
  final http.Client? _httpClient;
  Future<List<Voice>>? _voiceUpdate;

  int _nextRequestId = 0;

  var _streams = <int, SynthStream>{};

  /// A supplied HTTP client is owned and closed by the caller.
  EdgeTts({String? proxy, http.Client? httpClient})
    : _proxy = proxy,
      _httpClient = httpClient;

  Future<void> init() async {
    if (_isStarted) {
      return;
    }
    await _updateVoices(refresh: true);
    _isStarted = true;
  }

  /// Creates a synthesis stream. Call `synth()` on the returned stream to start.
  SynthStream synthText({
    required SynthRequest request,
    required SynthCallback callback,
  }) {
    if (request.text.isEmpty) {
      throw ArgumentError('text must not be empty');
    }

    final newReqId = _nextRequestId++;
    final newReq = SynthStream(
      id: newReqId,
      delegate: this,
      request: request,
      synthCallback: callback,
      proxy: _proxy,
    );

    _streams[newReqId] = newReq;
    return newReq;
  }

  Future<void> stopAll() async {
    final allStreamsMap = _streams;
    _streams = <int, SynthStream>{};

    await Future.wait(
      allStreamsMap.values.map((stream) async {
        try {
          await stream.stop();
        } catch (error) {
          _logger.warning('Failed to stop synthesis stream: $error');
        }
      }),
    );
  }

  Future<void> dispose() async {
    _isStarted = false;
    await stopAll();
  }

  /// Get the default voice.
  /// Selects the first voice of the platform language from [EdgeTts.getVoices]
  /// might be null if [EdgeTts.getVoices] returns an empty list
  ///
  /// [languageCode] The language code to filter voices. If null, the default language
  /// of the system will be used. e.g. 'en', 'zh'
  Voice? getDefaultVoice({String? languageCode}) {
    languageCode ??= Platform.localeName.split(RegExp(r'[_-]')).first;
    for (final voice in voices) {
      if (voice.language == languageCode) {
        return voice;
      }
    }

    if (voices.isNotEmpty) {
      return voices.first;
    }

    return null;
  }

  /// Get the list of available voices.
  ///
  /// [refresh] Whether to refresh the list of voices.
  /// If set to true, the list of voices will be fetched from the server.
  /// Otherwise, the cached list of voices will be returned.
  Future<List<Voice>> getVoices({bool refresh = false}) async {
    await _updateVoices(refresh: refresh);
    return voices;
  }

  @override
  void onSynthClose(SynthStream request) {
    _streams.remove(request.id);
  }

  @override
  Future<Voice?> fetchDefaultVoice() async {
    await _updateVoices();
    return getDefaultVoice();
  }

  /// Updates the list of available voices.
  Future<List<Voice>> _updateVoices({bool refresh = false}) async {
    if (_voiceUpdate case final pending?) return pending;
    if (voices.isNotEmpty && !refresh) return voices;

    final update = VoiceApi.fetchVoices(client: _httpClient);
    _voiceUpdate = update;
    try {
      final newVoices = await update;
      voices
        ..clear()
        ..addAll(newVoices);
      return voices;
    } finally {
      _voiceUpdate = null;
    }
  }
}
