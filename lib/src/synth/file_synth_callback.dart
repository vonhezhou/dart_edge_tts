import 'dart:io';

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/lrc/lrc_maker.dart';
import 'package:dart_edge_tts/src/synth/synth_callback.dart';
import 'package:logging/logging.dart';

final _logger = Logger("FileSynthCallback");

class FileSynthCallback implements SynthCallback {
  final IOSink audio;
  final IOSink? lrc;

  final _lrcMaker = LrcMaker();

  var _lastUtteranceId = "";
  var _lastOffset = 0;

  FileSynthCallback({required this.audio, this.lrc});

  Future<void> close() async {
    if (kLogLevel >= Level.INFO) {
      _logger.info("Close FileSynthCallback");
    }

    await audio.flush();
    await audio.close();
    if (lrc != null) {
      lrc!.write(_lrcMaker.getLrc());
      await lrc!.flush();
      await lrc!.close();
    }
  }

  @override
  void onAudioData(List<int> buffer, String utteranceId) {
    audio.add(buffer);
  }

  @override
  void onDone(String utteranceId) {
    if (kLogLevel >= Level.INFO) {
      _logger.info("UtteranceId: $utteranceId");
    }
  }

  @override
  void onError(Object error, String utteranceId) {
    if (error is WebsocketCloseException) {
      _logger.severe(
        "SocketException: ${error.closeReason}, UtteranceId: $utteranceId",
      );
      return;
    }

    if (error is EdgeTTSException) {
      _logger.severe(
        "EdgeTTSException: ${error.message}, UtteranceId: $utteranceId",
      );
      return;
    }

    _logger.severe("Error: $error, UtteranceId: $utteranceId");
  }

  @override
  void onRageStart(TtsMetaData metaData, String utteranceId) {
    _lrcMaker.feed(metaData, offsetCompensationUs: _lastOffset);

    if (utteranceId != _lastUtteranceId) {
      _lastOffset = _lastOffset + metaData.offsetUs + metaData.durationUs;
      _lastUtteranceId = utteranceId;
    }
  }

  @override
  void onStart(String utteranceId) {
    if (kLogLevel >= Level.INFO) {
      _logger.info("UtteranceId: $utteranceId");
    }
  }
}
