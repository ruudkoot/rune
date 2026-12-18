# signature MIDI_SMF

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI_SMF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi\_smf\_sig.sml](../../../../lib/midi/midi_smf_sig.sml) |

## Synopsis

```sml
signature MIDI_SMF
structure MidiSmf :> MIDI_SMF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiSmf`](../str/MidiSmf.md) | Standard MIDI File (SMF 1.0 Formats 0, 1, 2) binary reader, streaming track decoder, and writer (docs/plans/lib/midi.md, M4). | [lib/midi/midi\_smf.sml](../../../../lib/midi/midi_smf.sml) |

Standard MIDI File (SMF 1.0 Formats 0, 1, and 2) binary reader, streaming
track event decoder, and lossless writer with PPQN &amp; SMPTE divisions,
Running Status, multi-packet SysEx, `lib/encoding` text decoding, and
unknown chunk preservation.

## Interface

<pre>
signature MIDI_SMF =
sig
  datatype <a href="#type-smf_format">smf_format</a> =
      <a href="#con-format0">Format0</a>
    | <a href="#con-format1">Format1</a>
    | <a href="#con-format2">Format2</a>
  datatype <a href="#type-division">division</a> =
      <a href="#con-ppqn">Ppqn</a> of int
    | <a href="#con-smpte">Smpte</a> of {<a href="#fld-smpte.rate">rate</a> : MidiMsg.smpte_rate, <a href="#fld-smpte.ticksperframe">ticksPerFrame</a> : int}
  type <a href="#type-track_event">track_event</a> = {
    <a href="#fld-track_event.delta">delta</a> : int,
    <a href="#fld-track_event.tick">tick</a> : IntInf.int,
    <a href="#fld-track_event.event">event</a> : MidiMsg.smf_event
  }
  type <a href="#type-track">track</a> = {
    <a href="#fld-track.events">events</a> : track_event list,
    <a href="#fld-track.rawbytes">rawBytes</a> : Word8Vector.vector option
  }
  type <a href="#type-raw_chunk">raw_chunk</a> = {
    <a href="#fld-raw_chunk.fourcc">fourcc</a> : string,
    <a href="#fld-raw_chunk.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-smf">smf</a> = {
    <a href="#fld-smf.format">format</a> : smf_format,
    <a href="#fld-smf.division">division</a> : division,
    <a href="#fld-smf.tracks">tracks</a> : track list,
    <a href="#fld-smf.extrachunks">extraChunks</a> : raw_chunk list
  }
  datatype <a href="#type-parse_mode">parse_mode</a> = <a href="#con-strict">Strict</a> | <a href="#con-lenient">Lenient</a>
  type <a href="#type-parse_options">parse_options</a> = {
    <a href="#fld-parse_options.mode">mode</a> : parse_mode,
    <a href="#fld-parse_options.textencoding">textEncoding</a> : Encoding.scheme option,
    <a href="#fld-parse_options.limits">limits</a> : MidiLimits.limits
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.runningstatus">runningStatus</a> : bool,
    <a href="#fld-write_options.ensureendoftrack">ensureEndOfTrack</a> : bool
  }
  val <a href="#val-defaultparseoptions">defaultParseOptions</a> : parse_options
  val <a href="#val-strictparseoptions">strictParseOptions</a> : parse_options
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-parsebytes">parseBytes</a> : parse_options -&gt; Word8Vector.vector -&gt; smf
  val <a href="#val-parsefile">parseFile</a> : parse_options -&gt; string -&gt; smf
  val <a href="#val-encodebytes">encodeBytes</a> : write_options -&gt; smf -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : write_options -&gt; string -&gt; smf -&gt; unit
  val <a href="#val-streamtrackevents">streamTrackEvents</a> : parse_options -&gt; Word8Vector.vector -&gt; (track_event -&gt; unit) -&gt; unit
  val <a href="#val-maketrack">makeTrack</a> : track_event list -&gt; track
  val <a href="#val-recomputedeltas">recomputeDeltas</a> : track_event list -&gt; track_event list
  val <a href="#val-recomputeticks">recomputeTicks</a> : track_event list -&gt; track_event list
end
</pre>

### <a name="type-smf_format"></a>`smf_format`

```sml
datatype smf_format =
    Format0
  | Format1
  | Format2
```

Standard MIDI File format type (`MThd` format field).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-format0"></a>`Format0` |  | Single multi-channel track |
| <a name="con-format1"></a>`Format1` |  | Multiple synchronous tracks |
| <a name="con-format2"></a>`Format2` |  | Multiple independent sequential tracks |

### <a name="type-division"></a>`division`

```sml
datatype division =
    Ppqn of int
  | Smpte of {rate : MidiMsg.smpte_rate, ticksPerFrame : int}
```

Header time division (`MThd` division word).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ppqn"></a>`Ppqn` | `int` | Ticks per quarter note (`1..32767`) |
| <a name="con-smpte"></a>`Smpte` | `{rate : MidiMsg.smpte_rate, ticksPerFrame : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smpte.rate"></a>`rate` | `MidiMsg.smpte_rate` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-smpte.ticksperframe"></a>`ticksPerFrame` | `int` |  |

### <a name="type-track_event"></a>`track_event`

```sml
type track_event = {
  delta : int,
  tick : IntInf.int,
  event : MidiMsg.smf_event
}
```

Timestamped track event carrying delta ticks, absolute tick, and payload.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-track_event.delta"></a>`delta` | `int` |  |
| <a name="fld-track_event.tick"></a>`tick` | `IntInf.int` |  |
| <a name="fld-track_event.event"></a>`event` | `MidiMsg.smf_event` |  |

### <a name="type-track"></a>`track`

```sml
type track = {
  events : track_event list,
  rawBytes : Word8Vector.vector option
}
```

Parsed SMF `MTrk` track retaining raw source bytes for lossless surgical edits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-track.events"></a>`events` | `track_event list` |  |
| <a name="fld-track.rawbytes"></a>`rawBytes` | `Word8Vector.vector option` |  |

### <a name="type-raw_chunk"></a>`raw_chunk`

```sml
type raw_chunk = {
  fourcc : string,
  data : Word8Vector.vector
}
```

Preserved non-`MTrk` chunk inside an SMF file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_chunk.fourcc"></a>`fourcc` | `string` |  |
| <a name="fld-raw_chunk.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-smf"></a>`smf`

```sml
type smf = {
  format : smf_format,
  division : division,
  tracks : track list,
  extraChunks : raw_chunk list
}
```

Complete Standard MIDI File representation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smf.format"></a>`format` | `smf_format` |  |
| <a name="fld-smf.division"></a>`division` | `division` |  |
| <a name="fld-smf.tracks"></a>`tracks` | `track list` |  |
| <a name="fld-smf.extrachunks"></a>`extraChunks` | `raw_chunk list` |  |

### <a name="type-parse_mode"></a>`parse_mode`

```sml
datatype parse_mode = Strict | Lenient
```

Parsing strictness mode ([`Strict`](#con-strict) enforces spec; [`Lenient`](#con-lenient) recovers real-world `.mid` quirks).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-strict"></a>`Strict` |  |  |
| <a name="con-lenient"></a>`Lenient` |  |  |

### <a name="type-parse_options"></a>`parse_options`

```sml
type parse_options = {
  mode : parse_mode,
  textEncoding : Encoding.scheme option,
  limits : MidiLimits.limits
}
```

Options controlling SMF binary parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parse_options.mode"></a>`mode` | `parse_mode` |  |
| <a name="fld-parse_options.textencoding"></a>`textEncoding` | `Encoding.scheme option` | NONE = UTF-8 -\> Shift-JIS -\> Win1252 auto |
| <a name="fld-parse_options.limits"></a>`limits` | `MidiLimits.limits` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  runningStatus : bool,
  ensureEndOfTrack : bool
}
```

Options controlling SMF binary encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.runningstatus"></a>`runningStatus` | `bool` |  |
| <a name="fld-write_options.ensureendoftrack"></a>`ensureEndOfTrack` | `bool` |  |

### <a name="val-defaultparseoptions"></a>`defaultParseOptions`

```sml
val defaultParseOptions : parse_options
```

Default lenient parse options ([`Lenient`](#con-lenient), auto text encoding, [`MidiLimits.defaults`](../sig/MIDI_LIMITS.md#val-defaults)).

### <a name="val-strictparseoptions"></a>`strictParseOptions`

```sml
val strictParseOptions : parse_options
```

Strict specification parse options ([`Strict`](#con-strict), UTF-8, [`MidiLimits.defaults`](../sig/MIDI_LIMITS.md#val-defaults)).

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options (`runningStatus = true`, `ensureEndOfTrack = true`).

### <a name="val-parsebytes"></a>`parseBytes`

```sml
val parseBytes : parse_options -> Word8Vector.vector -> smf
```

`parseBytes opts bytes` parses an SMF binary buffer into [`smf`](#type-smf).

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : parse_options -> string -> smf
```

`parseFile opts path` reads and parses SMF file `path`.

### <a name="val-encodebytes"></a>`encodeBytes`

```sml
val encodeBytes : write_options -> smf -> Word8Vector.vector
```

`encodeBytes opts smf` serializes `smf` to a Standard MIDI File binary vector.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : write_options -> string -> smf -> unit
```

`writeFile opts path smf` writes `smf` to file `path`.

### <a name="val-streamtrackevents"></a>`streamTrackEvents`

```sml
val streamTrackEvents : parse_options -> Word8Vector.vector -> (track_event -> unit) -> unit
```

`streamTrackEvents opts trackPayload emit` streams events from one raw `MTrk` payload in O(1) memory.

### <a name="val-maketrack"></a>`makeTrack`

```sml
val makeTrack : track_event list -> track
```

`makeTrack events` constructs a track from absolute-tick-sorted or delta-encoded `events` (clearing cached raw bytes).

### <a name="val-recomputedeltas"></a>`recomputeDeltas`

```sml
val recomputeDeltas : track_event list -> track_event list
```

`recomputeDeltas events` recomputes delta ticks from monotonic `tick` fields, sorting ties stably.

### <a name="val-recomputeticks"></a>`recomputeTicks`

```sml
val recomputeTicks : track_event list -> track_event list
```

`recomputeTicks events` recomputes cumulative `tick` fields from `delta` fields.

## See also

[`MIDI_MSG`](../sig/MIDI_MSG.md), [`MIDI_RIFF`](../sig/MIDI_RIFF.md), [`MIDI_TIMELINE`](../sig/MIDI_TIMELINE.md), [`MIDI_EDIT`](../sig/MIDI_EDIT.md)

---

<sub>Generated by runedoc from lib/midi/midi\_smf\_sig.sml; do not edit.</sub>
