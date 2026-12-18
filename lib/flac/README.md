# RFC 9639 Free Lossless Audio Codec (FLAC & Ogg FLAC)

<!-- Area: Audio and MIDI -->

Pure Standard ML '97 implementation of **IETF RFC 9639 (FLAC)** supporting both
Native FLAC (`.flac`, `fLaC`) and RFC 9639 section 10 Ogg FLAC (`.oga`/`.ogg`)
over `lib/audio`, `lib/ogg`, `lib/compress`, and `lib/digest`.

Supports `4..32`-bit signed PCM (including 32-bit FLAC 1.4 with overflow-safe
`IntInf` LPC prediction), `1..8` channels plus `WAVEFORMATEXTENSIBLE_CHANNEL_MASK`,
all 4 stereo decorrelation modes (`Independent`, `LeftSide`, `RightSide`,
`MidSide`), wasted bits, all 4 subframe types (`CONSTANT`, `VERBATIM`,
`FIXED 0..4`, `LPC 1..32`), Rice & Rice2 partitions, all 7 metadata blocks
(`STREAMINFO`, `PADDING`, `APPLICATION`, `SEEKTABLE`, `VORBIS_COMMENT`,
`CUESHEET`, `PICTURE`), compression levels `0..8` with Levinson-Durbin LPC
analysis, streaming RFC 1321 MD5 verification, surgical `Flac.updateMetadata`,
and $O(1)$-memory streaming and seeking (`FlacStream`).

## Modules

- `Flac` (`FLAC`) — $O(1)$ header inspector, strict/lenient Native & Ogg FLAC decoder, compression-level `0..8` lossless encoder, full metadata codec, and surgical metadata updater.
- `FlacStream` (`FLAC_STREAM`) — $O(1)$-memory frame-by-frame streaming reader with `SEEKTABLE` sample-accurate seeking and streaming writer with in-place `STREAMINFO` + MD5 backpatching.
