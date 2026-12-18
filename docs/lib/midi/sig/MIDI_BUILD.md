# signature MIDI_BUILD

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi\_build\_sig.sml](../../../../lib/midi/midi_build_sig.sml) |

## Synopsis

```sml
signature MIDI_BUILD
structure MidiBuild :> MIDI_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiBuild`](../str/MidiBuild.md) | Fluent high-level MIDI composition DSL with exact Rational durations (docs/plans/lib/midi.md, M6). | [lib/midi/midi\_build.sml](../../../../lib/midi/midi_build.sml) |

Fluent high-level MIDI composition DSL with exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) durations
(whole, half, quarter, eighth, tuplets, dotted notes), sequential &amp; parallel
combinators, tempo/key/time signatures, and lyrics.

## Interface

<pre>
signature MIDI_BUILD =
sig
  datatype <a href="#type-music">music</a> =
      <a href="#con-rest">Rest</a> of Rational.t
    | <a href="#con-note">Note</a> of {<a href="#fld-note.key">key</a> : int, <a href="#fld-note.vel">vel</a> : int, <a href="#fld-note.dur">dur</a> : Rational.t}
    | <a href="#con-chord">Chord</a> of {<a href="#fld-chord.keys">keys</a> : int list, <a href="#fld-chord.vel">vel</a> : int, <a href="#fld-chord.dur">dur</a> : Rational.t}
    | <a href="#con-cc">Cc</a> of {<a href="#fld-cc.controller">controller</a> : int, <a href="#fld-cc.value">value</a> : int}
    | <a href="#con-program">Program</a> of int
    | <a href="#con-pitchbend">PitchBend</a> of int
    | <a href="#con-tempo">Tempo</a> of real
    | <a href="#con-timesig">TimeSig</a> of {<a href="#fld-timesig.numerator">numerator</a> : int, <a href="#fld-timesig.denomexp">denomExp</a> : int}
    | <a href="#con-keysig">KeySig</a> of {<a href="#fld-keysig.sharpsflats">sharpsFlats</a> : int, <a href="#fld-keysig.isminor">isMinor</a> : bool}
    | <a href="#con-lyric">Lyric</a> of string
    | <a href="#con-marker">Marker</a> of string
    | <a href="#con-seq">Seq</a> of music list
    | <a href="#con-par">Par</a> of music list
  val <a href="#val-whole">whole</a> : Rational.t
  val <a href="#val-half">half</a> : Rational.t
  val <a href="#val-quarter">quarter</a> : Rational.t
  val <a href="#val-eighth">eighth</a> : Rational.t
  val <a href="#val-sixteenth">sixteenth</a> : Rational.t
  val <a href="#val-tripleteighth">tripletEighth</a> : Rational.t
  val <a href="#val-dotted">dotted</a> : Rational.t -&gt; Rational.t
  val <a href="#val-note">note</a> : int * int * Rational.t -&gt; music
  val <a href="#val-chord">chord</a> : int list * int * Rational.t -&gt; music
  val <a href="#val-rest">rest</a> : Rational.t -&gt; music
  val <a href="#val-seq">seq</a> : music list -&gt; music
  val <a href="#val-par">par</a> : music list -&gt; music
  val <a href="#val-loop">loop</a> : int * music -&gt; music
  val <a href="#val-arpeggio">arpeggio</a> : int list * int * Rational.t -&gt; music
  val <a href="#val-durationbeats">durationBeats</a> : music -&gt; Rational.t
  type <a href="#type-track_spec">track_spec</a> = {
    <a href="#fld-track_spec.name">name</a> : string,
    <a href="#fld-track_spec.channel">channel</a> : int,
    <a href="#fld-track_spec.program">program</a> : int option,
    <a href="#fld-track_spec.music">music</a> : music
  }
  val <a href="#val-buildsmf">buildSmf</a> : {
    <a href="#fld-buildsmf.ppqn">ppqn</a> : int,
    <a href="#fld-buildsmf.bpm">bpm</a> : real,
    <a href="#fld-buildsmf.timesig">timeSig</a> : {numerator : int, denomExp : int},
    <a href="#fld-buildsmf.keysig">keySig</a> : {sharpsFlats : int, isMinor : bool},
    <a href="#fld-buildsmf.tracks">tracks</a> : track_spec list
  } -&gt; MidiSmf.smf
end
</pre>

### <a name="type-music"></a>`music`

```sml
datatype music =
    Rest of Rational.t
  | Note of {key : int, vel : int, dur : Rational.t}
  | Chord of {keys : int list, vel : int, dur : Rational.t}
  | Cc of {controller : int, value : int}
  | Program of int
  | PitchBend of int
  | Tempo of real
  | TimeSig of {numerator : int, denomExp : int}
  | KeySig of {sharpsFlats : int, isMinor : bool}
  | Lyric of string
  | Marker of string
  | Seq of music list
  | Par of music list
```

Compositional musical fragment over exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) quarter-note durations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rest"></a>`Rest` | `Rational.t` |  |
| <a name="con-note"></a>`Note` | `{key : int, vel : int, dur : Rational.t}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-note.key"></a>`key` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-note.vel"></a>`vel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-note.dur"></a>`dur` | `Rational.t` |  |
| <a name="con-chord"></a>`Chord` | `{keys : int list, vel : int, dur : Rational.t}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chord.keys"></a>`keys` | `int list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chord.vel"></a>`vel` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-chord.dur"></a>`dur` | `Rational.t` |  |
| <a name="con-cc"></a>`Cc` | `{controller : int, value : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cc.controller"></a>`controller` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cc.value"></a>`value` | `int` |  |
| <a name="con-program"></a>`Program` | `int` |  |
| <a name="con-pitchbend"></a>`PitchBend` | `int` |  |
| <a name="con-tempo"></a>`Tempo` | `real` |  |
| <a name="con-timesig"></a>`TimeSig` | `{numerator : int, denomExp : int}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-timesig.numerator"></a>`numerator` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-timesig.denomexp"></a>`denomExp` | `int` |  |
| <a name="con-keysig"></a>`KeySig` | `{sharpsFlats : int, isMinor : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-keysig.sharpsflats"></a>`sharpsFlats` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-keysig.isminor"></a>`isMinor` | `bool` |  |
| <a name="con-lyric"></a>`Lyric` | `string` |  |
| <a name="con-marker"></a>`Marker` | `string` |  |
| <a name="con-seq"></a>`Seq` | `music list` |  |
| <a name="con-par"></a>`Par` | `music list` |  |

### <a name="val-whole"></a>`whole`

```sml
val whole : Rational.t
```

Standard exact musical durations in quarter-note beats (`whole = 4`, `quarter = 1`, `tripletEighth = 1/3`).

### <a name="val-half"></a>`half`

```sml
val half : Rational.t
```

Half note duration (`2` quarter-note beats).

### <a name="val-quarter"></a>`quarter`

```sml
val quarter : Rational.t
```

Quarter note duration (`1` quarter-note beat).

### <a name="val-eighth"></a>`eighth`

```sml
val eighth : Rational.t
```

Eighth note duration (`1/2` quarter-note beat).

### <a name="val-sixteenth"></a>`sixteenth`

```sml
val sixteenth : Rational.t
```

Sixteenth note duration (`1/4` quarter-note beat).

### <a name="val-tripleteighth"></a>`tripletEighth`

```sml
val tripletEighth : Rational.t
```

Triplet eighth note duration (`1/3` quarter-note beat).

### <a name="val-dotted"></a>`dotted`

```sml
val dotted : Rational.t -> Rational.t
```

`dotted d` scales duration `d` by `3/2`.

**Example** `MidiBuild.dotted MidiBuild.quarter = Rational.make (IntInf.fromInt 3, IntInf.fromInt 2)`

### <a name="val-note"></a>`note`

```sml
val note : int * int * Rational.t -> music
```

`note (key, vel, dur)` constructs a [`Note`](#con-note).

### <a name="val-chord"></a>`chord`

```sml
val chord : int list * int * Rational.t -> music
```

`chord (keys, vel, dur)` constructs a simultaneous [`Chord`](#con-chord).

### <a name="val-rest"></a>`rest`

```sml
val rest : Rational.t -> music
```

`rest dur` constructs a [`Rest`](#con-rest).

### <a name="val-seq"></a>`seq`

```sml
val seq : music list -> music
```

`seq ms` sequences fragments back-to-back.

### <a name="val-par"></a>`par`

```sml
val par : music list -> music
```

`par ms` overlays fragments starting at the same beat.

### <a name="val-loop"></a>`loop`

```sml
val loop : int * music -> music
```

`loop (n, m)` repeats `m` `n` times in sequence.

### <a name="val-arpeggio"></a>`arpeggio`

```sml
val arpeggio : int list * int * Rational.t -> music
```

`arpeggio (keys, vel, stepDur)` plays `keys` sequentially at `stepDur` intervals.

### <a name="val-durationbeats"></a>`durationBeats`

```sml
val durationBeats : music -> Rational.t
```

`durationBeats m` returns the exact total beat length of `m`.

### <a name="type-track_spec"></a>`track_spec`

```sml
type track_spec = {
  name : string,
  channel : int,
  program : int option,
  music : music
}
```

Track specification for [`buildSmf`](#val-buildsmf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-track_spec.name"></a>`name` | `string` |  |
| <a name="fld-track_spec.channel"></a>`channel` | `int` |  |
| <a name="fld-track_spec.program"></a>`program` | `int option` |  |
| <a name="fld-track_spec.music"></a>`music` | `music` |  |

### <a name="val-buildsmf"></a>`buildSmf`

```sml
val buildSmf : {
  ppqn : int,
  bpm : real,
  timeSig : {numerator : int, denomExp : int},
  keySig : {sharpsFlats : int, isMinor : bool},
  tracks : track_spec list
} -> MidiSmf.smf
```

`buildSmf {ppqn, bpm, timeSig, keySig, tracks}` compiles track specs into a Format 1 (or Format 0 if single track) [`MidiSmf.smf`](../sig/MIDI_SMF.md#type-smf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildsmf.ppqn"></a>`ppqn` | `int` |  |
| <a name="fld-buildsmf.bpm"></a>`bpm` | `real` |  |
| <a name="fld-buildsmf.timesig"></a>`timeSig` | `{numerator : int, denomExp : int}` |  |
| <a name="fld-buildsmf.keysig"></a>`keySig` | `{sharpsFlats : int, isMinor : bool}` |  |
| <a name="fld-buildsmf.tracks"></a>`tracks` | `track_spec list` |  |

## See also

[`MIDI_SMF`](../sig/MIDI_SMF.md), [`MIDI_EDIT`](../sig/MIDI_EDIT.md), [`MIDI_TIMELINE`](../sig/MIDI_TIMELINE.md), `RATIONAL`

---

<sub>Generated by runedoc from lib/midi/midi\_build\_sig.sml; do not edit.</sub>
