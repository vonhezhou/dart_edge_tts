import 'dart:core';

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/models/audio_metadata_parser.dart';
import 'package:dart_edge_tts/src/synth/speech_boundary.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:dart_edge_tts/src/utils/xml_escape.dart';
import 'package:logging/logging.dart';

final _logger = Logger('MessageParser');

class TtsAudioData {
  final List<int> data;

  const TtsAudioData(this.data);
}

/// 消息解析器类，负责解析不同类型的消息
class MessageParser {
  int offsetCompensationUs = 0;
  int lastDurationOffsetUs = 0;

  /// 解析二进制消息（音频数据）
  (Map<String, String>, TtsAudioData?) parseBinaryMessage(List<int> message) {
    try {
      if (message.length < 2) {
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "header length(${message.length}) should >= 2 in a binary message.",
        );
      }

      final headerLen = intFromBytesBigEnd(message.sublist(0, 2));
      if (headerLen > message.length - 2) {
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "header length($headerLen) > message length(${message.length - 2}).",
        );
      }

      final headerStr = String.fromCharCodes(
        message.sublist(2, headerLen + 2),
      ).trim();
      final headers = _parseHeaders(headerStr);
      if (kLogLevel <= Level.FINEST) {
        _logger.fine('Headers parsed successfully: $headers');
      }

      final data = message.sublist(headerLen + 2);

      if (headers['Path'] != 'audio') {
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "Unknown path received: ${headers['Path']} vs audio.",
        );
      }

      // At termination of the stream, the service sends a binary message
      // with no Content-Type; this is expected. What is not expected is for
      // an MPEG audio stream to be sent with no data.
      final contentType = headers['Content-Type'];
      if (contentType != null && contentType != 'audio/mpeg') {
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "unexpected Content-Type($contentType vs audio/mpeg) in binary message.",
        );
      }

      // We only allow no Content-Type if there is no data.
      if (contentType == null) {
        if (data.isEmpty) {
          return (headers, null);
        }

        // If the data is not empty, then we need to raise an exception.
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "Received binary message with no Content-Type, but with data.",
        );
      }

      // If the data is empty now, then we need to raise an exception.
      if (data.isEmpty) {
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "Received binary message, but it is missing the audio data.",
        );
      }

      // Return the audio data.
      return (headers, TtsAudioData(data));
    } catch (e) {
      _logger.severe('Error parsing binary message: $e');
      rethrow;
    }
  }

  /// 解析文本消息（元数据）
  /// A service frame can contain multiple boundaries; preserve all of them.
  (Map<String, String>, List<SpeechBoundary>) parseTextMessages(
    String message,
  ) {
    try {
      final separator = message.indexOf('\r\n\r\n');
      final headerText = separator < 0
          ? message
          : message.substring(0, separator);
      final headers = _parseHeaders(headerText.trim());
      if (kLogLevel <= Level.FINEST) {
        _logger.fine('Headers parsed successfully: $headers');
      }

      final path = headers['Path'];
      if (path == "audio.metadata") {
        // Handle text messages (metadata)
        if (separator < 0) {
          throw const EdgeTTSException(
            EdgeTtsErrorCode.unknownServerResponse,
            'Metadata frame is missing its header/body separator.',
          );
        }
        final parsedMessage = _parseAudioMetaData(
          message.substring(separator + 4),
        );

        // Update the last duration offset for use by the next SSML request.
        lastDurationOffsetUs =
            parsedMessage.last.offsetUs + parsedMessage.last.durationUs;
        if (kLogLevel <= Level.FINE) {
          _logger.fine(
            'Metadata parsed successfully: ${parsedMessage.length} boundaries',
          );
        }
        return (headers, parsedMessage);
      } else if (path == "turn.end") {
        // Update the offset compensation for the next SSML request.
        offsetCompensationUs = lastDurationOffsetUs;
        // to the end of the audio data. This seems to work pretty
        // well for now, but we might ultimately need to use a
        // more sophisticated method like using ffmpeg to get
        // the actual duration of the audio data.
        offsetCompensationUs += 8_750_00;
        if (kLogLevel <= Level.FINE) {
          _logger.fine('Turn end signal received');
        }
        return (headers, const []);
      } else if (path != "response" && path != "turn.start") {
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "Unknown path received: $path",
        );
      }

      return (headers, const []);
    } catch (e) {
      _logger.severe('Error parsing text message: $e');
      rethrow;
    }
  }

  /// 解析头部信息
  Map<String, String> _parseHeaders(String headerStr) {
    try {
      final headers = <String, String>{};
      for (final line in headerStr.split("\r\n")) {
        final separator = line.indexOf(':');
        if (separator <= 0) {
          throw EdgeTTSException(
            EdgeTtsErrorCode.unknownServerResponse,
            "Unexpected header line: $line",
          );
        }
        headers[line.substring(0, separator)] = line
            .substring(separator + 1)
            .trim();
      }

      return headers;
    } catch (e) {
      _logger.severe(Exception('Error parsing headers: $e'));
      rethrow;
    }
  }

  /// 解析音频元数据
  List<SpeechBoundary> _parseAudioMetaData(String message) {
    if (kLogLevel <= Level.FINE) {
      _logger.fine("Audio metadata parsed successfully: $message");
    }

    try {
      final jsonData = AudioMetadataParser.fromJsonString(message);
      if (jsonData.metadataList.isEmpty) {
        throw EdgeTTSException(
          EdgeTtsErrorCode.unknownServerResponse,
          "No metadata found in message: $message",
        );
      }

      final result = <SpeechBoundary>[];
      for (final metadata in jsonData.metadataList) {
        final type = switch (metadata.type) {
          'WordBoundary' => BoundaryType.word,
          'SentenceBoundary' => BoundaryType.sentence,
          _ => null,
        };
        if (type != null) {
          result.add(
            SpeechBoundary(
              type: type,
              offsetUs:
                  (metadata.data.offset.toDouble() / 10.0).round() +
                  offsetCompensationUs,
              durationUs: (metadata.data.duration.toDouble() / 10.0).round(),
              text: XmlEscape.unescape(metadata.data.text.text),
            ),
          );
        } else {
          _logger.warning("Unknown metadata type: ${metadata.type}");
        }
      }

      if (result.isNotEmpty) return result;
      throw EdgeTTSException(
        EdgeTtsErrorCode.unknownServerResponse,
        "No known audio metadata found: $message",
      );
    } catch (e) {
      _logger.severe('Error parsing audio metadata: $e');
      rethrow;
    }
  }

  /// 重置偏移量补偿
  void resetOffsetCompensation() {
    offsetCompensationUs = 0;
    lastDurationOffsetUs = 0;
    _logger.info('Offset compensation reset');
  }
}
