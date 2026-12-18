# Network MIDI (RTP-MIDI & Network MIDI 2.0)

<!-- Area: Networking and protocols -->

Pure Standard ML '97 implementation of **IETF RFC 6295 RTP-MIDI** (command
section + section 4 Recovery Journal for automatic packet-loss recovery),
**AppleMIDI** (`IN`/`OK`/`NO`/`BY`/`CK`/`RS`) session control and clock
synchronization, and **MIDI 2.0 Network MIDI 2.0** (UDP UMP Transport, MMA
M2-124-UM) over `lib/net` and `lib/midi`.

## Modules

- `MidiNet` (`MIDI_NET`) — RTP-MIDI packet & recovery journal codec, sender/receiver session state machines, AppleMIDI control frames, and Network MIDI 2.0 UDP UMP framing.
