# signature MIDI_EDIT

[Musical Instrument Digital Interface](../README.md) &rsaquo; Audio and MIDI &rsaquo; **MIDI_EDIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/midi/midi\_edit\_sig.sml](../../../../lib/midi/midi_edit_sig.sml) |

## Synopsis

```sml
signature MIDI_EDIT
structure MidiEdit :> MIDI_EDIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MidiEdit`](../str/MidiEdit.md) | Lossless surgical MIDI editing, note pairing, quantization, merge/split, and PPQN resampling (docs/plans/lib/midi.md, M6). | [lib/midi/midi\_edit.sml](../../../../lib/midi/midi_edit.sml) |

Lossless surgical MIDI file updates, note-pair extraction/editing,
transposition, exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) quantization, Format 1 \<-\> Format 0 track
merging/splitting, and exact PPQN resampling.

## Contents

[Note-Level Inspection &amp; Replacement](#note-level-inspection--replacement) &middot;
[Surgical Track &amp; Metadata Updates (untouched tracks stay byte-identical!)](#surgical-track--metadata-updates-untouched-tracks-stay-byte-identical) &middot;
[Musical Transformations](#musical-transformations)

## Interface

<pre>
signature MIDI_EDIT =
sig
  type <a href="#type-note_event">note_event</a> = {
    <a href="#fld-note_event.track">track</a> : int,
    <a href="#fld-note_event.channel">channel</a> : int,
    <a href="#fld-note_event.key">key</a> : int,
    <a href="#fld-note_event.ontick">onTick</a> : IntInf.int,
    <a href="#fld-note_event.durationticks">durationTicks</a> : IntInf.int,
    <a href="#fld-note_event.onvelocity">onVelocity</a> : int,
    <a href="#fld-note_event.offvelocity">offVelocity</a> : int
  }
  val <a href="#val-notesoftrack">notesOfTrack</a> : int * MidiSmf.track -&gt; note_event list
  val <a href="#val-allnotes">allNotes</a> : MidiSmf.smf -&gt; note_event list
  val <a href="#val-replacetracknotes">replaceTrackNotes</a> : int * note_event list * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-updatetrack">updateTrack</a> : int * (MidiSmf.track -&gt; MidiSmf.track) * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-addtrack">addTrack</a> : MidiSmf.track * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-removetrack">removeTrack</a> : int * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-settrackname">setTrackName</a> : int * string * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-settempo">setTempo</a> : IntInf.int * real * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-settimesignature">setTimeSignature</a> : IntInf.int * {<a href="#fld-settimesignature.numerator">numerator</a> : int, <a href="#fld-settimesignature.denomexp">denomExp</a> : int} * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-setkeysignature">setKeySignature</a> : IntInf.int * {<a href="#fld-setkeysignature.sharpsflats">sharpsFlats</a> : int, <a href="#fld-setkeysignature.isminor">isMinor</a> : bool} * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-transpose">transpose</a> : {<a href="#fld-transpose.semitones">semitones</a> : int, <a href="#fld-transpose.skippercussion">skipPercussion</a> : bool} -&gt; MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-scalevelocity">scaleVelocity</a> : {<a href="#fld-scalevelocity.factor">factor</a> : real} -&gt; MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-shiftticks">shiftTicks</a> : IntInf.int -&gt; MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-quantize">quantize</a> : {<a href="#fld-quantize.gridbeats">gridBeats</a> : Rational.t, <a href="#fld-quantize.swing">swing</a> : real, <a href="#fld-quantize.strength">strength</a> : real} -&gt; MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-crop">crop</a> : {<a href="#fld-crop.starttick">startTick</a> : IntInf.int, <a href="#fld-crop.endtick">endTick</a> : IntInf.int} -&gt; MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-concat">concat</a> : MidiSmf.smf * MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-filterevents">filterEvents</a> : (MidiSmf.track_event -&gt; bool) -&gt; MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-toformat0">toFormat0</a> : MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-toformat1">toFormat1</a> : MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-resampleppqn">resamplePpqn</a> : int -&gt; MidiSmf.smf -&gt; MidiSmf.smf
  val <a href="#val-thincontrolchanges">thinControlChanges</a> : {<a href="#fld-thincontrolchanges.mindeltaticks">minDeltaTicks</a> : int} -&gt; MidiSmf.smf -&gt; MidiSmf.smf
end
</pre>

### <a name="type-note_event"></a>`note_event`

```sml
type note_event = {
  track : int,
  channel : int,
  key : int,
  onTick : IntInf.int,
  durationTicks : IntInf.int,
  onVelocity : int,
  offVelocity : int
}
```

High-level paired MIDI note event spanning `onTick .. onTick + durationTicks`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-note_event.track"></a>`track` | `int` |  |
| <a name="fld-note_event.channel"></a>`channel` | `int` |  |
| <a name="fld-note_event.key"></a>`key` | `int` |  |
| <a name="fld-note_event.ontick"></a>`onTick` | `IntInf.int` |  |
| <a name="fld-note_event.durationticks"></a>`durationTicks` | `IntInf.int` |  |
| <a name="fld-note_event.onvelocity"></a>`onVelocity` | `int` |  |
| <a name="fld-note_event.offvelocity"></a>`offVelocity` | `int` |  |

## Note-Level Inspection &amp; Replacement

### <a name="val-notesoftrack"></a>`notesOfTrack`

```sml
val notesOfTrack : int * MidiSmf.track -> note_event list
```

`notesOfTrack (trackIdx, trk)` pairs `NoteOn` and `NoteOff` (including vel-0 `NoteOn`) into [`note_event`](#type-note_event) values sorted by `onTick`.

### <a name="val-allnotes"></a>`allNotes`

```sml
val allNotes : MidiSmf.smf -> note_event list
```

`allNotes smf` extracts all paired notes across every track in `smf` sorted by `onTick`.

### <a name="val-replacetracknotes"></a>`replaceTrackNotes`

```sml
val replaceTrackNotes : int * note_event list * MidiSmf.smf -> MidiSmf.smf
```

`replaceTrackNotes (trackIdx, notes, smf)` replaces only the note events in track `trackIdx`.

Preserves all non-note events in `trackIdx` and leaves all other tracks
byte-identical.

## Surgical Track &amp; Metadata Updates (untouched tracks stay byte-identical!)

### <a name="val-updatetrack"></a>`updateTrack`

```sml
val updateTrack : int * (MidiSmf.track -> MidiSmf.track) * MidiSmf.smf -> MidiSmf.smf
```

`updateTrack (idx, f, smf)` updates track `idx` via `f`, leaving every other track's `rawBytes` untouched.

### <a name="val-addtrack"></a>`addTrack`

```sml
val addTrack : MidiSmf.track * MidiSmf.smf -> MidiSmf.smf
```

`addTrack (trk, smf)` appends `trk` to `smf` (promoting `Format0` to `Format1` if needed).

### <a name="val-removetrack"></a>`removeTrack`

```sml
val removeTrack : int * MidiSmf.smf -> MidiSmf.smf
```

`removeTrack (idx, smf)` removes track `idx` from `smf`.

### <a name="val-settrackname"></a>`setTrackName`

```sml
val setTrackName : int * string * MidiSmf.smf -> MidiSmf.smf
```

`setTrackName (idx, name, smf)` replaces or inserts `MetaText TrackName` at tick 0 of track `idx`.

### <a name="val-settempo"></a>`setTempo`

```sml
val setTempo : IntInf.int * real * MidiSmf.smf -> MidiSmf.smf
```

`setTempo (tick, bpm, smf)` inserts or replaces a `MetaTempo` event at `tick` in track 0.

### <a name="val-settimesignature"></a>`setTimeSignature`

```sml
val setTimeSignature : IntInf.int * {numerator : int, denomExp : int} * MidiSmf.smf -> MidiSmf.smf
```

`setTimeSignature (tick, {numerator, denomExp}, smf)` inserts or replaces `MetaTimeSignature` at `tick` in track 0.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-settimesignature.numerator"></a>`numerator` | `int` |  |
| <a name="fld-settimesignature.denomexp"></a>`denomExp` | `int` |  |

### <a name="val-setkeysignature"></a>`setKeySignature`

```sml
val setKeySignature : IntInf.int * {sharpsFlats : int, isMinor : bool} * MidiSmf.smf -> MidiSmf.smf
```

`setKeySignature (tick, {sharpsFlats, isMinor}, smf)` inserts or replaces `MetaKeySignature` at `tick` in track 0.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setkeysignature.sharpsflats"></a>`sharpsFlats` | `int` |  |
| <a name="fld-setkeysignature.isminor"></a>`isMinor` | `bool` |  |

## Musical Transformations

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : {semitones : int, skipPercussion : bool} -> MidiSmf.smf -> MidiSmf.smf
```

`transpose {semitones, skipPercussion} smf` transposes all NoteOn/NoteOff/PolyPressure pitches (clamped `0..127`), skipping channel 9 when `skipPercussion = true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transpose.semitones"></a>`semitones` | `int` |  |
| <a name="fld-transpose.skippercussion"></a>`skipPercussion` | `bool` |  |

### <a name="val-scalevelocity"></a>`scaleVelocity`

```sml
val scaleVelocity : {factor : real} -> MidiSmf.smf -> MidiSmf.smf
```

`scaleVelocity {factor} smf` scales non-zero `NoteOn` velocities by `factor` (clamped `1..127`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scalevelocity.factor"></a>`factor` | `real` |  |

### <a name="val-shiftticks"></a>`shiftTicks`

```sml
val shiftTicks : IntInf.int -> MidiSmf.smf -> MidiSmf.smf
```

`shiftTicks delta smf` shifts all track events by `delta` ticks (clamped at `>= 0`).

### <a name="val-quantize"></a>`quantize`

```sml
val quantize : {gridBeats : Rational.t, swing : real, strength : real} -> MidiSmf.smf -> MidiSmf.smf
```

`quantize {gridBeats, swing, strength} smf` snaps note onset ticks toward an exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) beat grid (`swing` in `0.0..0.5`, `strength` in `0.0..1.0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantize.gridbeats"></a>`gridBeats` | `Rational.t` |  |
| <a name="fld-quantize.swing"></a>`swing` | `real` |  |
| <a name="fld-quantize.strength"></a>`strength` | `real` |  |

### <a name="val-crop"></a>`crop`

```sml
val crop : {startTick : IntInf.int, endTick : IntInf.int} -> MidiSmf.smf -> MidiSmf.smf
```

`crop {startTick, endTick} smf` slices `smf` to `[startTick, endTick]` and rebases ticks to start at `0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crop.starttick"></a>`startTick` | `IntInf.int` |  |
| <a name="fld-crop.endtick"></a>`endTick` | `IntInf.int` |  |

### <a name="val-concat"></a>`concat`

```sml
val concat : MidiSmf.smf * MidiSmf.smf -> MidiSmf.smf
```

`concat (a, b)` concatenates two SMFs sequentially (resampling `b` to `a`'s PPQN if needed).

### <a name="val-filterevents"></a>`filterEvents`

```sml
val filterEvents : (MidiSmf.track_event -> bool) -> MidiSmf.smf -> MidiSmf.smf
```

`filterEvents pred smf` retains only track events satisfying `pred` (always preserving `MetaEndOfTrack`).

### <a name="val-toformat0"></a>`toFormat0`

```sml
val toFormat0 : MidiSmf.smf -> MidiSmf.smf
```

`toFormat0 smf` merges all tracks of `smf` into a single sorted Format 0 track via deterministic k-way merge.

### <a name="val-toformat1"></a>`toFormat1`

```sml
val toFormat1 : MidiSmf.smf -> MidiSmf.smf
```

`toFormat1 smf` splits a Format 0 SMF into a tempo/meta track 0 plus one Format 1 track per active MIDI channel.

### <a name="val-resampleppqn"></a>`resamplePpqn`

```sml
val resamplePpqn : int -> MidiSmf.smf -> MidiSmf.smf
```

`resamplePpqn newPpqn smf` rescales all tick timestamps to `Ppqn newPpqn` using exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) rounding.

### <a name="val-thincontrolchanges"></a>`thinControlChanges`

```sml
val thinControlChanges : {minDeltaTicks : int} -> MidiSmf.smf -> MidiSmf.smf
```

`thinControlChanges {minDeltaTicks} smf` removes redundant consecutive CC updates on the same `(channel, controller)` closer than `minDeltaTicks`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-thincontrolchanges.mindeltaticks"></a>`minDeltaTicks` | `int` |  |

## See also

[`MIDI_SMF`](../sig/MIDI_SMF.md), [`MIDI_TIMELINE`](../sig/MIDI_TIMELINE.md), [`MIDI_BUILD`](../sig/MIDI_BUILD.md)

---

<sub>Generated by runedoc from lib/midi/midi\_edit\_sig.sml; do not edit.</sub>
