# signature MIDI_NET

[Network MIDI (RTP-MIDI &amp; Network MIDI 2.0)](../README.md) &rsaquo; Networking and protocols &rsaquo; **MIDI_NET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/midi/net/midi\_net\_sig.sml](../../../../lib/midi/net/midi_net_sig.sml) |

## Synopsis

```sml
signature MIDI_NET
structure MidiNet :> MIDI_NET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiNet`](../str/MidiNet.md) | IETF RFC 6295 RTP-MIDI (with section 4 Recovery Journal), AppleMIDI Session Protocol, and MIDI 2.0 Network MIDI 2.0 UDP UMP framing over lib/net (docs/plans/lib/midi.md, M9). | [lib/midi/net/midi\_net.sml](../../../../lib/midi/net/midi_net.sml) |

IETF RFC 6295 RTP-MIDI (command section and section 4 Recovery Journal),
AppleMIDI UDP session handshake and clock sync, and MIDI 2.0 Network MIDI
2\.0 UDP UMP transport over `lib/net` and `lib/midi`.

## Contents

[RFC 6295 RTP-MIDI Packet &amp; Recovery Journal](#rfc-6295-rtp-midi-packet--recovery-journal) &middot;
[AppleMIDI Session Control Frames (IN / OK / NO / BY / CK / RS)](#applemidi-session-control-frames-in--ok--no--by--ck--rs) &middot;
[MIDI 2.0 Network MIDI 2.0 UDP UMP Framing (MMA M2-124-UM)](#midi-20-network-midi-20-udp-ump-framing-mma-m2-124-um) &middot;
[Direct UDP Transport Helpers (\`lib/net\` &amp; \`SimNet\`)](#direct-udp-transport-helpers-libnet--simnet)

## Interface

<pre>
signature MIDI_NET =
sig
  type <a href="#type-channel_journal">channel_journal</a> = {
    <a href="#fld-channel_journal.channel">channel</a> : int,
    <a href="#fld-channel_journal.program">program</a> : {program : int, bankMsb : int option, bankLsb : int option} option,
    <a href="#fld-channel_journal.pitchwheel">pitchWheel</a> : int option,
    <a href="#fld-channel_journal.channelpressure">channelPressure</a> : int option,
    <a href="#fld-channel_journal.controllers">controllers</a> : (int * int) list,
    <a href="#fld-channel_journal.activenotes">activeNotes</a> : (int * int) list,
    <a href="#fld-channel_journal.offnotes">offNotes</a> : int list
  }
  type <a href="#type-recovery_journal">recovery_journal</a> = {
    <a href="#fld-recovery_journal.checkpointseq">checkpointSeq</a> : int,
    <a href="#fld-recovery_journal.channels">channels</a> : channel_journal list
  }
  type <a href="#type-rtp_packet">rtp_packet</a> = {
    <a href="#fld-rtp_packet.seq">seq</a> : int,
    <a href="#fld-rtp_packet.timestamp">timestamp</a> : Word32.word,
    <a href="#fld-rtp_packet.ssrc">ssrc</a> : Word32.word,
    <a href="#fld-rtp_packet.commands">commands</a> : (int * MidiMsg.wire_msg) list,
    <a href="#fld-rtp_packet.journal">journal</a> : recovery_journal option
  }
  val <a href="#val-encodertppacket">encodeRtpPacket</a> : rtp_packet -&gt; Word8Vector.vector
  val <a href="#val-decodertppacket">decodeRtpPacket</a> : MidiLimits.limits -&gt; Word8Vector.vector -&gt; rtp_packet
  type <a href="#type-rtp_sender">rtp_sender</a>
  type <a href="#type-rtp_receiver">rtp_receiver</a>
  val <a href="#val-newsender">newSender</a> : {<a href="#fld-newsender.ssrc">ssrc</a> : Word32.word, <a href="#fld-newsender.initialseq">initialSeq</a> : int} -&gt; rtp_sender
  val <a href="#val-sendpacket">sendPacket</a> : rtp_sender * {<a href="#fld-sendpacket.timestamp">timestamp</a> : Word32.word, <a href="#fld-sendpacket.commands">commands</a> : (int * MidiMsg.wire_msg) list} -&gt; rtp_sender * Word8Vector.vector
  val <a href="#val-ackcheckpoint">ackCheckpoint</a> : rtp_sender * int -&gt; rtp_sender
  val <a href="#val-newreceiver">newReceiver</a> : unit -&gt; rtp_receiver
  val <a href="#val-receivepacket">receivePacket</a> : rtp_receiver * MidiLimits.limits * Word8Vector.vector -&gt; rtp_receiver * {
    <a href="#fld-receivepacket.recovered">recovered</a> : MidiMsg.wire_msg list,
    <a href="#fld-receivepacket.commands">commands</a> : (int * MidiMsg.wire_msg) list,
    <a href="#fld-receivepacket.lostcount">lostCount</a> : int
  }
  datatype <a href="#type-apple_ctrl">apple_ctrl</a> =
      <a href="#con-appleinvite">AppleInvite</a> of {<a href="#fld-appleinvite.version">version</a> : int, <a href="#fld-appleinvite.token">token</a> : Word32.word, <a href="#fld-appleinvite.ssrc">ssrc</a> : Word32.word, <a href="#fld-appleinvite.name">name</a> : string}
    | <a href="#con-appleaccept">AppleAccept</a> of {<a href="#fld-appleaccept.version">version</a> : int, <a href="#fld-appleaccept.token">token</a> : Word32.word, <a href="#fld-appleaccept.ssrc">ssrc</a> : Word32.word, <a href="#fld-appleaccept.name">name</a> : string}
    | <a href="#con-applereject">AppleReject</a> of {<a href="#fld-applereject.version">version</a> : int, <a href="#fld-applereject.token">token</a> : Word32.word, <a href="#fld-applereject.ssrc">ssrc</a> : Word32.word}
    | <a href="#con-appleexit">AppleExit</a> of {<a href="#fld-appleexit.version">version</a> : int, <a href="#fld-appleexit.token">token</a> : Word32.word, <a href="#fld-appleexit.ssrc">ssrc</a> : Word32.word}
    | <a href="#con-applesync">AppleSync</a> of {<a href="#fld-applesync.ssrc">ssrc</a> : Word32.word, <a href="#fld-applesync.count">count</a> : int, <a href="#fld-applesync.ts1">ts1</a> : IntInf.int, <a href="#fld-applesync.ts2">ts2</a> : IntInf.int, <a href="#fld-applesync.ts3">ts3</a> : IntInf.int}
    | <a href="#con-applefeedback">AppleFeedback</a> of {<a href="#fld-applefeedback.ssrc">ssrc</a> : Word32.word, <a href="#fld-applefeedback.journalseq">journalSeq</a> : int}
  val <a href="#val-encodeapplectrl">encodeAppleCtrl</a> : apple_ctrl -&gt; Word8Vector.vector
  val <a href="#val-decodeapplectrl">decodeAppleCtrl</a> : Word8Vector.vector -&gt; apple_ctrl
  val <a href="#val-encodenetump">encodeNetUmp</a> : {<a href="#fld-encodenetump.seq">seq</a> : int, <a href="#fld-encodenetump.packets">packets</a> : Midi2.ump list} -&gt; Word8Vector.vector
  val <a href="#val-decodenetump">decodeNetUmp</a> : MidiLimits.limits -&gt; Word8Vector.vector -&gt; {<a href="#fld-decodenetump.seq">seq</a> : int, <a href="#fld-decodenetump.packets">packets</a> : Midi2.ump list}
  val <a href="#val-sendrtpudp">sendRtpUdp</a> : Udp.socket * SockAddr.t * rtp_sender * {<a href="#fld-sendrtpudp.timestamp">timestamp</a> : Word32.word, <a href="#fld-sendrtpudp.commands">commands</a> : (int * MidiMsg.wire_msg) list} -&gt; rtp_sender
  val <a href="#val-recvrtpudp">recvRtpUdp</a> : Udp.socket * rtp_receiver * MidiLimits.limits -&gt; rtp_receiver * SockAddr.t * {
    <a href="#fld-recvrtpudp.recovered">recovered</a> : MidiMsg.wire_msg list,
    <a href="#fld-recvrtpudp.commands">commands</a> : (int * MidiMsg.wire_msg) list,
    <a href="#fld-recvrtpudp.lostcount">lostCount</a> : int
  }
  val <a href="#val-sendapplectrludp">sendAppleCtrlUdp</a> : Udp.socket * SockAddr.t * apple_ctrl -&gt; unit
  val <a href="#val-recvapplectrludp">recvAppleCtrlUdp</a> : Udp.socket -&gt; apple_ctrl * SockAddr.t
  val <a href="#val-sendnetumpudp">sendNetUmpUdp</a> : Udp.socket * SockAddr.t * {<a href="#fld-sendnetumpudp.seq">seq</a> : int, <a href="#fld-sendnetumpudp.packets">packets</a> : Midi2.ump list} -&gt; unit
  val <a href="#val-recvnetumpudp">recvNetUmpUdp</a> : Udp.socket * MidiLimits.limits -&gt; {<a href="#fld-recvnetumpudp.seq">seq</a> : int, <a href="#fld-recvnetumpudp.packets">packets</a> : Midi2.ump list} * SockAddr.t
end
</pre>

## RFC 6295 RTP-MIDI Packet &amp; Recovery Journal

### <a name="type-channel_journal"></a>`channel_journal`

```sml
type channel_journal = {
  channel : int,
  program : {program : int, bankMsb : int option, bankLsb : int option} option,
  pitchWheel : int option,
  channelPressure : int option,
  controllers : (int * int) list,
  activeNotes : (int * int) list,
  offNotes : int list
}
```

RFC 6295 section 4 Channel Journal chapter state for one MIDI channel.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-channel_journal.channel"></a>`channel` | `int` |  |
| <a name="fld-channel_journal.program"></a>`program` | `{program : int, bankMsb : int option, bankLsb : int option} option` |  |
| <a name="fld-channel_journal.pitchwheel"></a>`pitchWheel` | `int option` |  |
| <a name="fld-channel_journal.channelpressure"></a>`channelPressure` | `int option` |  |
| <a name="fld-channel_journal.controllers"></a>`controllers` | `(int * int) list` | (cc, value) |
| <a name="fld-channel_journal.activenotes"></a>`activeNotes` | `(int * int) list` | (key, velocity) |
| <a name="fld-channel_journal.offnotes"></a>`offNotes` | `int list` | recently released keys |

### <a name="type-recovery_journal"></a>`recovery_journal`

```sml
type recovery_journal = {
  checkpointSeq : int,
  channels : channel_journal list
}
```

RFC 6295 section 4 Recovery Journal attached to an RTP-MIDI packet.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recovery_journal.checkpointseq"></a>`checkpointSeq` | `int` | 16-bit RTP sequence number |
| <a name="fld-recovery_journal.channels"></a>`channels` | `channel_journal list` |  |

### <a name="type-rtp_packet"></a>`rtp_packet`

```sml
type rtp_packet = {
  seq : int,
  timestamp : Word32.word,
  ssrc : Word32.word,
  commands : (int * MidiMsg.wire_msg) list,
  journal : recovery_journal option
}
```

Complete RFC 6295 RTP-MIDI packet (12-byte RTP header + command section + optional journal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rtp_packet.seq"></a>`seq` | `int` | 16-bit sequence number |
| <a name="fld-rtp_packet.timestamp"></a>`timestamp` | `Word32.word` | 32-bit RTP timestamp |
| <a name="fld-rtp_packet.ssrc"></a>`ssrc` | `Word32.word` | 32-bit synchronization source |
| <a name="fld-rtp_packet.commands"></a>`commands` | `(int * MidiMsg.wire_msg) list` | (deltaTicks, msg) |
| <a name="fld-rtp_packet.journal"></a>`journal` | `recovery_journal option` |  |

### <a name="val-encodertppacket"></a>`encodeRtpPacket`

```sml
val encodeRtpPacket : rtp_packet -> Word8Vector.vector
```

`encodeRtpPacket pkt` encodes an RFC 6295 RTP-MIDI packet to UDP datagram bytes.

### <a name="val-decodertppacket"></a>`decodeRtpPacket`

```sml
val decodeRtpPacket : MidiLimits.limits -> Word8Vector.vector -> rtp_packet
```

`decodeRtpPacket limits bytes` decodes an RFC 6295 RTP-MIDI UDP datagram.

### <a name="type-rtp_sender"></a>`rtp_sender`

```sml
type rtp_sender
```

Stateful RFC 6295 sender maintaining running channel state for the Recovery Journal.

### <a name="type-rtp_receiver"></a>`rtp_receiver`

```sml
type rtp_receiver
```

Stateful RFC 6295 receiver detecting sequence gaps and synthesizing recovery messages from the Recovery Journal.

### <a name="val-newsender"></a>`newSender`

```sml
val newSender : {ssrc : Word32.word, initialSeq : int} -> rtp_sender
```

`newSender {ssrc, initialSeq}` creates an RFC 6295 RTP-MIDI sender.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newsender.ssrc"></a>`ssrc` | `Word32.word` |  |
| <a name="fld-newsender.initialseq"></a>`initialSeq` | `int` |  |

### <a name="val-sendpacket"></a>`sendPacket`

```sml
val sendPacket : rtp_sender * {timestamp : Word32.word, commands : (int * MidiMsg.wire_msg) list} -> rtp_sender * Word8Vector.vector
```

`sendPacket (sender, {timestamp, commands})` emits the next RFC 6295 RTP-MIDI datagram carrying an updated Recovery Journal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sendpacket.timestamp"></a>`timestamp` | `Word32.word` |  |
| <a name="fld-sendpacket.commands"></a>`commands` | `(int * MidiMsg.wire_msg) list` |  |

### <a name="val-ackcheckpoint"></a>`ackCheckpoint`

```sml
val ackCheckpoint : rtp_sender * int -> rtp_sender
```

`ackCheckpoint (sender, seq)` advances the sender's Recovery Journal checkpoint to `seq` (trimming acknowledged history).

### <a name="val-newreceiver"></a>`newReceiver`

```sml
val newReceiver : unit -> rtp_receiver
```

`newReceiver ()` creates an RFC 6295 RTP-MIDI receiver.

### <a name="val-receivepacket"></a>`receivePacket`

```sml
val receivePacket : rtp_receiver * MidiLimits.limits * Word8Vector.vector -> rtp_receiver * {
  recovered : MidiMsg.wire_msg list,
  commands : (int * MidiMsg.wire_msg) list,
  lostCount : int
}
```

`receivePacket (rx, limits, bytes)` processes one incoming RTP-MIDI datagram, returning `(rx', {recovered, commands, lostCount})`.

When a sequence gap is detected (`lostCount > 0`), `recovered` holds the
synthesized MIDI 1.0 channel state recovery messages (ProgramChange, CC,
PitchBend, NoteOn/NoteOff) reconstructed from the RFC 6295 Recovery Journal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-receivepacket.recovered"></a>`recovered` | `MidiMsg.wire_msg list` |  |
| <a name="fld-receivepacket.commands"></a>`commands` | `(int * MidiMsg.wire_msg) list` |  |
| <a name="fld-receivepacket.lostcount"></a>`lostCount` | `int` |  |

## AppleMIDI Session Control Frames (IN / OK / NO / BY / CK / RS)

### <a name="type-apple_ctrl"></a>`apple_ctrl`

```sml
datatype apple_ctrl =
    AppleInvite of {version : int, token : Word32.word, ssrc : Word32.word, name : string}
  | AppleAccept of {version : int, token : Word32.word, ssrc : Word32.word, name : string}
  | AppleReject of {version : int, token : Word32.word, ssrc : Word32.word}
  | AppleExit of {version : int, token : Word32.word, ssrc : Word32.word}
  | AppleSync of {ssrc : Word32.word, count : int, ts1 : IntInf.int, ts2 : IntInf.int, ts3 : IntInf.int}
  | AppleFeedback of {ssrc : Word32.word, journalSeq : int}
```

AppleMIDI control/session frame.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-appleinvite"></a>`AppleInvite` | `{version : int, token : Word32.word, ssrc : Word32.word, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleinvite.version"></a>`version` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleinvite.token"></a>`token` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleinvite.ssrc"></a>`ssrc` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleinvite.name"></a>`name` | `string` |  |
| <a name="con-appleaccept"></a>`AppleAccept` | `{version : int, token : Word32.word, ssrc : Word32.word, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleaccept.version"></a>`version` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleaccept.token"></a>`token` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleaccept.ssrc"></a>`ssrc` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleaccept.name"></a>`name` | `string` |  |
| <a name="con-applereject"></a>`AppleReject` | `{version : int, token : Word32.word, ssrc : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applereject.version"></a>`version` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applereject.token"></a>`token` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applereject.ssrc"></a>`ssrc` | `Word32.word` |  |
| <a name="con-appleexit"></a>`AppleExit` | `{version : int, token : Word32.word, ssrc : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleexit.version"></a>`version` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleexit.token"></a>`token` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-appleexit.ssrc"></a>`ssrc` | `Word32.word` |  |
| <a name="con-applesync"></a>`AppleSync` | `{ssrc : Word32.word, count : int, ts1 : IntInf.int, ts2 : IntInf.int, ts3 : IntInf.int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applesync.ssrc"></a>`ssrc` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applesync.count"></a>`count` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applesync.ts1"></a>`ts1` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applesync.ts2"></a>`ts2` | `IntInf.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applesync.ts3"></a>`ts3` | `IntInf.int` |  |
| <a name="con-applefeedback"></a>`AppleFeedback` | `{ssrc : Word32.word, journalSeq : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applefeedback.ssrc"></a>`ssrc` | `Word32.word` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-applefeedback.journalseq"></a>`journalSeq` | `int` |  |

### <a name="val-encodeapplectrl"></a>`encodeAppleCtrl`

```sml
val encodeAppleCtrl : apple_ctrl -> Word8Vector.vector
```

`encodeAppleCtrl frame` encodes an AppleMIDI control frame (`0xFFFF` signature).

### <a name="val-decodeapplectrl"></a>`decodeAppleCtrl`

```sml
val decodeAppleCtrl : Word8Vector.vector -> apple_ctrl
```

`decodeAppleCtrl bytes` decodes an AppleMIDI control frame.

## MIDI 2.0 Network MIDI 2.0 UDP UMP Framing (MMA M2-124-UM)

### <a name="val-encodenetump"></a>`encodeNetUmp`

```sml
val encodeNetUmp : {seq : int, packets : Midi2.ump list} -> Word8Vector.vector
```

`encodeNetUmp {seq, packets}` encodes MIDI 2.0 UMP packets into a Network MIDI 2.0 (`"MIDI"` signature) UDP packet.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodenetump.seq"></a>`seq` | `int` |  |
| <a name="fld-encodenetump.packets"></a>`packets` | `Midi2.ump list` |  |

### <a name="val-decodenetump"></a>`decodeNetUmp`

```sml
val decodeNetUmp : MidiLimits.limits -> Word8Vector.vector -> {seq : int, packets : Midi2.ump list}
```

`decodeNetUmp limits bytes` decodes a Network MIDI 2.0 UDP packet into `{seq, packets}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodenetump.seq"></a>`seq` | `int` |  |
| <a name="fld-decodenetump.packets"></a>`packets` | `Midi2.ump list` |  |

## Direct UDP Transport Helpers (\`lib/net\` &amp; \`SimNet\`)

### <a name="val-sendrtpudp"></a>`sendRtpUdp`

```sml
val sendRtpUdp : Udp.socket * SockAddr.t * rtp_sender * {timestamp : Word32.word, commands : (int * MidiMsg.wire_msg) list} -> rtp_sender
```

`sendRtpUdp (sock, peer, sender, msg)` emits and sends one RFC 6295 RTP-MIDI datagram over [`Udp.socket`](../../net/sig/UDP.md#type-socket).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sendrtpudp.timestamp"></a>`timestamp` | `Word32.word` |  |
| <a name="fld-sendrtpudp.commands"></a>`commands` | `(int * MidiMsg.wire_msg) list` |  |

### <a name="val-recvrtpudp"></a>`recvRtpUdp`

```sml
val recvRtpUdp : Udp.socket * rtp_receiver * MidiLimits.limits -> rtp_receiver * SockAddr.t * {
  recovered : MidiMsg.wire_msg list,
  commands : (int * MidiMsg.wire_msg) list,
  lostCount : int
}
```

`recvRtpUdp (sock, rx, limits)` receives and decodes one RFC 6295 RTP-MIDI datagram from [`Udp.socket`](../../net/sig/UDP.md#type-socket).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recvrtpudp.recovered"></a>`recovered` | `MidiMsg.wire_msg list` |  |
| <a name="fld-recvrtpudp.commands"></a>`commands` | `(int * MidiMsg.wire_msg) list` |  |
| <a name="fld-recvrtpudp.lostcount"></a>`lostCount` | `int` |  |

### <a name="val-sendapplectrludp"></a>`sendAppleCtrlUdp`

```sml
val sendAppleCtrlUdp : Udp.socket * SockAddr.t * apple_ctrl -> unit
```

`sendAppleCtrlUdp (sock, peer, frame)` sends an AppleMIDI control frame over [`Udp.socket`](../../net/sig/UDP.md#type-socket).

### <a name="val-recvapplectrludp"></a>`recvAppleCtrlUdp`

```sml
val recvAppleCtrlUdp : Udp.socket -> apple_ctrl * SockAddr.t
```

`recvAppleCtrlUdp sock` receives and decodes an AppleMIDI control frame from [`Udp.socket`](../../net/sig/UDP.md#type-socket).

### <a name="val-sendnetumpudp"></a>`sendNetUmpUdp`

```sml
val sendNetUmpUdp : Udp.socket * SockAddr.t * {seq : int, packets : Midi2.ump list} -> unit
```

`sendNetUmpUdp (sock, peer, frame)` sends a Network MIDI 2.0 UDP UMP packet over [`Udp.socket`](../../net/sig/UDP.md#type-socket).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sendnetumpudp.seq"></a>`seq` | `int` |  |
| <a name="fld-sendnetumpudp.packets"></a>`packets` | `Midi2.ump list` |  |

### <a name="val-recvnetumpudp"></a>`recvNetUmpUdp`

```sml
val recvNetUmpUdp : Udp.socket * MidiLimits.limits -> {seq : int, packets : Midi2.ump list} * SockAddr.t
```

`recvNetUmpUdp (sock, limits)` receives and decodes a Network MIDI 2.0 UDP UMP packet from [`Udp.socket`](../../net/sig/UDP.md#type-socket).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recvnetumpudp.seq"></a>`seq` | `int` |  |
| <a name="fld-recvnetumpudp.packets"></a>`packets` | `Midi2.ump list` |  |

## See also

`MIDI_WIRE`, `MIDI2`, `UDP`

---

<sub>Generated by runedoc from lib/midi/net/midi\_net\_sig.sml; do not edit.</sub>
