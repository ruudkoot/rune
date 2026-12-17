# Musical Instrument Digital Interface

Pure Standard ML '97 implementation of the complete MIDI 1.0 and MIDI 2.0
specifications: MIDI 1.0 wire protocol, Standard MIDI Files (Formats 0, 1, and
2; PPQN and SMPTE), RIFF-RMID (`.rmi`), General MIDI 1 &amp; 2, Universal SysEx
(Identity, GM/GS/XG, MTC, MMC, MTS microtonal tuning, MSC, SDS), stateful
RPN/NRPN/MPE, exact `Rational.t` musical timelines, lossless surgical editing,
fluent composition DSL, complete MIDI 2.0 (UMP 32/64/96/128-bit, MMA Appendix D
scaling &amp; translation, MIDI-CI, `.midi2` Clip Files), and lossless `midicsv`,
JSON, MMA MIDI-XML, and `Pretty` interchange.

\#\# Modules

- [`MidiError`](str/MidiError.md), [`MidiLimits`](str/MidiLimits.md), [`MidiGm`](str/MidiGm.md) — structured errors, explicit DoS/memory bounds, and GM1/GM2/CC catalogs.
- [`MidiMsg`](str/MidiMsg.md), [`MidiSysEx`](str/MidiSysEx.md) — MIDI 1.0 channel/system/meta messages, 14-bit packing, and Universal SysEx codecs.
- [`MidiWire`](str/MidiWire.md), [`MidiProfile`](str/MidiProfile.md) — 1-byte-chunk-invariant MIDI 1.0 wire stream (Running Status + Real-Time interleaving) and stateful RPN/NRPN/MPE engines.
- [`MidiSmf`](str/MidiSmf.md), [`MidiRiff`](str/MidiRiff.md) — strict &amp; lenient SMF 0/1/2 binary reader/writer (with O(1) streaming) and RIFF-RMID container codec.
- [`MidiTimeline`](str/MidiTimeline.md), [`MidiEdit`](str/MidiEdit.md), [`MidiBuild`](str/MidiBuild.md) — exact `Rational.t` tempo/meter timeline, lossless surgical MIDI updater, and fluent composition DSL.
- [`Midi2`](str/Midi2.md) — complete MIDI 2.0 UMP (`MT 0x0..0xF`), MMA Appendix D scaling &amp; translation, MIDI-CI, and `.midi2` (`SMF2CLIP`) Clip Files.
- [`MidiText`](str/MidiText.md) — lossless bidirectional `midicsv`, JSON, MMA MIDI-XML, and `Pretty` score dumper.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [y](index/y.md)

## Data formats

| Signature |  |
| --- | --- |
| [`MIDI2`](sig/MIDI2.md) | Complete MIDI 2.0 stack: Universal MIDI Packet (UMP, MMA M2-104-UM v1.1.2, 32/64/96/128-bit packets), normative Appendix D value scaling &amp; bidirectional MIDI 1.0 \<-\> MIDI 2.0 translation, MIDI-CI (MMA M2-101-UM), and MIDI 2.0 Clip Files (`.midi2` `SMF2CLIP`, MMA M2-116-UM). |
| [`MIDI_BUILD`](sig/MIDI_BUILD.md) | Fluent high-level MIDI composition DSL with exact `Rational.t` durations (whole, half, quarter, eighth, tuplets, dotted notes), sequential &amp; parallel combinators, tempo/key/time signatures, and lyrics. |
| [`MIDI_EDIT`](sig/MIDI_EDIT.md) | Lossless surgical MIDI file updates, note-pair extraction/editing, transposition, exact `Rational.t` quantization, Format 1 \<-\> Format 0 track merging/splitting, and exact PPQN resampling. |
| [`MIDI_ERROR`](sig/MIDI_ERROR.md) | Structured error kinds, byte/track/tick context, and exception helpers for `lib/midi`. |
| [`MIDI_GM`](sig/MIDI_GM.md) | General MIDI Level 1 (128 melodic programs, 16 instrument families, 47 drum keys), General MIDI Level 2 bank catalog, and standard MIDI 1.0 Control Change (`0..127`) name tables. |
| [`MIDI_LIMITS`](sig/MIDI_LIMITS.md) | Explicit adversarial DoS and memory bounds for SMF, RIFF-RMID, wire stream, SysEx, MIDI 2.0 UMP, and `.midi2` Clip File codecs. |
| [`MIDI_MSG`](sig/MIDI_MSG.md) | Complete MIDI 1.0 message model: Channel Voice, Channel Mode, System Common, System Real-Time, System Exclusive, all 16+ Standard MIDI File Meta Events, 14-bit value packing, and pitch-name helpers. |
| [`MIDI_PROFILE`](sig/MIDI_PROFILE.md) | Stateful MIDI 1.0 Registered Parameter Number (RPN), Non-Registered Parameter Number (NRPN), and MIDI Polyphonic Expression (MPE, MMA 2018) state machines. |
| [`MIDI_RIFF`](sig/MIDI_RIFF.md) | Microsoft RIFF-RMID (`.rmi`) container reader and writer with `LIST`/`INFO` metadata tags, lossless extra chunk preservation, and unified SMF/RMID auto-detection. |
| [`MIDI_SMF`](sig/MIDI_SMF.md) | Standard MIDI File (SMF 1.0 Formats 0, 1, and 2) binary reader, streaming track event decoder, and lossless writer with PPQN &amp; SMPTE divisions, Running Status, multi-packet SysEx, `lib/encoding` text decoding, and unknown chunk preservation. |
| [`MIDI_SYSEX`](sig/MIDI_SYSEX.md) | MIDI 1.0 System Exclusive codecs: 1- &amp; 3-byte Manufacturer IDs, Universal Non-Real-Time (`0x7E`) &amp; Real-Time (`0x7F`) SysEx (Identity, GM1/GM2/GS/XG Reset, Master Volume/Balance/Tuning, MTC Full Frame &amp; Quarter-Frame assembler, MMC, MTS microtonal tuning with XOR checksum, MSC, and SDS). |
| [`MIDI_TEXT`](sig/MIDI_TEXT.md) | Lossless text and structured interchange for Standard MIDI Files: John Walker `midicsv` (`midicsv`/`csvmidi` compatible), JSON (`lib/json`), MMA MIDI-XML (`lib/xml`), and `lib/pretty` annotated score dumps. |
| [`MIDI_TIMELINE`](sig/MIDI_TIMELINE.md) | Exact `Rational.t` musical timeline, piecewise-linear tempo &amp; time-signature map across PPQN and SMPTE SMF files, and equal-temperament / MTS microtonal frequency conversion. |
| [`MIDI_WIRE`](sig/MIDI_WIRE.md) | Sans-I/O 1-byte-chunk-invariant MIDI 1.0 wire stream parser and serializer with Running Status, mid-message/mid-SysEx Real-Time interleaving, and SysEx length caps. |

---

<sub>Generated by runedoc; do not edit.</sub>
