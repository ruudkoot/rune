# Roadmap: Pure Standard ML RFC 9639 FLAC Audio Library (`lib/flac`), Shared RFC 3533 Ogg (`lib/ogg`), and `lib/compress` CRC Refactors

**Status:** Complete (`M0`–`M10`, 2026-12-16; owner confirmed `D1` 6-host-portable `lib/compress` CRCs (`Crc8`, `Crc16.buypass*`, `Crc32.ogg*`) + shared `lib/ogg` RFC 3533 page/packet & Vorbis Comment library, `D2` full RFC 9639 `4..32`-bit decoder + compression-level `0..8` Levinson-Durbin LPC/stereo/Rice/Rice2 encoder + surgical `updateMetadata` + $O(1)$-memory `FlacStream` with `seekToSample`, `D3` lightweight acyclic `lib/flac` dependencies free of `lib/wav`/`lib/png`/`lib/math`, `D4` `RuneOnly` policy for `lib/ogg`, `lib/flac`, and `examples/flac/*`, and `D5` 3-tier `bin/rune-external flacconf` verified against live Xiph.Org `libFLAC 1.4.3`, `libsndfile 1.2.2`, and `FluidSynth 2.3.4` plus `--flac-test-files DIR` for `ietf-wg-cellar/flac-test-files`).

Mirroring how `lib/wav` + `lib/riff` sit over `lib/audio` (and `lib/png` + `lib/exif` sit over `lib/image`), this roadmap adds **two acyclic pure-SML libraries**—**`lib/ogg`** and **`lib/flac`**—plus 6-host-portable CRC additions in `lib/compress`:

- **Shared CRCs in `lib/compress` (100% 6-host-portable, zero `rune.plan` churn):**
  - `Crc8` (`CRC8`): CRC-8/SMBUS/FLAC (polynomial `0x07` MSB-first, init `0x00`, check `"123456789" = 0xF4`) for FLAC frame headers.
  - `Crc16.buypass*` (`CRC16`): CRC-16/UMTS/BUYPASS/FLAC (polynomial `0x8005` MSB-first, init `0x0000`, check `"123456789" = 0xFEE8`) for FLAC frame footers.
  - `Crc32.ogg*` (`CRC32`): RFC 3533 Ogg CRC-32 (polynomial `0x04C11DB7` MSB-first, init `0x00000000`, no final XOR, check `"123456789" = 0x89A1897F`) for Ogg pages.
- **Shared RFC 3533 Ogg Container & Vorbis Comment Library (`lib/ogg`):**
  - `Ogg` (`OGG`): Ogg page header & segment lacing codec (`OggS`, BOS/EOS/continued flags, 64-bit granule position, 32-bit serial/page sequence, Ogg CRC-32 validation & generation), multi-page packet reassembly & splitting, and the shared Vorbis Comment codec (`Ogg.vorbis_comment`, UTF-8 validated via `lib/unicode`, case-insensitive tag lookup) reusable by `lib/flac` and future `lib/vorbis`/`lib/opus`.
- **RFC 9639 FLAC Codec (`lib/flac`):**
  - `Flac` (`FLAC`): $O(1)$ `inspectHeader`, full RFC 9639 Native FLAC (`fLaC`) & RFC 9639 §10 Ogg FLAC (`.oga`/`.ogg`) decoder and compression-level `0..8` lossless encoder over `lib/audio`, `lib/digest` (`Md5`), `lib/compress`, and `lib/ogg`. Covers all 7 metadata blocks (`STREAMINFO`, `PADDING`, `APPLICATION`, `SEEKTABLE`, `VORBIS_COMMENT`, `CUESHEET`, `PICTURE`), `4..32`-bit PCM (with overflow-safe `IntInf` LPC for `25..32`-bit), `1..8` channels + `WAVEFORMATEXTENSIBLE_CHANNEL_MASK`, all 4 stereo decorrelations (`Independent`, `LeftSide`, `RightSide`, `MidSide`), wasted bits, all 4 subframe types (`CONSTANT`, `VERBATIM`, `FIXED(0..4)`, `LPC(1..32)`), Rice & Rice2 partitions, streaming RFC 1321 MD5 verification, pre-allocation security limits, and surgical `updateMetadata`.
  - `FlacStream` (`FLAC_STREAM`): $O(1)$-memory frame-by-frame streaming reader (`openReader`, `readFrame`, `seekToSample`, `foldFrames`) and writer (`openWriter`, `writeFrames`, `closeWriter` with in-place `STREAMINFO` + MD5 backpatch).

---

## Owner-Confirmed Architectural Decisions (`D1`–`D5`)

- **D1 (`lib/compress` CRCs + shared `lib/ogg`):** Add 6-host-portable `Crc8`, `Crc16.buypass*`, and `Crc32.ogg*` to `lib/compress`, and factor RFC 3533 Ogg page/packet framing + Vorbis Comments into `lib/ogg`.
- **D2 (Full RFC 9639 decoder + level `0..8` LPC encoder + `FlacStream`):** Support `4..32`-bit decoding (including 32-bit overflow-safe LPC), real Levinson-Durbin LPC + stereo decorrelation + Rice/Rice2 encoding (levels `0..8`), surgical `updateMetadata`, and $O(1)$-memory `FlacStream` with `seekToSample`.
- **D3 (Lightweight acyclic dependencies):** `lib/flac` depends only on `binary collections unicode encoding digest compress rational ogg audio` (zero dependency on `lib/wav`, `lib/png`, `lib/jpeg`, or `lib/math`).
- **D4 (Host-portability policy):** Mark `lib/ogg`, `lib/flac`, and `examples/flac/*` as `RuneOnly`, while keeping all `lib/compress` additions 100% 6-host-portable.
- **D5 (`bin/rune-external flacconf` conformance oracles):** Verify against offline RFC 9639 KATs (`--no-oracle`), live Xiph.Org `libFLAC 1.4.3` (native + Ogg FLAC bidirectional), live `libsndfile 1.2.2` (`SF_FORMAT_FLAC`), and live `FluidSynth 2.3.4` (`--require-oracles`), plus `--flac-test-files DIR` for `ietf-wg-cellar/flac-test-files`.

---

## Status & Milestone DAG (`M0`–`M10`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote roadmap to `docs/plans/lib/flac.md` | Owner approval | Done |
| **M1** | **Cross-library refactors:** 6-host-portable `lib/compress` (`Crc8`, `Crc16.buypass*`, `Crc32.ogg*`) + shared **`lib/ogg`** (`Ogg`: RFC 3533 pages/packets + Vorbis Comments) | M0 | Done |
| **M2** | **`lib/flac` bitstream & metadata:** big-endian bit I/O, UTF-8 36-bit numbers, ZigZag/Rice/Rice2, all 7 metadata blocks, $O(1)$ `Flac.inspectHeader` | M1 | Done |
| **M3** | **`lib/flac` RFC 9639 full frame/subframe decoder:** sync, CRC-8/16, all channel modes, wasted bits, `CONSTANT`/`VERBATIM`/`FIXED(0..4)`/`LPC(1..32)` (incl. 32-bit `IntInf`), `4..32`-bit unpacking to `Audio.t`, streaming `Md5`, `limits`, `Strict`/`Lenient` | M2 | Done |
| **M4** | **`lib/flac` lossless encoder (levels `0..8`):** autocorrelation + Levinson-Durbin LPC, apodization, wasted-bit stripping, stereo decorrelation search, Rice/Rice2 partition optimizer, `Md5`, `SEEKTABLE`, `verify` | M3 | Done |
| **M5** | **Ogg FLAC (RFC 9639 §10) & surgical metadata update:** Ogg FLAC decode/encode over `lib/ogg`, `WAVEFORMATEXTENSIBLE_CHANNEL_MASK`, `Flac.updateMetadata` | M1, M4 | Done |
| **M6** | **$O(1)$-memory streaming & seeking (`FlacStream`):** streaming reader, `seekToSample`, `foldFrames`, and streaming writer with in-place `STREAMINFO` + MD5 backpatch | M4, M5 | Done |
| **M7** | **Tests, QuickCheck, Benchmark & 16 MiB Fixed-Heap Bomb Proof:** `tests/lib/compress/`, `tests/lib/ogg/`, `tests/lib/flac/`, and `tests/runner/flac-bomb-bound.sml` (`lib/flac/@bomb-bound`) | M6 | Done |
| **M8** | **Multi-Engine Conformance Runner (`bin/rune-external flacconf`):** offline KATs + live `libFLAC 1.4.3`, `libsndfile 1.2.2`, `FluidSynth 2.3.4`, plus `--flac-test-files DIR` / `--flac-corpus DIR` | M7 | Done |
| **M9** | **5 Standalone Examples (`examples/flac/`, `RuneOnly`):** `wav_flac_roundtrip`, `metadata_cover_art_edit`, `ogg_flac_and_surround`, `stream_and_seek`, `midi_synth_to_flac` | M7 | Done |
| **M10** | **Repo Wiring, `runedoc` & Final Verification:** `Makefile`, `AGENTS.md`, `tests/runner/*`, `docs/lib/{compress,ogg,flac}`, `make docs && make check-docs`, full `bin/rune-test`, and `bin/rune-external flacconf --require-oracles` | M8, M9 | Done |

---

## Library Structure

- **`lib/ogg`** (1 sealed `RuneOnly` demand-loaded module): `Ogg` (`OGG`).
- **`lib/flac`** (2 sealed `RuneOnly` demand-loaded modules): `Flac` (`FLAC`), `FlacStream` (`FLAC_STREAM`).

## Examples (`examples/flac/`, `RuneOnly`)

1. `examples/flac/wav_flac_roundtrip.build` — Lossless WAV <-> FLAC transcoding (`lib/wav` + `lib/flac`), measuring compression ratios across levels `0`, `5`, and `8` with cryptographic MD5 sample verification.
2. `examples/flac/metadata_cover_art_edit.build` — Embed a `lib/png` cover image in a FLAC `PICTURE` block, Vorbis Comments, `CUESHEET`, and `SEEKTABLE`, then surgically update tags via `Flac.updateMetadata` leaving audio frames byte-identical.
3. `examples/flac/ogg_flac_and_surround.build` — Encode and decode 5.1 surround 24-bit audio in both native `.flac` and RFC 9639 §10 Ogg FLAC (`.oga`) over `lib/ogg` with `WAVEFORMATEXTENSIBLE_CHANNEL_MASK`.
4. `examples/flac/stream_and_seek.build` — Stream-encode audio with `FlacStream.openWriter` (`SEEKTABLE` + in-place MD5 backpatching), then sample-accurately `seekToSample` and decode arbitrary ranges in $O(1)$ memory.
5. `examples/flac/midi_synth_to_flac.build` — End-to-end pure-SML pipeline: compose with `lib/midi`, synthesize into `lib/audio`, encode lossless 24-bit FLAC with Vorbis Comments, and verify MD5.
