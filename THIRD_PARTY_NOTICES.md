The v2 authentication implementation in `lib/src/utils/gec_v2.dart` is a Dart
adaptation of `src/edge_tts/drm.py` from rany2/edge-tts:

- Source: https://github.com/rany2/edge-tts/blob/bd44c1d1aaebdc1db7f47456ee12431b42ec7cac/src/edge_tts/drm.py
- Copyright (c) 2025- rany <rany@riseup.net>
- License: GNU Lesser General Public License, version 3 (LGPL-3.0)
- Changes: Dart implementation using explicit 32-bit rotations, byte access,
  modular arithmetic, and a conventional SHA-256 round loop in place of the
  Python implementation's unrolled loop. The modified SHA-256 and CS64
  constants and algorithm are preserved.

The upstream license notice and LGPL text are provided in `LICENSE.edge-tts`.
The accompanying GNU GPL version 3 text is provided in `gpl-3.0.txt`.
