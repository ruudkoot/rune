(* Exact `Rational.t` musical timeline, piecewise-linear tempo & time-signature
   map across PPQN and SMPTE SMF files, and equal-temperament / MTS microtonal
   frequency conversion.

   Area: Audio and MIDI

   See also: `MIDI_SMF`, `MIDI_SYSEX`, `MIDI_EDIT`, `RATIONAL` *)
signature MIDI_TIMELINE =
sig
  (* A tempo change entry on the timeline (`microsPerQuarter`, `atTick`, cumulative `atMicros`). *)
  type tempo_point = {
    tick : IntInf.int,
    microsPerQuarter : int,
    atMicros : IntInf.int
  }

  (* A time-signature change entry on the timeline. *)
  type timesig_point = {
    tick : IntInf.int,
    numerator : int,
    denomExp : int,
    bar : int (* 1-based measure number *)
  }

  (* A key-signature change entry on the timeline. *)
  type keysig_point = {
    tick : IntInf.int,
    sharpsFlats : int,
    isMinor : bool
  }

  (* Immutable compiled musical timeline extracted from an SMF. *)
  type timeline

  (* `fromSmf smf` builds a compiled tempo, time-signature, and key-signature timeline from `smf`. *)
  val fromSmf : MidiSmf.smf -> timeline

  (* `division tl` returns the header time division of `tl`. *)
  val division : timeline -> MidiSmf.division

  (* `tempoPoints tl` returns all tempo segments in ascending tick order. *)
  val tempoPoints : timeline -> tempo_point list

  (* `timeSigPoints tl` returns all time-signature segments in ascending tick order. *)
  val timeSigPoints : timeline -> timesig_point list

  (* `keySigPoints tl` returns all key-signature changes in ascending tick order. *)
  val keySigPoints : timeline -> keysig_point list

  (* `totalTicks tl` returns the maximum tick across all tracks of the source SMF. *)
  val totalTicks : timeline -> IntInf.int

  (* `tickToMicros (tl, tick)` converts `tick` to exact wall-clock microseconds using the piecewise-linear tempo map (or SMPTE rate). *)
  val tickToMicros : timeline * IntInf.int -> IntInf.int

  (* `tickToSeconds (tl, tick)` converts `tick` to wall-clock seconds. *)
  val tickToSeconds : timeline * IntInf.int -> real

  (* `secondsToTick (tl, secs)` inverts the tempo map to find the nearest tick at `secs` seconds. *)
  val secondsToTick : timeline * real -> IntInf.int

  (* `durationSeconds tl` returns the total playback duration of the SMF in seconds. *)
  val durationSeconds : timeline -> real

  (* `tickToBeat (tl, tick)` converts `tick` to exact quarter-note beats as a `Rational.t` (for PPQN divisions). *)
  val tickToBeat : timeline * IntInf.int -> Rational.t

  (* `beatToTick (tl, beat)` converts exact quarter-note `beat` to its nearest integer tick. *)
  val beatToTick : timeline * Rational.t -> IntInf.int

  (* `tickToBarBeatTick (tl, tick)` computes 1-based `(bar, beat)` plus remaining tick offset within that beat. *)
  val tickToBarBeatTick : timeline * IntInf.int -> {bar : int, beat : int, tick : int}

  (* `tempoAt (tl, tick)` returns the active microseconds-per-quarter-note at `tick` (default `500000` = 120 BPM). *)
  val tempoAt : timeline * IntInf.int -> int

  (* `noteToHz {a4Hz, tuning} key` computes the frequency in Hz for MIDI key `0..127` (equal temperament or optional 128-entry MTS tuning table).

     Example: `Real.abs (MidiTimeline.noteToHz {a4Hz = 440.0, tuning = NONE} 69 - 440.0) < 1e~9` *)
  val noteToHz : {a4Hz : real, tuning : MidiSysEx.mts_entry vector option} -> int -> real
end
