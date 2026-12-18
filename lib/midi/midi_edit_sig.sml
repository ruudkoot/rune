(* Lossless surgical MIDI file updates, note-pair extraction/editing,
   transposition, exact `Rational.t` quantization, Format 1 <-> Format 0 track
   merging/splitting, and exact PPQN resampling.

   Area: Audio and MIDI

   See also: `MIDI_SMF`, `MIDI_TIMELINE`, `MIDI_BUILD` *)
signature MIDI_EDIT =
sig
  (* High-level paired MIDI note event spanning `onTick .. onTick + durationTicks`. *)
  type note_event = {
    track : int,
    channel : int,
    key : int,
    onTick : IntInf.int,
    durationTicks : IntInf.int,
    onVelocity : int,
    offVelocity : int
  }

  (* ---- Note-Level Inspection & Replacement ---- *)

  (* `notesOfTrack (trackIdx, trk)` pairs `NoteOn` and `NoteOff` (including vel-0 `NoteOn`) into `note_event` values sorted by `onTick`. *)
  val notesOfTrack : int * MidiSmf.track -> note_event list

  (* `allNotes smf` extracts all paired notes across every track in `smf` sorted by `onTick`. *)
  val allNotes : MidiSmf.smf -> note_event list

  (* `replaceTrackNotes (trackIdx, notes, smf)` replaces only the note events in track `trackIdx`.

     Preserves all non-note events in `trackIdx` and leaves all other tracks
     byte-identical. *)
  val replaceTrackNotes : int * note_event list * MidiSmf.smf -> MidiSmf.smf

  (* ---- Surgical Track & Metadata Updates (untouched tracks stay byte-identical!) ---- *)

  (* `updateTrack (idx, f, smf)` updates track `idx` via `f`, leaving every other track's `rawBytes` untouched. *)
  val updateTrack : int * (MidiSmf.track -> MidiSmf.track) * MidiSmf.smf -> MidiSmf.smf

  (* `addTrack (trk, smf)` appends `trk` to `smf` (promoting `Format0` to `Format1` if needed). *)
  val addTrack : MidiSmf.track * MidiSmf.smf -> MidiSmf.smf

  (* `removeTrack (idx, smf)` removes track `idx` from `smf`. *)
  val removeTrack : int * MidiSmf.smf -> MidiSmf.smf

  (* `setTrackName (idx, name, smf)` replaces or inserts `MetaText TrackName` at tick 0 of track `idx`. *)
  val setTrackName : int * string * MidiSmf.smf -> MidiSmf.smf

  (* `setTempo (tick, bpm, smf)` inserts or replaces a `MetaTempo` event at `tick` in track 0. *)
  val setTempo : IntInf.int * real * MidiSmf.smf -> MidiSmf.smf

  (* `setTimeSignature (tick, {numerator, denomExp}, smf)` inserts or replaces `MetaTimeSignature` at `tick` in track 0. *)
  val setTimeSignature : IntInf.int * {numerator : int, denomExp : int} * MidiSmf.smf -> MidiSmf.smf

  (* `setKeySignature (tick, {sharpsFlats, isMinor}, smf)` inserts or replaces `MetaKeySignature` at `tick` in track 0. *)
  val setKeySignature : IntInf.int * {sharpsFlats : int, isMinor : bool} * MidiSmf.smf -> MidiSmf.smf

  (* ---- Musical Transformations ---- *)

  (* `transpose {semitones, skipPercussion} smf` transposes all NoteOn/NoteOff/PolyPressure pitches (clamped `0..127`), skipping channel 9 when `skipPercussion = true`. *)
  val transpose : {semitones : int, skipPercussion : bool} -> MidiSmf.smf -> MidiSmf.smf

  (* `scaleVelocity {factor} smf` scales non-zero `NoteOn` velocities by `factor` (clamped `1..127`). *)
  val scaleVelocity : {factor : real} -> MidiSmf.smf -> MidiSmf.smf

  (* `shiftTicks delta smf` shifts all track events by `delta` ticks (clamped at `>= 0`). *)
  val shiftTicks : IntInf.int -> MidiSmf.smf -> MidiSmf.smf

  (* `quantize {gridBeats, swing, strength} smf` snaps note onset ticks toward an exact `Rational.t` beat grid (`swing` in `0.0..0.5`, `strength` in `0.0..1.0`). *)
  val quantize : {gridBeats : Rational.t, swing : real, strength : real} -> MidiSmf.smf -> MidiSmf.smf

  (* `crop {startTick, endTick} smf` slices `smf` to `[startTick, endTick]` and rebases ticks to start at `0`. *)
  val crop : {startTick : IntInf.int, endTick : IntInf.int} -> MidiSmf.smf -> MidiSmf.smf

  (* `concat (a, b)` concatenates two SMFs sequentially (resampling `b` to `a`'s PPQN if needed). *)
  val concat : MidiSmf.smf * MidiSmf.smf -> MidiSmf.smf

  (* `filterEvents pred smf` retains only track events satisfying `pred` (always preserving `MetaEndOfTrack`). *)
  val filterEvents : (MidiSmf.track_event -> bool) -> MidiSmf.smf -> MidiSmf.smf

  (* `toFormat0 smf` merges all tracks of `smf` into a single sorted Format 0 track via deterministic k-way merge. *)
  val toFormat0 : MidiSmf.smf -> MidiSmf.smf

  (* `toFormat1 smf` splits a Format 0 SMF into a tempo/meta track 0 plus one Format 1 track per active MIDI channel. *)
  val toFormat1 : MidiSmf.smf -> MidiSmf.smf

  (* `resamplePpqn newPpqn smf` rescales all tick timestamps to `Ppqn newPpqn` using exact `Rational.t` rounding. *)
  val resamplePpqn : int -> MidiSmf.smf -> MidiSmf.smf

  (* `thinControlChanges {minDeltaTicks} smf` removes redundant consecutive CC updates on the same `(channel, controller)` closer than `minDeltaTicks`. *)
  val thinControlChanges : {minDeltaTicks : int} -> MidiSmf.smf -> MidiSmf.smf
end
