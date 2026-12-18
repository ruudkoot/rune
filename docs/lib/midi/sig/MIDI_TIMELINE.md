# signature MIDI_TIMELINE

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI_TIMELINE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi\_timeline\_sig.sml](../../../../lib/midi/midi_timeline_sig.sml) |

## Synopsis

```sml
signature MIDI_TIMELINE
structure MidiTimeline :> MIDI_TIMELINE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiTimeline`](../str/MidiTimeline.md) | Exact Rational musical timeline, piecewise-linear tempo &amp; time-signature map, and microtonal frequency calculation (docs/plans/lib/midi.md, M5). | [lib/midi/midi\_timeline.sml](../../../../lib/midi/midi_timeline.sml) |

Exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) musical timeline, piecewise-linear tempo &amp; time-signature
map across PPQN and SMPTE SMF files, and equal-temperament / MTS microtonal
frequency conversion.

## Interface

<pre>
signature MIDI_TIMELINE =
sig
  type <a href="#type-tempo_point">tempo_point</a> = {
    <a href="#fld-tempo_point.tick">tick</a> : IntInf.int,
    <a href="#fld-tempo_point.microsperquarter">microsPerQuarter</a> : int,
    <a href="#fld-tempo_point.atmicros">atMicros</a> : IntInf.int
  }
  type <a href="#type-timesig_point">timesig_point</a> = {
    <a href="#fld-timesig_point.tick">tick</a> : IntInf.int,
    <a href="#fld-timesig_point.numerator">numerator</a> : int,
    <a href="#fld-timesig_point.denomexp">denomExp</a> : int,
    <a href="#fld-timesig_point.bar">bar</a> : int
  }
  type <a href="#type-keysig_point">keysig_point</a> = {
    <a href="#fld-keysig_point.tick">tick</a> : IntInf.int,
    <a href="#fld-keysig_point.sharpsflats">sharpsFlats</a> : int,
    <a href="#fld-keysig_point.isminor">isMinor</a> : bool
  }
  type <a href="#type-timeline">timeline</a>
  val <a href="#val-fromsmf">fromSmf</a> : MidiSmf.smf -&gt; timeline
  val <a href="#val-division">division</a> : timeline -&gt; MidiSmf.division
  val <a href="#val-tempopoints">tempoPoints</a> : timeline -&gt; tempo_point list
  val <a href="#val-timesigpoints">timeSigPoints</a> : timeline -&gt; timesig_point list
  val <a href="#val-keysigpoints">keySigPoints</a> : timeline -&gt; keysig_point list
  val <a href="#val-totalticks">totalTicks</a> : timeline -&gt; IntInf.int
  val <a href="#val-ticktomicros">tickToMicros</a> : timeline * IntInf.int -&gt; IntInf.int
  val <a href="#val-ticktoseconds">tickToSeconds</a> : timeline * IntInf.int -&gt; real
  val <a href="#val-secondstotick">secondsToTick</a> : timeline * real -&gt; IntInf.int
  val <a href="#val-durationseconds">durationSeconds</a> : timeline -&gt; real
  val <a href="#val-ticktobeat">tickToBeat</a> : timeline * IntInf.int -&gt; Rational.t
  val <a href="#val-beattotick">beatToTick</a> : timeline * Rational.t -&gt; IntInf.int
  val <a href="#val-ticktobarbeattick">tickToBarBeatTick</a> : timeline * IntInf.int -&gt; {<a href="#fld-ticktobarbeattick.bar">bar</a> : int, <a href="#fld-ticktobarbeattick.beat">beat</a> : int, <a href="#fld-ticktobarbeattick.tick">tick</a> : int}
  val <a href="#val-tempoat">tempoAt</a> : timeline * IntInf.int -&gt; int
  val <a href="#val-notetohz">noteToHz</a> : {<a href="#fld-notetohz.a4hz">a4Hz</a> : real, <a href="#fld-notetohz.tuning">tuning</a> : MidiSysEx.mts_entry vector option} -&gt; int -&gt; real
end
</pre>

### <a name="type-tempo_point"></a>`tempo_point`

```sml
type tempo_point = {
  tick : IntInf.int,
  microsPerQuarter : int,
  atMicros : IntInf.int
}
```

A tempo change entry on the timeline (`microsPerQuarter`, `atTick`, cumulative `atMicros`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tempo_point.tick"></a>`tick` | `IntInf.int` |  |
| <a name="fld-tempo_point.microsperquarter"></a>`microsPerQuarter` | `int` |  |
| <a name="fld-tempo_point.atmicros"></a>`atMicros` | `IntInf.int` |  |

### <a name="type-timesig_point"></a>`timesig_point`

```sml
type timesig_point = {
  tick : IntInf.int,
  numerator : int,
  denomExp : int,
  bar : int
}
```

A time-signature change entry on the timeline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-timesig_point.tick"></a>`tick` | `IntInf.int` |  |
| <a name="fld-timesig_point.numerator"></a>`numerator` | `int` |  |
| <a name="fld-timesig_point.denomexp"></a>`denomExp` | `int` |  |
| <a name="fld-timesig_point.bar"></a>`bar` | `int` | 1-based measure number |

### <a name="type-keysig_point"></a>`keysig_point`

```sml
type keysig_point = {
  tick : IntInf.int,
  sharpsFlats : int,
  isMinor : bool
}
```

A key-signature change entry on the timeline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keysig_point.tick"></a>`tick` | `IntInf.int` |  |
| <a name="fld-keysig_point.sharpsflats"></a>`sharpsFlats` | `int` |  |
| <a name="fld-keysig_point.isminor"></a>`isMinor` | `bool` |  |

### <a name="type-timeline"></a>`timeline`

```sml
type timeline
```

Immutable compiled musical timeline extracted from an SMF.

### <a name="val-fromsmf"></a>`fromSmf`

```sml
val fromSmf : MidiSmf.smf -> timeline
```

`fromSmf smf` builds a compiled tempo, time-signature, and key-signature timeline from `smf`.

### <a name="val-division"></a>`division`

```sml
val division : timeline -> MidiSmf.division
```

`division tl` returns the header time division of `tl`.

### <a name="val-tempopoints"></a>`tempoPoints`

```sml
val tempoPoints : timeline -> tempo_point list
```

`tempoPoints tl` returns all tempo segments in ascending tick order.

### <a name="val-timesigpoints"></a>`timeSigPoints`

```sml
val timeSigPoints : timeline -> timesig_point list
```

`timeSigPoints tl` returns all time-signature segments in ascending tick order.

### <a name="val-keysigpoints"></a>`keySigPoints`

```sml
val keySigPoints : timeline -> keysig_point list
```

`keySigPoints tl` returns all key-signature changes in ascending tick order.

### <a name="val-totalticks"></a>`totalTicks`

```sml
val totalTicks : timeline -> IntInf.int
```

`totalTicks tl` returns the maximum tick across all tracks of the source SMF.

### <a name="val-ticktomicros"></a>`tickToMicros`

```sml
val tickToMicros : timeline * IntInf.int -> IntInf.int
```

`tickToMicros (tl, tick)` converts `tick` to exact wall-clock microseconds using the piecewise-linear tempo map (or SMPTE rate).

### <a name="val-ticktoseconds"></a>`tickToSeconds`

```sml
val tickToSeconds : timeline * IntInf.int -> real
```

`tickToSeconds (tl, tick)` converts `tick` to wall-clock seconds.

### <a name="val-secondstotick"></a>`secondsToTick`

```sml
val secondsToTick : timeline * real -> IntInf.int
```

`secondsToTick (tl, secs)` inverts the tempo map to find the nearest tick at `secs` seconds.

### <a name="val-durationseconds"></a>`durationSeconds`

```sml
val durationSeconds : timeline -> real
```

`durationSeconds tl` returns the total playback duration of the SMF in seconds.

### <a name="val-ticktobeat"></a>`tickToBeat`

```sml
val tickToBeat : timeline * IntInf.int -> Rational.t
```

`tickToBeat (tl, tick)` converts `tick` to exact quarter-note beats as a [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) (for PPQN divisions).

### <a name="val-beattotick"></a>`beatToTick`

```sml
val beatToTick : timeline * Rational.t -> IntInf.int
```

`beatToTick (tl, beat)` converts exact quarter-note `beat` to its nearest integer tick.

### <a name="val-ticktobarbeattick"></a>`tickToBarBeatTick`

```sml
val tickToBarBeatTick : timeline * IntInf.int -> {bar : int, beat : int, tick : int}
```

`tickToBarBeatTick (tl, tick)` computes 1-based `(bar, beat)` plus remaining tick offset within that beat.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ticktobarbeattick.bar"></a>`bar` | `int` |  |
| <a name="fld-ticktobarbeattick.beat"></a>`beat` | `int` |  |
| <a name="fld-ticktobarbeattick.tick"></a>`tick` | `int` |  |

### <a name="val-tempoat"></a>`tempoAt`

```sml
val tempoAt : timeline * IntInf.int -> int
```

`tempoAt (tl, tick)` returns the active microseconds-per-quarter-note at `tick` (default `500000` \= 120 BPM).

### <a name="val-notetohz"></a>`noteToHz`

```sml
val noteToHz : {a4Hz : real, tuning : MidiSysEx.mts_entry vector option} -> int -> real
```

`noteToHz {a4Hz, tuning} key` computes the frequency in Hz for MIDI key `0..127` (equal temperament or optional 128-entry MTS tuning table).

**Example** `Real.abs (MidiTimeline.noteToHz {a4Hz = 440.0, tuning = NONE} 69 - 440.0) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-notetohz.a4hz"></a>`a4Hz` | `real` |  |
| <a name="fld-notetohz.tuning"></a>`tuning` | `MidiSysEx.mts_entry vector option` |  |

## See also

[`MIDI_SMF`](../sig/MIDI_SMF.md), [`MIDI_SYSEX`](../sig/MIDI_SYSEX.md), [`MIDI_EDIT`](../sig/MIDI_EDIT.md), `RATIONAL`

---

<sub>Generated by runedoc from lib/midi/midi\_timeline\_sig.sml; do not edit.</sub>
