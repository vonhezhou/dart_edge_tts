import 'dart:convert';

import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/network/request_auth.dart';
import 'package:dart_edge_tts/src/utils/utils.dart';
import 'package:http/http.dart' as http;

/// Fetches voice metadata. Caching and stable voice identity belong to `VoiceCatalog`.
class VoiceApi {
  /// Caller-supplied clients remain owned by the caller.
  static Future<List<Voice>> fetchVoices({http.Client? client}) async {
    final httpClient = client ?? http.Client();
    try {
      return await RequestAuth.withClockSkewRetry(() async {
        final uri = RequestAuth.authenticate(Constants.voiceListUrl());
        final response = await httpClient.get(
          uri,
          headers: headersWithMuid(Constants.voiceHeaders),
        );
        if (response.statusCode != 200) {
          throw HttpException(
            message: 'Voice list request failed: HTTP ${response.statusCode}',
            headers: response.headers,
            uri: uri,
            statusCode: response.statusCode,
          );
        }
        final data =
            jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
        // A schema mismatch must be visible instead of silently losing voices.
        return data
            .map((item) => Voice.fromJson(item as Map<String, dynamic>))
            .toList();
      });
    } finally {
      if (client == null) httpClient.close();
    }
  }
}
