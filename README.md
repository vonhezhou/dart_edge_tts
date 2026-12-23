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

Fetch a `Voice` object, then supply your own utterance ID:

```dart
import 'package:dart_edge_tts/dart_edge_tts.dart';

Future<void> main() async {
  final tts = EdgeTts();
  try {
    final voice = (await tts.listVoices()).firstWhere(
      (voice) => voice.shortName == 'zh-CN-XiaoxiaoNeural',
    );
    final utterance = TtsUtterance(id: 'page-1', text: '你好，世界。');
    final audio = await tts.synthesize(utterance, voice: voice);
    print('${audio.utteranceId}: ${audio.bytes.length} bytes');

    await tts.save(utterance, voice: voice,
      audioPath: 'hello.mp3', subtitlesPath: 'hello.srt');
  } finally {
    await tts.close();
  }
}
```

`listVoices()` returns an immutable cached snapshot. `refresh: true` refreshes
it; concurrent fetches share one request. Synthesis takes a `Voice` whose stable
name exists in this client's fetched catalog, including objects retained across
catalog refreshes. It does not accept an arbitrary voice-name string.

`TtsOptions(rate: 1.2, volume: 0.8, pitch: 1.0)` configures an utterance or
session. Values are validated: rate 0.5–2.0, volume 0–1.0, pitch 0.5–1.5.
`TtsClientOptions` on `EdgeTts` configures connection timeouts and retries.
Keep the same client for consecutive requests. After a successful `turn.end`,
the client keeps at most one idle WebSocket for 5 seconds. Requests with the
same boundary type can reuse it across sessions, including calls to `stream()`
and `synthesize()`. Concurrent requests use separate connections. Each utterance
starts a new subtitle timeline. Cancellation or failure discards the active
connection. Set `connectionIdleTimeout: Duration.zero` to disable reuse.
Call `await tts.close()` to release both active and idle connections.
An optional `httpClient` configures voice-list requests and remains caller-owned.

### Continuous input and page changes

```dart
final session = tts.createSession(
  voice: voice,
  maxPendingUtterances: 8,
  interruptionStrategy: (context) => context.audioStarted
      ? TtsInterruptionPolicy.finishCurrent
      : TtsInterruptionPolicy.immediate,
);

final output = session.events.listen((event) {
  switch (event) {
    case TtsAudioChunk(:final utteranceId, :final bytes):
      // Feed audio to your player, associating it with utteranceId.
    case TtsBoundary(:final utteranceId, :final range):
      // Look up your own original text and use substring(range.start, range.end).
    case TtsQueueFlushed(:final policy, :final retainedUtteranceId):
      // Reset the player's buffered playlist too; see example/audiobook.dart.
    default:
      break;
  }
}, onError: (Object error) {
  // TtsSynthesisException carries utteranceId and the underlying cause.
});

await session.add(TtsUtterance(id: 'p1', text: '第一段。'));
// Input can arrive after an arbitrary wait; an empty queue stays open.
await session.add(TtsUtterance(id: 'p2', text: '第二段。'));

// Page jump: clear pending text and immediately stop current synthesis.
await session.add(TtsUtterance(id: 'p100', text: '跳页后的正文。'),
  queueMode: TtsQueueMode.flush,
  interruptionPolicy: TtsInterruptionPolicy.immediate);

// Clear pending text, but finish the current synthesis before the new page.
await session.add(TtsUtterance(id: 'p200', text: '另一页正文。'),
  queueMode: TtsQueueMode.flush,
  interruptionPolicy: TtsInterruptionPolicy.finishCurrent);

session.finishInput();
await session.done;
```

- `add()` completes when the input is accepted, not when synthesis or playback
  completes. Await each add to apply queue backpressure. The capacity counts
  pending utterances, excluding the active one. Waiting producers retain their
  own input until admission; do not fire an entire book's adds without awaiting.
- `queueMode.add` preserves order. `queueMode.flush` cancels pending utterances
  and applies the per-add interruption policy, or the custom session strategy,
  or `immediate` by default, in that priority order.
- `finishCurrent` finishes the active **utterance**, including all its internal
  text chunks. It does not wait for playback. `TtsQueueFlushed` identifies the
  active synthesis that is retained; a player may also finish its currently
  playing item before advancing to retained/new audio.
- Pending utterances receive `TtsUtteranceCancelled`. Adds still waiting for
  capacity when a flush arrives fail with `TtsQueueClearedException` and are not
  silently appended after the jump. IDs must be unique for the entire session,
  including cancelled and superseded input.
- `finishInput()` rejects further adds, drains accepted work and closes events.
  `cancel()` discards queued work and stops the active synthesis. Cancelling the
  event subscription cancels the session. A paused subscription pauses transport
  delivery and prevents starting additional utterances.
- Before the first audio bytes of each internal text chunk, a WebSocket
  close with code 1002 and no reason can trigger a reconnect if the service
  already sent a turn start, response or metadata, or if the socket was reused.
  Dart can report a connection reset this way. The SDK shares the
  `TtsClientOptions.maxRetries` budget (default 3) across retryable errors.
  For retryable WebSocket closures after a service response, the delay grows
  from `retryDelay` to twice and then four times that value (default 100, 200
  and 400 ms). Set `maxRetries` to zero to disable synthesis retries.
  A 1002 with a reason or a chunk that has already emitted audio is never
  retried.
  Boundaries received before audio are held until the first audio packet,
  so failed attempts cannot duplicate subtitles.
- Synthesis failures stop the session. Both the stream error and `done` carry
  `TtsSynthesisException` with the failing utterance ID. Handle either API (or
  both); the unused `done` error does not become an uncaught asynchronous error.
- `cancel()` and `done` wait for active transport cleanup. `done` means audio
  production stopped, not that playback finished. `close()`
  cancels all client sessions and permanently closes the client.

Events carry the caller's utterance ID and do not echo the input text. Boundary
ranges use UTF-16 indices into the original text, and timestamps are `Duration`
values relative to the utterance. XML escaping and internal text chunks are
handled internally. `TtsAudio` contains MP3 bytes and boundary metadata.
`stream(utterance, voice: voice)` exposes the same events for one utterance.

`save()` streams to temporary files and then publishes successful output. It
cleans its temporary files on failure and preserves existing output if synthesis
fails. Audio/subtitle publication is sequential, not a two-file transaction.

### Runnable audiobook example

```sh
# Network synthesis, delayed input and both reset policies; no audible playback.
dart run example/audiobook.dart --demo --no-play

# Interactive playback: append text, jump TEXT, smooth TEXT, quit.
dart run example/audiobook.dart
```

The example uses `afplay` on macOS and `ffplay` elsewhere (`--player=ffplay`
overrides it). It streams audio to per-utterance MP3 files under
`build/audiobook`, bounds the completed playback queue, and resets stale playback
buffers on page changes. Smooth reset lets the playing item finish and retains
active synthesis; immediate reset stops the player. It also signals the player
before a flush so a paused event subscription cannot delay an immediate reset.

This CLI reference plays completed utterances as playlist items; transitions may
have gaps. For continuous low-latency playback, feed `TtsAudioChunk.bytes` into
your platform's streaming decoder and implement buffer flush/fade in that
player. Finishing an utterance avoids cutting it off; sample-level fades and
crossfades belong to the audio player.

### Public API and structure

The public entry point exports `EdgeTts`, `Voice`, session models/events,
`TtsSession`, public synthesis errors and the package version. The client exposes
`listVoices`, `synthesize`, `save`, `stream`, `createSession` and `close`.
All synthesis failures use Future/Stream errors. Voice cache, transport,
protocol metadata, task execution and subtitle composition are internal.

- `lib/src/session/tts_session.dart`: public session contract.
- `lib/src/session/synthesis_session.dart`: scheduling, reset policy and lifecycle.
- `lib/src/session/utterance_queue.dart`: bounded admission, unique IDs and flush
  invalidation of waiting producers.
- `lib/src/session/utterance_events.dart`: per-utterance boundary mapping and
  filtering of cancelled output.
- `lib/src/session/tts_file_writer.dart`: incremental file output and cleanup.
- `lib/src/network/request_auth.dart`: shared authentication and clock-skew retry.
- `lib/src/voice/voice_api.dart`: voice-list requests and decoding.
- `lib/src/voice/voice_catalog.dart`: immutable snapshots, stable identity and
  concurrent refresh coalescing, including empty-list caching.
- `lib/src/synth/`: connection transport, synthesis lifecycle and protocol parsing.
- `lib/src/utils/gec_v2.dart`: upstream-compatible authentication algorithm.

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
