# Roadmap: Pure Standard ML Audio Container (`lib/audio`), Shared RIFF/RF64 (`lib/riff`), and WAVE Codec (`lib/wav`)

**Status:** Complete (`M0`–`M12`, 2026-12-16; owner confirmed `D1` shared `lib/riff` + `lib/midi` (`MidiRiff`) delegation + 6-host-portable `lib/binary` additions, `D2` `lib/audio` with `Audio`, `AudioConvert` + TPDF/noise-shaped dithering + ITU-R BS.775 remixing, and `AudioResample` Kaiser-windowed sinc while keeping `lib/audio` free of `lib/math`/graphics + adding `Special.besselI0` to `lib/math`, `D3` full `lib/wav` covering RIFF `WAVE` + `WAVEFORMATEXTENSIBLE` + EBU Tech 3306 `RF64` + PCM/IEEE Float/G.711 A-Law & u-Law/IMA ADPCM/MS ADPCM + BWF `bext`/`LIST/INFO`/`cue`/`smpl`/`inst`/`PEAK` + surgical `updateMetadata` + $O(1)$ `WavStream`, `D4` `RuneOnly` policy for `lib/riff`, `lib/audio`, `lib/wav`, and `examples/audio/*`, and `D5` 3-tier `bin/rune-external wavconf` verified against live `libsndfile 1.2.2`, `scipy.io.wavfile 1.11.4`, Python `wave`/`audioop`, `FluidSynth 2.3.4`, and `libsamplerate 0.2.2` plus `--mcgill-dir` and `--wav-corpus` hooks).

Mirroring Rune's raster image stack (`docs/plans/lib/image.md`: shared `lib/exif`, unboxed strided `lib/image`, and format codecs `lib/png`/`lib/jpeg`/`lib/tiff`), this roadmap adds three strictly acyclic pure-SML audio libraries—**`lib/riff`**, **`lib/audio`**, and **`lib/wav`**—along with targeted cross-library refactors in `lib/binary`, `lib/math`, and `lib/midi`:

- **Shared RIFF / RIFX / RF64 Container (`lib/riff`):** Little-endian `RIFF`, big-endian `RIFX`, and EBU Tech 3306 64-bit `RF64`/`BW64` (`ds64` chunk size table + `JUNK`-to-`ds64` header reservation), bomb-bounded strict and lenient chunk walking, 2-byte word-alignment pad-byte handling, `LIST/INFO` metadata decoded via `lib/encoding`, and lossless surgical chunk editing. Shared identically by `lib/wav` (`WAVE`) and `lib/midi` (`MidiRiff` `RMID`).
- **In-Memory Audio Container, Conversion & Resampling (`lib/audio`):** Exact audio counterpart to `lib/image`: immutable unboxed strided `Word8Vector.vector` audio clips (`Audio.t`) with $O(1)$ zero-copy `sliceFrames` (interleaved) and `extractChannel` (planar); orthogonal `sample_format` (`U8`, `S8`, `S16`, `S24`, `S24In32`, `S32`, `F32`, `F64`), `packing` (`Interleaved | Planar`), and `channel_layout` (`Mono`, `Stereo`, `Quad`, `Surround51`, `Surround51Side`, `Surround71`, `CustomSpeakers` covering all 18 Microsoft `WAVEFORMATEXTENSIBLE` speaker positions, and `Discrete of int` for `1..65535` arbitrary channels); exact `Rational.t` durations via `lib/rational`; scoped mutable `Audio.Buffer`; peak/RMS/dBFS/SNR/PSNR metrics; all 64 format conversions with deterministic `Truncate`/`RoundNearest`/`Rpdf`/`Tpdf`/`TpdfHighPass` dithering via `lib/random` and ITU-R BS.775 downmix/upmix/matrix remixing (`AudioConvert`); and `ZeroOrderHold`/`Linear`/`CubicHermite`/polyphase `KaiserSinc` sample-rate conversion (`AudioResample`).
- **WAVE / WAVEFORMATEXTENSIBLE / RF64 / BWF Codec (`lib/wav`):** Exact audio counterpart to `lib/png`: $O(1)$ `Wav.inspectHeader`, full reader & writer for RIFF `WAVE`, `WAVEFORMATEXTENSIBLE` (incl. arbitrary `wValidBitsPerSample` such as 12-bit-in-16 and 20-bit-in-24), and EBU Tech 3306 `RF64`; linear PCM (`U8`/`S16`/`S24`/`S32`), IEEE Float (`F32`/`F64`), bit-accurate ITU-T G.711 A-Law & u-Law, IMA/DVI ADPCM (mono & multi-channel), and Microsoft ADPCM (mono & stereo) with mandatory `fact` chunk validation/emission; full metadata (`LIST/INFO`, EBU Tech 3285 BWF `bext` v0/v1/v2 with 64-bit `TimeReference`, UMID & R128 loudness, `cue `+`LIST/adtl` markers/regions, `smpl`/`inst` MIDI sampler/loop chunks, `PEAK`, `iXML`/`aXML`/`_PMX`/`id3 `, and preserved `rawChunks`); surgical `Wav.updateMetadata` leaving `data` untouched byte-for-byte; and $O(1)$-memory block-streaming `WavStream` with automatic `JUNK`→`ds64` RF64 promotion.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D5`)

- **D1 (Shared `lib/riff` + `lib/midi` delegation + `lib/binary` additions):** Factor RIFF/RIFX/RF64/`ds64`/`LIST/INFO` into `lib/riff` (mirroring `lib/exif`) and delegate `lib/midi` (`MidiRiff`) onto `lib/riff`; add 6-host-portable `Binary.getI24LE`, `Binary.getI24BE`, `Binary.swap24`, `ByteBuf.setU64LE`, `ByteBuf.setU64BE`, `ByteBuf.pushF32LE`, `ByteBuf.pushF32BE`, `ByteBuf.pushF64LE`, `ByteBuf.pushF64BE` to existing `lib/binary` files (zero `rune.plan` churn).
- **D2 (`lib/audio` scope & dependencies):** Include `Audio`, `AudioConvert`, and `AudioResample` inside `lib/audio`, keeping `lib/audio` lightweight (`requires binary collections random rational end`) with zero dependency on `lib/math`, `lib/draw`, or `lib/xml`; also add `Special.besselI0` to `lib/math`.
- **D3 (`lib/wav` codec breadth):** Full RIFF `WAVE` + `WAVEFORMATEXTENSIBLE` + EBU Tech 3306 `RF64` + PCM (`U8`/`S16`/`S24`/`S32` + non-byte-aligned `wValidBitsPerSample`) + IEEE Float (`F32`/`F64`) + ITU-T G.711 A-Law & u-Law + IMA/DVI ADPCM + Microsoft ADPCM + full BWF/studio metadata + surgical `updateMetadata` + $O(1)$-memory `WavStream`.
- **D4 (Host-portability policy):** Mark `lib/riff`, `lib/audio`, `lib/wav`, and `examples/audio/*` as `RuneOnly` (consistent with `lib/midi`, `lib/rdf`, `lib/mathml`, `lib/plot`), while keeping all `lib/binary` additions 100% 6-host-portable.
- **D5 (Multi-engine conformance):** `bin/rune-external wavconf` verifies offline KATs & adversarial bombs (`--no-oracle`), live `libsndfile 1.2.2`, `scipy.io.wavfile 1.11.4`, Python `wave`/`audioop`, `FluidSynth 2.3.4`, and `libsamplerate 0.2.2` (`--require-oracles`), plus `--mcgill-dir DIR` and `--wav-corpus DIR`.

---

## Status & Milestone DAG (`M0`–`M12`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote roadmap to `docs/plans/lib/audio.md` | Owner approval | Done |
| **M1** | **Cross-library refactors:** 6-host-portable `lib/binary` additions (`getI24LE/BE`, `swap24`, `setU64LE/BE`, `pushF32/F64{LE,BE}`), `lib/math` (`Special.besselI0`), new shared **`lib/riff`**, and `lib/midi` (`MidiRiff`) delegation onto `lib/riff` | M0 | Done |
| **M2** | **`lib/audio` core (`Audio`):** 8 sample formats, `Interleaved`/`Planar`, arbitrary channels + 18-speaker `WAVEFORMATEXTENSIBLE` masks, $O(1)$ `sliceFrames`, lossless channel/frame ops, scoped mutable `Audio.Buffer`, and peak/RMS/dBFS/SNR/PSNR metrics | M1 | Done |
| **M3** | **`lib/audio` conversion (`AudioConvert`):** all 64 format pairs, deterministic `Truncate`/`RoundNearest`/`Rpdf`/`Tpdf`/`TpdfHighPass` dithering via `lib/random`, ITU-R BS.775 downmix/upmix/matrix remixing, gain/normalize/DC-offset/fade/mix | M2 | Done |
| **M4** | **`lib/audio` resampling (`AudioResample`):** `ZeroOrderHold`, `Linear`, `CubicHermite`, and anti-aliased polyphase `KaiserSinc` sample-rate conversion | M2 | Done |
| **M5** | **`lib/wav` reader & inspector:** $O(1)$ `inspectHeader`, RIFF `WAVE` + `WAVEFORMATEXTENSIBLE` (incl. 12/20-bit valid bits) + `RF64`/`ds64`, PCM (`U8`/`S16`/`S24`/`S32`), IEEE Float (`F32`/`F64`), pre-allocation `limits`, `Strict`/`Lenient` modes | M1, M2 | Done |
| **M6** | **`lib/wav` compressed codecs:** bit-accurate ITU-T G.711 A-Law & u-Law, IMA/DVI ADPCM (mono & multi-channel), and Microsoft ADPCM (mono & stereo) decoders & encoders + mandatory `fact` chunk validation/emission | M3, M5 | Done |
| **M7** | **`lib/wav` full metadata, writer & surgical update:** `LIST/INFO`, EBU Tech 3285 BWF `bext` v0/v1/v2, `cue `+`LIST/adtl`, `smpl`/`inst`, `PEAK`, `iXML`/`aXML`/`_PMX`/`id3 `, unknown chunk preservation, automatic `RIFF`/`WAVEFORMATEXTENSIBLE`/`RF64` encoder, and `Wav.updateMetadata` | M5, M6 | Done |
| **M8** | **`lib/wav` $O(1)$-memory streaming (`WavStream`):** block-based streaming reader & writer with `JUNK`→`ds64` automatic RF64 promotion on finalize | M7 | Done |
| **M9** | **Unit, QuickCheck, Benchmark & 16 MiB Fixed-Heap Bomb Proof:** `tests/lib/binary/`, `tests/lib/riff/`, `tests/lib/audio/`, `tests/lib/wav/`, and `tests/runner/wav-bomb-bound.sml` (`lib/wav/@bomb-bound`: 8+ adversarial WAV/RF64 bombs rejected + >1,000,000 streamed frames in 16 MiB heap) | M3, M4, M8 | Done |
| **M10** | **Multi-Engine Conformance Runner (`bin/rune-external wavconf`):** offline KATs + live `libsndfile 1.2.2`, `scipy.io.wavfile`, Python `wave`/`audioop`, `FluidSynth 2.3.4`, `libsamplerate 0.2.2`, plus `--mcgill-dir` / `--wav-corpus` hooks | M9 | Done |
| **M11** | **5 Standalone Examples (`examples/audio/`, `RuneOnly`):** `wav_inspect_convert`, `synth_and_resample`, `bwf_metadata_update`, `midi_to_wav_synth`, and `waveform_spectrogram_svg_png` | M9 | Done |
| **M12** | **Repo Wiring, `runedoc` & Final Verification:** `Makefile`, `AGENTS.md`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `docs/lib/{riff,audio,wav}`, `make docs && make check-docs`, full `bin/rune-test` across all touched components, and `bin/rune-external wavconf --require-oracles` | M10, M11 | Done |

---

## Library Structure

- **`lib/riff`** (1 sealed `RuneOnly` demand-loaded module): `Riff` (`RIFF`).
- **`lib/audio`** (3 sealed `RuneOnly` demand-loaded modules): `Audio` (`AUDIO`), `AudioConvert` (`AUDIO_CONVERT`), `AudioResample` (`AUDIO_RESAMPLE`).
- **`lib/wav`** (2 sealed `RuneOnly` demand-loaded modules): `Wav` (`WAV`), `WavStream` (`WAV_STREAM`).

## Examples (`examples/audio/`, `RuneOnly`)

1. `examples/audio/wav_inspect_convert.build` — $O(1)$ `Wav.inspectHeader`, decode WAV, measure peak/RMS dBFS, convert `F32` → `S16` with TPDF dithering and 5.1 → Stereo ITU downmix, verify SNR.
2. `examples/audio/synth_and_resample.build` — Synthesize harmonic chords into `Audio.Buffer`, apply ADSR envelope & equal-power fade, resample 44.1 kHz → 48 kHz via Kaiser-windowed sinc (`AudioResample`), write `WAVEFORMATEXTENSIBLE` 24-bit WAV + RF64 WAV.
3. `examples/audio/bwf_metadata_update.build` — Author and surgically update EBU Tech 3285 Broadcast Wave (`bext` v2 + R128 loudness), `LIST/INFO`, `cue `+`labl` DAW regions, and `smpl`/`inst` MIDI loop chunks without re-encoding `data`.
4. `examples/audio/midi_to_wav_synth.build` — Pure-SML integration with `lib/midi`: compose with `MidiBuild`, evaluate `MidiTimeline`, synthesize into `Audio.t`, embed `smpl`/`inst` metadata, and write a `.wav`.
5. `examples/audio/waveform_spectrogram_svg_png.build` — Pure-SML integration with `lib/draw`, `lib/svg`, and `lib/png`: render a stereo peak/RMS waveform + STFT dB spectrogram to SVG 2 and PNG.
