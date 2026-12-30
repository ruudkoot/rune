(* Fluent high-level MIDI composition DSL with exact Rational durations
   (docs/plans/lib/midi.md, M6).

   Implements: MIDI_BUILD *)
structure MidiBuild :> MIDI_BUILD =
struct
  structure M = MidiMsg
  structure S = MidiSmf
  structure R = Rational

  datatype music =
      Rest of R.t
    | Note of {key : int, vel : int, dur : R.t}
    | Chord of {keys : int list, vel : int, dur : R.t}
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

  val whole         = R.fromInt 4
  val half          = R.fromInt 2
  val quarter       = R.fromInt 1
  val eighth        = R.make (IntInf.fromInt 1, IntInf.fromInt 2)
  val sixteenth     = R.make (IntInf.fromInt 1, IntInf.fromInt 4)
  val tripletEighth = R.make (IntInf.fromInt 1, IntInf.fromInt 3)

  fun dotted d = R.* (d, R.make (IntInf.fromInt 3, IntInf.fromInt 2))

  fun note (k, v, d) = Note {key = k, vel = v, dur = d}
  fun chord (ks, v, d) = Chord {keys = ks, vel = v, dur = d}
  fun rest d = Rest d
  fun seq ms = Seq ms
  fun par ms = Par ms
  fun loop (n, m) = if n <= 0 then Seq [] else Seq (List.tabulate (n, fn _ => m))
  fun arpeggio (ks, v, stepDur) = Seq (List.map (fn k => Note {key = k, vel = v, dur = stepDur}) ks)

  fun maxRat (a, b) = if R.compare (a, b) = LESS then b else a

  fun durationBeats (m : music) : R.t =
    case m of
      Rest d => d
    | Note {dur, ...} => dur
    | Chord {dur, ...} => dur
    | Seq ms => List.foldl (fn (x, acc) => R.+ (acc, durationBeats x)) R.zero ms
    | Par ms => List.foldl (fn (x, acc) => maxRat (acc, durationBeats x)) R.zero ms
    | _ => R.zero

  type track_spec = {
    name : string,
    channel : int,
    program : int option,
    music : music
  }

  fun buildSmf {ppqn, bpm, timeSig, keySig, tracks} : S.smf =
    let
      val effPpqn = Int.max (1, Int.min (32767, ppqn))
      val ppqnR = R.fromInt effPpqn
      fun clamp7 x = Int.max (0, Int.min (127, x))
      fun clampCh c = Int.max (0, Int.min (15, c))
      fun clampDur d = if R.compare (d, R.zero) = LESS then R.zero else d
      fun beatToTick (b : R.t) : IntInf.int =
        let val s = R.* (b, ppqnR)
            val n = R.num s val d = R.den s
        in IntInf.div (IntInf.+ (n, IntInf.div (d, IntInf.fromInt 2)), d) end

      fun lowerTrack (ch0 : int, m : music) : S.track_event list =
        let
          val ch = clampCh ch0
          val evsRev = ref ([] : S.track_event list)
          fun emit (b : R.t, ev : M.smf_event) =
            evsRev := {delta = 0, tick = beatToTick b, event = ev} :: !evsRev
          fun go (curB : R.t, node : music) : R.t =
            case node of
              Rest d => R.+ (curB, clampDur d)
            | Note {key, vel, dur} =>
                let val endB = R.+ (curB, clampDur dur)
                    val k = clamp7 key val v = clamp7 vel
                in
                  emit (curB, M.SmfChannel (M.NoteOn {channel = ch, key = k, velocity = v}));
                  emit (endB, M.SmfChannel (M.NoteOff {channel = ch, key = k, velocity = 0}));
                  endB
                end
            | Chord {keys, vel, dur} =>
                let val endB = R.+ (curB, clampDur dur)
                    val v = clamp7 vel
                in
                  List.app (fn k => emit (curB, M.SmfChannel (M.NoteOn {channel = ch, key = clamp7 k, velocity = v}))) keys;
                  List.app (fn k => emit (endB, M.SmfChannel (M.NoteOff {channel = ch, key = clamp7 k, velocity = 0}))) keys;
                  endB
                end
            | Cc {controller, value} => (emit (curB, M.SmfChannel (M.ControlChange {channel = ch, controller = clamp7 controller, value = clamp7 value})); curB)
            | Program p => (emit (curB, M.SmfChannel (M.ProgramChange {channel = ch, program = clamp7 p})); curB)
            | PitchBend v => (emit (curB, M.SmfChannel (M.PitchBend {channel = ch, value = Int.max (0, Int.min (16383, v))})); curB)
            | Tempo b => (emit (curB, M.SmfMeta (M.MetaTempo (M.bpmToMicros b))); curB)
            | TimeSig {numerator, denomExp} =>
                (emit (curB, M.SmfMeta (M.MetaTimeSignature {numerator = Int.max (1, numerator), denomExp = Int.max (0, Int.min (8, denomExp)), clocksPerClick = 24, thirtySecondsPerQuarter = 8})); curB)
            | KeySig ks => (emit (curB, M.SmfMeta (M.MetaKeySignature ks)); curB)
            | Lyric s => (emit (curB, M.SmfMeta (M.metaText (M.Lyric, s))); curB)
            | Marker s => (emit (curB, M.SmfMeta (M.metaText (M.Marker, s))); curB)
            | Seq ms => List.foldl (fn (x, b) => go (b, x)) curB ms
            | Par ms => List.foldl (fn (x, mx) => maxRat (mx, go (curB, x))) curB ms
          val _ = go (R.zero, m)
        in List.rev (!evsRev) end

      val metaHeader : S.track_event list = [
        {delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta (M.MetaTimeSignature {numerator = Int.max (1, #numerator timeSig), denomExp = Int.max (0, Int.min (8, #denomExp timeSig)), clocksPerClick = 24, thirtySecondsPerQuarter = 8})},
        {delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta (M.MetaKeySignature keySig)},
        {delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta (M.MetaTempo (M.bpmToMicros bpm))}
      ]

      fun mkTrackEvs (isFirst, {name, channel, program, music} : track_spec) : S.track =
        let
          val ch = clampCh channel
          val hdr =
            (if isFirst then metaHeader else [])
            @ (if name <> "" then [{delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta (M.metaText (M.TrackName, name))}] else [])
            @ (case program of SOME p => [{delta = 0, tick = IntInf.fromInt 0, event = M.SmfChannel (M.ProgramChange {channel = ch, program = clamp7 p})}] | NONE => [])
          val body = S.recomputeDeltas (hdr @ lowerTrack (ch, music))
          val endTick = case List.rev body of {tick, ...} :: _ => tick | [] => IntInf.fromInt 0
        in S.makeTrack (body @ [{delta = 0, tick = endTick, event = M.SmfMeta M.MetaEndOfTrack}]) end

      val builtTracks =
        case tracks of
          [] => [S.makeTrack (metaHeader @ [{delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta M.MetaEndOfTrack}])]
        | [one] => [mkTrackEvs (true, one)]
        | _ =>
            let
              val condTrack = S.makeTrack (metaHeader @ [{delta = 0, tick = IntInf.fromInt 0, event = M.SmfMeta M.MetaEndOfTrack}])
            in condTrack :: List.map (fn spec => mkTrackEvs (false, spec)) tracks end
      val fmt = if length builtTracks <= 1 then S.Format0 else S.Format1
    in {format = fmt, division = S.Ppqn effPpqn, tracks = builtTracks, extraChunks = []} end
end
