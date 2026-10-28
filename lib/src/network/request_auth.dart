import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/utils/clock_skew_manager.dart';

/// Shared authentication for voice-list requests and WebSocket handshakes.
class RequestAuth {
  static Uri authenticate(
    String url, {
    Map<String, String> parameters = const {},
  }) {
    final uri = Uri.parse(url);
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        ...parameters,
        'Sec-MS-GEC': ClockSkewManager.generateSecMsGec(),
        'Sec-MS-GEC-Version': Constants.secMsGecVersion,
      },
    );
  }

  /// Retry once after correcting clock skew. [request] must rebuild its token.
  static Future<T> withClockSkewRetry<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on HttpException catch (error) {
      if (error.statusCode != 403) rethrow;
      ClockSkewManager.handleClientResponseError(error);
      return request();
    }
  }
}
