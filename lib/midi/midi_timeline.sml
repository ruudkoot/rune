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
    temposVec : (tempo_point * IntInf.int) vector,
    timeSigs : timesig_point list,
    timeSigsVec : timesig_point vector,
    keySigs : keysig_point list,
    maxTick : IntInf.int
  }

  val zeroInf = IntInf.fromInt 0
  val maxIntInf = IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823))

  fun pow2 n =
    let fun lp (0, a) = a | lp (k, a) = lp (k - 1, a * 2)
    in lp (Int.max (0, Int.min (16, n)), 1) end

  fun safePpqn (d : S.division) : int =
    case d of
      S.Ppqn p => Int.max (1, p)
    | S.Smpte _ => 480

  fun bsearchLastLe (vec : 'a vector, keyOf : 'a -> IntInf.int, target : IntInf.int) : 'a =
    let
      fun go (lo, hi) =
        if lo >= hi then Vector.sub (vec, lo)
        else
          let val mid = lo + (hi - lo + 1) div 2
          in
            if IntInf.<= (keyOf (Vector.sub (vec, mid)), target) then go (mid, hi)
            else go (lo, mid - 1)
          end
    in go (0, Vector.length vec - 1) end

  fun fromSmf (doc : S.smf) : timeline =
    let
      val rawTempos = ref ([] : (IntInf.int * int) list)
      val rawTsigs = ref ([] : (IntInf.int * int * int) list)
      val rawKsigs = ref ([] : (IntInf.int * int * bool) list)
      val maxT = ref zeroInf

      val () = List.app (fn trk =>
        List.app (fn {tick, event, ...} =>
          let val tk = IntInf.max (zeroInf, tick)
          in
            if IntInf.> (tk, !maxT) then maxT := tk else ();
            case event of
              M.SmfMeta (M.MetaTempo us) => rawTempos := (tk, Int.max (1, us)) :: !rawTempos
            | M.SmfMeta (M.MetaTimeSignature {numerator, denomExp, ...}) =>
                rawTsigs := (tk, Int.max (1, numerator), Int.max (0, Int.min (8, denomExp))) :: !rawTsigs
            | M.SmfMeta (M.MetaKeySignature {sharpsFlats, isMinor}) =>
                rawKsigs := (tk, sharpsFlats, isMinor) :: !rawKsigs
            | _ => ()
          end) (#events trk)) (#tracks doc)

      (* Keep last tempo at identical tick *)
      val sortedT0 = ListSort.sort (fn ((t1, _), (t2, _)) => IntInf.compare (t1, t2)) (List.rev (!rawTempos))
      fun dedupT [] = []
        | dedupT [x] = [x]
        | dedupT ((t1, v1) :: (rest as (t2, _) :: _)) =
            if t1 = t2 then dedupT rest else (t1, v1) :: dedupT rest
      val dedupedT =
        case dedupT sortedT0 of
          [] => [(zeroInf, 500000)]
        | xs as ((t0, _) :: _) => if t0 = zeroInf then xs else (zeroInf, 500000) :: xs

      val ppqnInf = IntInf.fromInt (safePpqn (#division doc))

      fun buildTempos ([], _, _, acc) = List.rev acc
        | buildTempos ((tk, us) :: rest, prevTk, prevScaledUs, acc) =
            let
              val dt = IntInf.- (tk, prevTk)
              val prevRate =
                case acc of
                  ({microsPerQuarter, ...}, _) :: _ => IntInf.fromInt microsPerQuarter
                | [] => IntInf.fromInt 500000
              val curScaledUs = IntInf.+ (prevScaledUs, IntInf.* (dt, prevRate))
              val curUs = IntInf.div (curScaledUs, ppqnInf)
              val tp : tempo_point = {tick = tk, microsPerQuarter = us, atMicros = curUs}
            in
              buildTempos (rest, tk, curScaledUs, (tp, curScaledUs) :: acc)
            end
      val tempoPairs = buildTempos (dedupedT, zeroInf, zeroInf, [])
      val tempos = List.map #1 tempoPairs
      val temposVec = Vector.fromList tempoPairs

      val sortedTs0 = ListSort.sort (fn ((t1, _, _), (t2, _, _)) => IntInf.compare (t1, t2)) (List.rev (!rawTsigs))
      fun dedupTs [] = []
        | dedupTs [x] = [x]
        | dedupTs ((t1, n1, d1) :: (rest as (t2, _, _) :: _)) =
            if t1 = t2 then dedupTs rest else (t1, n1, d1) :: dedupTs rest
      val dedupedTs =
        case dedupTs sortedTs0 of
          [] => [(zeroInf, 4, 2)]
        | xs as ((t0, _, _) :: _) => if t0 = zeroInf then xs else (zeroInf, 4, 2) :: xs

      fun ticksPerBar (num, dexp) =
        let val den = pow2 dexp
        in IntInf.max (IntInf.fromInt 1, IntInf.div (IntInf.* (IntInf.fromInt (num * 4), ppqnInf), IntInf.fromInt den)) end

      fun buildTsigs ([], _, _, _, _, acc) = List.rev acc
        | buildTsigs ((tk, num, dexp) :: rest, prevTk, prevNum, prevDexp, prevBar, acc) =
            let
              val dt = IntInf.- (tk, prevTk)
              val tpb = ticksPerBar (prevNum, prevDexp)
              val barsElapsedInf = IntInf.div (dt, tpb)
              val curBar = IntInf.toInt (IntInf.min (maxIntInf, IntInf.+ (IntInf.fromInt prevBar, barsElapsedInf)))
            in
              buildTsigs (rest, tk, num, dexp, curBar, {tick = tk, numerator = num, denomExp = dexp, bar = curBar} :: acc)
            end
      val timeSigs = buildTsigs (dedupedTs, zeroInf, 4, 2, 1, [])
      val timeSigsVec = Vector.fromList timeSigs

      val sortedKs = ListSort.sort (fn ((t1, _, _), (t2, _, _)) => IntInf.compare (t1, t2)) (List.rev (!rawKsigs))
      val keySigs = List.map (fn (tk, sf, im) => {tick = tk, sharpsFlats = sf, isMinor = im}) sortedKs
    in
      {divVal = #division doc, tempos = tempos, temposVec = temposVec,
       timeSigs = timeSigs, timeSigsVec = timeSigsVec, keySigs = keySigs, maxTick = !maxT}
    end

  fun division (tl : timeline) = #divVal tl
  fun tempoPoints (tl : timeline) = #tempos tl
  fun timeSigPoints (tl : timeline) = #timeSigs tl
  fun keySigPoints (tl : timeline) = #keySigs tl
  fun totalTicks (tl : timeline) = #maxTick tl

  val defaultTempoPair : tempo_point * IntInf.int =
    ({tick = zeroInf, microsPerQuarter = 500000, atMicros = zeroInf}, zeroInf)

  fun findTempoPair (vec : (tempo_point * IntInf.int) vector, tick : IntInf.int) : tempo_point * IntInf.int =
    if Vector.length vec = 0 then defaultTempoPair
    else bsearchLastLe (vec, fn (tp, _) => #tick tp, tick)

  fun tempoAt (tl : timeline, tick : IntInf.int) : int =
    #microsPerQuarter (#1 (findTempoPair (#temposVec tl, tick)))

  fun tickToMicros (tl : timeline, tick : IntInf.int) : IntInf.int =
    if IntInf.<= (tick, zeroInf) then zeroInf
    else
      case #divVal tl of
        S.Ppqn p =>
          let
            val ppqnInf = IntInf.fromInt (Int.max (1, p))
            val (tp, scaledUs) = findTempoPair (#temposVec tl, tick)
            val dt = IntInf.- (tick, #tick tp)
          in
            IntInf.div (IntInf.+ (scaledUs, IntInf.* (dt, IntInf.fromInt (#microsPerQuarter tp))), ppqnInf)
          end
      | S.Smpte {rate, ticksPerFrame} =>
          let
            val tpf = Int.max (1, ticksPerFrame)
            val ticksPerSec = M.smpteRateFps rate * Real.fromInt tpf
            val secs = Real.fromLargeInt tick / ticksPerSec
            val us = secs * 1000000.0
          in
            if Real.isFinite us then Real.toLargeInt IEEEReal.TO_NEAREST us
            else zeroInf
          end

  fun tickToSeconds (tl : timeline, tick : IntInf.int) : real =
    Real.fromLargeInt (tickToMicros (tl, tick)) / 1000000.0

  fun secondsToTick (tl : timeline, secs : real) : IntInf.int =
    if not (Real.isFinite secs) orelse secs <= 0.0 then zeroInf
    else
      case #divVal tl of
        S.Ppqn p =>
          let
            val ppqnInf = IntInf.fromInt (Int.max (1, p))
            val usR = secs * 1000000.0
            val targetUs =
              if Real.isFinite usR then Real.toLargeInt IEEEReal.TO_NEAREST usR
              else zeroInf
            val targetScaled = IntInf.* (targetUs, ppqnInf)
            val vec = #temposVec tl
            val (tp, scaledUs) =
              if Vector.length vec = 0 then defaultTempoPair
              else bsearchLastLe (vec, #2, targetScaled)
            val remScaled = IntInf.max (zeroInf, IntInf.- (targetScaled, scaledUs))
            val usPerQ = #microsPerQuarter tp
            val addTicks = IntInf.div (IntInf.+ (remScaled, IntInf.fromInt (usPerQ div 2)), IntInf.fromInt usPerQ)
          in IntInf.+ (#tick tp, addTicks) end
      | S.Smpte {rate, ticksPerFrame} =>
          let
            val tpf = Int.max (1, ticksPerFrame)
            val tR = secs * M.smpteRateFps rate * Real.fromInt tpf
          in if Real.isFinite tR then Real.toLargeInt IEEEReal.TO_NEAREST tR else zeroInf end

  fun durationSeconds tl = tickToSeconds (tl, #maxTick tl)

  fun tickToBeat (tl : timeline, tick : IntInf.int) : Rational.t =
    case #divVal tl of
      S.Ppqn p => Rational.make (tick, IntInf.fromInt (Int.max (1, p)))
    | S.Smpte _ =>
        let val us = tickToMicros (tl, tick)
        in Rational.make (us, IntInf.fromInt 500000) end

  fun beatToTick (tl : timeline, beat : Rational.t) : IntInf.int =
    case #divVal tl of
      S.Ppqn p =>
        let
          val scaled = Rational.* (beat, Rational.fromInt (Int.max (1, p)))
          val n = Rational.num scaled
          val d = Rational.den scaled
        in IntInf.div (IntInf.+ (n, IntInf.div (d, IntInf.fromInt 2)), d) end
    | S.Smpte _ =>
        let val secs = Real.fromLargeInt (Rational.num beat) / Real.fromLargeInt (Rational.den beat) * 0.5
        in secondsToTick (tl, secs) end

  fun tickToBarBeatTick (tl : timeline, tick : IntInf.int) : {bar : int, beat : int, tick : int} =
    let
      val ppqn = IntInf.fromInt (safePpqn (#divVal tl))
      val tsVec = #timeSigsVec tl
      val ts =
        if Vector.length tsVec = 0 then {tick = zeroInf, numerator = 4, denomExp = 2, bar = 1}
        else bsearchLastLe (tsVec, #tick, tick)
      val den = pow2 (#denomExp ts)
      val ticksPerBeat = IntInf.max (IntInf.fromInt 1, IntInf.div (IntInf.* (IntInf.fromInt 4, ppqn), IntInf.fromInt den))
      val ticksPerBar = IntInf.* (IntInf.fromInt (#numerator ts), ticksPerBeat)
      val dt = IntInf.max (zeroInf, IntInf.- (tick, #tick ts))
      val (barsOff, remBar) = IntInf.divMod (dt, ticksPerBar)
      val (beatOff, remTick) = IntInf.divMod (remBar, ticksPerBeat)
    in
      {bar = IntInf.toInt (IntInf.min (maxIntInf, IntInf.+ (IntInf.fromInt (#bar ts), barsOff))),
       beat = 1 + IntInf.toInt (IntInf.min (maxIntInf, beatOff)),
       tick = IntInf.toInt (IntInf.min (maxIntInf, remTick))}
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
