# Roadmap: Pure Standard ML MIDI 1.0 & MIDI 2.0 Library (`lib/midi`, `lib/midi/net`) — SMF 0/1/2, RIFF-RMID, Wire Protocol, Universal SysEx, RPN/NRPN/MPE, GM1/GM2, UMP, MIDI-CI, `.midi2` Clips, Surgical Editing, Exact Musical Timing, and RTP-MIDI

**Status:** Complete (`M0`–`M12`, 2026-12-16; owner confirmed `D1` core `lib/midi` free of network/graphics + `lib/midi/net` for RTP-MIDI/AppleMIDI/Network MIDI 2.0, `D2` full MIDI 2.0 UMP + MIDI-CI + `.midi2` Clip File alongside MIDI 1.0/SMF/RMID, `D3` 6-host-portable `lib/binary` VLQ/u24LE/fourcc + `lib/asn1` delegation, `D4` lossless `midicsv`/JSON/MIDI-XML/`Pretty` + piano-roll SVG/PNG example, and `D5` 3-tier `midiconf` verified against live `midicsv`/`csvmidi`, `python3-mido 1.2.10`, `smf-utils`/`smfsh`, `abcmidi`/`abc2midi`/`midi2abc`, and `fluidsynth 2.3.4` + `FluidR3_GM.sf2`).

Rune already provides the exact binary, text-encoding, exact-rational, structured-format, and networking foundations needed to build a complete, specification-faithful MIDI 1.0 and MIDI 2.0 library in pure 7-bit ASCII Standard ML '97:

- **`lib/binary`** provides portable big-endian and little-endian integer codecs (`Binary.getU16BE/LE`, `Binary.getU24BE`, `Binary.getU32BE/LE`, `Binary.getI8`), growable bomb-bounded mutable buffers (`ByteBuf.newBounded`, `ByteBuf.pushU24BE`, `ByteBuf.padAlign`), and in-place length backpatching (`ByteBuf.setU32BE` for `MTrk` chunks, `ByteBuf.setU32LE` for RIFF `RMID` chunks).
- **`lib/encoding`** provides strict and replacement-mode decoding/encoding for `Utf8`, `Windows1252`, `Iso8859_1`, `MacRoman`, and **`ShiftJis`** — covering 100% of legacy and modern Standard MIDI File text, lyric, copyright, track-name, and marker meta events.
- **`lib/rational`** provides arbitrary-precision exact rational arithmetic (`Rational.t`) — enabling drift-free musical beat/measure/tuplet arithmetic, exact PPQN resampling, and exact piecewise-linear tempo-map integration (`tick <-> seconds` and `tick <-> bar:beat:tick`).
- **`lib/collections`**, **`lib/pretty`**, **`lib/json`**, and **`lib/xml`** provide deterministic ordered maps/sets, Wadler–Lindig pretty-printing, JSON & MIDI-CI Property Exchange payloads, and MMA MIDI-XML export/import.
- **`lib/net`** and **`lib/net/sim`** provide UDP sockets (`Udp`), `NetLoop`, and deterministic lossy/reordered virtual networking (`SimNet`) for **`lib/midi/net`**.
- **`lib/draw`**, **`lib/svg`**, and **`lib/png`** power the piano-roll + tempo/velocity visualization example under `examples/midi/` without adding graphics dependencies to core `lib/midi`.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D5`)

- **D1 (Package layering):** Core **`lib/midi`** (`RuneOnly`, 14 sealed demand-loaded modules) depends only on `binary collections unicode encoding pretty json xml rational` (zero network/graphics dependencies). Paired with **`lib/midi/net`** (`MidiNet`: RFC 6295 RTP-MIDI + §4 Recovery Journal, AppleMIDI, and MIDI 2.0 Network MIDI 2.0 UDP UMP transport over `lib/net`, deterministically tested under `SimNet`).
- **D2 (MIDI 1.0 + MIDI 2.0):** Full MIDI 1.0 (wire protocol with Running Status & interleaved Real-Time, SMF 0/1/2 PPQN & SMPTE, RIFF-RMID, GM1/GM2/GS/XG, Universal SysEx MTC/MMC/MTS/MSC/SDS, RPN/NRPN/MPE) AND complete MIDI 2.0 (all 16 UMP Message Types `32/64/96/128`-bit, MMA Appendix D exact scaling & bidirectional 1.0 <-> 2.0 translation, MIDI-CI Discovery/Profiles/Property Exchange/Protocol Negotiation, and `.midi2` `SMF2CLIP` Clip Files).
- **D3 (Cross-library refactor `M1`):** Add 6-host-portable `Binary.getVlqBE`, `Binary.vlqBELength`, `Binary.getU24LE`, `Binary.setU24BE`, `Binary.setU24LE`, `Binary.fourcc`, `ByteBuf.pushVlqBE`, `ByteBuf.pushU24LE` to existing `lib/binary` files (zero `rune.plan` churn) and delegate `lib/asn1` (`asn1_oid.sml`, `asn1_tag.sml`) onto them.
- **D4 (Interchange & visualization):** Include lossless bidirectional **`midicsv`**, **JSON**, **MMA MIDI-XML**, and `Pretty` score dumps in `MidiText`, plus a piano-roll SVG 2 + PNG example under `examples/midi/`.
- **D5 (Multi-engine conformance):** `bin/rune-external midiconf` verifies offline MIDI 1.0/SMF/RMID/MIDI 2.0/UMP/Clip KATs (`--no-oracle`), live **`midicsv`/`csvmidi`**, **`python3-mido 1.2.10`**, **`smf-utils` (`smfsh`)**, **`abcmidi` (`abc2midi`/`midi2abc`)**, and **`fluidsynth 2.3.4`**, plus `--midi-corpus DIR` and `--ump-vectors DIR`.

---

## Status & Milestone DAG (`M0`–`M12`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote roadmap to `docs/plans/lib/midi.md` | Owner approval | Done |
| **M1** | **Foundational 6-host-portable refactor (`lib/binary` & `lib/asn1`):** add `Binary.getVlqBE`, `Binary.vlqBELength`, `Binary.getU24LE`, `Binary.setU24BE`, `Binary.setU24LE`, `Binary.fourcc`, `ByteBuf.pushVlqBE`, `ByteBuf.pushU24LE`; delegate `lib/asn1` (`asn1_oid.sml`, `asn1_tag.sml`); verify `binary` + `asn1` suites | M0 | Done |
| **M2** | **Core MIDI 1.0 Data Model, Limits, GM1/GM2 Catalog & Universal SysEx (`MidiError`, `MidiLimits`, `MidiGm`, `MidiMsg`, `MidiSysEx`)** | M1 | Done |
| **M3** | **Sans-I/O MIDI 1.0 Wire Stream (`MidiWire`) & RPN/NRPN/MPE State Machines (`MidiProfile`)** | M2 | Done |
| **M4** | **Standard MIDI Files 0/1/2 (`MidiSmf`: Strict + Lenient, PPQN + SMPTE, Streaming) & RIFF-RMID (`MidiRiff`)** | M1, M2 | Done |
| **M5** | **Exact `Rational.t` Musical Timeline, Tempo Map & Microtonal Tuning (`MidiTimeline`)** | M2, M4 | Done |
| **M6** | **Lossless Surgical MIDI Editing (`MidiEdit`) & Fluent Composition DSL (`MidiBuild`)** | M4, M5 | Done |
| **M7** | **Complete MIDI 2.0: UMP (`MT 0x0..0xF`), Appendix D Translation, MIDI-CI & `.midi2` Clip Files (`Midi2`)** | M2, M3, M4 | Done |
| **M8** | **Lossless Text & Structured Interchange (`MidiText`: `midicsv`, JSON, MMA MIDI-XML, `Pretty`)** | M4, M5, M7 | Done |
| **M9** | **Network MIDI Sub-Library (`lib/midi/net`: RFC 6295 RTP-MIDI + §4 Recovery Journal, AppleMIDI, Network MIDI 2.0 over `lib/net` & `SimNet`)** | M3, M7 | Done |
| **M10** | **Unit, QuickCheck, `SimNet`, Benchmark & 16 MiB Fixed-Heap Bomb Proof (`tests/lib/midi/*`, `midi/@bomb-bound`)** | M2–M9 | Done |
| **M11** | **Multi-Engine Conformance & External Corpus Runner (`bin/rune-external midiconf`: `midicsv`/`csvmidi`, `python3-mido`, `smfsh`, `abcmidi`, `fluidsynth`, `--midi-corpus`, `--ump-vectors`)** | M10 | Done |
| **M12** | **5 `RuneOnly` Examples under `examples/midi/` (incl. Piano-Roll SVG/PNG), `runedoc`, CI/Repo Wiring, `make docs && make check-docs` & Sign-Off** | M10, M11 | Done |

---

## Library Structure

- **`lib/midi`** (14 sealed `RuneOnly` demand-loaded modules):
  `MidiError`, `MidiLimits`, `MidiGm`, `MidiMsg`, `MidiSysEx`, `MidiWire`, `MidiProfile`, `MidiSmf`, `MidiRiff`, `MidiTimeline`, `MidiEdit`, `MidiBuild`, `Midi2`, `MidiText`.
- **`lib/midi/net`** (1 sealed `RuneOnly` module): `MidiNet` (`MIDI_NET`).

## Examples (`examples/midi/`, `RuneOnly`)

1. `examples/midi/read_inspect_and_update.build` — Read SMF / RIFF-RMID, inspect via `midicsv` & `Pretty`, surgically transpose melody (preserving drums & untouched chunks), update tempo/metadata.
2. `examples/midi/compose_bach_canon.build` — Compose a polyphonic multi-track score with `MidiBuild`, exact `Rational.t` quantization, and export `.mid`, `.rmi`, `midicsv`, and MIDI-XML.
3. `examples/midi/midi2_ump_and_clip.build` — Author a MIDI 2.0 `.midi2` (`SMF2CLIP`) file with 32-bit controllers & per-note pitch bend, run MIDI-CI Discovery/Property Exchange, and convert SMF <-> Clip.
4. `examples/midi/rtp_midi_simnet.build` — Stream MIDI over RFC 6295 RTP-MIDI through `SimNet` with 15% UDP loss and verify automatic note/controller recovery via the §4 Recovery Journal.
5. `examples/midi/piano_roll_svg_png.build` — Render a composed multi-track MIDI score as a color-coded piano roll with bar lines and velocity lanes via `lib/draw`, exporting SVG 2 and PNG.
