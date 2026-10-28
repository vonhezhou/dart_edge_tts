/// DRM module is used to handle DRM operations with clock skew correction.
library;

// Import required crypto libraries
import 'dart:io' show HttpDate;

import 'package:dart_edge_tts/src/utils/gec_v2.dart';
import 'package:dart_edge_tts/exceptions.dart';
import 'package:dart_edge_tts/src/constants.dart';
import 'package:logging/logging.dart';

final _logger = Logger('DRM.dart');

/// DRM module is used to handle DRM operations with clock skew correction.
class ClockSkewManager {
  /// Clock skew in seconds
  static double clockSkewSeconds = 0.0;

  /// Windows epoch (1601-01-01 00:00:00 UTC) in Unix seconds
  static const int winEpoch = 11644473600;
  static const double sToNs = 1e9;

  /// Adjust the clock skew in seconds in case the system clock is off.
  static void adjClockSkewSeconds(double skewSeconds) {
    clockSkewSeconds += skewSeconds;
  }

  /// Gets the current timestamp in Unix format with clock skew correction.
  static double getUnixTimestamp() {
    final now = DateTime.now().toUtc();
    return now.millisecondsSinceEpoch / 1000 + clockSkewSeconds;
  }

  /// Parses an RFC 2616 date string into a Unix timestamp.
  static double? parseRfc2616Date(String date) {
    try {
      // Parse RFC 2616 date format: "Mon, 01 Jan 2024 12:00:00 GMT"
      final parsed = HttpDate.parse(date);
      return parsed.millisecondsSinceEpoch / 1000;
    } catch (e) {
      _logger.warning("parseRfc2616Date: $e");
      return null;
    }
  }

  /// Handle a client response error.
  static void handleClientResponseError(HttpException e) {
    ///     Handle a client response error.
    ///     This method adjusts the clock skew based on the server date in the response headers
    ///     and raises a SkewAdjustmentError if the server date is missing or invalid.
    ///     Args:
    ///         e (Exception): The client response error to handle.
    ///     Returns:
    ///         None
    final serverDate = e.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'date')
        .map((entry) => entry.value)
        .firstOrNull;
    if (serverDate == null || serverDate.isEmpty) {
      throw SkewAdjustmentError("No server date in headers.");
    }

    final serverDateParsed = ClockSkewManager.parseRfc2616Date(serverDate);
    if (serverDateParsed == null) {
      throw SkewAdjustmentError("Failed to parse server date: $serverDate");
    }

    final clientDate = ClockSkewManager.getUnixTimestamp();
    ClockSkewManager.adjClockSkewSeconds(serverDateParsed - clientDate);
  }

  /// Generates the Sec-MS-GEC token value.
  static String generateSecMsGec() {
    return generateSecMsGecV2(getUnixTimestamp(), Constants.trustedClientToken);
  }
}
