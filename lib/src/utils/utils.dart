import 'dart:math';

import 'package:dart_edge_tts/src/constants.dart';
import 'package:dart_edge_tts/src/synth/synth_callback.dart';
import 'package:dart_edge_tts/src/utils/chunk_split.dart';
import 'package:dart_edge_tts/src/utils/xml_escape.dart';
import 'package:uuid/uuid.dart';

int intFromBytesBigEnd(List<int> msg) {
  if (msg.length != 2) throw RangeError('need only 2 bytes');
  return (msg[0] << 8) | msg[1];
}

/// Remove incompatible characters from text
/// The service does not support a couple character ranges.
/// Most important being the vertical tab character which is
/// commonly present in OCR-ed PDFs. Not doing this will
/// result in an error from the service.
///
/// Args:
///   [text] The string to be cleaned.
///
/// Returns:
///    str: The cleaned string
String removeIncompatibleCharacters(String text) {
  final chars = text.split('');

  for (var i = 0; i < chars.length; i++) {
    final code = chars[i].codeUnitAt(0);
    if ((code >= 0 && code <= 8) ||
        (code >= 11 && code <= 12) ||
        (code >= 14 && code <= 31)) {
      chars[i] = ' ';
    }
  }

  return chars.join('');
}

List<String> splitText(String text) {
  if (text.isEmpty) {
    return [];
  }

  const kChunkSize = 4096;

  return ttsSplitText(
    XmlEscape.escape(removeIncompatibleCharacters(text)),
    kChunkSize,
  );
}

/// Generate connection ID
String uuidV4Str() {
  return Uuid().v4().replaceAll('-', '');
}

/// Generate JavaScript-style date string
String jsStyleDateString({DateTime? date}) {
  final now = (date ?? DateTime.now()).toUtc();
  final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  return '${days[now.weekday - 1]} ${months[now.month - 1]} ${now.day.toString().padLeft(2, '0')} ${now.year} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')} GMT+0000 (Coordinated Universal Time)';
}

TtsBoundaryType? ttsBoundaryTypeFromStr(String str) {
  for (final type in TtsBoundaryType.values) {
    if (type.name.toLowerCase() == str.toLowerCase()) {
      return type;
    }
  }

  return null;
}

String _muid(int len) {
  var r = Random.secure();
  const kCharsToUse = '0123456789ABCDEF';
  return List.generate(
    len,
    (index) => kCharsToUse[r.nextInt(kCharsToUse.length)],
  ).join();
}

/// Returns a copy of the given headers with the MUID header added.
///
///  [headers] The original headers.
///  return The headers with the MUID header added.
Map<String, String> headersWithMuid(Map<String, String> headers) {
  if (kUseV2Api) {
    return headers;
  }

  final combinedHeaders = <String, String>{};
  for (final entry in headers.entries) {
    combinedHeaders[entry.key] = entry.value;
  }

  combinedHeaders["Cookie"] = "muid=${_muid(32)};";
  return combinedHeaders;
}
