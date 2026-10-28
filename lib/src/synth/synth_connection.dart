import 'package:dart_edge_tts/src/synth/synth_api.dart';

/// Transport boundary used by the synthesis lifecycle and in-memory tests.
abstract class SynthConnection with SynthApi {
  Future<void> connect();
  Future<void> disconnect();
  Stream<dynamic> get messageStream;
  bool get isConnected;
  int? get closeCode;
  String? get closeReason;
}
