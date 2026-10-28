<!-- 
This README describes the package. If you publish this package to pub.dev,
this README's contents appear on the landing page for your package.

For information about how to write a good package README, see the guide for
[writing package pages](https://dart.dev/tools/pub/writing-package-pages). 

For general information about developing packages, see the Dart guide for
[creating packages](https://dart.dev/guides/libraries/create-packages)
and the Flutter guide for
[developing packages and plugins](https://flutter.dev/to/develop-packages). 
-->

**Service verified working on 2026-10-28.** This port now uses the v2
`Sec-MS-GEC` authentication implemented by Python
[edge-tts](https://github.com/rany2/edge-tts/tree/bd44c1d1aaebdc1db7f47456ee12431b42ec7cac).
The earlier warning about the December 2025 service breakage is superseded by
this verified implementation.

A Dart port of [edge-tts](https://github.com/rany2/edge-tts) that allows you to use Microsoft Edge's online text-to-speech service from your Dart/Flutter applications.

**This package is for non-commercial use only.** It uses Microsoft's TTS service that was designed to provide the "Read Aloud" functionality for Microsoft Edge browser. Using this service in commercial applications may violate Microsoft's terms of service. Please consider this restriction before using this package in any commercial project

## Features

- Text-to-speech using Microsoft Edge's TTS engine.

## Usage

```dart
import 'dart:io';
import 'package:dart_edge_tts/dart_edge_tts.dart';

Future<void> main() async {
  final client = EdgeTts();
  final voices = await client.getVoices();
  final voice = voices.firstWhere((v) => v.shortName == 'zh-CN-XiaoxiaoNeural');
  final callback = FileSynthCallback(audio: File('hello.mp3').openWrite());
  try {
    await client.synthText(
      request: SynthRequest(
        utteranceId: 'hello', text: '你好，世界。', voice: voice.name,
      ),
      callback: callback,
    ).synth();
  } finally {
    await callback.close();
    await client.stopAll();
    await client.dispose();
  }
}
```

`SynthCallback.onError` reports synthesis errors. Applications that need to fail
on errors should capture that callback; `synth()` itself reports them through
the callback rather than throwing them to its caller.

## Project structure

- `lib/src/network/request_auth.dart`: shared authentication and one-time clock
  skew retry for HTTP requests and WebSocket handshakes.
- `lib/src/voice/voice_api.dart`: voice metadata requests and decoding.
  `EdgeTts` owns the cache and merges concurrent refresh requests.
- `lib/src/synth/synth_connection.dart`: transport boundary;
  `SynthClient` implements the WebSocket connection and `SynthStream` manages
  text chunks, retries, cancellation, and callbacks.
- `lib/src/synth/message_parser.dart`: protocol parsing and metadata timing.
- `lib/src/utils/gec_v2.dart`: upstream-compatible authentication algorithm.

Existing `EdgeTts`, `SynthRequest`, and callback usage remains supported. A
caller can optionally supply `EdgeTts(httpClient: client)` to configure or test
voice-list requests; the caller retains ownership of that client. The original
`src/vocie/voice_api.dart` path remains as a compatibility export.

Completion and cancellation deliver `onDone` at most once. Failures deliver
`onError` once and unregister the stream. Transient failures are retried per
text chunk, but a chunk is never replayed after audio has been delivered.
`SynthRequest.copyWith` preserves retry settings unless explicitly overridden.

## Verification

Offline regression tests:

```sh
dart test
dart analyze
```

Explicit live acceptance test (requires network access, `ffprobe`, and `ffmpeg`):

```sh
dart run tool/verify_live.dart
```

This fetches and saves the voice list, selects `zh-CN-XiaoxiaoNeural`, synthesizes
Chinese text, and writes `build/acceptance/dart.mp3` and `report.json`. It fails
if synthesis reports errors, no audio is received, MP3 decoding fails, PCM is
silent, or the speech boundary text differs from the input.

On 2026-10-28, both upstream Python 7.3.1 (commit
`bd44c1d1aaebdc1db7f47456ee12431b42ec7cac`) and this Dart port returned **322
voices** and produced a **48,240-byte, 8.04-second MP3 at 24 kHz, mono** for:

> 你好，这是语音合成验收测试。今天我们验证声音列表和音频数据是否正常。

The entire Dart MP3 decoded successfully to 192,960 PCM samples, with peak
21,429 and RMS approximately 3,650 (signed 16-bit scale). The returned boundary
text matched the input. These checks establish valid, non-silent audio and
matching service metadata; they do not perform independent speech recognition.
The service may change, so use the live acceptance test to verify availability
in your own environment.

## Upstream attribution

The v2 authentication implementation is adapted from `rany2/edge-tts` under
LGPL-3.0. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md),
[LICENSE.edge-tts](LICENSE.edge-tts), and [gpl-3.0.txt](gpl-3.0.txt).
