# signature MIDI2

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI2**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi2\_sig.sml](../../../../lib/midi/midi2_sig.sml) |

## Synopsis

```sml
signature MIDI2
structure Midi2 :> MIDI2
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Midi2`](../str/Midi2.md) | Complete MIDI 2.0: UMP (MT 0x0..0xF), Appendix D Scaling &amp; Translation, MIDI-CI (M2-101-UM), and .midi2 Clip File (SMF2CLIP, M2-116-UM) (docs/plans/lib/midi.md, M7). | [lib/midi/midi2.sml](../../../../lib/midi/midi2.sml) |

Complete MIDI 2.0 stack: Universal MIDI Packet (UMP, MMA M2-104-UM v1.1.2,
32/64/96/128-bit packets), normative Appendix D value scaling &amp; bidirectional
MIDI 1.0 \<-\> MIDI 2.0 translation, MIDI-CI (MMA M2-101-UM), and MIDI 2.0
Clip Files (`.midi2` `SMF2CLIP`, MMA M2-116-UM).

## Contents

[Normative MMA Appendix D.3 Value Scaling](#normative-mma-appendix-d3-value-scaling) &middot;
[UMP Binary Codec](#ump-binary-codec) &middot;
[Bidirectional MIDI 1.0 \<-\> MIDI 2.0 Translation](#bidirectional-midi-10---midi-20-translation) &middot;
[MIDI 2.0 Clip File (\`.midi2\` / \`SMF2CLIP\`, MMA M2-116-UM)](#midi-20-clip-file-midi2--smf2clip-mma-m2-116-um) &middot;
[MIDI-CI (MMA M2-101-UM)](#midi-ci-mma-m2-101-um)

## Interface

<pre>
signature MIDI2 =
sig
  datatype <a href="#type-ump">ump</a> =
      <a href="#con-umpnoop">UmpNoop</a>
    | <a href="#con-umpjrclock">UmpJrClock</a> of int
    | <a href="#con-umpjrtimestamp">UmpJrTimestamp</a> of int
    | <a href="#con-umpdctpq">UmpDctpq</a> of int
    | <a href="#con-umpdeltaclockstamp">UmpDeltaClockstamp</a> of int
    | <a href="#con-umpsystem">UmpSystem</a> of {<a href="#fld-umpsystem.group">group</a> : int, <a href="#fld-umpsystem.msg">msg</a> : MidiMsg.system_msg}
    | <a href="#con-umpmidi1channel">UmpMidi1Channel</a> of {<a href="#fld-umpmidi1channel.group">group</a> : int, <a href="#fld-umpmidi1channel.msg">msg</a> : MidiMsg.channel_msg}
    | <a href="#con-umpsysex7">UmpSysEx7</a> of {<a href="#fld-umpsysex7.group">group</a> : int, <a href="#fld-umpsysex7.status">status</a> : int, <a href="#fld-umpsysex7.data">data</a> : Word8Vector.vector}
    | <a href="#con-umpmidi2noteoff">UmpMidi2NoteOff</a> of {<a href="#fld-umpmidi2noteoff.group">group</a> : int, <a href="#fld-umpmidi2noteoff.channel">channel</a> : int, <a href="#fld-umpmidi2noteoff.key">key</a> : int, <a href="#fld-umpmidi2noteoff.attrtype">attrType</a> : int, <a href="#fld-umpmidi2noteoff.velocity16">velocity16</a> : int, <a href="#fld-umpmidi2noteoff.attrdata">attrData</a> : int}
    | <a href="#con-umpmidi2noteon">UmpMidi2NoteOn</a> of {<a href="#fld-umpmidi2noteon.group">group</a> : int, <a href="#fld-umpmidi2noteon.channel">channel</a> : int, <a href="#fld-umpmidi2noteon.key">key</a> : int, <a href="#fld-umpmidi2noteon.attrtype">attrType</a> : int, <a href="#fld-umpmidi2noteon.velocity16">velocity16</a> : int, <a href="#fld-umpmidi2noteon.attrdata">attrData</a> : int}
    | <a href="#con-umpmidi2polypressure">UmpMidi2PolyPressure</a> of {<a href="#fld-umpmidi2polypressure.group">group</a> : int, <a href="#fld-umpmidi2polypressure.channel">channel</a> : int, <a href="#fld-umpmidi2polypressure.key">key</a> : int, <a href="#fld-umpmidi2polypressure.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2controlchange">UmpMidi2ControlChange</a> of {<a href="#fld-umpmidi2controlchange.group">group</a> : int, <a href="#fld-umpmidi2controlchange.channel">channel</a> : int, <a href="#fld-umpmidi2controlchange.controller">controller</a> : int, <a href="#fld-umpmidi2controlchange.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2programchange">UmpMidi2ProgramChange</a> of {<a href="#fld-umpmidi2programchange.group">group</a> : int, <a href="#fld-umpmidi2programchange.channel">channel</a> : int, <a href="#fld-umpmidi2programchange.bankvalid">bankValid</a> : bool, <a href="#fld-umpmidi2programchange.program">program</a> : int, <a href="#fld-umpmidi2programchange.bankmsb">bankMsb</a> : int, <a href="#fld-umpmidi2programchange.banklsb">bankLsb</a> : int}
    | <a href="#con-umpmidi2channelpressure">UmpMidi2ChannelPressure</a> of {<a href="#fld-umpmidi2channelpressure.group">group</a> : int, <a href="#fld-umpmidi2channelpressure.channel">channel</a> : int, <a href="#fld-umpmidi2channelpressure.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2pitchbend">UmpMidi2PitchBend</a> of {<a href="#fld-umpmidi2pitchbend.group">group</a> : int, <a href="#fld-umpmidi2pitchbend.channel">channel</a> : int, <a href="#fld-umpmidi2pitchbend.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2pernotepitchbend">UmpMidi2PerNotePitchBend</a> of {<a href="#fld-umpmidi2pernotepitchbend.group">group</a> : int, <a href="#fld-umpmidi2pernotepitchbend.channel">channel</a> : int, <a href="#fld-umpmidi2pernotepitchbend.key">key</a> : int, <a href="#fld-umpmidi2pernotepitchbend.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2registeredcontroller">UmpMidi2RegisteredController</a> of {<a href="#fld-umpmidi2registeredcontroller.group">group</a> : int, <a href="#fld-umpmidi2registeredcontroller.channel">channel</a> : int, <a href="#fld-umpmidi2registeredcontroller.bank">bank</a> : int, <a href="#fld-umpmidi2registeredcontroller.index">index</a> : int, <a href="#fld-umpmidi2registeredcontroller.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2assignablecontroller">UmpMidi2AssignableController</a> of {<a href="#fld-umpmidi2assignablecontroller.group">group</a> : int, <a href="#fld-umpmidi2assignablecontroller.channel">channel</a> : int, <a href="#fld-umpmidi2assignablecontroller.bank">bank</a> : int, <a href="#fld-umpmidi2assignablecontroller.index">index</a> : int, <a href="#fld-umpmidi2assignablecontroller.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2pernotecontroller">UmpMidi2PerNoteController</a> of {<a href="#fld-umpmidi2pernotecontroller.group">group</a> : int, <a href="#fld-umpmidi2pernotecontroller.channel">channel</a> : int, <a href="#fld-umpmidi2pernotecontroller.key">key</a> : int, <a href="#fld-umpmidi2pernotecontroller.assignable">assignable</a> : bool, <a href="#fld-umpmidi2pernotecontroller.index">index</a> : int, <a href="#fld-umpmidi2pernotecontroller.data32">data32</a> : Word32.word}
    | <a href="#con-umpmidi2pernotemanagement">UmpMidi2PerNoteManagement</a> of {<a href="#fld-umpmidi2pernotemanagement.group">group</a> : int, <a href="#fld-umpmidi2pernotemanagement.channel">channel</a> : int, <a href="#fld-umpmidi2pernotemanagement.key">key</a> : int, <a href="#fld-umpmidi2pernotemanagement.detach">detach</a> : bool, <a href="#fld-umpmidi2pernotemanagement.reset">reset</a> : bool}
    | <a href="#con-umpsysex8">UmpSysEx8</a> of {<a href="#fld-umpsysex8.group">group</a> : int, <a href="#fld-umpsysex8.status">status</a> : int, <a href="#fld-umpsysex8.streamid">streamId</a> : int, <a href="#fld-umpsysex8.data">data</a> : Word8Vector.vector}
    | <a href="#con-umpflextempo">UmpFlexTempo</a> of {<a href="#fld-umpflextempo.group">group</a> : int, <a href="#fld-umpflextempo.tennsperquarter">tenNsPerQuarter</a> : Word32.word}
    | <a href="#con-umpflextimesig">UmpFlexTimeSig</a> of {<a href="#fld-umpflextimesig.group">group</a> : int, <a href="#fld-umpflextimesig.numerator">numerator</a> : int, <a href="#fld-umpflextimesig.denominator">denominator</a> : int, <a href="#fld-umpflextimesig.num32nds">num32nds</a> : int}
    | <a href="#con-umpflexkeysig">UmpFlexKeySig</a> of {<a href="#fld-umpflexkeysig.group">group</a> : int, <a href="#fld-umpflexkeysig.channel">channel</a> : int, <a href="#fld-umpflexkeysig.sharpsflats">sharpsFlats</a> : int, <a href="#fld-umpflexkeysig.tonicnote">tonicNote</a> : int}
    | <a href="#con-umpflextext">UmpFlexText</a> of {<a href="#fld-umpflextext.group">group</a> : int, <a href="#fld-umpflextext.channel">channel</a> : int, <a href="#fld-umpflextext.format">format</a> : int, <a href="#fld-umpflextext.status">status</a> : int, <a href="#fld-umpflextext.text">text</a> : string}
    | <a href="#con-umpstartofclip">UmpStartOfClip</a>
    | <a href="#con-umpendofclip">UmpEndOfClip</a>
    | <a href="#con-umpendpointinfo">UmpEndpointInfo</a> of {<a href="#fld-umpendpointinfo.numfunctionblocks">numFunctionBlocks</a> : int, <a href="#fld-umpendpointinfo.midi2capable">midi2Capable</a> : bool, <a href="#fld-umpendpointinfo.midi1capable">midi1Capable</a> : bool}
    | <a href="#con-umpraw">UmpRaw</a> of Word32.word list
  type <a href="#type-clip_file">clip_file</a> = {
    <a href="#fld-clip_file.dctpq">dctpq</a> : int,
    <a href="#fld-clip_file.headerpackets">headerPackets</a> : ump list,
    <a href="#fld-clip_file.events">events</a> : {delta : int, packet : ump} list
  }
  datatype <a href="#type-ci_msg">ci_msg</a> =
      <a href="#con-cidiscoveryrequest">CiDiscoveryRequest</a> of {<a href="#fld-cidiscoveryrequest.sourcemuid">sourceMuid</a> : int, <a href="#fld-cidiscoveryrequest.manufacturer">manufacturer</a> : MidiSysEx.manufacturer_id, <a href="#fld-cidiscoveryrequest.family">family</a> : int, <a href="#fld-cidiscoveryrequest.model">model</a> : int, <a href="#fld-cidiscoveryrequest.version">version</a> : Word8Vector.vector, <a href="#fld-cidiscoveryrequest.cicategory">ciCategory</a> : int, <a href="#fld-cidiscoveryrequest.maxsysex">maxSysEx</a> : int}
    | <a href="#con-cidiscoveryreply">CiDiscoveryReply</a> of {<a href="#fld-cidiscoveryreply.sourcemuid">sourceMuid</a> : int, <a href="#fld-cidiscoveryreply.destmuid">destMuid</a> : int, <a href="#fld-cidiscoveryreply.manufacturer">manufacturer</a> : MidiSysEx.manufacturer_id, <a href="#fld-cidiscoveryreply.family">family</a> : int, <a href="#fld-cidiscoveryreply.model">model</a> : int, <a href="#fld-cidiscoveryreply.version">version</a> : Word8Vector.vector, <a href="#fld-cidiscoveryreply.cicategory">ciCategory</a> : int, <a href="#fld-cidiscoveryreply.maxsysex">maxSysEx</a> : int}
    | <a href="#con-ciprofileinquiry">CiProfileInquiry</a> of {<a href="#fld-ciprofileinquiry.sourcemuid">sourceMuid</a> : int, <a href="#fld-ciprofileinquiry.destmuid">destMuid</a> : int, <a href="#fld-ciprofileinquiry.channel">channel</a> : int}
    | <a href="#con-ciprofileset">CiProfileSet</a> of {<a href="#fld-ciprofileset.sourcemuid">sourceMuid</a> : int, <a href="#fld-ciprofileset.destmuid">destMuid</a> : int, <a href="#fld-ciprofileset.channel">channel</a> : int, <a href="#fld-ciprofileset.enable">enable</a> : bool, <a href="#fld-ciprofileset.profileid">profileId</a> : Word8Vector.vector}
    | <a href="#con-cipropertyexchange">CiPropertyExchange</a> of {<a href="#fld-cipropertyexchange.sourcemuid">sourceMuid</a> : int, <a href="#fld-cipropertyexchange.destmuid">destMuid</a> : int, <a href="#fld-cipropertyexchange.subid2">subId2</a> : int, <a href="#fld-cipropertyexchange.requestid">requestId</a> : int, <a href="#fld-cipropertyexchange.header">header</a> : Json.value, <a href="#fld-cipropertyexchange.body">body</a> : Json.value option}
    | <a href="#con-ciprotocolnegotiation">CiProtocolNegotiation</a> of {<a href="#fld-ciprotocolnegotiation.sourcemuid">sourceMuid</a> : int, <a href="#fld-ciprotocolnegotiation.destmuid">destMuid</a> : int, <a href="#fld-ciprotocolnegotiation.subid2">subId2</a> : int, <a href="#fld-ciprotocolnegotiation.protocoltype">protocolType</a> : int, <a href="#fld-ciprotocolnegotiation.version">version</a> : int}
  val <a href="#val-scale7to16">scale7To16</a> : int -&gt; int
  val <a href="#val-downscale16to7">downscale16To7</a> : int -&gt; int
  val <a href="#val-scale7to32">scale7To32</a> : int -&gt; Word32.word
  val <a href="#val-downscale32to7">downscale32To7</a> : Word32.word -&gt; int
  val <a href="#val-scale14to32">scale14To32</a> : int -&gt; Word32.word
  val <a href="#val-downscale32to14">downscale32To14</a> : Word32.word -&gt; int
  val <a href="#val-umpwordcount">umpWordCount</a> : int -&gt; int
  val <a href="#val-encodeump">encodeUmp</a> : ump -&gt; Word32.word list
  val <a href="#val-encodeumpbytes">encodeUmpBytes</a> : ump list -&gt; Word8Vector.vector
  val <a href="#val-decodeumpbytes">decodeUmpBytes</a> : MidiLimits.limits -&gt; Word8Vector.vector -&gt; ump list
  val <a href="#val-midi1toump">midi1ToUmp</a> : {<a href="#fld-midi1toump.group">group</a> : int, <a href="#fld-midi1toump.upgradetomidi2">upgradeToMidi2</a> : bool} -&gt; MidiMsg.wire_msg -&gt; ump list
  val <a href="#val-umptomidi1">umpToMidi1</a> : ump -&gt; MidiMsg.wire_msg list
  val <a href="#val-isclipfile">isClipFile</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-parseclipbytes">parseClipBytes</a> : MidiLimits.limits -&gt; Word8Vector.vector -&gt; clip_file
  val <a href="#val-encodeclipbytes">encodeClipBytes</a> : clip_file -&gt; Word8Vector.vector
  val <a href="#val-smftoclip">smfToClip</a> : {<a href="#fld-smftoclip.upgradetomidi2">upgradeToMidi2</a> : bool} -&gt; MidiSmf.smf -&gt; clip_file
  val <a href="#val-cliptosmf">clipToSmf</a> : clip_file -&gt; MidiSmf.smf
  val <a href="#val-encodeci">encodeCi</a> : ci_msg -&gt; Word8Vector.vector
  val <a href="#val-decodeci">decodeCi</a> : Word8Vector.vector -&gt; ci_msg option
end
</pre>

### <a name="type-ump"></a>`ump`

```sml
datatype ump =
    UmpNoop
  | UmpJrClock of int
  | UmpJrTimestamp of int
  | UmpDctpq of int
  | UmpDeltaClockstamp of int
  | UmpSystem of {group : int, msg : MidiMsg.system_msg}
  | UmpMidi1Channel of {group : int, msg : MidiMsg.channel_msg}
  | UmpSysEx7 of {group : int, status : int, data : Word8Vector.vector}
  | UmpMidi2NoteOff of {group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}
  | UmpMidi2NoteOn of {group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}
  | UmpMidi2PolyPressure of {group : int, channel : int, key : int, data32 : Word32.word}
  | UmpMidi2ControlChange of {group : int, channel : int, controller : int, data32 : Word32.word}
  | UmpMidi2ProgramChange of {group : int, channel : int, bankValid : bool, program : int, bankMsb : int, bankLsb : int}
  | UmpMidi2ChannelPressure of {group : int, channel : int, data32 : Word32.word}
  | UmpMidi2PitchBend of {group : int, channel : int, data32 : Word32.word}
  | UmpMidi2PerNotePitchBend of {group : int, channel : int, key : int, data32 : Word32.word}
  | UmpMidi2RegisteredController of {group : int, channel : int, bank : int, index : int, data32 : Word32.word}
  | UmpMidi2AssignableController of {group : int, channel : int, bank : int, index : int, data32 : Word32.word}
  | UmpMidi2PerNoteController of {group : int, channel : int, key : int, assignable : bool, index : int, data32 : Word32.word}
  | UmpMidi2PerNoteManagement of {group : int, channel : int, key : int, detach : bool, reset : bool}
  | UmpSysEx8 of {group : int, status : int, streamId : int, data : Word8Vector.vector}
  | UmpFlexTempo of {group : int, tenNsPerQuarter : Word32.word}
  | UmpFlexTimeSig of {group : int, numerator : int, denominator : int, num32nds : int}
  | UmpFlexKeySig of {group : int, channel : int, sharpsFlats : int, tonicNote : int}
  | UmpFlexText of {group : int, channel : int, format : int, status : int, text : string}
  | UmpStartOfClip
  | UmpEndOfClip
  | UmpEndpointInfo of {numFunctionBlocks : int, midi2Capable : bool, midi1Capable : bool}
  | UmpRaw of Word32.word list
```

Decoded Universal MIDI Packet (UMP, 1..4 big-endian 32-bit words).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-umpnoop"></a>`UmpNoop` |  | MT=0x0 Utility (32-bit) |
| <a name="con-umpjrclock"></a>`UmpJrClock` | `int` | 16-bit |
| <a name="con-umpjrtimestamp"></a>`UmpJrTimestamp` | `int` | 16-bit |
| <a name="con-umpdctpq"></a>`UmpDctpq` | `int` | 16-bit ticks per quarter note |
| <a name="con-umpdeltaclockstamp"></a>`UmpDeltaClockstamp` | `int` | 20-bit delta ticks |
| <a name="con-umpsystem"></a>`UmpSystem` | `{group : int, msg : MidiMsg.system_msg}` | MT=0x1 System Common &amp; Real-Time (32-bit) |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsystem.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsystem.msg"></a>`msg` | `MidiMsg.system_msg` |  |
| <a name="con-umpmidi1channel"></a>`UmpMidi1Channel` | `{group : int, msg : MidiMsg.channel_msg}` | MT=0x2 MIDI 1.0 Channel Voice in UMP (32-bit) |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi1channel.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi1channel.msg"></a>`msg` | `MidiMsg.channel_msg` |  |
| <a name="con-umpsysex7"></a>`UmpSysEx7` | `{group : int, status : int, data : Word8Vector.vector}` | MT=0x3 7-bit SysEx Data (64-bit) |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsysex7.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsysex7.status"></a>`status` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsysex7.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-umpmidi2noteoff"></a>`UmpMidi2NoteOff` | `{group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}` | MT=0x4 MIDI 2.0 High-Resolution Channel Voice (64-bit) |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteoff.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteoff.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteoff.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteoff.attrtype"></a>`attrType` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteoff.velocity16"></a>`velocity16` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteoff.attrdata"></a>`attrData` | `int` |  |
| <a name="con-umpmidi2noteon"></a>`UmpMidi2NoteOn` | `{group : int, channel : int, key : int, attrType : int, velocity16 : int, attrData : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteon.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteon.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteon.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteon.attrtype"></a>`attrType` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteon.velocity16"></a>`velocity16` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2noteon.attrdata"></a>`attrData` | `int` |  |
| <a name="con-umpmidi2polypressure"></a>`UmpMidi2PolyPressure` | `{group : int, channel : int, key : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2polypressure.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2polypressure.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2polypressure.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2polypressure.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2controlchange"></a>`UmpMidi2ControlChange` | `{group : int, channel : int, controller : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2controlchange.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2controlchange.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2controlchange.controller"></a>`controller` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2controlchange.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2programchange"></a>`UmpMidi2ProgramChange` | `{group : int, channel : int, bankValid : bool, program : int, bankMsb : int, bankLsb : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2programchange.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2programchange.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2programchange.bankvalid"></a>`bankValid` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2programchange.program"></a>`program` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2programchange.bankmsb"></a>`bankMsb` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2programchange.banklsb"></a>`bankLsb` | `int` |  |
| <a name="con-umpmidi2channelpressure"></a>`UmpMidi2ChannelPressure` | `{group : int, channel : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2channelpressure.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2channelpressure.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2channelpressure.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2pitchbend"></a>`UmpMidi2PitchBend` | `{group : int, channel : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pitchbend.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pitchbend.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pitchbend.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2pernotepitchbend"></a>`UmpMidi2PerNotePitchBend` | `{group : int, channel : int, key : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotepitchbend.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotepitchbend.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotepitchbend.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotepitchbend.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2registeredcontroller"></a>`UmpMidi2RegisteredController` | `{group : int, channel : int, bank : int, index : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2registeredcontroller.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2registeredcontroller.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2registeredcontroller.bank"></a>`bank` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2registeredcontroller.index"></a>`index` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2registeredcontroller.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2assignablecontroller"></a>`UmpMidi2AssignableController` | `{group : int, channel : int, bank : int, index : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2assignablecontroller.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2assignablecontroller.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2assignablecontroller.bank"></a>`bank` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2assignablecontroller.index"></a>`index` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2assignablecontroller.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2pernotecontroller"></a>`UmpMidi2PerNoteController` | `{group : int, channel : int, key : int, assignable : bool, index : int, data32 : Word32.word}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotecontroller.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotecontroller.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotecontroller.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotecontroller.assignable"></a>`assignable` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotecontroller.index"></a>`index` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotecontroller.data32"></a>`data32` | `Word32.word` |  |
| <a name="con-umpmidi2pernotemanagement"></a>`UmpMidi2PerNoteManagement` | `{group : int, channel : int, key : int, detach : bool, reset : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotemanagement.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotemanagement.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotemanagement.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotemanagement.detach"></a>`detach` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpmidi2pernotemanagement.reset"></a>`reset` | `bool` |  |
| <a name="con-umpsysex8"></a>`UmpSysEx8` | `{group : int, status : int, streamId : int, data : Word8Vector.vector}` | MT=0x5 Extended Data SysEx8 (128-bit) |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsysex8.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsysex8.status"></a>`status` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsysex8.streamid"></a>`streamId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpsysex8.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-umpflextempo"></a>`UmpFlexTempo` | `{group : int, tenNsPerQuarter : Word32.word}` | MT=0xD Flex Data (128-bit) |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextempo.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextempo.tennsperquarter"></a>`tenNsPerQuarter` | `Word32.word` |  |
| <a name="con-umpflextimesig"></a>`UmpFlexTimeSig` | `{group : int, numerator : int, denominator : int, num32nds : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextimesig.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextimesig.numerator"></a>`numerator` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextimesig.denominator"></a>`denominator` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextimesig.num32nds"></a>`num32nds` | `int` |  |
| <a name="con-umpflexkeysig"></a>`UmpFlexKeySig` | `{group : int, channel : int, sharpsFlats : int, tonicNote : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflexkeysig.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflexkeysig.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflexkeysig.sharpsflats"></a>`sharpsFlats` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflexkeysig.tonicnote"></a>`tonicNote` | `int` |  |
| <a name="con-umpflextext"></a>`UmpFlexText` | `{group : int, channel : int, format : int, status : int, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextext.group"></a>`group` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextext.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextext.format"></a>`format` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextext.status"></a>`status` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpflextext.text"></a>`text` | `string` |  |
| <a name="con-umpstartofclip"></a>`UmpStartOfClip` |  | MT=0xF UMP Stream Messages (128-bit) |
| <a name="con-umpendofclip"></a>`UmpEndOfClip` |  |  |
| <a name="con-umpendpointinfo"></a>`UmpEndpointInfo` | `{numFunctionBlocks : int, midi2Capable : bool, midi1Capable : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpendpointinfo.numfunctionblocks"></a>`numFunctionBlocks` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpendpointinfo.midi2capable"></a>`midi2Capable` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-umpendpointinfo.midi1capable"></a>`midi1Capable` | `bool` |  |
| <a name="con-umpraw"></a>`UmpRaw` | `Word32.word list` |  |

### <a name="type-clip_file"></a>`clip_file`

```sml
type clip_file = {
  dctpq : int,
  headerPackets : ump list,
  events : {delta : int, packet : ump} list
}
```

Complete MIDI 2.0 Clip File (`.midi2`, `SMF2CLIP` header + UMP packets).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clip_file.dctpq"></a>`dctpq` | `int` |  |
| <a name="fld-clip_file.headerpackets"></a>`headerPackets` | `ump list` |  |
| <a name="fld-clip_file.events"></a>`events` | `{delta : int, packet : ump} list` |  |

### <a name="type-ci_msg"></a>`ci_msg`

```sml
datatype ci_msg =
    CiDiscoveryRequest of {sourceMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}
  | CiDiscoveryReply of {sourceMuid : int, destMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}
  | CiProfileInquiry of {sourceMuid : int, destMuid : int, channel : int}
  | CiProfileSet of {sourceMuid : int, destMuid : int, channel : int, enable : bool, profileId : Word8Vector.vector}
  | CiPropertyExchange of {sourceMuid : int, destMuid : int, subId2 : int, requestId : int, header : Json.value, body : Json.value option}
  | CiProtocolNegotiation of {sourceMuid : int, destMuid : int, subId2 : int, protocolType : int, version : int}
```

Decoded MIDI-CI (Capability Inquiry, MMA M2-101-UM) message.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cidiscoveryrequest"></a>`CiDiscoveryRequest` | `{sourceMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryrequest.sourcemuid"></a>`sourceMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryrequest.manufacturer"></a>`manufacturer` | `MidiSysEx.manufacturer_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryrequest.family"></a>`family` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryrequest.model"></a>`model` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryrequest.version"></a>`version` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryrequest.cicategory"></a>`ciCategory` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryrequest.maxsysex"></a>`maxSysEx` | `int` |  |
| <a name="con-cidiscoveryreply"></a>`CiDiscoveryReply` | `{sourceMuid : int, destMuid : int, manufacturer : MidiSysEx.manufacturer_id, family : int, model : int, version : Word8Vector.vector, ciCategory : int, maxSysEx : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.sourcemuid"></a>`sourceMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.destmuid"></a>`destMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.manufacturer"></a>`manufacturer` | `MidiSysEx.manufacturer_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.family"></a>`family` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.model"></a>`model` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.version"></a>`version` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.cicategory"></a>`ciCategory` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cidiscoveryreply.maxsysex"></a>`maxSysEx` | `int` |  |
| <a name="con-ciprofileinquiry"></a>`CiProfileInquiry` | `{sourceMuid : int, destMuid : int, channel : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileinquiry.sourcemuid"></a>`sourceMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileinquiry.destmuid"></a>`destMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileinquiry.channel"></a>`channel` | `int` |  |
| <a name="con-ciprofileset"></a>`CiProfileSet` | `{sourceMuid : int, destMuid : int, channel : int, enable : bool, profileId : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileset.sourcemuid"></a>`sourceMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileset.destmuid"></a>`destMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileset.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileset.enable"></a>`enable` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprofileset.profileid"></a>`profileId` | `Word8Vector.vector` |  |
| <a name="con-cipropertyexchange"></a>`CiPropertyExchange` | `{sourceMuid : int, destMuid : int, subId2 : int, requestId : int, header : Json.value, body : Json.value option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cipropertyexchange.sourcemuid"></a>`sourceMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cipropertyexchange.destmuid"></a>`destMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cipropertyexchange.subid2"></a>`subId2` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cipropertyexchange.requestid"></a>`requestId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cipropertyexchange.header"></a>`header` | `Json.value` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cipropertyexchange.body"></a>`body` | `Json.value option` |  |
| <a name="con-ciprotocolnegotiation"></a>`CiProtocolNegotiation` | `{sourceMuid : int, destMuid : int, subId2 : int, protocolType : int, version : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprotocolnegotiation.sourcemuid"></a>`sourceMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprotocolnegotiation.destmuid"></a>`destMuid` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprotocolnegotiation.subid2"></a>`subId2` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprotocolnegotiation.protocoltype"></a>`protocolType` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ciprotocolnegotiation.version"></a>`version` | `int` |  |

## Normative MMA Appendix D.3 Value Scaling

### <a name="val-scale7to16"></a>`scale7To16`

```sml
val scale7To16 : int -> int
```

`scale7To16 v` upscales a 7-bit MIDI 1.0 value (`0..127`) to 16-bit MIDI 2.0 (`0..65535`) preserving exact min, center (`64 -> 0x8000`), and max (`127 -> 0xFFFF`).

**Example** `Midi2.scale7To16 0 = 0 andalso Midi2.scale7To16 64 = 0x8000 andalso Midi2.scale7To16 127 = 0xFFFF`

### <a name="val-downscale16to7"></a>`downscale16To7`

```sml
val downscale16To7 : int -> int
```

`downscale16To7 v` downscales a 16-bit MIDI 2.0 value to 7-bit (`v >> 9`).

**Example** `Midi2.downscale16To7 (Midi2.scale7To16 99) = 99`

### <a name="val-scale7to32"></a>`scale7To32`

```sml
val scale7To32 : int -> Word32.word
```

`scale7To32 v` upscales a 7-bit MIDI 1.0 value (`0..127`) to 32-bit MIDI 2.0 preserving center `0x80000000` and max `0xFFFFFFFF`.

**Example** `Midi2.scale7To32 64 = 0wx80000000 andalso Midi2.scale7To32 127 = 0wxFFFFFFFF`

### <a name="val-downscale32to7"></a>`downscale32To7`

```sml
val downscale32To7 : Word32.word -> int
```

`downscale32To7 w` downscales a 32-bit MIDI 2.0 value to 7-bit (`w >> 25`).

### <a name="val-scale14to32"></a>`scale14To32`

```sml
val scale14To32 : int -> Word32.word
```

`scale14To32 v` upscales a 14-bit MIDI 1.0 value (`0..16383`, center `8192`) to 32-bit MIDI 2.0.

**Example** `Midi2.scale14To32 8192 = 0wx80000000 andalso Midi2.scale14To32 16383 = 0wxFFFFFFFF`

### <a name="val-downscale32to14"></a>`downscale32To14`

```sml
val downscale32To14 : Word32.word -> int
```

`downscale32To14 w` downscales a 32-bit MIDI 2.0 value to 14-bit (`w >> 18`).

## UMP Binary Codec

### <a name="val-umpwordcount"></a>`umpWordCount`

```sml
val umpWordCount : int -> int
```

`umpWordCount mt` returns the normative word count (`1`, `2`, `3`, or `4`) for 4-bit Message Type `mt`.

**Example** `Midi2.umpWordCount 0x2 = 1 andalso Midi2.umpWordCount 0x4 = 2 andalso Midi2.umpWordCount 0xF = 4`

### <a name="val-encodeump"></a>`encodeUmp`

```sml
val encodeUmp : ump -> Word32.word list
```

`encodeUmp pkt` encodes a UMP packet into its 1..4 big-endian 32-bit words.

### <a name="val-encodeumpbytes"></a>`encodeUmpBytes`

```sml
val encodeUmpBytes : ump list -> Word8Vector.vector
```

`encodeUmpBytes pkts` encodes a UMP packet list into big-endian bytes.

### <a name="val-decodeumpbytes"></a>`decodeUmpBytes`

```sml
val decodeUmpBytes : MidiLimits.limits -> Word8Vector.vector -> ump list
```

`decodeUmpBytes limits bytes` decodes a stream of UMP packets from big-endian bytes.

## Bidirectional MIDI 1.0 \<-\> MIDI 2.0 Translation

### <a name="val-midi1toump"></a>`midi1ToUmp`

```sml
val midi1ToUmp : {group : int, upgradeToMidi2 : bool} -> MidiMsg.wire_msg -> ump list
```

`midi1ToUmp {group, upgradeToMidi2} msg` translates a MIDI 1.0 wire message into UMP packet(s).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-midi1toump.group"></a>`group` | `int` |  |
| <a name="fld-midi1toump.upgradetomidi2"></a>`upgradeToMidi2` | `bool` |  |

### <a name="val-umptomidi1"></a>`umpToMidi1`

```sml
val umpToMidi1 : ump -> MidiMsg.wire_msg list
```

`umpToMidi1 pkt` translates a UMP packet back into MIDI 1.0 wire message(s), if representable.

## MIDI 2.0 Clip File (\`.midi2\` / \`SMF2CLIP\`, MMA M2-116-UM)

### <a name="val-isclipfile"></a>`isClipFile`

```sml
val isClipFile : Word8Vector.vector -> bool
```

`isClipFile bytes` returns `true` iff `bytes` begins with the 8-byte `"SMF2CLIP"` header.

### <a name="val-parseclipbytes"></a>`parseClipBytes`

```sml
val parseClipBytes : MidiLimits.limits -> Word8Vector.vector -> clip_file
```

`parseClipBytes limits bytes` parses a `.midi2` Clip File into [`clip_file`](#type-clip_file).

### <a name="val-encodeclipbytes"></a>`encodeClipBytes`

```sml
val encodeClipBytes : clip_file -> Word8Vector.vector
```

`encodeClipBytes clip` serializes `clip` to a `.midi2` (`SMF2CLIP`) binary buffer.

### <a name="val-smftoclip"></a>`smfToClip`

```sml
val smfToClip : {upgradeToMidi2 : bool} -> MidiSmf.smf -> clip_file
```

`smfToClip {upgradeToMidi2} smf` converts an SMF 1.0 file into a MIDI 2.0 Clip File.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smftoclip.upgradetomidi2"></a>`upgradeToMidi2` | `bool` |  |

### <a name="val-cliptosmf"></a>`clipToSmf`

```sml
val clipToSmf : clip_file -> MidiSmf.smf
```

`clipToSmf clip` converts a MIDI 2.0 Clip File back into a Standard MIDI File.

## MIDI-CI (MMA M2-101-UM)

### <a name="val-encodeci"></a>`encodeCi`

```sml
val encodeCi : ci_msg -> Word8Vector.vector
```

`encodeCi msg` encodes a MIDI-CI message into a Universal Non-Real-Time SysEx payload (`7E 7F 0D ...`).

### <a name="val-decodeci"></a>`decodeCi`

```sml
val decodeCi : Word8Vector.vector -> ci_msg option
```

`decodeCi payload` decodes a MIDI-CI SysEx payload, returning `NONE` if not a MIDI-CI message.

## See also

[`MIDI_MSG`](../sig/MIDI_MSG.md), [`MIDI_SMF`](../sig/MIDI_SMF.md), [`MIDI_SYSEX`](../sig/MIDI_SYSEX.md), `JSON`

---

<sub>Generated by runedoc from lib/midi/midi2\_sig.sml; do not edit.</sub>
