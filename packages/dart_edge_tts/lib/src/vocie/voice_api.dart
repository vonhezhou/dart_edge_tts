import 'dart:convert';

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/utils/clock_skew_manager.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

final _logger = Logger('VoiceApi');

/// A class to find the correct voice based on their attributes.
class VoiceApi {
  /// List all available voices and their attributes.
  static Future<List<Voice>> fetchVoices() async {
    try {
      final data = await _httpFetchVoices();
      return data;
    } catch (e) {
      // Handle client response errors (simplified for Dart)
      if (e is HttpException && e.statusCode == 403) {
        ClockSkewManager.handleClientResponseError(e);
        return await _httpFetchVoices();
      }

      rethrow;
    }
  }

  /// Private function that makes the request to the voice list URL and parses the
  /// JSON response.
  static Future<List<Voice>> _httpFetchVoices() async {
    try {
      final requestUri = Uri.parse(
        '${Constants.voiceListUrl()}&Sec-MS-GEC=${ClockSkewManager.generateSecMsGec()}&Sec-MS-GEC-Version=${Constants.secMsGecVersion}',
      );
      final response = await http.get(
        requestUri,
        headers: headersWithMuid(Constants.voiceHeaders),
      );

      if (response.statusCode != 200) {
        throw HttpException(
          message: "HTTP ${response.statusCode}",
          headers: response.headers,
          uri: requestUri,
          statusCode: response.statusCode,
        );
      }

      final jsonData = json.decode(response.body) as List<dynamic>;
      final voices = <Voice>[];
      for (final item in jsonData) {
        try {
          voices.add(Voice.fromJson(item as Map<String, dynamic>));
        } on Exception catch (e) {
          _logger.warning("failed to parse voice: $e");
        }
      }

      return voices;
    } catch (e) {
      _logger.warning("_httpFetchVoices: $e");
      rethrow;
    }
  }
}
