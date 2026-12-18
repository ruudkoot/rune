# RIFF, RIFX, and RF64 Container Framing

<!-- Area: Audio and MIDI -->

Pure Standard ML '97 container codec for Microsoft **RIFF** (little-endian),
**RIFX** (big-endian), and EBU Tech 3306 **RF64 / BW64** (`ds64` 64-bit size
table) chunked binary containers, recursive `LIST` sub-chunks, and `LIST/INFO`
metadata decoded via `lib/encoding`. Shared by `lib/wav` (`WAVE`) and `lib/midi`
(`RMID`).

## Modules

- `Riff` (`RIFF`) — $O(1)$ header inspector, zero-copy chunk scanner, strict/lenient RIFF/RIFX/RF64 parser and encoder, `ds64` codec, `LIST/INFO` metadata codec, and lossless surgical chunk helpers.
