// From repository root:
//   dart run example/audiobook.dart --demo --no-play
//   dart run example/audiobook.dart                 # interactive playback
// Uses afplay on macOS, ffplay elsewhere; override with --player=ffplay.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_edge_tts/dart_edge_tts.dart';

import 'audiobook_player.dart';

Future<void> main(List<String> args) async {
  final tts = EdgeTts();
  final player = AudiobookPlayer(
    output: Directory('build/audiobook'),
    noPlay: args.contains('--no-play'),
    executable: args
        .where((arg) => arg.startsWith('--player='))
        .firstOrNull
        ?.substring(9),
  );
  var nextId = 0;
  try {
    final voice = (await tts.listVoices()).firstWhere(
      (v) => v.shortName == 'zh-CN-XiaoxiaoNeural',
    );
    // Example custom policy: after audio has started, prefer finishing the
    // current synthesis. Per-add interruptionPolicy overrides this decision.
    final session = tts.createSession(
      voice: voice,
      maxPendingUtterances: 4,
      interruptionStrategy: (context) => context.audioStarted
          ? TtsInterruptionPolicy.finishCurrent
          : TtsInterruptionPolicy.immediate,
    );
    player.attach(session);

    Future<void> submit(String text, {TtsInterruptionPolicy? reset}) async {
      if (reset != null) player.prepareReset(reset);
      await session.add(
        TtsUtterance(id: 'paragraph-${++nextId}', text: text),
        queueMode: reset == null ? TtsQueueMode.add : TtsQueueMode.flush,
        interruptionPolicy: reset,
      );
    }

    if (args.contains('--demo')) {
      await submit('这是听书示例的第一页。后面的文字可以在等待网络或翻页之后再输入。');
      await submit('这段排队的旧文字会在跳页时取消。');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await submit(
        '已经跳到了新的一页。这段文字会继续合成。',
        reset: TtsInterruptionPolicy.immediate,
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await submit(
        '现在演示平滑跳页。当前段落完成后，继续阅读这里。',
        reset: TtsInterruptionPolicy.finishCurrent,
      );
    } else {
      print('输入正文可追加；jump 正文立即跳页；smooth 正文等当前段落完成；quit 结束输入。');
      await for (final line
          in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
        final text = line.trim();
        if (text == 'quit') break;
        if (text.isEmpty) continue;
        if (text.startsWith('jump ')) {
          await submit(
            text.substring(5),
            reset: TtsInterruptionPolicy.immediate,
          );
        } else if (text.startsWith('smooth ')) {
          await submit(
            text.substring(7),
            reset: TtsInterruptionPolicy.finishCurrent,
          );
        } else {
          await submit(text);
        }
      }
    }
    session.finishInput();
    // Synthesis completion and playback completion are separate futures.
    await session.done;
    await player.done;
  } finally {
    await player.close();
    await tts.close();
  }
}
