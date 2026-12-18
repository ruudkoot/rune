(* Exact Rational musical timeline, piecewise-linear tempo & time-signature map,
   and microtonal frequency calculation (docs/plans/lib/midi.md, M5).

   Implements: MIDI_TIMELINE *)
structure MidiTimeline :> MIDI_TIMELINE =
struct
  structure M = MidiMsg
  structure S = MidiSmf

  type tempo_point = {
    tick : IntInf.int,
    microsPerQuarter : int,
    atMicros : IntInf.int
  }

  type timesig_point = {
    tick : IntInf.int,
    numerator : int,
    denomExp : int,
    bar : int
  }

  type keysig_point = {
    tick : IntInf.int,
    sharpsFlats : int,
    isMinor : bool
  }

  type timeline = {
    divVal : S.division,
    tempos : tempo_point list,
    timeSigs : timesig_point list,
    keySigs : keysig_point list,
    maxTick : IntInf.int
  }

  fun pow2 n =
    let fun lp (0, a) = a | lp (k, a) = lp (k - 1, a * 2)
    in lp (Int.max (0, Int.min (16, n)), 1) end

  fun fromSmf (doc : S.smf) : timeline =
    let
      val rawTempos = ref ([] : (IntInf.int * int) list)
      val rawTsigs = ref ([] : (IntInf.int * int * int) list)
      val rawKsigs = ref ([] : (IntInf.int * int * bool) list)
      val maxT = ref (IntInf.fromInt 0)

      val () = List.app (fn trk =>
        List.app (fn {tick, event, ...} =>
          (if IntInf.> (tick, !maxT) then maxT := tick else ();
           case event of
             M.SmfMeta (M.MetaTempo us) => rawTempos := (tick, Int.max (1, us)) :: !rawTempos
           | M.SmfMeta (M.MetaTimeSignature {numerator, denomExp, ...}) =>
               rawTsigs := (tick, Int.max (1, numerator), Int.max (0, Int.min (8, denomExp))) :: !rawTsigs
           | M.SmfMeta (M.MetaKeySignature {sharpsFlats, isMinor}) =>
               rawKsigs := (tick, sharpsFlats, isMinor) :: !rawKsigs
           | _ => ())) (#events trk)) (#tracks doc)

      (* Keep last tempo at identical tick *)
      val sortedT0 = ListSort.sort (fn ((t1, _), (t2, _)) => IntInf.compare (t1, t2)) (List.rev (!rawTempos))
      fun dedupT [] = []
        | dedupT [x] = [x]
        | dedupT ((t1, v1) :: (rest as (t2, _) :: _)) =
            if t1 = t2 then dedupT rest else (t1, v1) :: dedupT rest
      val dedupedT =
        case dedupT sortedT0 of
          [] => [(IntInf.fromInt 0, 500000)]
        | xs as ((t0, _) :: _) => if t0 = IntInf.fromInt 0 then xs else (IntInf.fromInt 0, 500000) :: xs

      val ppqnInf =
        case #division doc of
          S.Ppqn p => IntInf.fromInt p
        | S.Smpte _ => IntInf.fromInt 480

      fun buildTempos ([], _, _, acc) = List.rev acc
        | buildTempos ((tk, us) :: rest, prevTk, prevUs, acc) =
            let
              val dt = IntInf.- (tk, prevTk)
              val prevRate =
                case acc of
                  {microsPerQuarter, ...} :: _ => IntInf.fromInt microsPerQuarter
                | [] => IntInf.fromInt 500000
              val curUs = IntInf.+ (prevUs, IntInf.div (IntInf.* (dt, prevRate), ppqnInf))
            in
              buildTempos (rest, tk, curUs, {tick = tk, microsPerQuarter = us, atMicros = curUs} :: acc)
            end
      val tempos = buildTempos (dedupedT, IntInf.fromInt 0, IntInf.fromInt 0, [])

      val sortedTs0 = ListSort.sort (fn ((t1, _, _), (t2, _, _)) => IntInf.compare (t1, t2)) (List.rev (!rawTsigs))
      fun dedupTs [] = []
        | dedupTs [x] = [x]
        | dedupTs ((t1, n1, d1) :: (rest as (t2, _, _) :: _)) =
            if t1 = t2 then dedupTs rest else (t1, n1, d1) :: dedupTs rest
      val dedupedTs =
        case dedupTs sortedTs0 of
          [] => [(IntInf.fromInt 0, 4, 2)]
        | xs as ((t0, _, _) :: _) => if t0 = IntInf.fromInt 0 then xs else (IntInf.fromInt 0, 4, 2) :: xs

      fun ticksPerBar (num, dexp) =
        let val den = pow2 dexp
        in IntInf.max (IntInf.fromInt 1, IntInf.div (IntInf.* (IntInf.fromInt (num * 4), ppqnInf), IntInf.fromInt den)) end

      fun buildTsigs ([], _, _, _, _, acc) = List.rev acc
        | buildTsigs ((tk, num, dexp) :: rest, prevTk, prevNum, prevDexp, prevBar, acc) =
            let
              val dt = IntInf.- (tk, prevTk)
              val tpb = ticksPerBar (prevNum, prevDexp)
              val barsElapsed = IntInf.toInt (IntInf.div (dt, tpb))
              val curBar = prevBar + barsElapsed
            in
              buildTsigs (rest, tk, num, dexp, curBar, {tick = tk, numerator = num, denomExp = dexp, bar = curBar} :: acc)
            end
      val timeSigs = buildTsigs (dedupedTs, IntInf.fromInt 0, 4, 2, 1, [])

      val sortedKs = ListSort.sort (fn ((t1, _, _), (t2, _, _)) => IntInf.compare (t1, t2)) (List.rev (!rawKsigs))
      val keySigs = List.map (fn (tk, sf, im) => {tick = tk, sharpsFlats = sf, isMinor = im}) sortedKs
    in
      {divVal = #division doc, tempos = tempos, timeSigs = timeSigs, keySigs = keySigs, maxTick = !maxT}
    end

  fun division (tl : timeline) = #divVal tl
  fun tempoPoints (tl : timeline) = #tempos tl
  fun timeSigPoints (tl : timeline) = #timeSigs tl
  fun keySigPoints (tl : timeline) = #keySigs tl
  fun totalTicks (tl : timeline) = #maxTick tl

  fun findTempoPoint (tps : tempo_point list, tick : IntInf.int) : tempo_point =
    let
      fun lp ([], last) = last
        | lp (tp :: rest, last) =
            if IntInf.<= (#tick tp, tick) then lp (rest, tp) else last
    in
      case tps of
        [] => {tick = IntInf.fromInt 0, microsPerQuarter = 500000, atMicros = IntInf.fromInt 0}
      | first :: rest => lp (rest, first)
    end

  fun tempoAt (tl : timeline, tick : IntInf.int) : int =
    #microsPerQuarter (findTempoPoint (#tempos tl, tick))

  fun tickToMicros (tl : timeline, tick : IntInf.int) : IntInf.int =
    if IntInf.<= (tick, IntInf.fromInt 0) then IntInf.fromInt 0
    else
      case #divVal tl of
        S.Ppqn ppqn =>
          let
            val tp = findTempoPoint (#tempos tl, tick)
            val dt = IntInf.- (tick, #tick tp)
          in
            IntInf.+ (#atMicros tp, IntInf.div (IntInf.* (dt, IntInf.fromInt (#microsPerQuarter tp)), IntInf.fromInt ppqn))
          end
      | S.Smpte {rate, ticksPerFrame} =>
          let
            val ticksPerSec = M.smpteRateFps rate * Real.fromInt ticksPerFrame
            val secs = Real.fromLargeInt tick / ticksPerSec
            val us = secs * 1000000.0
          in
            if Real.isFinite us then Real.toLargeInt IEEEReal.TO_NEAREST us
            else IntInf.fromInt 0
          end

  fun tickToSeconds (tl : timeline, tick : IntInf.int) : real =
    Real.fromLargeInt (tickToMicros (tl, tick)) / 1000000.0

  fun secondsToTick (tl : timeline, secs : real) : IntInf.int =
    if secs <= 0.0 then IntInf.fromInt 0
    else
      case #divVal tl of
        S.Ppqn ppqn =>
          let
            val usR = secs * 1000000.0
            val targetUs =
              if Real.isFinite usR then Real.toLargeInt IEEEReal.TO_NEAREST usR
              else IntInf.fromInt 0
            fun findByUs ([], last) = last
              | findByUs (tp :: rest, last) =
                  if IntInf.<= (#atMicros tp, targetUs) then findByUs (rest, tp) else last
            val tp =
              case #tempos tl of
                [] => {tick = IntInf.fromInt 0, microsPerQuarter = 500000, atMicros = IntInf.fromInt 0}
              | first :: rest => findByUs (rest, first)
            val remUs = IntInf.- (targetUs, #atMicros tp)
            val addTicks = IntInf.div (IntInf.+ (IntInf.* (remUs, IntInf.fromInt ppqn), IntInf.fromInt (#microsPerQuarter tp div 2)), IntInf.fromInt (#microsPerQuarter tp))
          in IntInf.+ (#tick tp, addTicks) end
      | S.Smpte {rate, ticksPerFrame} =>
          let val tR = secs * M.smpteRateFps rate * Real.fromInt ticksPerFrame
          in if Real.isFinite tR then Real.toLargeInt IEEEReal.TO_NEAREST tR else IntInf.fromInt 0 end

  fun durationSeconds tl = tickToSeconds (tl, #maxTick tl)

  fun tickToBeat (tl : timeline, tick : IntInf.int) : Rational.t =
    case #divVal tl of
      S.Ppqn ppqn => Rational.make (tick, IntInf.fromInt ppqn)
    | S.Smpte {rate, ticksPerFrame} =>
        let val us = tickToMicros (tl, tick)
        in Rational.make (us, IntInf.fromInt 500000) end

  fun beatToTick (tl : timeline, beat : Rational.t) : IntInf.int =
    case #divVal tl of
      S.Ppqn ppqn =>
        let
          val scaled = Rational.* (beat, Rational.fromInt ppqn)
          val n = Rational.num scaled
          val d = Rational.den scaled
        in IntInf.div (IntInf.+ (n, IntInf.div (d, IntInf.fromInt 2)), d) end
    | S.Smpte _ =>
        let val secs = Real.fromLargeInt (Rational.num beat) / Real.fromLargeInt (Rational.den beat) * 0.5
        in secondsToTick (tl, secs) end

  fun tickToBarBeatTick (tl : timeline, tick : IntInf.int) : {bar : int, beat : int, tick : int} =
    let
      val ppqn = case #divVal tl of S.Ppqn p => IntInf.fromInt p | S.Smpte _ => IntInf.fromInt 480
      fun findTs ([], last) = last
        | findTs (ts :: rest, last) =
            if IntInf.<= (#tick ts, tick) then findTs (rest, ts) else last
      val ts =
        case #timeSigs tl of
          [] => {tick = IntInf.fromInt 0, numerator = 4, denomExp = 2, bar = 1}
        | first :: rest => findTs (rest, first)
      val den = pow2 (#denomExp ts)
      val ticksPerBeat = IntInf.max (IntInf.fromInt 1, IntInf.div (IntInf.* (IntInf.fromInt 4, ppqn), IntInf.fromInt den))
      val ticksPerBar = IntInf.* (IntInf.fromInt (#numerator ts), ticksPerBeat)
      val dt = IntInf.max (IntInf.fromInt 0, IntInf.- (tick, #tick ts))
      val (barsOff, remBar) = IntInf.divMod (dt, ticksPerBar)
      val (beatOff, remTick) = IntInf.divMod (remBar, ticksPerBeat)
    in
      {bar = #bar ts + IntInf.toInt barsOff, beat = 1 + IntInf.toInt beatOff, tick = IntInf.toInt remTick}
    end

  fun noteToHz {a4Hz : real, tuning : MidiSysEx.mts_entry vector option} (key : int) : real =
    let val k = Int.max (0, Int.min (127, key))
    in
      case tuning of
        SOME tbl =>
          if k < Vector.length tbl then MidiSysEx.mtsEntryToHz (Vector.sub (tbl, k)) * (a4Hz / 440.0)
          else a4Hz * Math.pow (2.0, Real.fromInt (k - 69) / 12.0)
      | NONE => a4Hz * Math.pow (2.0, Real.fromInt (k - 69) / 12.0)
    end
end
