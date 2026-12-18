# Musical Instrument Digital Interface

<!-- Area: Audio and MIDI -->

Pure Standard ML '97 implementation of the complete MIDI 1.0 and MIDI 2.0
specifications: MIDI 1.0 wire protocol, Standard MIDI Files (Formats 0, 1, and
2; PPQN and SMPTE), RIFF-RMID (`.rmi`), General MIDI 1 & 2, Universal SysEx
(Identity, GM/GS/XG, MTC, MMC, MTS microtonal tuning, MSC, SDS), stateful
RPN/NRPN/MPE, exact `Rational.t` musical timelines, lossless surgical editing,
fluent composition DSL, complete MIDI 2.0 (UMP 32/64/96/128-bit, MMA Appendix D
scaling & translation, MIDI-CI, `.midi2` Clip Files), and lossless `midicsv`,
JSON, MMA MIDI-XML, and `Pretty` interchange.

## Modules

- `MidiError`, `MidiLimits`, `MidiGm` — structured errors, explicit DoS/memory bounds, and GM1/GM2/CC catalogs.
- `MidiMsg`, `MidiSysEx` — MIDI 1.0 channel/system/meta messages, 14-bit packing, and Universal SysEx codecs.
- `MidiWire`, `MidiProfile` — 1-byte-chunk-invariant MIDI 1.0 wire stream (Running Status + Real-Time interleaving) and stateful RPN/NRPN/MPE engines.
- `MidiSmf`, `MidiRiff` — strict & lenient SMF 0/1/2 binary reader/writer (with O(1) streaming) and RIFF-RMID container codec.
- `MidiTimeline`, `MidiEdit`, `MidiBuild` — exact `Rational.t` tempo/meter timeline, lossless surgical MIDI updater, and fluent composition DSL.
- `Midi2` — complete MIDI 2.0 UMP (`MT 0x0..0xF`), MMA Appendix D scaling & translation, MIDI-CI, and `.midi2` (`SMF2CLIP`) Clip Files.
- `MidiText` — lossless bidirectional `midicsv`, JSON, MMA MIDI-XML, and `Pretty` score dumper.
