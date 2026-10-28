// Run explicitly: dart run tool/verify_live.dart [output-directory]
// Requires network access, ffprobe and ffmpeg. Not part of offline unit tests.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dart_edge_tts/dart_edge_tts.dart';

const sampleText = '你好，这是语音合成验收测试。今天我们验证声音列表和音频数据是否正常。';

class Capture implements SynthCallback {
  final audio = BytesBuilder();
  final metadata = <TtsMetaData>[];
  final errors = <Object>[];
  bool done = false;

  @override
  void onStart(String utteranceId) {}
  @override
  void onAudioData(List<int> buffer, String utteranceId) => audio.add(buffer);
  @override
  void onRageStart(TtsMetaData metaData, String utteranceId) =>
      metadata.add(metaData);
  @override
  void onError(Object error, String utteranceId) => errors.add(error);
  @override
  void onDone(String utteranceId) => done = true;
}

Future<void> main(List<String> args) async {
  final directory = Directory(args.isEmpty ? 'build/acceptance' : args.first);
  await directory.create(recursive: true);
  final client = EdgeTts();
  try {
    final voices = await client.getVoices().timeout(
      const Duration(seconds: 30),
    );
    if (voices.isEmpty) throw StateError('Empty voice list');
    await File(
      '${directory.path}/voices.json',
    ).writeAsString(jsonEncode(voices));
    final voice = voices.firstWhere(
      (v) => v.shortName == 'zh-CN-XiaoxiaoNeural',
    );
    final capture = Capture();
    final stream = client.synthText(
      request: SynthRequest(
        utteranceId: 'acceptance',
        text: sampleText,
        voice: voice.name,
      ),
      callback: capture,
    );
    try {
      await stream.synth().timeout(const Duration(seconds: 90));
    } finally {
      await stream.stop();
    }
    if (capture.errors.isNotEmpty) {
      throw StateError('Synthesis failed: ${capture.errors}');
    }
    final bytes = capture.audio.takeBytes();
    if (!capture.done || bytes.isEmpty) throw StateError('No completed audio');
    final audioPath = '${directory.path}/dart.mp3';
    await File(audioPath).writeAsBytes(bytes);
    final probe = await Process.run('ffprobe', [
      '-v',
      'error',
      '-show_streams',
      '-show_format',
      '-of',
      'json',
      audioPath,
    ]);
    if (probe.exitCode != 0) throw StateError('ffprobe: ${probe.stderr}');
    final info = jsonDecode(probe.stdout as String) as Map<String, dynamic>;
    final audio = (info['streams'] as List).single as Map<String, dynamic>;
    final duration = double.parse(info['format']['duration'] as String);
    if (audio['codec_name'] != 'mp3' ||
        audio['sample_rate'] != '24000' ||
        audio['channels'] != 1 ||
        duration <= 0) {
      throw StateError('Unexpected audio format: $info');
    }
    // Decode the entire stream; fail on corrupt frames rather than checking only a header.
    final decoded = await Process.run('ffmpeg', [
      '-v',
      'error',
      '-xerror',
      '-i',
      audioPath,
      '-f',
      's16le',
      '-acodec',
      'pcm_s16le',
      '-ac',
      '1',
      '-ar',
      '24000',
      'pipe:1',
    ], stdoutEncoding: null);
    if (decoded.exitCode != 0 || (decoded.stderr as String).isNotEmpty) {
      throw StateError('MP3 decode failed: ${decoded.stderr}');
    }
    final pcm = ByteData.sublistView(decoded.stdout as Uint8List);
    final samples = pcm.lengthInBytes ~/ 2;
    if (samples == 0) throw StateError('Empty PCM');
    var energy = 0.0;
    var peak = 0;
    for (var i = 0; i < samples; i++) {
      final value = pcm.getInt16(i * 2, Endian.little);
      peak = max(peak, value.abs());
      energy += value * value;
    }
    final rms = sqrt(energy / samples);
    if (peak < 100 || rms < 10) {
      throw StateError('Silent audio: peak=$peak rms=$rms');
    }
    final spoken = capture.metadata.map((m) => m.text).join();
    if (spoken != sampleText ||
        capture.metadata.any((m) => m.durationUs <= 0)) {
      throw StateError('Speech metadata does not match input: $spoken');
    }
    final report = {
      'verifiedAt': DateTime.now().toUtc().toIso8601String(),
      'voiceCount': voices.length,
      'voice': voice.shortName,
      'text': sampleText,
      'bytes': bytes.length,
      'codec': audio['codec_name'],
      'sampleRate': audio['sample_rate'],
      'channels': audio['channels'],
      'durationSeconds': duration,
      'decodedSamples': samples,
      'pcmPeak': peak,
      'pcmRms': rms,
      'metadataText': spoken,
      'fullDecodePassed': true,
    };
    final json = const JsonEncoder.withIndent('  ').convert(report);
    await File('${directory.path}/report.json').writeAsString(json);
    print(json);
  } finally {
    await client.stopAll();
    await client.dispose();
  }
}
