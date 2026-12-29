(* Lossless surgical MIDI editing, note pairing, quantization, merge/split, and
   PPQN resampling (docs/plans/lib/midi.md, M6).

   Implements: MIDI_EDIT *)
structure MidiEdit :> MIDI_EDIT =
struct
  structure M = MidiMsg
  structure S = MidiSmf

  type note_event = {
    track : int,
    channel : int,
    key : int,
    onTick : IntInf.int,
    durationTicks : IntInf.int,
    onVelocity : int,
    offVelocity : int
  }

  fun stripEot (evs : S.track_event list) : S.track_event list =
    List.filter (fn {event = M.SmfMeta M.MetaEndOfTrack, ...} => false | _ => true) evs

  fun finishTrack (evs : S.track_event list) : S.track =
    let
      val body = S.recomputeDeltas (stripEot evs)
      val endTick = case List.rev body of {tick, ...} :: _ => tick | [] => IntInf.fromInt 0
      val withEot = body @ [{delta = 0, tick = endTick, event = M.SmfMeta M.MetaEndOfTrack}]
    in S.makeTrack withEot end

  (* ---- Note Pairing ---- *)

  fun notesOfTrack (trkIdx : int, trk : S.track) : note_event list =
    let
      val zero = IntInf.fromInt 0
      val one = IntInf.fromInt 1
      val qs : ((IntInf.int * int) list * (IntInf.int * int) list) array = Array.array (2048, ([], []))
      val doneRev = ref ([] : note_event list)
      val lastTick = ref zero

      fun enqueue (ch, key, item) =
        if ch < 0 orelse ch >= 16 orelse key < 0 orelse key >= 128 then ()
        else
          let
            val slot = ch * 128 + key
            val (f, b) = Array.sub (qs, slot)
          in Array.update (qs, slot, (f, item :: b)) end

      fun dequeue (ch, key) =
        if ch < 0 orelse ch >= 16 orelse key < 0 orelse key >= 128 then NONE
        else
          let val slot = ch * 128 + key
          in
            case Array.sub (qs, slot) of
              (x :: f, b) => (Array.update (qs, slot, (f, b)); SOME x)
            | ([], []) => NONE
            | ([], b) =>
                (case List.rev b of
                   x :: f => (Array.update (qs, slot, (f, [])); SOME x)
                 | [] => NONE)
          end

      val () = List.app (fn {tick, event, ...} =>
        (lastTick := tick;
         case event of
           M.SmfChannel (M.NoteOn {channel, key, velocity}) =>
             if velocity > 0 then
               enqueue (channel, key, (tick, velocity))
             else
               (case dequeue (channel, key) of
                  SOME (onT, onV) =>
                    doneRev := {track = trkIdx, channel = channel, key = key, onTick = onT,
                                durationTicks = IntInf.max (zero, IntInf.- (tick, onT)),
                                onVelocity = onV, offVelocity = 0} :: !doneRev
                | NONE => ())
         | M.SmfChannel (M.NoteOff {channel, key, velocity}) =>
             (case dequeue (channel, key) of
                SOME (onT, onV) =>
                  doneRev := {track = trkIdx, channel = channel, key = key, onTick = onT,
                              durationTicks = IntInf.max (zero, IntInf.- (tick, onT)),
                              onVelocity = onV, offVelocity = velocity} :: !doneRev
              | NONE => ())
         | _ => ())) (#events trk)

      (* Close any dangling notes at end of track *)
      fun flushSlot slot =
        if slot >= 2048 then ()
        else
          let
            val (f, b) = Array.sub (qs, slot)
            val ch = slot div 128
            val k = slot mod 128
            val () =
              if null f andalso null b then ()
              else
                List.app (fn (onT, onV) =>
                  doneRev := {track = trkIdx, channel = ch, key = k, onTick = onT,
                              durationTicks = IntInf.max (one, IntInf.- (!lastTick, onT)),
                              onVelocity = onV, offVelocity = 0} :: !doneRev) (f @ List.rev b)
          in flushSlot (slot + 1) end
      val () = flushSlot 0
    in
      ListSort.sort (fn (a, b) =>
        case IntInf.compare (#onTick a, #onTick b) of
          EQUAL => Int.compare (#key a, #key b)
        | ord => ord) (!doneRev)
    end

  fun allNotes (doc : S.smf) : note_event list =
    let
      fun collect (_, [], acc) = List.rev acc
        | collect (i, trk :: trks, acc) = collect (i + 1, trks, notesOfTrack (i, trk) :: acc)
      val nested = collect (0, #tracks doc, [])
    in
      ListSort.sort (fn (a, b) =>
        case IntInf.compare (#onTick a, #onTick b) of
          EQUAL => (case Int.compare (#track a, #track b) of EQUAL => Int.compare (#key a, #key b) | o1 => o1)
        | ord => ord) (List.concat nested)
    end

  fun updateTrack (idx : int, f : S.track -> S.track, doc : S.smf) : S.smf =
    let
      val n = length (#tracks doc)
      val () =
        if idx < 0 orelse idx >= n then
          MidiError.fail (MidiError.InvalidEdit, "MIDI-EDIT-TRK", "track index out of range")
        else ()
      fun walk (_, [], acc) = List.rev acc
        | walk (i, t :: ts, acc) = walk (i + 1, ts, (if i = idx then f t else t) :: acc)
      val tracks' = walk (0, #tracks doc, [])
    in {format = #format doc, division = #division doc, tracks = tracks', extraChunks = #extraChunks doc} end

  fun replaceTrackNotes (idx : int, notes : note_event list, doc : S.smf) : S.smf =
    updateTrack (idx, fn trk =>
      let
        val nonNotes =
          List.filter (fn {event, ...} =>
            case event of
              M.SmfChannel (M.NoteOn _) => false
            | M.SmfChannel (M.NoteOff _) => false
            | _ => true) (stripEot (#events trk))
        val taggedNotes =
          List.concat (List.map (fn nt => [
            (IntInf.+ (#onTick nt, IntInf.max (IntInf.fromInt 0, #durationTicks nt)), 0,
             {delta = 0, tick = IntInf.+ (#onTick nt, IntInf.max (IntInf.fromInt 0, #durationTicks nt)),
              event = M.SmfChannel (M.NoteOff {channel = #channel nt, key = #key nt, velocity = #offVelocity nt})}),
            (#onTick nt, 1,
             {delta = 0, tick = #onTick nt,
              event = M.SmfChannel (M.NoteOn {channel = #channel nt, key = #key nt, velocity = #onVelocity nt})})
          ]) notes)
        val sortedNoteEvs =
          List.map #3 (ListSort.sort (fn ((t1, p1, _), (t2, p2, _)) =>
            case IntInf.compare (t1, t2) of
              EQUAL => Int.compare (p1, p2)
            | ord => ord) taggedNotes)
      in finishTrack (nonNotes @ sortedNoteEvs) end, doc)

  fun addTrack (trk : S.track, doc : S.smf) : S.smf =
    let
      val newTracks = #tracks doc @ [trk]
      val fmt' = if #format doc = S.Format0 andalso length newTracks > 1 then S.Format1 else #format doc
    in {format = fmt', division = #division doc, tracks = newTracks, extraChunks = #extraChunks doc} end

  fun removeTrack (idx : int, doc : S.smf) : S.smf =
    let
      val n = length (#tracks doc)
      val () = if idx < 0 orelse idx >= n then MidiError.fail (MidiError.InvalidEdit, "MIDI-EDIT-TRK", "track index out of range") else ()
      fun walk (_, [], acc) = List.rev acc
        | walk (i, t :: ts, acc) = walk (i + 1, ts, if i = idx then acc else t :: acc)
      val tracks' = walk (0, #tracks doc, [])
    in {format = #format doc, division = #division doc, tracks = tracks', extraChunks = #extraChunks doc} end

  fun setMetaAt (idx : int, tick : IntInf.int, isSameMeta : M.meta_event -> bool, newMeta : M.meta_event, doc : S.smf) : S.smf =
    updateTrack (idx, fn trk =>
      let
        val kept = List.filter (fn {tick = t, event, ...} =>
          case event of
            M.SmfMeta m => not (t = tick andalso isSameMeta m)
          | _ => true) (stripEot (#events trk))
      in finishTrack ({delta = 0, tick = tick, event = M.SmfMeta newMeta} :: kept) end, doc)

  fun setTrackName (idx, name, doc) =
    setMetaAt (idx, IntInf.fromInt 0, fn M.MetaText {kind = M.TrackName, ...} => true | _ => false, M.metaText (M.TrackName, name), doc)

  fun setTempo (tick, bpm, doc) =
    setMetaAt (0, tick, fn M.MetaTempo _ => true | _ => false, M.MetaTempo (M.bpmToMicros bpm), doc)

  fun setTimeSignature (tick, {numerator, denomExp}, doc) =
    setMetaAt (0, tick, fn M.MetaTimeSignature _ => true | _ => false,
      M.MetaTimeSignature {numerator = numerator, denomExp = denomExp, clocksPerClick = 24, thirtySecondsPerQuarter = 8}, doc)

  fun setKeySignature (tick, ks, doc) =
    setMetaAt (0, tick, fn M.MetaKeySignature _ => true | _ => false, M.MetaKeySignature ks, doc)

  (* ---- Musical Transformations ---- *)

  fun mapAllEvents (f : S.track_event -> S.track_event) (doc : S.smf) : S.smf =
    {format = #format doc, division = #division doc,
     tracks = List.map (fn trk => finishTrack (List.map f (stripEot (#events trk)))) (#tracks doc),
     extraChunks = #extraChunks doc}

  fun transpose {semitones, skipPercussion} doc =
    let
      fun shiftKey (ch, k) =
        if skipPercussion andalso ch = MidiGm.percussionChannel then k
        else Int.max (0, Int.min (127, k + semitones))
    in
      mapAllEvents (fn ev as {delta, tick, event} =>
        case event of
          M.SmfChannel (M.NoteOn {channel, key, velocity}) =>
            {delta = delta, tick = tick, event = M.SmfChannel (M.NoteOn {channel = channel, key = shiftKey (channel, key), velocity = velocity})}
        | M.SmfChannel (M.NoteOff {channel, key, velocity}) =>
            {delta = delta, tick = tick, event = M.SmfChannel (M.NoteOff {channel = channel, key = shiftKey (channel, key), velocity = velocity})}
        | M.SmfChannel (M.PolyPressure {channel, key, pressure}) =>
            {delta = delta, tick = tick, event = M.SmfChannel (M.PolyPressure {channel = channel, key = shiftKey (channel, key), pressure = pressure})}
        | _ => ev) doc
    end

  fun scaleVelocity {factor} doc =
    let
      val f = if Real.isFinite factor then factor else 1.0
    in
      mapAllEvents (fn ev as {delta, tick, event} =>
        case event of
          M.SmfChannel (M.NoteOn {channel, key, velocity}) =>
            if velocity = 0 then ev
            else
              let
                val scaled = Real.fromInt velocity * f
                val v' =
                  if not (Real.isFinite scaled) orelse scaled <= 1.0 then 1
                  else if scaled >= 127.0 then 127
                  else Int.max (1, Int.min (127, Real.round scaled))
              in {delta = delta, tick = tick, event = M.SmfChannel (M.NoteOn {channel = channel, key = key, velocity = v'})} end
        | _ => ev) doc
    end

  fun shiftTicks deltaTick doc =
    mapAllEvents (fn {delta, tick, event} =>
      {delta = delta, tick = IntInf.max (IntInf.fromInt 0, IntInf.+ (tick, deltaTick)), event = event}) doc

  fun quantize {gridBeats, swing, strength} (doc : S.smf) : S.smf =
    let
      val zero = IntInf.fromInt 0
      val one = IntInf.fromInt 1
      val two = IntInf.fromInt 2
      val tl = MidiTimeline.fromSmf doc
      val gridTicks = IntInf.max (one, MidiTimeline.beatToTick (tl, gridBeats))
      val str = if Real.isFinite strength then Real.max (0.0, Real.min (1.0, strength)) else 0.0
      val sw = if Real.isFinite swing then Real.max (0.0, Real.min (0.5, swing)) else 0.0
      val swingDeltaR = sw * Real.fromLargeInt gridTicks
      val swingDelta = if Real.isFinite swingDeltaR then Real.toLargeInt IEEEReal.TO_NEAREST swingDeltaR else zero
      fun snapTick (t : IntInf.int) : IntInf.int =
        let
          val tPos = IntInf.max (zero, t)
          val (q, rem) = IntInf.divMod (tPos, gridTicks)
          val stepIdx = if IntInf.>= (IntInf.* (rem, two), gridTicks) then IntInf.+ (q, one) else q
          val baseTarget = IntInf.* (stepIdx, gridTicks)
          val targetTick =
            if IntInf.mod (stepIdx, two) = one then IntInf.+ (baseTarget, swingDelta)
            else baseTarget
          val diffR = Real.fromLargeInt (IntInf.- (targetTick, tPos)) * str
          val blended =
            if Real.isFinite diffR then IntInf.+ (tPos, Real.toLargeInt IEEEReal.TO_NEAREST diffR)
            else tPos
        in IntInf.max (zero, blended) end
      fun walkTracks (_, [], acc) = List.rev acc
        | walkTracks (i, trk :: trks, acc) =
            let
              val ns = notesOfTrack (i, trk)
              val qns = List.map (fn nt => {
                track = #track nt, channel = #channel nt, key = #key nt,
                onTick = snapTick (#onTick nt),
                durationTicks = IntInf.max (IntInf.fromInt 1, #durationTicks nt),
                onVelocity = #onVelocity nt, offVelocity = #offVelocity nt
              }) ns
              val tmpDoc = replaceTrackNotes (0, qns, {format = S.Format0, division = #division doc, tracks = [trk], extraChunks = []})
            in walkTracks (i + 1, trks, hd (#tracks tmpDoc) :: acc) end
      val tracks' = walkTracks (0, #tracks doc, [])
    in {format = #format doc, division = #division doc, tracks = tracks', extraChunks = #extraChunks doc} end

  fun crop {startTick, endTick} (doc : S.smf) : S.smf =
    let
      val tracks' = List.map (fn trk =>
        let
          val kept = List.mapPartial (fn {tick, event, ...} =>
            if IntInf.>= (tick, startTick) andalso IntInf.<= (tick, endTick) then
              SOME {delta = 0, tick = IntInf.- (tick, startTick), event = event}
            else NONE) (stripEot (#events trk))
        in finishTrack kept end) (#tracks doc)
    in {format = #format doc, division = #division doc, tracks = tracks', extraChunks = #extraChunks doc} end

  fun filterEvents pred doc =
    let
      val tracks' = List.map (fn trk =>
        finishTrack (List.filter pred (stripEot (#events trk)))) (#tracks doc)
    in {format = #format doc, division = #division doc, tracks = tracks', extraChunks = #extraChunks doc} end

  fun toFormat0 (doc : S.smf) : S.smf =
    let
      val allEvs = List.concat (List.map (fn trk => stripEot (#events trk)) (#tracks doc))
    in {format = S.Format0, division = #division doc, tracks = [finishTrack allEvs], extraChunks = #extraChunks doc} end

  fun toFormat1 (doc : S.smf) : S.smf =
    let
      val metaRev = ref ([] : S.track_event list)
      val buckets : S.track_event list array = Array.array (16, [])
      val () = List.app (fn trk =>
        List.app (fn ev =>
          case #event ev of
            M.SmfChannel cm =>
              let val ch = Int.max (0, Int.min (15, M.channelOf cm))
              in Array.update (buckets, ch, ev :: Array.sub (buckets, ch)) end
          | _ => metaRev := ev :: !metaRev) (stripEot (#events trk))) (#tracks doc)
      fun collectCh (ch, acc) =
        if ch >= 16 then List.rev acc
        else
          case Array.sub (buckets, ch) of
            [] => collectCh (ch + 1, acc)
          | revEvs => collectCh (ch + 1, finishTrack (List.rev revEvs) :: acc)
      val chanTracks = collectCh (0, [])
    in
      {format = S.Format1, division = #division doc, tracks = finishTrack (List.rev (!metaRev)) :: chanTracks, extraChunks = #extraChunks doc}
    end

  fun resamplePpqn (newPpqn : int) (doc : S.smf) : S.smf =
    if newPpqn <= 0 orelse newPpqn > 32767 then
      MidiError.fail (MidiError.InvalidEdit, "MIDI-EDIT-PPQN", "PPQN must be in 1..32767")
    else
      case #division doc of
        S.Ppqn oldPpqn =>
          if oldPpqn = newPpqn then doc
          else
            let
              val ratio = Rational.make (IntInf.fromInt newPpqn, IntInf.fromInt oldPpqn)
              fun scaleT tk =
                let val r = Rational.* (Rational.fromIntInf tk, ratio)
                    val n = Rational.num r val d = Rational.den r
                in IntInf.div (IntInf.+ (n, IntInf.div (d, IntInf.fromInt 2)), d) end
              val tracks' = List.map (fn trk =>
                finishTrack (List.map (fn {tick, event, ...} => {delta = 0, tick = scaleT tick, event = event}) (stripEot (#events trk)))) (#tracks doc)
            in {format = #format doc, division = S.Ppqn newPpqn, tracks = tracks', extraChunks = #extraChunks doc} end
      | S.Smpte _ => doc

  fun concat (a : S.smf, b0 : S.smf) : S.smf =
    let
      val b = case #division a of S.Ppqn p => resamplePpqn p b0 | S.Smpte _ => b0
      val endA = MidiTimeline.totalTicks (MidiTimeline.fromSmf a)
      val bShifted = shiftTicks endA b
      fun zipTracks ([], [], acc) = List.rev acc
        | zipTracks (ta :: as', [], acc) = zipTracks (as', [], finishTrack (stripEot (#events ta)) :: acc)
        | zipTracks ([], tb :: bs', acc) = zipTracks ([], bs', finishTrack (stripEot (#events tb)) :: acc)
        | zipTracks (ta :: as', tb :: bs', acc) =
            zipTracks (as', bs', finishTrack (stripEot (#events ta) @ stripEot (#events tb)) :: acc)
      val tracks' = zipTracks (#tracks a, #tracks bShifted, [])
      val maxN = length tracks'
      val fmt' = if maxN > 1 andalso #format a = S.Format0 then S.Format1 else #format a
    in {format = fmt', division = #division a, tracks = tracks', extraChunks = #extraChunks a} end

  fun thinControlChanges {minDeltaTicks} (doc : S.smf) : S.smf =
    let
      val minD = IntInf.fromInt (Int.max (0, minDeltaTicks))
      fun thinTrack (trk : S.track) : S.track =
        let
          val lastCc : IntInf.int option array = Array.array (2048, NONE)
          fun keep ({tick, event, ...} : S.track_event) =
            case event of
              M.SmfChannel (M.ControlChange {channel, controller, ...}) =>
                if channel < 0 orelse channel >= 16 orelse controller < 0 orelse controller >= 128 then true
                else
                  let val slot = channel * 128 + controller
                  in
                    case Array.sub (lastCc, slot) of
                      SOME pt =>
                        if IntInf.< (IntInf.- (tick, pt), minD) then false
                        else (Array.update (lastCc, slot, SOME tick); true)
                    | NONE => (Array.update (lastCc, slot, SOME tick); true)
                  end
            | _ => true
        in finishTrack (List.filter keep (stripEot (#events trk))) end
    in
      {format = #format doc, division = #division doc,
       tracks = List.map thinTrack (#tracks doc), extraChunks = #extraChunks doc}
    end
end
