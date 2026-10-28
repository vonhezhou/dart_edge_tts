import 'dart:async';
import 'dart:convert';
import 'package:dart_edge_tts/src/synth/synth_connection.dart';
import 'package:dart_edge_tts/src/models/voice.dart';
import 'package:dart_edge_tts/src/session/tts_models.dart';

class FakeConnection extends SynthConnection {
  StreamController<dynamic>? controller;
  void Function(FakeConnection)? onRequest;
  Future<void> Function()? beforeConnect;
  Future<void> Function()? beforeDisconnect;
  int attempts = 0;
  Voice? voice;
  TtsOptions? options;
  @override
  void sendText({
    required String escapedText,
    required Voice voice,
    required TtsOptions options,
  }) {
    this.voice = voice;
    this.options = options;
    super.sendText(escapedText: escapedText, voice: voice, options: options);
  }

  @override
  bool isConnected = false;
  @override
  int? closeCode = 1006;
  @override
  String? closeReason;
  @override
  Stream<dynamic> get messageStream => controller!.stream;
  @override
  Future<void> connect() async {
    attempts++;
    await beforeConnect?.call();
    controller = StreamController<dynamic>.broadcast();
    isConnected = true;
  }

  @override
  Future<void> disconnect() async {
    final wasConnected = isConnected;
    isConnected = false;
    if (wasConnected) await beforeDisconnect?.call();
    await controller?.close();
  }

  @override
  void sendMessage(String message) {
    if (message.contains('Path:ssml')) onRequest?.call(this);
  }

  void finish({bool audio = true}) {
    if (audio) {
      final header = ascii.encode('Path:audio\r\nContent-Type:audio/mpeg\r\n');
      controller!.add([
        header.length >> 8,
        header.length & 255,
        ...header,
        1,
        2,
        3,
      ]);
    }
    controller!.add('Path:turn.end\r\n\r\n');
  }
}
