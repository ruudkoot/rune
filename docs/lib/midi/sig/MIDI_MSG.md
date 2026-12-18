# signature MIDI_MSG

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI_MSG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi\_msg\_sig.sml](../../../../lib/midi/midi_msg_sig.sml) |

## Synopsis

```sml
signature MIDI_MSG
structure MidiMsg :> MIDI_MSG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiMsg`](../str/MidiMsg.md) | MIDI 1.0 channel, system, SysEx, and SMF meta event data model (docs/plans/lib/midi.md, M2). | [lib/midi/midi\_msg.sml](../../../../lib/midi/midi_msg.sml) |

Complete MIDI 1.0 message model: Channel Voice, Channel Mode, System Common,
System Real-Time, System Exclusive, all 16+ Standard MIDI File Meta Events,
14-bit value packing, and pitch-name helpers.

## Contents

[Packing, Validation &amp; Musical Helpers](#packing-validation--musical-helpers)

## Interface

<pre>
signature MIDI_MSG =
sig
  datatype <a href="#type-smpte_rate">smpte_rate</a> =
      <a href="#con-fps24">Fps24</a>
    | <a href="#con-fps25">Fps25</a>
    | <a href="#con-fps29_97drop">Fps29_97Drop</a>
    | <a href="#con-fps30">Fps30</a>
  type <a href="#type-smpte_time">smpte_time</a> = {
    <a href="#fld-smpte_time.rate">rate</a> : smpte_rate,
    <a href="#fld-smpte_time.hours">hours</a> : int,
    <a href="#fld-smpte_time.minutes">minutes</a> : int,
    <a href="#fld-smpte_time.seconds">seconds</a> : int,
    <a href="#fld-smpte_time.frames">frames</a> : int,
    <a href="#fld-smpte_time.subframes">subframes</a> : int
  }
  datatype <a href="#type-channel_msg">channel_msg</a> =
      <a href="#con-noteoff">NoteOff</a> of {<a href="#fld-noteoff.channel">channel</a> : int, <a href="#fld-noteoff.key">key</a> : int, <a href="#fld-noteoff.velocity">velocity</a> : int}
    | <a href="#con-noteon">NoteOn</a> of {<a href="#fld-noteon.channel">channel</a> : int, <a href="#fld-noteon.key">key</a> : int, <a href="#fld-noteon.velocity">velocity</a> : int}
    | <a href="#con-polypressure">PolyPressure</a> of {<a href="#fld-polypressure.channel">channel</a> : int, <a href="#fld-polypressure.key">key</a> : int, <a href="#fld-polypressure.pressure">pressure</a> : int}
    | <a href="#con-controlchange">ControlChange</a> of {<a href="#fld-controlchange.channel">channel</a> : int, <a href="#fld-controlchange.controller">controller</a> : int, <a href="#fld-controlchange.value">value</a> : int}
    | <a href="#con-programchange">ProgramChange</a> of {<a href="#fld-programchange.channel">channel</a> : int, <a href="#fld-programchange.program">program</a> : int}
    | <a href="#con-channelpressure">ChannelPressure</a> of {<a href="#fld-channelpressure.channel">channel</a> : int, <a href="#fld-channelpressure.pressure">pressure</a> : int}
    | <a href="#con-pitchbend">PitchBend</a> of {<a href="#fld-pitchbend.channel">channel</a> : int, <a href="#fld-pitchbend.value">value</a> : int}
  datatype <a href="#type-system_msg">system_msg</a> =
      <a href="#con-mtcquarterframe">MtcQuarterFrame</a> of {<a href="#fld-mtcquarterframe.msgtype">msgType</a> : int, <a href="#fld-mtcquarterframe.nibble">nibble</a> : int}
    | <a href="#con-songposition">SongPosition</a> of int
    | <a href="#con-songselect">SongSelect</a> of int
    | <a href="#con-tunerequest">TuneRequest</a>
    | <a href="#con-timingclock">TimingClock</a>
    | <a href="#con-start">Start</a>
    | <a href="#con-continue">Continue</a>
    | <a href="#con-stop">Stop</a>
    | <a href="#con-activesensing">ActiveSensing</a>
    | <a href="#con-systemreset">SystemReset</a>
  datatype <a href="#type-wire_msg">wire_msg</a> =
      <a href="#con-channelmsg">ChannelMsg</a> of channel_msg
    | <a href="#con-systemmsg">SystemMsg</a> of system_msg
    | <a href="#con-sysex">SysEx</a> of Word8Vector.vector
  datatype <a href="#type-text_kind">text_kind</a> =
      <a href="#con-textevent">TextEvent</a>
    | <a href="#con-copyright">Copyright</a>
    | <a href="#con-trackname">TrackName</a>
    | <a href="#con-instrumentname">InstrumentName</a>
    | <a href="#con-lyric">Lyric</a>
    | <a href="#con-marker">Marker</a>
    | <a href="#con-cuepoint">CuePoint</a>
    | <a href="#con-programname">ProgramName</a>
    | <a href="#con-devicename">DeviceName</a>
  datatype <a href="#type-meta_event">meta_event</a> =
      <a href="#con-metasequencenumber">MetaSequenceNumber</a> of int option
    | <a href="#con-metatext">MetaText</a> of {<a href="#fld-metatext.kind">kind</a> : text_kind, <a href="#fld-metatext.raw">raw</a> : Word8Vector.vector, <a href="#fld-metatext.text">text</a> : string}
    | <a href="#con-metachannelprefix">MetaChannelPrefix</a> of int
    | <a href="#con-metaport">MetaPort</a> of int
    | <a href="#con-metaendoftrack">MetaEndOfTrack</a>
    | <a href="#con-metatempo">MetaTempo</a> of int
    | <a href="#con-metasmpteoffset">MetaSmpteOffset</a> of smpte_time
    | <a href="#con-metatimesignature">MetaTimeSignature</a> of {
        <a href="#fld-metatimesignature.numerator">numerator</a> : int,
        <a href="#fld-metatimesignature.denomexp">denomExp</a> : int,
        <a href="#fld-metatimesignature.clocksperclick">clocksPerClick</a> : int,
        <a href="#fld-metatimesignature.thirtysecondsperquarter">thirtySecondsPerQuarter</a> : int
      }
    | <a href="#con-metakeysignature">MetaKeySignature</a> of {<a href="#fld-metakeysignature.sharpsflats">sharpsFlats</a> : int, <a href="#fld-metakeysignature.isminor">isMinor</a> : bool}
    | <a href="#con-metasequencerspecific">MetaSequencerSpecific</a> of Word8Vector.vector
    | <a href="#con-metaunknown">MetaUnknown</a> of {<a href="#fld-metaunknown.tag">tag</a> : int, <a href="#fld-metaunknown.data">data</a> : Word8Vector.vector}
  datatype <a href="#type-smf_event">smf_event</a> =
      <a href="#con-smfchannel">SmfChannel</a> of channel_msg
    | <a href="#con-smfsysex">SmfSysEx</a> of Word8Vector.vector
    | <a href="#con-smfescape">SmfEscape</a> of Word8Vector.vector
    | <a href="#con-smfmeta">SmfMeta</a> of meta_event
  val <a href="#val-pitchbendcenter">pitchBendCenter</a> : int
  val <a href="#val-pack14">pack14</a> : {<a href="#fld-pack14.msb">msb</a> : int, <a href="#fld-pack14.lsb">lsb</a> : int} -&gt; int
  val <a href="#val-unpack14">unpack14</a> : int -&gt; {<a href="#fld-unpack14.msb">msb</a> : int, <a href="#fld-unpack14.lsb">lsb</a> : int}
  val <a href="#val-signedpitchbend">signedPitchBend</a> : int -&gt; int
  val <a href="#val-unsignedpitchbend">unsignedPitchBend</a> : int -&gt; int
  val <a href="#val-bpmtomicros">bpmToMicros</a> : real -&gt; int
  val <a href="#val-microstobpm">microsToBpm</a> : int -&gt; real
  val <a href="#val-notename">noteName</a> : int -&gt; string option
  val <a href="#val-parsenotename">parseNoteName</a> : string -&gt; int option
  val <a href="#val-keysignaturename">keySignatureName</a> : {<a href="#fld-keysignaturename.sharpsflats">sharpsFlats</a> : int, <a href="#fld-keysignaturename.isminor">isMinor</a> : bool} -&gt; string
  val <a href="#val-isnoteoff">isNoteOff</a> : channel_msg -&gt; bool
  val <a href="#val-channelof">channelOf</a> : channel_msg -&gt; int
  val <a href="#val-statusbyte">statusByte</a> : channel_msg -&gt; Word8.word
  val <a href="#val-textkindtag">textKindTag</a> : text_kind -&gt; int
  val <a href="#val-textkindfromtag">textKindFromTag</a> : int -&gt; text_kind option
  val <a href="#val-metatext">metaText</a> : text_kind * string -&gt; meta_event
  val <a href="#val-smpteratefps">smpteRateFps</a> : smpte_rate -&gt; real
  val <a href="#val-isvalidchannelmsg">isValidChannelMsg</a> : channel_msg -&gt; bool
end
</pre>

### <a name="type-smpte_rate"></a>`smpte_rate`

```sml
datatype smpte_rate =
    Fps24
  | Fps25
  | Fps29_97Drop
  | Fps30
```

SMPTE frame-rate codes used in MTC and SMF SMPTE offset/division.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fps24"></a>`Fps24` |  |  |
| <a name="con-fps25"></a>`Fps25` |  |  |
| <a name="con-fps29_97drop"></a>`Fps29_97Drop` |  |  |
| <a name="con-fps30"></a>`Fps30` |  |  |

### <a name="type-smpte_time"></a>`smpte_time`

```sml
type smpte_time = {
  rate : smpte_rate,
  hours : int,
  minutes : int,
  seconds : int,
  frames : int,
  subframes : int
}
```

Decoded SMPTE timecode `(rate, hours, minutes, seconds, frames, subframes)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smpte_time.rate"></a>`rate` | `smpte_rate` |  |
| <a name="fld-smpte_time.hours"></a>`hours` | `int` |  |
| <a name="fld-smpte_time.minutes"></a>`minutes` | `int` |  |
| <a name="fld-smpte_time.seconds"></a>`seconds` | `int` |  |
| <a name="fld-smpte_time.frames"></a>`frames` | `int` |  |
| <a name="fld-smpte_time.subframes"></a>`subframes` | `int` |  |

### <a name="type-channel_msg"></a>`channel_msg`

```sml
datatype channel_msg =
    NoteOff of {channel : int, key : int, velocity : int}
  | NoteOn of {channel : int, key : int, velocity : int}
  | PolyPressure of {channel : int, key : int, pressure : int}
  | ControlChange of {channel : int, controller : int, value : int}
  | ProgramChange of {channel : int, program : int}
  | ChannelPressure of {channel : int, pressure : int}
  | PitchBend of {channel : int, value : int}
```

MIDI 1.0 Channel Voice and Channel Mode messages (`0x80..0xEF`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noteoff"></a>`NoteOff` | `{channel : int, key : int, velocity : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noteoff.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noteoff.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noteoff.velocity"></a>`velocity` | `int` |  |
| <a name="con-noteon"></a>`NoteOn` | `{channel : int, key : int, velocity : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noteon.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noteon.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-noteon.velocity"></a>`velocity` | `int` |  |
| <a name="con-polypressure"></a>`PolyPressure` | `{channel : int, key : int, pressure : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polypressure.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polypressure.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polypressure.pressure"></a>`pressure` | `int` |  |
| <a name="con-controlchange"></a>`ControlChange` | `{channel : int, controller : int, value : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-controlchange.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-controlchange.controller"></a>`controller` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-controlchange.value"></a>`value` | `int` |  |
| <a name="con-programchange"></a>`ProgramChange` | `{channel : int, program : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-programchange.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-programchange.program"></a>`program` | `int` |  |
| <a name="con-channelpressure"></a>`ChannelPressure` | `{channel : int, pressure : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-channelpressure.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-channelpressure.pressure"></a>`pressure` | `int` |  |
| <a name="con-pitchbend"></a>`PitchBend` | `{channel : int, value : int}` | unsigned 14-bit 0..16383, center 8192 |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pitchbend.channel"></a>`channel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pitchbend.value"></a>`value` | `int` |  |

### <a name="type-system_msg"></a>`system_msg`

```sml
datatype system_msg =
    MtcQuarterFrame of {msgType : int, nibble : int}
  | SongPosition of int
  | SongSelect of int
  | TuneRequest
  | TimingClock
  | Start
  | Continue
  | Stop
  | ActiveSensing
  | SystemReset
```

MIDI 1.0 System Common (`0xF1..0xF6`) and System Real-Time (`0xF8..0xFF`) messages.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mtcquarterframe"></a>`MtcQuarterFrame` | `{msgType : int, nibble : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtcquarterframe.msgtype"></a>`msgType` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mtcquarterframe.nibble"></a>`nibble` | `int` |  |
| <a name="con-songposition"></a>`SongPosition` | `int` | 14-bit MIDI beats 0..16383 |
| <a name="con-songselect"></a>`SongSelect` | `int` | 0\..127 |
| <a name="con-tunerequest"></a>`TuneRequest` |  |  |
| <a name="con-timingclock"></a>`TimingClock` |  |  |
| <a name="con-start"></a>`Start` |  |  |
| <a name="con-continue"></a>`Continue` |  |  |
| <a name="con-stop"></a>`Stop` |  |  |
| <a name="con-activesensing"></a>`ActiveSensing` |  |  |
| <a name="con-systemreset"></a>`SystemReset` |  |  |

### <a name="type-wire_msg"></a>`wire_msg`

```sml
datatype wire_msg =
    ChannelMsg of channel_msg
  | SystemMsg of system_msg
  | SysEx of Word8Vector.vector
```

Complete MIDI 1.0 wire message.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-channelmsg"></a>`ChannelMsg` | `channel_msg` |  |
| <a name="con-systemmsg"></a>`SystemMsg` | `system_msg` |  |
| <a name="con-sysex"></a>`SysEx` | `Word8Vector.vector` | payload between 0xF0 and 0xF7, excluding both |

### <a name="type-text_kind"></a>`text_kind`

```sml
datatype text_kind =
    TextEvent
  | Copyright
  | TrackName
  | InstrumentName
  | Lyric
  | Marker
  | CuePoint
  | ProgramName
  | DeviceName
```

Standard MIDI File text-bearing meta event kinds (`0x01..0x09`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textevent"></a>`TextEvent` |  | 0x01 |
| <a name="con-copyright"></a>`Copyright` |  | 0x02 |
| <a name="con-trackname"></a>`TrackName` |  | 0x03 |
| <a name="con-instrumentname"></a>`InstrumentName` |  | 0x04 |
| <a name="con-lyric"></a>`Lyric` |  | 0x05 |
| <a name="con-marker"></a>`Marker` |  | 0x06 |
| <a name="con-cuepoint"></a>`CuePoint` |  | 0x07 |
| <a name="con-programname"></a>`ProgramName` |  | 0x08, RP-019 |
| <a name="con-devicename"></a>`DeviceName` |  | 0x09, RP-019 |

### <a name="type-meta_event"></a>`meta_event`

```sml
datatype meta_event =
    MetaSequenceNumber of int option
  | MetaText of {kind : text_kind, raw : Word8Vector.vector, text : string}
  | MetaChannelPrefix of int
  | MetaPort of int
  | MetaEndOfTrack
  | MetaTempo of int
  | MetaSmpteOffset of smpte_time
  | MetaTimeSignature of {
      numerator : int,
      denomExp : int,
      clocksPerClick : int,
      thirtySecondsPerQuarter : int
    }
  | MetaKeySignature of {sharpsFlats : int, isMinor : bool}
  | MetaSequencerSpecific of Word8Vector.vector
  | MetaUnknown of {tag : int, data : Word8Vector.vector}
```

Complete Standard MIDI File Meta Event (`0xFF tag len data`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-metasequencenumber"></a>`MetaSequenceNumber` | `int option` |  |
| <a name="con-metatext"></a>`MetaText` | `{kind : text_kind, raw : Word8Vector.vector, text : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metatext.kind"></a>`kind` | `text_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metatext.raw"></a>`raw` | `Word8Vector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metatext.text"></a>`text` | `string` |  |
| <a name="con-metachannelprefix"></a>`MetaChannelPrefix` | `int` |  |
| <a name="con-metaport"></a>`MetaPort` | `int` |  |
| <a name="con-metaendoftrack"></a>`MetaEndOfTrack` |  |  |
| <a name="con-metatempo"></a>`MetaTempo` | `int` | microseconds per quarter note, 1..16777215 |
| <a name="con-metasmpteoffset"></a>`MetaSmpteOffset` | `smpte_time` |  |
| <a name="con-metatimesignature"></a>`MetaTimeSignature` | `{ numerator : int, denomExp : int, clocksPerClick : int, thirtySecondsPerQuarter : int }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metatimesignature.numerator"></a>`numerator` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metatimesignature.denomexp"></a>`denomExp` | `int` | denominator = 2^denomExp |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metatimesignature.clocksperclick"></a>`clocksPerClick` | `int` | MIDI clocks per metronome click, typically 24 |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metatimesignature.thirtysecondsperquarter"></a>`thirtySecondsPerQuarter` | `int` | typically 8 |
| <a name="con-metakeysignature"></a>`MetaKeySignature` | `{sharpsFlats : int, isMinor : bool}` | \-7..+7 |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metakeysignature.sharpsflats"></a>`sharpsFlats` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metakeysignature.isminor"></a>`isMinor` | `bool` |  |
| <a name="con-metasequencerspecific"></a>`MetaSequencerSpecific` | `Word8Vector.vector` |  |
| <a name="con-metaunknown"></a>`MetaUnknown` | `{tag : int, data : Word8Vector.vector}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metaunknown.tag"></a>`tag` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-metaunknown.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-smf_event"></a>`smf_event`

```sml
datatype smf_event =
    SmfChannel of channel_msg
  | SmfSysEx of Word8Vector.vector
  | SmfEscape of Word8Vector.vector
  | SmfMeta of meta_event
```

Standard MIDI File track event payload (`MTrk`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-smfchannel"></a>`SmfChannel` | `channel_msg` |  |
| <a name="con-smfsysex"></a>`SmfSysEx` | `Word8Vector.vector` | F0-framed SysEx payload, without leading F0 or trailing F7 |
| <a name="con-smfescape"></a>`SmfEscape` | `Word8Vector.vector` | F7 continuation / arbitrary raw escape bytes |
| <a name="con-smfmeta"></a>`SmfMeta` | `meta_event` |  |

## Packing, Validation &amp; Musical Helpers

### <a name="val-pitchbendcenter"></a>`pitchBendCenter`

```sml
val pitchBendCenter : int
```

[`pitchBendCenter`](#val-pitchbendcenter) is the 14-bit neutral pitch-bend value (`8192`).

### <a name="val-pack14"></a>`pack14`

```sml
val pack14 : {msb : int, lsb : int} -> int
```

`pack14 {msb, lsb}` combines two 7-bit bytes into an unsigned 14-bit integer (`0..16383`).

**Example** `MidiMsg.pack14 {msb = 64, lsb = 0} = 8192`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pack14.msb"></a>`msb` | `int` |  |
| <a name="fld-pack14.lsb"></a>`lsb` | `int` |  |

### <a name="val-unpack14"></a>`unpack14`

```sml
val unpack14 : int -> {msb : int, lsb : int}
```

`unpack14 v` splits an unsigned 14-bit integer into `{msb, lsb}` (each `0..127`).

**Example** `MidiMsg.unpack14 8192 = {msb = 64, lsb = 0}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unpack14.msb"></a>`msb` | `int` |  |
| <a name="fld-unpack14.lsb"></a>`lsb` | `int` |  |

### <a name="val-signedpitchbend"></a>`signedPitchBend`

```sml
val signedPitchBend : int -> int
```

`signedPitchBend v` converts unsigned 14-bit pitch bend (`0..16383`) to signed (`~8192..8191`).

**Example** `MidiMsg.signedPitchBend 8192 = 0`

### <a name="val-unsignedpitchbend"></a>`unsignedPitchBend`

```sml
val unsignedPitchBend : int -> int
```

`unsignedPitchBend s` converts signed pitch bend (`~8192..8191`) to unsigned (`0..16383`).

### <a name="val-bpmtomicros"></a>`bpmToMicros`

```sml
val bpmToMicros : real -> int
```

`bpmToMicros bpm` converts beats-per-minute to SMF microseconds per quarter note.

**Example** `MidiMsg.bpmToMicros 120.0 = 500000`

### <a name="val-microstobpm"></a>`microsToBpm`

```sml
val microsToBpm : int -> real
```

`microsToBpm us` converts SMF microseconds per quarter note to beats-per-minute.

### <a name="val-notename"></a>`noteName`

```sml
val noteName : int -> string option
```

`noteName key` formats MIDI key number `0..127` as scientific pitch name (`C4 = 60`).

**Example** `MidiMsg.noteName 60 = SOME "C4" andalso MidiMsg.noteName 69 = SOME "A4"`

### <a name="val-parsenotename"></a>`parseNoteName`

```sml
val parseNoteName : string -> int option
```

`parseNoteName s` parses scientific pitch names (`"C4"`, `"F#3"`, `"Bb5"`, `"C-1"`) into MIDI key `0..127`.

**Example** `MidiMsg.parseNoteName "C4" = SOME 60 andalso MidiMsg.parseNoteName "Bb3" = SOME 58`

### <a name="val-keysignaturename"></a>`keySignatureName`

```sml
val keySignatureName : {sharpsFlats : int, isMinor : bool} -> string
```

`keySignatureName {sharpsFlats, isMinor}` returns the human-readable key name (e.g. `"C major"`, `"A minor"`, `"Bb major"`).

**Example** `MidiMsg.keySignatureName {sharpsFlats = 0, isMinor = false} = "C major"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keysignaturename.sharpsflats"></a>`sharpsFlats` | `int` |  |
| <a name="fld-keysignaturename.isminor"></a>`isMinor` | `bool` |  |

### <a name="val-isnoteoff"></a>`isNoteOff`

```sml
val isNoteOff : channel_msg -> bool
```

`isNoteOff msg` returns `true` for [`NoteOff`](#con-noteoff) OR [`NoteOn`](#con-noteon) with `velocity = 0`.

### <a name="val-channelof"></a>`channelOf`

```sml
val channelOf : channel_msg -> int
```

`channelOf msg` returns the 0-based channel (`0..15`) of `msg`.

### <a name="val-statusbyte"></a>`statusByte`

```sml
val statusByte : channel_msg -> Word8.word
```

`statusByte msg` returns the MIDI 1.0 status byte (`0x80..0xEF`) of `msg`.

### <a name="val-textkindtag"></a>`textKindTag`

```sml
val textKindTag : text_kind -> int
```

`textKindTag k` returns the SMF meta tag byte (`0x01..0x09`) of `k`.

### <a name="val-textkindfromtag"></a>`textKindFromTag`

```sml
val textKindFromTag : int -> text_kind option
```

`textKindFromTag tag` maps SMF meta tag `0x01..0x09` to `SOME text_kind`.

### <a name="val-metatext"></a>`metaText`

```sml
val metaText : text_kind * string -> meta_event
```

`metaText (kind, s)` builds a UTF-8 [`MetaText`](#con-metatext) meta event.

### <a name="val-smpteratefps"></a>`smpteRateFps`

```sml
val smpteRateFps : smpte_rate -> real
```

`smpteRateFps r` returns the nominal frame rate of `r` (`24.0`, `25.0`, `29.97`, `30.0`).

### <a name="val-isvalidchannelmsg"></a>`isValidChannelMsg`

```sml
val isValidChannelMsg : channel_msg -> bool
```

`isValidChannelMsg msg` checks that channel (`0..15`) and all data values are in valid MIDI 1.0 ranges.

## See also

[`MIDI_GM`](../sig/MIDI_GM.md), [`MIDI_SYSEX`](../sig/MIDI_SYSEX.md), [`MIDI_WIRE`](../sig/MIDI_WIRE.md), [`MIDI_SMF`](../sig/MIDI_SMF.md)

---

<sub>Generated by runedoc from lib/midi/midi\_msg\_sig.sml; do not edit.</sub>
