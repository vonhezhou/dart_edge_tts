import 'package:logging/logging.dart';

const kLogLevel = Level.INFO;

/// Constants for the edge_tts package.
class Constants {
  // Base configuration
  static const String baseUrl = "api.msedgeservices.com/tts/cognitiveservices";
  static const String trustedClientToken = "6A5AA1D4EAFF4E9FB37E23D68491D6F4";

  // WebSocket URL
  static const String wssUrl =
      "wss://$baseUrl/websocket/v1?Ocp-Apim-Subscription-Key=$trustedClientToken";

  // Voice list URL
  static const String voiceList =
      "https://$baseUrl/voices/list?Ocp-Apim-Subscription-Key=$trustedClientToken";

  // Browser version information
  static const String chromiumFullVersion = "140.0.3485.14";
  static final String chromiumMajorVersion = chromiumFullVersion.split(".")[0];
  static final String secMsGecVersion = "1-$chromiumFullVersion";

  // Base headers
  static final Map<String, String> baseHeaders = {
    "User-Agent":
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        " (KHTML, like Gecko) Chrome/$chromiumMajorVersion.0.0.0 Safari/537.36"
        " Edg/$chromiumMajorVersion.0.0.0",
    "Accept-Encoding": "gzip, deflate, br",
    "Accept-Language": "en-US,en;q=0.9",
  };

  // WebSocket headers
  static final Map<String, String> wssHeaders = {
    ...{
      "Pragma": "no-cache",
      "Cache-Control": "no-cache",
      "Origin": "chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold",
      "Sec-WebSocket-Protocol": "synthesize",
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
