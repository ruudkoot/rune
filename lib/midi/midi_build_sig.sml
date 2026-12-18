(* Fluent high-level MIDI composition DSL with exact `Rational.t` durations
   (whole, half, quarter, eighth, tuplets, dotted notes), sequential & parallel
   combinators, tempo/key/time signatures, and lyrics.

   Area: Audio and MIDI

   See also: `MIDI_SMF`, `MIDI_EDIT`, `MIDI_TIMELINE`, `RATIONAL` *)
signature MIDI_BUILD =
sig
  (* Compositional musical fragment over exact `Rational.t` quarter-note durations. *)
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

  (* Standard exact musical durations in quarter-note beats (`whole = 4`, `quarter = 1`, `tripletEighth = 1/3`). *)
  val whole : Rational.t
  (* Half note duration (`2` quarter-note beats). *)
  val half : Rational.t
  (* Quarter note duration (`1` quarter-note beat). *)
  val quarter : Rational.t
  (* Eighth note duration (`1/2` quarter-note beat). *)
  val eighth : Rational.t
  (* Sixteenth note duration (`1/4` quarter-note beat). *)
  val sixteenth : Rational.t
  (* Triplet eighth note duration (`1/3` quarter-note beat). *)
  val tripletEighth : Rational.t

  (* `dotted d` scales duration `d` by `3/2`.

     Example: `MidiBuild.dotted MidiBuild.quarter = Rational.make (IntInf.fromInt 3, IntInf.fromInt 2)` *)
  val dotted : Rational.t -> Rational.t

  (* `note (key, vel, dur)` constructs a `Note`. *)
  val note : int * int * Rational.t -> music

  (* `chord (keys, vel, dur)` constructs a simultaneous `Chord`. *)
  val chord : int list * int * Rational.t -> music

  (* `rest dur` constructs a `Rest`. *)
  val rest : Rational.t -> music

  (* `seq ms` sequences fragments back-to-back. *)
  val seq : music list -> music

  (* `par ms` overlays fragments starting at the same beat. *)
  val par : music list -> music

  (* `loop (n, m)` repeats `m` `n` times in sequence. *)
  val loop : int * music -> music

  (* `arpeggio (keys, vel, stepDur)` plays `keys` sequentially at `stepDur` intervals. *)
  val arpeggio : int list * int * Rational.t -> music

  (* `durationBeats m` returns the exact total beat length of `m`. *)
  val durationBeats : music -> Rational.t

  (* Track specification for `buildSmf`. *)
  type track_spec = {
    name : string,
    channel : int,
    program : int option,
    music : music
  }

  (* `buildSmf {ppqn, bpm, timeSig, keySig, tracks}` compiles track specs into a Format 1 (or Format 0 if single track) `MidiSmf.smf`. *)
  val buildSmf : {
    ppqn : int,
    bpm : real,
    timeSig : {numerator : int, denomExp : int},
    keySig : {sharpsFlats : int, isMinor : bool},
    tracks : track_spec list
  } -> MidiSmf.smf
end
