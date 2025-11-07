/// DRM module is used to handle DRM operations with clock skew correction.
library;

// Import required crypto libraries
import 'dart:convert';

import 'package:crypto/crypto.dart';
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
      final parsed = DateTime.parse(date.replaceAll('GMT', '').trim());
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
    final serverDate = e.headers["Date"];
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
    // Get the current timestamp in Unix format with clock skew correction
    var ticks = getUnixTimestamp();

    // Switch to Windows file time epoch (1601-01-01 00:00:00 UTC)
    ticks += winEpoch;

    // Round down to the nearest 5 minutes (300 seconds)
    ticks -= ticks % 300;

    // Convert the ticks to 100-nanosecond intervals (Windows file time format)
    ticks *= sToNs / 100;

    // Create the string to hash by concatenating the ticks and the trusted client token
    final strToHash = "${ticks.toInt()}${Constants.trustedClientToken}";

    // Compute the SHA256 hash and return the uppercased hex digest
    final bytes = utf8.encode(strToHash);
    final digest = sha256.convert(bytes);
    return digest.toString().toUpperCase();
  }
}
