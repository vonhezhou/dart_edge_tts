import 'package:logging/logging.dart';

const kLogLevel = Level.INFO;

const kUseV2Api = false;

/// Constants for the edge_tts package.
class Constants {
  // Base configuration
  static const String baseUrl =
      "speech.platform.bing.com/consumer/speech/synthesize/readaloud";
  static const String baseUrlV2 =
      "api.msedgeservices.com/tts/cognitiveservices";

  static const String trustedClientToken = "6A5AA1D4EAFF4E9FB37E23D68491D6F4";

  static String wssUrl() => kUseV2Api ? wssUrlV2 : wssUrlV1;
  static String voiceListUrl() => kUseV2Api ? voiceListV2 : voiceListV1;

  // WebSocket URL
  static const String wssUrlV1 =
      "wss://$baseUrl/edge/v1?TrustedClientToken=$trustedClientToken";
  static const String wssUrlV2 =
      "wss://$baseUrlV2/websocket/v1?Ocp-Apim-Subscription-Key=$trustedClientToken";

  // Voice list URL
  static const String voiceListV1 =
      "https://$baseUrl/voices/list?trustedclienttoken=$trustedClientToken";
  static const String voiceListV2 =
      "https://$baseUrlV2/voices/list?Ocp-Apim-Subscription-Key=$trustedClientToken";

  // Browser version information
  static const String chromiumFullVersion = "143.0.3650.75";
  static final String chromiumMajorVersion = chromiumFullVersion.split(".")[0];
  static final String secMsGecVersion = "2-$chromiumFullVersion";

  // Base headers
  static final Map<String, String> baseHeaders = {
    "User-Agent":
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        " (KHTML, like Gecko) Chrome/$chromiumMajorVersion.0.0.0 Safari/537.36"
        " Edg/$chromiumMajorVersion.0.0.0",
    // dart:io transparently decodes gzip; do not advertise Brotli/Zstandard.
    "Accept-Encoding": "gzip",
    "Accept-Language": "en-US,en;q=0.9",
  };

  // WebSocket headers
  static final Map<String, String> wssHeaders = {
    ...{
      "Pragma": "no-cache",
      "Cache-Control": "no-cache",
      "Origin": "chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold",
      "Sec-WebSocket-Version": "13",
    },
    ...baseHeaders,
  };

  // Voice list headers
  static final Map<String, String> voiceHeaders = {
    ...{
      "Authority": "speech.platform.bing.com",
      "Sec-CH-UA":
          '" Not;A Brand";v="99", "Microsoft Edge";v="$chromiumMajorVersion",'
          '"Chromium";v="$chromiumMajorVersion"',
      "Sec-CH-UA-Mobile": "?0",
      "Accept": "*/*",
      "Sec-Fetch-Site": "none",
      "Sec-Fetch-Mode": "cors",
      "Sec-Fetch-Dest": "empty",
    },
    ...baseHeaders,
  };
}
