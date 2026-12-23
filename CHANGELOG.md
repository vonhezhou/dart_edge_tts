## Unreleased

- Reuse one idle WebSocket per client for up to five seconds across sequential
  utterances. Set `TtsClientOptions.connectionIdleTimeout` to zero to opt out.
- Recover from reasonless WebSocket 1002 closures after a service response or
  on a reused socket before the first audio packet. Back off on repeated
  closures and discard boundaries from failed attempts.

## 1.0.0

- Initial version.
