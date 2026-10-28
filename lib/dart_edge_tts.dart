/// Edge TTS voice discovery, synthesis and continuous-input sessions.
library;

export 'exceptions.dart' show EdgeTTSException, EdgeTtsErrorCode;
export 'src/edge_tts.dart' show EdgeTts;
export 'src/models/voice.dart' show Voice, VoiceTag;
export 'src/session/tts_models.dart';
export 'src/session/tts_session.dart' show TtsSession;
export 'src/version.dart';
