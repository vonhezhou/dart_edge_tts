enum EdgeTtsErrorCode {
  network,
  networkTimeout,

  /// server returns an unknown response
  unknownServerResponse,
}

/// Custom exceptions for the edge_tts package.
class EdgeTTSException implements Exception {
  final EdgeTtsErrorCode code;
  final String message;

  const EdgeTTSException(this.code, this.message);

  @override
  String toString() => message;
}

class WebsocketCloseException implements Exception {
  final int? closeCode;
  final String? closeReason;

  const WebsocketCloseException(this.closeCode, this.closeReason);
}

class SkewAdjustmentError implements Exception {
  final String message;

  const SkewAdjustmentError(this.message);
}

class HttpException implements Exception {
  final String message;
  final Map<String, String> headers;
  final Uri uri;
  final int statusCode;
  const HttpException({
    required this.message,
    required this.headers,
    required this.uri,
    required this.statusCode,
  });
}
