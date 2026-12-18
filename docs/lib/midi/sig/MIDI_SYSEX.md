# signature MIDI_SYSEX

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI_SYSEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi\_sysex\_sig.sml](../../../../lib/midi/midi_sysex_sig.sml) |

## Synopsis

```sml
signature MIDI_SYSEX
structure MidiSysEx :> MIDI_SYSEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiSysEx`](../str/MidiSysEx.md) | MIDI 1.0 System Exclusive codecs &amp; MTC Quarter-Frame assembler (docs/plans/lib/midi.md, M2). | [lib/midi/midi\_sysex.sml](../../../../lib/midi/midi_sysex.sml) |

MIDI 1.0 System Exclusive codecs: 1- &amp; 3-byte Manufacturer IDs, Universal
Non-Real-Time (`0x7E`) &amp; Real-Time (`0x7F`) SysEx (Identity, GM1/GM2/GS/XG
Reset, Master Volume/Balance/Tuning, MTC Full Frame &amp; Quarter-Frame
assembler, MMC, MTS microtonal tuning with XOR checksum, MSC, and SDS).

## Interface

<pre>
signature MIDI_SYSEX =
sig
  datatype <a href="#type-manufacturer_id">manufacturer_id</a> =
      <a href="#con-mfrshort">MfrShort</a> of int
    | <a href="#con-mfrextended">MfrExtended</a> of int * int
    | <a href="#con-universalnonrealtime">UniversalNonRealTime</a>
    | <a href="#con-universalrealtime">UniversalRealTime</a>
  datatype <a href="#type-mmc_cmd">mmc_cmd</a> =
      <a href="#con-mmcstop">MmcStop</a>
    | <a href="#con-mmcplay">MmcPlay</a>
    | <a href="#con-mmcdeferredplay">MmcDeferredPlay</a>
    | <a href="#con-mmcfastforward">MmcFastForward</a>
    | <a href="#con-mmcrewind">MmcRewind</a>
    | <a href="#con-mmcrecordstrobe">MmcRecordStrobe</a>
    | <a href="#con-mmcrecordexit">MmcRecordExit</a>
    | <a href="#con-mmcrecordpause">MmcRecordPause</a>
    | <a href="#con-mmcpause">MmcPause</a>
    | <a href="#con-mmceject">MmcEject</a>
    | <a href="#con-mmcchase">MmcChase</a>
    | <a href="#con-mmcreset">MmcReset</a>
    | <a href="#con-mmclocate">MmcLocate</a> of MidiMsg.smpte_time
    | <a href="#con-mmcunknown">MmcUnknown</a> of int * Word8Vector.vector
  type <a href="#type-mts_entry">mts_entry</a> = {
    <a href="#fld-mts_entry.semitone">semitone</a> : int,
    <a href="#fld-mts_entry.fraction">fraction</a> : int
  }
  datatype <a href="#type-decoded">decoded</a> =
      <a href="#con-identityrequest">IdentityRequest</a> of {<a href="#fld-identityrequest.deviceid">deviceId</a> : int}
    | <a href="#con-identityreply">IdentityReply</a> of {
        <a href="#fld-identityreply.deviceid">deviceId</a> : int,
        <a href="#fld-identityreply.manufacturer">manufacturer</a> : manufacturer_id,
        <a href="#fld-identityreply.family">family</a> : int,
        <a href="#fld-identityreply.member">member</a> : int,
        <a href="#fld-identityreply.version">version</a> : Word8Vector.vector
      }
    | <a href="#con-gm1systemon">Gm1SystemOn</a> of {<a href="#fld-gm1systemon.deviceid">deviceId</a> : int}
    | <a href="#con-gmsystemoff">GmSystemOff</a> of {<a href="#fld-gmsystemoff.deviceid">deviceId</a> : int}
    | <a href="#con-gm2systemon">Gm2SystemOn</a> of {<a href="#fld-gm2systemon.deviceid">deviceId</a> : int}
    | <a href="#con-rolandgsreset">RolandGsReset</a>
    | <a href="#con-yamahaxgsystemon">YamahaXgSystemOn</a>
    | <a href="#con-mastervolume">MasterVolume</a> of {<a href="#fld-mastervolume.deviceid">deviceId</a> : int, <a href="#fld-mastervolume.value">value</a> : int}
    | <a href="#con-masterbalance">MasterBalance</a> of {<a href="#fld-masterbalance.deviceid">deviceId</a> : int, <a href="#fld-masterbalance.value">value</a> : int}
    | <a href="#con-masterfinetuning">MasterFineTuning</a> of {<a href="#fld-masterfinetuning.deviceid">deviceId</a> : int, <a href="#fld-masterfinetuning.value">value</a> : int}
    | <a href="#con-mastercoarsetuning">MasterCoarseTuning</a> of {<a href="#fld-mastercoarsetuning.deviceid">deviceId</a> : int, <a href="#fld-mastercoarsetuning.semitones">semitones</a> : int}
    | <a href="#con-mtcfullframe">MtcFullFrame</a> of {<a href="#fld-mtcfullframe.deviceid">deviceId</a> : int, <a href="#fld-mtcfullframe.time">time</a> : MidiMsg.smpte_time}
    | <a href="#con-mmc">Mmc</a> of {<a href="#fld-mmc.deviceid">deviceId</a> : int, <a href="#fld-mmc.cmd">cmd</a> : mmc_cmd}
    | <a href="#con-mtssinglenote">MtsSingleNote</a> of {
        <a href="#fld-mtssinglenote.realtime">realtime</a> : bool,
        <a href="#fld-mtssinglenote.deviceid">deviceId</a> : int,
        <a href="#fld-mtssinglenote.program">program</a> : int,
        <a href="#fld-mtssinglenote.changes">changes</a> : (int * mts_entry) list
      }
    | <a href="#con-mtsbulkdump">MtsBulkDump</a> of {
        <a href="#fld-mtsbulkdump.deviceid">deviceId</a> : int,
        <a href="#fld-mtsbulkdump.program">program</a> : int,
        <a href="#fld-mtsbulkdump.name">name</a> : string,
        <a href="#fld-mtsbulkdump.entries">entries</a> : mts_entry vector
      }
    | <a href="#con-mtsscaleoctave1byte">MtsScaleOctave1Byte</a> of {
        <a href="#fld-mtsscaleoctave1byte.realtime">realtime</a> : bool,
        <a href="#fld-mtsscaleoctave1byte.deviceid">deviceId</a> : int,
        <a href="#fld-mtsscaleoctave1byte.channelmask">channelMask</a> : int,
        <a href="#fld-mtsscaleoctave1byte.offsetscents">offsetsCents</a> : int vector
      }
    | <a href="#con-msc">Msc</a> of {<a href="#fld-msc.deviceid">deviceId</a> : int, <a href="#fld-msc.format">format</a> : int, <a href="#fld-msc.command">command</a> : int, <a href="#fld-msc.data">data</a> : Word8Vector.vector}
    | <a href="#con-vendorsysex">VendorSysEx</a> of {<a href="#fld-vendorsysex.manufacturer">manufacturer</a> : manufacturer_id, <a href="#fld-vendorsysex.data">data</a> : Word8Vector.vector}
  type <a href="#type-mtc_assembler">mtc_assembler</a>
  val <a href="#val-decode">decode</a> : Word8Vector.vector -&gt; decoded
  val <a href="#val-encode">encode</a> : decoded -&gt; Word8Vector.vector
  val <a href="#val-manufacturername">manufacturerName</a> : manufacturer_id -&gt; string option
  val <a href="#val-mtsentrytohz">mtsEntryToHz</a> : mts_entry -&gt; real
  val <a href="#val-hztomtsentry">hzToMtsEntry</a> : real -&gt; mts_entry
  val <a href="#val-newmtcassembler">newMtcAssembler</a> : unit -&gt; mtc_assembler
  val <a href="#val-feedmtcquarterframe">feedMtcQuarterFrame</a> : mtc_assembler * {<a href="#fld-feedmtcquarterframe.msgtype">msgType</a> : int, <a href="#fld-feedmtcquarterframe.nibble">nibble</a> : int} -&gt; mtc_assembler * MidiMsg.smpte_time option
end
</pre>

### <a name="type-manufacturer_id"></a>`manufacturer_id`

```sml
datatype manufacturer_id =
    MfrShort of int
  | MfrExtended of int * int
  | UniversalNonRealTime
  | UniversalRealTime
```

MIDI Manufacturer ID (`0x01..0x7D`, 3-byte extended `0x00 xx yy`, or Universal `0x7E`/`0x7F`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mfrshort"></a>`MfrShort` | `int` |  |
| <a name="con-mfrextended"></a>`MfrExtended` | `int * int` |  |
| <a name="con-universalnonrealtime"></a>`UniversalNonRealTime` |  |  |
| <a name="con-universalrealtime"></a>`UniversalRealTime` |  |  |

### <a name="type-mmc_cmd"></a>`mmc_cmd`

```sml
datatype mmc_cmd =
    MmcStop
  | MmcPlay
  | MmcDeferredPlay
  | MmcFastForward
  | MmcRewind
  | MmcRecordStrobe
  | MmcRecordExit
  | MmcRecordPause
  | MmcPause
  | MmcEject
  | MmcChase
  | MmcReset
  | MmcLocate of MidiMsg.smpte_time
  | MmcUnknown of int * Word8Vector.vector
```

MIDI Machine Control (MMC) command codes (`7F dev 06 cmd`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mmcstop"></a>`MmcStop` |  |  |
| <a name="con-mmcplay"></a>`MmcPlay` |  |  |
| <a name="con-mmcdeferredplay"></a>`MmcDeferredPlay` |  |  |
| <a name="con-mmcfastforward"></a>`MmcFastForward` |  |  |
| <a name="con-mmcrewind"></a>`MmcRewind` |  |  |
| <a name="con-mmcrecordstrobe"></a>`MmcRecordStrobe` |  |  |
| <a name="con-mmcrecordexit"></a>`MmcRecordExit` |  |  |
| <a name="con-mmcrecordpause"></a>`MmcRecordPause` |  |  |
| <a name="con-mmcpause"></a>`MmcPause` |  |  |
| <a name="con-mmceject"></a>`MmcEject` |  |  |
| <a name="con-mmcchase"></a>`MmcChase` |  |  |
| <a name="con-mmcreset"></a>`MmcReset` |  |  |
| <a name="con-mmclocate"></a>`MmcLocate` | `MidiMsg.smpte_time` |  |
| <a name="con-mmcunknown"></a>`MmcUnknown` | `int * Word8Vector.vector` |  |

### <a name="type-mts_entry"></a>`mts_entry`

```sml
type mts_entry = {
  semitone : int,
  fraction : int
}
```

One MIDI Tuning Standard (MTS) 3-byte pitch entry (`semitone`, `cents` in `0..16383` \= `1/16384` semitone; `0x7F 0x7F 0x7F` \= no change).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mts_entry.semitone"></a>`semitone` | `int` |  |
| <a name="fld-mts_entry.fraction"></a>`fraction` | `int` | 14-bit 0..16383 |

### <a name="type-decoded"></a>`decoded`

```sml
datatype decoded =
    IdentityRequest of {deviceId : int}
  | IdentityReply of {
      deviceId : int,
      manufacturer : manufacturer_id,
      family : int,
      member : int,
      version : Word8Vector.vector
    }
  | Gm1SystemOn of {deviceId : int}
  | GmSystemOff of {deviceId : int}
  | Gm2SystemOn of {deviceId : int}
  | RolandGsReset
  | YamahaXgSystemOn
  | MasterVolume of {deviceId : int, value : int}
  | MasterBalance of {deviceId : int, value : int}
  | MasterFineTuning of {deviceId : int, value : int}
  | MasterCoarseTuning of {deviceId : int, semitones : int}
  | MtcFullFrame of {deviceId : int, time : MidiMsg.smpte_time}
  | Mmc of {deviceId : int, cmd : mmc_cmd}
  | MtsSingleNote of {
      realtime : bool,
      deviceId : int,
      program : int,
      changes : (int * mts_entry) list
    }
  | MtsBulkDump of {
      deviceId : int,
      program : int,
      name : string,
      entries : mts_entry vector
    }
  | MtsScaleOctave1Byte of {
      realtime : bool,
      deviceId : int,
      channelMask : int,
      offsetsCents : int vector
    }
  | Msc of {deviceId : int, format : int, command : int, data : Word8Vector.vector}
  | VendorSysEx of {manufacturer : manufacturer_id, data : Word8Vector.vector}
```

Decoded Universal &amp; Vendor SysEx message.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-identityrequest"></a>`IdentityRequest` | `{deviceId : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-identityrequest.deviceid"></a>`deviceId` | `int` |  |
| <a name="con-identityreply"></a>`IdentityReply` | `{ deviceId : int, manufacturer : manufacturer_id, family : int, member : int, version : Word8Vector.vector }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-identityreply.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-identityreply.manufacturer"></a>`manufacturer` | `manufacturer_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-identityreply.family"></a>`family` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-identityreply.member"></a>`member` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-identityreply.version"></a>`version` | `Word8Vector.vector` |  |
| <a name="con-gm1systemon"></a>`Gm1SystemOn` | `{deviceId : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gm1systemon.deviceid"></a>`deviceId` | `int` |  |
| <a name="con-gmsystemoff"></a>`GmSystemOff` | `{deviceId : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gmsystemoff.deviceid"></a>`deviceId` | `int` |  |
| <a name="con-gm2systemon"></a>`Gm2SystemOn` | `{deviceId : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gm2systemon.deviceid"></a>`deviceId` | `int` |  |
| <a name="con-rolandgsreset"></a>`RolandGsReset` |  |  |
| <a name="con-yamahaxgsystemon"></a>`YamahaXgSystemOn` |  |  |
| <a name="con-mastervolume"></a>`MasterVolume` | `{deviceId : int, value : int}` | 14-bit 0..16383 |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mastervolume.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mastervolume.value"></a>`value` | `int` |  |
| <a name="con-masterbalance"></a>`MasterBalance` | `{deviceId : int, value : int}` | 14-bit 0..16383 |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-masterbalance.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-masterbalance.value"></a>`value` | `int` |  |
| <a name="con-masterfinetuning"></a>`MasterFineTuning` | `{deviceId : int, value : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-masterfinetuning.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-masterfinetuning.value"></a>`value` | `int` |  |
| <a name="con-mastercoarsetuning"></a>`MasterCoarseTuning` | `{deviceId : int, semitones : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mastercoarsetuning.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mastercoarsetuning.semitones"></a>`semitones` | `int` |  |
| <a name="con-mtcfullframe"></a>`MtcFullFrame` | `{deviceId : int, time : MidiMsg.smpte_time}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtcfullframe.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtcfullframe.time"></a>`time` | `MidiMsg.smpte_time` |  |
| <a name="con-mmc"></a>`Mmc` | `{deviceId : int, cmd : mmc_cmd}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmc.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmc.cmd"></a>`cmd` | `mmc_cmd` |  |
| <a name="con-mtssinglenote"></a>`MtsSingleNote` | `{ realtime : bool, deviceId : int, program : int, changes : (int * mts_entry) list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtssinglenote.realtime"></a>`realtime` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtssinglenote.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtssinglenote.program"></a>`program` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtssinglenote.changes"></a>`changes` | `(int * mts_entry) list` |  |
| <a name="con-mtsbulkdump"></a>`MtsBulkDump` | `{ deviceId : int, program : int, name : string, entries : mts_entry vector }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsbulkdump.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsbulkdump.program"></a>`program` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsbulkdump.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsbulkdump.entries"></a>`entries` | `mts_entry vector` |  |
| <a name="con-mtsscaleoctave1byte"></a>`MtsScaleOctave1Byte` | `{ realtime : bool, deviceId : int, channelMask : int, offsetsCents : int vector }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsscaleoctave1byte.realtime"></a>`realtime` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsscaleoctave1byte.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsscaleoctave1byte.channelmask"></a>`channelMask` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtsscaleoctave1byte.offsetscents"></a>`offsetsCents` | `int vector` | 12 values in \~64..+63 cents |
| <a name="con-msc"></a>`Msc` | `{deviceId : int, format : int, command : int, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msc.deviceid"></a>`deviceId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msc.format"></a>`format` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msc.command"></a>`command` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msc.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="con-vendorsysex"></a>`VendorSysEx` | `{manufacturer : manufacturer_id, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vendorsysex.manufacturer"></a>`manufacturer` | `manufacturer_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vendorsysex.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-mtc_assembler"></a>`mtc_assembler`

```sml
type mtc_assembler
```

Stateful 8-message MIDI Time Code (MTC) Quarter-Frame assembler.

### <a name="val-decode"></a>`decode`

```sml
val decode : Word8Vector.vector -> decoded
```

`decode payload` decodes a SysEx payload (without leading `0xF0` or trailing `0xF7`).

### <a name="val-encode"></a>`encode`

```sml
val encode : decoded -> Word8Vector.vector
```

`encode msg` encodes `msg` into a SysEx payload (without leading `0xF0` or trailing `0xF7`).

### <a name="val-manufacturername"></a>`manufacturerName`

```sml
val manufacturerName : manufacturer_id -> string option
```

`manufacturerName m` returns the known MMA manufacturer name for `m`, if recognized.

**Example** `MidiSysEx.manufacturerName (MidiSysEx.MfrShort 0x41) = SOME "Roland"`

### <a name="val-mtsentrytohz"></a>`mtsEntryToHz`

```sml
val mtsEntryToHz : mts_entry -> real
```

`mtsEntryToHz entry` converts an MTS tuning entry to frequency in Hz (`A4 = 440.0` Hz).

**Example** `Real.abs (MidiSysEx.mtsEntryToHz {semitone = 69, fraction = 0} - 440.0) < 1e~9`

### <a name="val-hztomtsentry"></a>`hzToMtsEntry`

```sml
val hzToMtsEntry : real -> mts_entry
```

`hzToMtsEntry hz` encodes a positive frequency in Hz into its nearest 3-byte MTS tuning entry.

### <a name="val-newmtcassembler"></a>`newMtcAssembler`

```sml
val newMtcAssembler : unit -> mtc_assembler
```

`newMtcAssembler ()` returns an initial empty MTC Quarter-Frame assembler.

### <a name="val-feedmtcquarterframe"></a>`feedMtcQuarterFrame`

```sml
val feedMtcQuarterFrame : mtc_assembler * {msgType : int, nibble : int} -> mtc_assembler * MidiMsg.smpte_time option
```

`feedMtcQuarterFrame (asm, {msgType, nibble})` feeds one `0xF1` Quarter-Frame message, returning `(asm', SOME time)` once a full 8-piece frame is assembled.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feedmtcquarterframe.msgtype"></a>`msgType` | `int` |  |
| <a name="fld-feedmtcquarterframe.nibble"></a>`nibble` | `int` |  |

## See also

[`MIDI_MSG`](../sig/MIDI_MSG.md), [`MIDI_WIRE`](../sig/MIDI_WIRE.md), [`MIDI_TIMELINE`](../sig/MIDI_TIMELINE.md)

---

<sub>Generated by runedoc from lib/midi/midi\_sysex\_sig.sml; do not edit.</sub>
