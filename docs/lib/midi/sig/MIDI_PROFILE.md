# signature MIDI_PROFILE

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI_PROFILE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi\_profile\_sig.sml](../../../../lib/midi/midi_profile_sig.sml) |

## Synopsis

```sml
signature MIDI_PROFILE
structure MidiProfile :> MIDI_PROFILE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiProfile`](../str/MidiProfile.md) | Stateful MIDI 1.0 RPN, NRPN, and MPE (MIDI Polyphonic Expression) engines (docs/plans/lib/midi.md, M3). | [lib/midi/midi\_profile.sml](../../../../lib/midi/midi_profile.sml) |

Stateful MIDI 1.0 Registered Parameter Number (RPN), Non-Registered Parameter
Number (NRPN), and MIDI Polyphonic Expression (MPE, MMA 2018) state machines.

## Contents

[MPE (MIDI Polyphonic Expression, MMA 2018)](#mpe-midi-polyphonic-expression-mma-2018)

## Interface

<pre>
signature MIDI_PROFILE =
sig
  datatype <a href="#type-param_event">param_event</a> =
      <a href="#con-rpnpitchbendsensitivity">RpnPitchBendSensitivity</a> of {<a href="#fld-rpnpitchbendsensitivity.channel">channel</a> : int, <a href="#fld-rpnpitchbendsensitivity.semitones">semitones</a> : int, <a href="#fld-rpnpitchbendsensitivity.cents">cents</a> : int}
    | <a href="#con-rpnfinetuning">RpnFineTuning</a> of {<a href="#fld-rpnfinetuning.channel">channel</a> : int, <a href="#fld-rpnfinetuning.value14">value14</a> : int}
    | <a href="#con-rpncoarsetuning">RpnCoarseTuning</a> of {<a href="#fld-rpncoarsetuning.channel">channel</a> : int, <a href="#fld-rpncoarsetuning.semitones">semitones</a> : int}
    | <a href="#con-rpntuningprogram">RpnTuningProgram</a> of {<a href="#fld-rpntuningprogram.channel">channel</a> : int, <a href="#fld-rpntuningprogram.program">program</a> : int}
    | <a href="#con-rpntuningbank">RpnTuningBank</a> of {<a href="#fld-rpntuningbank.channel">channel</a> : int, <a href="#fld-rpntuningbank.bank">bank</a> : int}
    | <a href="#con-rpnmoddepthrange">RpnModDepthRange</a> of {<a href="#fld-rpnmoddepthrange.channel">channel</a> : int, <a href="#fld-rpnmoddepthrange.value14">value14</a> : int}
    | <a href="#con-rpnmpeconfig">RpnMpeConfig</a> of {<a href="#fld-rpnmpeconfig.channel">channel</a> : int, <a href="#fld-rpnmpeconfig.memberchannels">memberChannels</a> : int}
    | <a href="#con-rpnraw">RpnRaw</a> of {<a href="#fld-rpnraw.channel">channel</a> : int, <a href="#fld-rpnraw.msb">msb</a> : int, <a href="#fld-rpnraw.lsb">lsb</a> : int, <a href="#fld-rpnraw.datamsb">dataMsb</a> : int, <a href="#fld-rpnraw.datalsb">dataLsb</a> : int option}
    | <a href="#con-nrpnraw">NrpnRaw</a> of {<a href="#fld-nrpnraw.channel">channel</a> : int, <a href="#fld-nrpnraw.msb">msb</a> : int, <a href="#fld-nrpnraw.lsb">lsb</a> : int, <a href="#fld-nrpnraw.datamsb">dataMsb</a> : int, <a href="#fld-nrpnraw.datalsb">dataLsb</a> : int option}
  type <a href="#type-param_state">param_state</a>
  val <a href="#val-newparamstate">newParamState</a> : unit -&gt; param_state
  val <a href="#val-feedparam">feedParam</a> : param_state * MidiMsg.channel_msg -&gt; param_state * param_event option
  val <a href="#val-encoderpn">encodeRpn</a> : {
    <a href="#fld-encoderpn.channel">channel</a> : int,
    <a href="#fld-encoderpn.msb">msb</a> : int,
    <a href="#fld-encoderpn.lsb">lsb</a> : int,
    <a href="#fld-encoderpn.datamsb">dataMsb</a> : int,
    <a href="#fld-encoderpn.datalsb">dataLsb</a> : int option,
    <a href="#fld-encoderpn.sendnull">sendNull</a> : bool
  } -&gt; MidiMsg.channel_msg list
  val <a href="#val-encodenrpn">encodeNrpn</a> : {
    <a href="#fld-encodenrpn.channel">channel</a> : int,
    <a href="#fld-encodenrpn.msb">msb</a> : int,
    <a href="#fld-encodenrpn.lsb">lsb</a> : int,
    <a href="#fld-encodenrpn.datamsb">dataMsb</a> : int,
    <a href="#fld-encodenrpn.datalsb">dataLsb</a> : int option,
    <a href="#fld-encodenrpn.sendnull">sendNull</a> : bool
  } -&gt; MidiMsg.channel_msg list
  val <a href="#val-encodepitchbendsensitivity">encodePitchBendSensitivity</a> : {<a href="#fld-encodepitchbendsensitivity.channel">channel</a> : int, <a href="#fld-encodepitchbendsensitivity.semitones">semitones</a> : int, <a href="#fld-encodepitchbendsensitivity.cents">cents</a> : int} -&gt; MidiMsg.channel_msg list
  datatype <a href="#type-mpe_zone">mpe_zone</a> = <a href="#con-lowerzone">LowerZone</a> | <a href="#con-upperzone">UpperZone</a>
  type <a href="#type-mpe_state">mpe_state</a>
  val <a href="#val-newmpe">newMpe</a> : {<a href="#fld-newmpe.lowermembers">lowerMembers</a> : int, <a href="#fld-newmpe.uppermembers">upperMembers</a> : int} -&gt; mpe_state
  val <a href="#val-encodempeconfig">encodeMpeConfig</a> : mpe_zone * int -&gt; MidiMsg.channel_msg list
  val <a href="#val-memberchannels">memberChannels</a> : mpe_state * mpe_zone -&gt; int list
  val <a href="#val-allocatevoice">allocateVoice</a> : mpe_state * mpe_zone * int -&gt; mpe_state * int option
  val <a href="#val-releasevoice">releaseVoice</a> : mpe_state * int * int -&gt; mpe_state
end
</pre>

### <a name="type-param_event"></a>`param_event`

```sml
datatype param_event =
    RpnPitchBendSensitivity of {channel : int, semitones : int, cents : int}
  | RpnFineTuning of {channel : int, value14 : int}
  | RpnCoarseTuning of {channel : int, semitones : int}
  | RpnTuningProgram of {channel : int, program : int}
  | RpnTuningBank of {channel : int, bank : int}
  | RpnModDepthRange of {channel : int, value14 : int}
  | RpnMpeConfig of {channel : int, memberChannels : int}
  | RpnRaw of {channel : int, msb : int, lsb : int, dataMsb : int, dataLsb : int option}
  | NrpnRaw of {channel : int, msb : int, lsb : int, dataMsb : int, dataLsb : int option}
```

Decoded RPN / NRPN parameter update emitted by the parameter decoder.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rpnpitchbendsensitivity"></a>`RpnPitchBendSensitivity` | `{channel : int, semitones : int, cents : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnpitchbendsensitivity.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnpitchbendsensitivity.semitones"></a>`semitones` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnpitchbendsensitivity.cents"></a>`cents` | `int` |  |
| <a name="con-rpnfinetuning"></a>`RpnFineTuning` | `{channel : int, value14 : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnfinetuning.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnfinetuning.value14"></a>`value14` | `int` |  |
| <a name="con-rpncoarsetuning"></a>`RpnCoarseTuning` | `{channel : int, semitones : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpncoarsetuning.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpncoarsetuning.semitones"></a>`semitones` | `int` |  |
| <a name="con-rpntuningprogram"></a>`RpnTuningProgram` | `{channel : int, program : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpntuningprogram.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpntuningprogram.program"></a>`program` | `int` |  |
| <a name="con-rpntuningbank"></a>`RpnTuningBank` | `{channel : int, bank : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpntuningbank.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpntuningbank.bank"></a>`bank` | `int` |  |
| <a name="con-rpnmoddepthrange"></a>`RpnModDepthRange` | `{channel : int, value14 : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnmoddepthrange.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnmoddepthrange.value14"></a>`value14` | `int` |  |
| <a name="con-rpnmpeconfig"></a>`RpnMpeConfig` | `{channel : int, memberChannels : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnmpeconfig.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnmpeconfig.memberchannels"></a>`memberChannels` | `int` |  |
| <a name="con-rpnraw"></a>`RpnRaw` | `{channel : int, msb : int, lsb : int, dataMsb : int, dataLsb : int option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnraw.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnraw.msb"></a>`msb` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnraw.lsb"></a>`lsb` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnraw.datamsb"></a>`dataMsb` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rpnraw.datalsb"></a>`dataLsb` | `int option` |  |
| <a name="con-nrpnraw"></a>`NrpnRaw` | `{channel : int, msb : int, lsb : int, dataMsb : int, dataLsb : int option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nrpnraw.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nrpnraw.msb"></a>`msb` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nrpnraw.lsb"></a>`lsb` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nrpnraw.datamsb"></a>`dataMsb` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-nrpnraw.datalsb"></a>`dataLsb` | `int option` |  |

### <a name="type-param_state"></a>`param_state`

```sml
type param_state
```

Immutable per-channel RPN/NRPN decoder state across all 16 MIDI channels.

### <a name="val-newparamstate"></a>`newParamState`

```sml
val newParamState : unit -> param_state
```

`newParamState ()` initializes clean RPN/NRPN state across channels `0..15`.

### <a name="val-feedparam"></a>`feedParam`

```sml
val feedParam : param_state * MidiMsg.channel_msg -> param_state * param_event option
```

`feedParam (st, msg)` processes a `ControlChange` message, returning `(st', SOME param_event)` when Data Entry updates the selected RPN/NRPN.

### <a name="val-encoderpn"></a>`encodeRpn`

```sml
val encodeRpn : {
  channel : int,
  msb : int,
  lsb : int,
  dataMsb : int,
  dataLsb : int option,
  sendNull : bool
} -> MidiMsg.channel_msg list
```

`encodeRpn {channel, msb, lsb, dataMsb, dataLsb, sendNull}` emits the CC sequence (`101`, `100`, `6`, optional `38`, optional RPN Null `127/127`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encoderpn.channel"></a>`channel` | `int` |  |
| <a name="fld-encoderpn.msb"></a>`msb` | `int` |  |
| <a name="fld-encoderpn.lsb"></a>`lsb` | `int` |  |
| <a name="fld-encoderpn.datamsb"></a>`dataMsb` | `int` |  |
| <a name="fld-encoderpn.datalsb"></a>`dataLsb` | `int option` |  |
| <a name="fld-encoderpn.sendnull"></a>`sendNull` | `bool` |  |

### <a name="val-encodenrpn"></a>`encodeNrpn`

```sml
val encodeNrpn : {
  channel : int,
  msb : int,
  lsb : int,
  dataMsb : int,
  dataLsb : int option,
  sendNull : bool
} -> MidiMsg.channel_msg list
```

`encodeNrpn {channel, msb, lsb, dataMsb, dataLsb, sendNull}` emits the NRPN CC sequence (`99`, `98`, `6`, optional `38`, optional RPN Null).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodenrpn.channel"></a>`channel` | `int` |  |
| <a name="fld-encodenrpn.msb"></a>`msb` | `int` |  |
| <a name="fld-encodenrpn.lsb"></a>`lsb` | `int` |  |
| <a name="fld-encodenrpn.datamsb"></a>`dataMsb` | `int` |  |
| <a name="fld-encodenrpn.datalsb"></a>`dataLsb` | `int option` |  |
| <a name="fld-encodenrpn.sendnull"></a>`sendNull` | `bool` |  |

### <a name="val-encodepitchbendsensitivity"></a>`encodePitchBendSensitivity`

```sml
val encodePitchBendSensitivity : {channel : int, semitones : int, cents : int} -> MidiMsg.channel_msg list
```

`encodePitchBendSensitivity {channel, semitones, cents}` builds the RPN `0,0` CC sequence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodepitchbendsensitivity.channel"></a>`channel` | `int` |  |
| <a name="fld-encodepitchbendsensitivity.semitones"></a>`semitones` | `int` |  |
| <a name="fld-encodepitchbendsensitivity.cents"></a>`cents` | `int` |  |

## MPE (MIDI Polyphonic Expression, MMA 2018)

### <a name="type-mpe_zone"></a>`mpe_zone`

```sml
datatype mpe_zone = LowerZone | UpperZone
```

MPE Zone selector ([`LowerZone`](#con-lowerzone) master channel `0`, [`UpperZone`](#con-upperzone) master channel `15`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lowerzone"></a>`LowerZone` |  |  |
| <a name="con-upperzone"></a>`UpperZone` |  |  |

### <a name="type-mpe_state"></a>`mpe_state`

```sml
type mpe_state
```

Immutable MPE configuration and polyphonic channel voice allocator state.

### <a name="val-newmpe"></a>`newMpe`

```sml
val newMpe : {lowerMembers : int, upperMembers : int} -> mpe_state
```

`newMpe {lowerMembers, upperMembers}` initializes MPE zones (`0..15` member channels; Lower + Upper `<= 14`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newmpe.lowermembers"></a>`lowerMembers` | `int` |  |
| <a name="fld-newmpe.uppermembers"></a>`upperMembers` | `int` |  |

### <a name="val-encodempeconfig"></a>`encodeMpeConfig`

```sml
val encodeMpeConfig : mpe_zone * int -> MidiMsg.channel_msg list
```

`encodeMpeConfig (zone, memberCount)` builds the MPE Configuration Message (MCM, RPN `0,6`) on the zone's master channel.

### <a name="val-memberchannels"></a>`memberChannels`

```sml
val memberChannels : mpe_state * mpe_zone -> int list
```

`memberChannels (st, zone)` returns the list of 0-based member channels active in `zone`.

### <a name="val-allocatevoice"></a>`allocateVoice`

```sml
val allocateVoice : mpe_state * mpe_zone * int -> mpe_state * int option
```

`allocateVoice (st, zone, key)` allocates an MPE member channel for `key`, returning `(st', SOME channel)` or `(st, NONE)` if `zone` is disabled.

### <a name="val-releasevoice"></a>`releaseVoice`

```sml
val releaseVoice : mpe_state * int * int -> mpe_state
```

`releaseVoice (st, channel, key)` marks `(channel, key)` inactive for reuse by [`allocateVoice`](#val-allocatevoice).

## See also

[`MIDI_MSG`](../sig/MIDI_MSG.md), [`MIDI_WIRE`](../sig/MIDI_WIRE.md)

---

<sub>Generated by runedoc from lib/midi/midi\_profile\_sig.sml; do not edit.</sub>
