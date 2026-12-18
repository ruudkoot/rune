# structure MidiNet

[Network MIDI (RTP-MIDI &amp; Network MIDI 2.0)](../README.md) &rsaquo; Networking and protocols &rsaquo; [Structures](../structures.md) &rsaquo; **MidiNet**

|  |  |
| --- | --- |
| Signature | [`MIDI_NET`](../sig/MIDI_NET.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/midi/net/midi\_net.sml](../../../../lib/midi/net/midi_net.sml) |

## Synopsis

```sml
structure MidiNet :> MIDI_NET
```

IETF RFC 6295 RTP-MIDI (with section 4 Recovery Journal), AppleMIDI Session
Protocol, and MIDI 2.0 Network MIDI 2.0 UDP UMP framing over lib/net
(docs/plans/lib/midi.md, M9).

## Members

What each means is on [`MIDI_NET`](../sig/MIDI_NET.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`apple_ctrl`](../sig/MIDI_NET.md#type-apple_ctrl) | `AppleInvite` &#124; `AppleAccept` &#124; `AppleReject` &#124; `AppleExit` &#124; `AppleSync` &#124; `AppleFeedback` |
| type | [`channel_journal`](../sig/MIDI_NET.md#type-channel_journal) | `{activeNotes : (int * int) list, channel : int, channelPressure : int option, controllers : (int * int) list, offNotes : int list, pitchWheel : int option, program : {bankLsb : int option, bankMsb : int option, program : int} option}` |
| type | [`recovery_journal`](../sig/MIDI_NET.md#type-recovery_journal) | `{channels : channel_journal list, checkpointSeq : int}` |
| type | [`rtp_packet`](../sig/MIDI_NET.md#type-rtp_packet) | `{commands : (int * MidiMsg.wire_msg) list, journal : recovery_journal option, seq : int, ssrc : Word32.word, timestamp : Word32.word}` |
| type | [`rtp_receiver`](../sig/MIDI_NET.md#type-rtp_receiver) | *a type of its own* |
| type | [`rtp_sender`](../sig/MIDI_NET.md#type-rtp_sender) | *a type of its own* |
| val | [`ackCheckpoint`](../sig/MIDI_NET.md#val-ackcheckpoint) | `rtp_sender * int -> rtp_sender` |
| val | [`decodeAppleCtrl`](../sig/MIDI_NET.md#val-decodeapplectrl) | `Word8Vector.vector -> apple_ctrl` |
| val | [`decodeNetUmp`](../sig/MIDI_NET.md#val-decodenetump) | `{maxChunkBytes : int, maxEventsPerTrack : int, maxFileBytes : int, maxMetaBytes : int, maxRiffDepth : int, maxSysExBytes : int, maxTotalEvents : int, maxTracks : int, maxUmpPackets : int, maxUnknownChunks : int} -> Word8Vector.vector -> {packets : Midi2.ump list, seq : int}` |
| val | [`decodeRtpPacket`](../sig/MIDI_NET.md#val-decodertppacket) | `{maxChunkBytes : int, maxEventsPerTrack : int, maxFileBytes : int, maxMetaBytes : int, maxRiffDepth : int, maxSysExBytes : int, maxTotalEvents : int, maxTracks : int, maxUmpPackets : int, maxUnknownChunks : int} -> Word8Vector.vector -> rtp_packet` |
| val | [`encodeAppleCtrl`](../sig/MIDI_NET.md#val-encodeapplectrl) | `apple_ctrl -> Word8Vector.vector` |
| val | [`encodeNetUmp`](../sig/MIDI_NET.md#val-encodenetump) | `{packets : Midi2.ump list, seq : int} -> Word8Vector.vector` |
| val | [`encodeRtpPacket`](../sig/MIDI_NET.md#val-encodertppacket) | `rtp_packet -> Word8Vector.vector` |
| val | [`newReceiver`](../sig/MIDI_NET.md#val-newreceiver) | `unit -> rtp_receiver` |
| val | [`newSender`](../sig/MIDI_NET.md#val-newsender) | `{initialSeq : int, ssrc : Word32.word} -> rtp_sender` |
| val | [`receivePacket`](../sig/MIDI_NET.md#val-receivepacket) | `rtp_receiver * {maxChunkBytes : int, maxEventsPerTrack : int, maxFileBytes : int, maxMetaBytes : int, maxRiffDepth : int, maxSysExBytes : int, maxTotalEvents : int, maxTracks : int, maxUmpPackets : int, maxUnknownChunks : int} * Word8Vector.vector -> rtp_receiver * {commands : (int * MidiMsg.wire_msg) list, lostCount : int, recovered : MidiMsg.wire_msg list}` |
| val | [`recvAppleCtrlUdp`](../sig/MIDI_NET.md#val-recvapplectrludp) | `Udp.socket -> apple_ctrl * SockAddr.t` |
| val | [`recvNetUmpUdp`](../sig/MIDI_NET.md#val-recvnetumpudp) | `Udp.socket * {maxChunkBytes : int, maxEventsPerTrack : int, maxFileBytes : int, maxMetaBytes : int, maxRiffDepth : int, maxSysExBytes : int, maxTotalEvents : int, maxTracks : int, maxUmpPackets : int, maxUnknownChunks : int} -> {packets : Midi2.ump list, seq : int} * SockAddr.t` |
| val | [`recvRtpUdp`](../sig/MIDI_NET.md#val-recvrtpudp) | `Udp.socket * rtp_receiver * {maxChunkBytes : int, maxEventsPerTrack : int, maxFileBytes : int, maxMetaBytes : int, maxRiffDepth : int, maxSysExBytes : int, maxTotalEvents : int, maxTracks : int, maxUmpPackets : int, maxUnknownChunks : int} -> rtp_receiver * SockAddr.t * {commands : (int * MidiMsg.wire_msg) list, lostCount : int, recovered : MidiMsg.wire_msg list}` |
| val | [`sendAppleCtrlUdp`](../sig/MIDI_NET.md#val-sendapplectrludp) | `Udp.socket * SockAddr.t * apple_ctrl -> unit` |
| val | [`sendNetUmpUdp`](../sig/MIDI_NET.md#val-sendnetumpudp) | `Udp.socket * SockAddr.t * {packets : Midi2.ump list, seq : int} -> unit` |
| val | [`sendPacket`](../sig/MIDI_NET.md#val-sendpacket) | `rtp_sender * {commands : (int * MidiMsg.wire_msg) list, timestamp : Word32.word} -> rtp_sender * Word8Vector.vector` |
| val | [`sendRtpUdp`](../sig/MIDI_NET.md#val-sendrtpudp) | `Udp.socket * SockAddr.t * rtp_sender * {commands : (int * MidiMsg.wire_msg) list, timestamp : Word32.word} -> rtp_sender` |

---

<sub>Generated by runedoc from lib/midi/net/midi\_net.sml; do not edit.</sub>
