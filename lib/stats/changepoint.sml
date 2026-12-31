(* Changepoint detection (`G13NA`/`G13ND`, docs/plans/math/nag/stats-g.md,
   P8.M5): Killick-Fearnhead-Eckley exact `O(n)` PELT, exact `O(n^2)` Optimal
   Partitioning, and Binary Segmentation.

   Implements: CHANGEPOINT *)
structure Changepoint :> CHANGEPOINT =
struct
  datatype cost_model =
      NormalMean of real option
    | NormalVar of real option
    | NormalMeanVar
    | PoissonRate
    | ExponentialRate

  datatype penalty =
      Bic
    | Aic
    | Mbic
    | CustomPenalty of real

  type segment_info = {
    startIdx : int,
    endIdx : int,
    length : int,
    mean : real,
    variance : real,
    cost : real
  }

  type changepoint_result = {
    changepoints : int vector,
    segments : segment_info vector,
    totalCost : real,
    penaltyValue : real,
    nChangepoints : int
  }

  val lnTwoPi = Math.ln (2.0 * Math.pi)
  val translateBoundary = StatsInternal.translateBoundary

  fun estimateDiffVar (y : RealVector.vector) : real =
    let
      val n = RealVector.length y
    in
      if n < 2 then 1.0
      else
        let
          val diffs = RealVector.tabulate (n - 1, fn i => (RealVector.sub (y, i + 1) - RealVector.sub (y, i)) / Math.sqrt 2.0)
          val sdMad = StatsInternal.madScale diffs
        in
          if sdMad > 1.0e~8 then sdMad * sdMad
          else
            let
              val s = Stats.summarize (Vector.tabulate (n, fn i => RealVector.sub (y, i)))
            in Real.max (1.0e~8, #variance s) end
        end
    end

  fun preparePrefix (name : string, limits : StatsLimits.t, cost : cost_model, pen : penalty, minSegLen : int, y : RealVector.vector)
      : {n : int, effMin : int, beta : real, isMbic : bool, pruneK : real,
         segCost : int * int -> real, segStats : int * int -> real * real} =
    let
      val () = StatsLimits.validate limits
      val n = RealVector.length y
      val effMin =
        case cost of
          NormalMeanVar => Int.max (2, minSegLen)
        | _ => minSegLen
      val () =
        if n < 2 then
          StatsError.fail (StatsError.InsufficientData, name ^ ": series must have at least 2 observations")
        else if n > #maxSamples limits then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": series length exceeds maxSamples")
        else if minSegLen < 1 then
          StatsError.fail (StatsError.InvalidConfig, name ^ ": minSegLen must be >= 1")
        else if effMin > n then
          StatsError.fail (StatsError.InsufficientData, name ^ ": minSegLen exceeds series length")
        else if not (RealVector.all Real.isFinite y) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ ": series contains non-finite values")
        else ()
      val () =
        case cost of
          NormalMean (SOME s2) =>
            if not (Real.isFinite s2) orelse s2 <= 0.0 then
              StatsError.fail (StatsError.InvalidConfig, name ^ ": known variance must be finite and > 0")
            else ()
        | NormalVar (SOME mu) =>
            if not (Real.isFinite mu) then
              StatsError.fail (StatsError.NonFiniteInput, name ^ ": known mean must be finite")
            else ()
        | PoissonRate =>
            if RealVector.all (fn v => v >= 0.0) y then ()
            else StatsError.fail (StatsError.InvalidInput, name ^ ": PoissonRate requires y_i >= 0")
        | ExponentialRate =>
            if RealVector.all (fn v => v > 0.0) y then ()
            else StatsError.fail (StatsError.InvalidInput, name ^ ": ExponentialRate requires y_i > 0")
        | _ => ()

      (* Build O(1)-query prefix sums S1 and S2 *)
      val s1Arr = RealArray.array (n + 1, 0.0)
      val s2Arr = RealArray.array (n + 1, 0.0)
      val () =
        let
          fun lp i =
            if i >= n then ()
            else
              let val yi = RealVector.sub (y, i)
              in
                RealArray.update (s1Arr, i + 1, RealArray.sub (s1Arr, i) + yi);
                RealArray.update (s2Arr, i + 1, RealArray.sub (s2Arr, i) + yi * yi);
                lp (i + 1)
              end
        in lp 0 end
      val s1 = RealArray.vector s1Arr
      val s2 = RealArray.vector s2Arr

      val nParam =
        case cost of
          NormalMeanVar => 3.0
        | _ => 2.0
      val lnN = Math.ln (Real.fromInt n)
      val (beta, isMbic, pruneK) =
        case pen of
          Bic => (nParam * lnN, false, 0.0)
        | Aic => (2.0 * nParam, false, 0.0)
        | Mbic => (3.0 * lnN, true, ~lnN)
        | CustomPenalty b =>
            if not (Real.isFinite b) orelse b < 0.0 then
              StatsError.fail (StatsError.InvalidConfig, name ^ ": CustomPenalty must be finite and >= 0")
            else (b, false, 0.0)

      val fixedVar =
        case cost of
          NormalMean (SOME s2v) => s2v
        | NormalMean NONE => estimateDiffVar y
        | _ => 1.0
      val fixedMu =
        case cost of
          NormalVar (SOME mv) => mv
        | NormalVar NONE => RealVector.sub (s1, n) / Real.fromInt n
        | _ => 0.0

      fun segStats (s : int, t : int) : real * real =
        let
          val m = Real.fromInt (t - s)
          val sum1 = RealVector.sub (s1, t) - RealVector.sub (s1, s)
          val sum2 = RealVector.sub (s2, t) - RealVector.sub (s2, s)
          val mu = sum1 / m
          val sse = Real.max (0.0, sum2 - m * mu * mu)
        in (mu, sse / m) end

      fun segCostBase (s : int, t : int) : real =
        let
          val mInt = t - s
          val m = Real.fromInt mInt
          val sum1 = RealVector.sub (s1, t) - RealVector.sub (s1, s)
          val sum2 = RealVector.sub (s2, t) - RealVector.sub (s2, s)
        in
          case cost of
            NormalMean _ =>
              let val mu = sum1 / m
                  val sse = Real.max (0.0, sum2 - m * mu * mu)
              in sse / fixedVar end
          | NormalVar _ =>
              let val ss = Real.max (1.0e~15 * m, sum2 - 2.0 * fixedMu * sum1 + m * fixedMu * fixedMu)
                  val v = ss / m
              in m * (lnTwoPi + Math.ln v + 1.0) end
          | NormalMeanVar =>
              let val mu = sum1 / m
                  val sse = Real.max (1.0e~15 * m, sum2 - m * mu * mu)
                  val v = sse / m
              in m * (lnTwoPi + Math.ln v + 1.0) end
          | PoissonRate =>
              if sum1 <= 1.0e~30 then 0.0
              else ~2.0 * (sum1 * Math.ln (sum1 / m) - sum1)
          | ExponentialRate =>
              let val mu = Real.max (1.0e~30, sum1 / m)
              in 2.0 * m * (Math.ln mu + 1.0) end
        end

      fun segCost (s : int, t : int) : real =
        let val base = segCostBase (s, t)
        in if isMbic then base + Math.ln (Real.fromInt (t - s)) else base end
    in
      {n = n, effMin = effMin, beta = beta, isMbic = isMbic, pruneK = pruneK,
       segCost = segCost, segStats = segStats}
    end

  fun buildResult (n : int, cpts : int list, beta : real, isMbic : bool,
                   segCost : int * int -> real, segStats : int * int -> real * real) : changepoint_result =
    let
      val cptVec = Vector.fromList cpts
      fun mkSegs (s, [], acc) =
            let
              val (mu, v) = segStats (s, n)
              val c = segCost (s, n)
            in Vector.fromList (List.rev ({startIdx = s, endIdx = n, length = n - s, mean = mu, variance = v, cost = c} :: acc)) end
        | mkSegs (s, cp :: rest, acc) =
            let
              val (mu, v) = segStats (s, cp)
              val c = segCost (s, cp)
            in mkSegs (cp, rest, {startIdx = s, endIdx = cp, length = cp - s, mean = mu, variance = v, cost = c} :: acc) end
      val segs = mkSegs (0, cpts, [])
      val sumSegCost = Vector.foldl (fn (sg, acc) => acc + #cost sg) 0.0 segs
      val m = Vector.length cptVec
      val penTot = Real.fromInt m * beta
      val _ = isMbic
    in
      {
        changepoints = cptVec,
        segments = segs,
        totalCost = sumSegCost + penTot,
        penaltyValue = beta,
        nChangepoints = m
      }
    end

  fun backtrack (prev : int array, n : int) : int list =
    let
      fun lp (cur, acc) =
        let val p = Array.sub (prev, cur)
        in if p <= 0 then acc else lp (p, p :: acc) end
    in lp (n, []) end

  fun pelt {limits : StatsLimits.t, cost : cost_model, penalty : penalty, minSegLen : int}
           (y : RealVector.vector) : changepoint_result =
    translateBoundary (fn () =>
      let
        val {n, effMin, beta, isMbic, pruneK, segCost, segStats} =
          preparePrefix ("Changepoint.pelt", limits, cost, penalty, minSegLen, y)
        val fArr = RealArray.array (n + 1, Real.posInf)
        val prev = Array.array (n + 1, 0)
        val () = RealArray.update (fArr, 0, ~beta)

        (* Initialize first 2*effMin - 1 points without splitting *)
        val () =
          let
            fun initT t =
              if t >= Int.min (n + 1, 2 * effMin) then ()
              else (
                RealArray.update (fArr, t, segCost (0, t));
                Array.update (prev, t, 0);
                initT (t + 1)
              )
          in initT effMin end

        (* Killick-Fearnhead-Eckley (2012) PELT exact pruned dynamic programming *)
        fun stepT (t : int, candSet : int list) : unit =
          if t > n then ()
          else
            let
              val newCand = t - effMin
              val cands = if newCand >= effMin then newCand :: candSet else candSet
              fun evalAll ([], bestVal, bestS, evaluated) = (bestVal, bestS, evaluated)
                | evalAll (s :: rest, bestVal, bestS, evaluated) =
                    let
                      val fs = RealArray.sub (fArr, s)
                      val cst = segCost (s, t)
                      val candVal = fs + cst + beta
                    in
                      if candVal < bestVal then
                        evalAll (rest, candVal, s, (s, fs + cst) :: evaluated)
                      else
                        evalAll (rest, bestVal, bestS, (s, fs + cst) :: evaluated)
                    end
              val (fBest, sBest, evals) = evalAll (cands, Real.posInf, 0, [])
              val () = RealArray.update (fArr, t, fBest)
              val () = Array.update (prev, t, sBest)
              (* Exact PELT pruning: retain s iff F(s) + C(s, t) + K < F(t) *)
              val kept =
                List.foldl (fn ((s, v), acc) =>
                  if v + pruneK <= fBest + 1.0e~12 then s :: acc else acc) [] evals
            in
              stepT (t + 1, kept)
            end

        val () = if 2 * effMin <= n then stepT (2 * effMin, [0]) else ()
        val cpts = backtrack (prev, n)
      in
        buildResult (n, cpts, beta, isMbic, segCost, segStats)
      end)

  fun optimalPartitioning {limits : StatsLimits.t, cost : cost_model, penalty : penalty, minSegLen : int}
                          (y : RealVector.vector) : changepoint_result =
    translateBoundary (fn () =>
      let
        val {n, effMin, beta, isMbic, segCost, segStats, ...} =
          preparePrefix ("Changepoint.optimalPartitioning", limits, cost, penalty, minSegLen, y)
        val () =
          if IntInf.> (IntInf.* (IntInf.fromInt n, IntInf.fromInt n), IntInf.fromInt (#maxExactStates limits)) then
            StatsError.fail (StatsError.LimitExceeded,
              "Changepoint.optimalPartitioning: n^2 exceeds StatsLimits.maxExactStates")
          else ()
        val fArr = RealArray.array (n + 1, Real.posInf)
        val prev = Array.array (n + 1, 0)
        val () = RealArray.update (fArr, 0, ~beta)
        fun tLp t =
          if t > n then ()
          else
            let
              fun sLp (s, bestV, bestS) =
                if s > t - effMin then (bestV, bestS)
                else if s > 0 andalso s < effMin then sLp (effMin, bestV, bestS)
                else
                  let
                    val v = RealArray.sub (fArr, s) + segCost (s, t) + beta
                  in
                    if v < bestV then sLp (s + 1, v, s) else sLp (s + 1, bestV, bestS)
                  end
              val (bv, bs) = sLp (0, Real.posInf, 0)
            in
              RealArray.update (fArr, t, bv);
              Array.update (prev, t, bs);
              tLp (t + 1)
            end
        val () = tLp effMin
        val cpts = backtrack (prev, n)
      in
        buildResult (n, cpts, beta, isMbic, segCost, segStats)
      end)

  fun binSeg {limits : StatsLimits.t, cost : cost_model, penalty : penalty, minSegLen : int, maxChangepoints : int}
             (y : RealVector.vector) : changepoint_result =
    translateBoundary (fn () =>
      let
        val () =
          if maxChangepoints < 0 then
            StatsError.fail (StatsError.InvalidConfig, "Changepoint.binSeg: maxChangepoints must be >= 0")
          else ()
        val {n, effMin, beta, isMbic, segCost, segStats, ...} =
          preparePrefix ("Changepoint.binSeg", limits, cost, penalty, minSegLen, y)

        (* Find best single split inside segment [s, t) maximizing cost reduction *)
        fun bestSplitIn (s : int, t : int) : (int * real) option =
          if t - s < 2 * effMin then NONE
          else
            let
              val fullCost = segCost (s, t)
              fun lp (cp, bestGain, bestCp) =
                if cp > t - effMin then (bestGain, bestCp)
                else
                  let val gain = fullCost - (segCost (s, cp) + segCost (cp, t))
                  in if gain > bestGain then lp (cp + 1, gain, cp) else lp (cp + 1, bestGain, bestCp) end
              val (bg, bcp) = lp (s + effMin, ~Real.posInf, ~1)
            in
              if bcp >= 0 andalso bg > beta then SOME (bcp, bg) else NONE
            end

        (* Greedy global best-split Binary Segmentation up to maxChangepoints *)
        fun greedLoop (segs : (int * int) list, cptsAcc : int list, cnt : int) : int list =
          if cnt >= maxChangepoints then cptsAcc
          else
            let
              fun scanSegs ([], bestOpt) = bestOpt
                | scanSegs ((s, t) :: rest, bestOpt) =
                    case bestSplitIn (s, t) of
                      NONE => scanSegs (rest, bestOpt)
                    | SOME (cp, gain) =>
                        let
                          val best' =
                            case bestOpt of
                              NONE => SOME (s, t, cp, gain)
                            | SOME (_, _, _, bg) => if gain > bg then SOME (s, t, cp, gain) else bestOpt
                        in scanSegs (rest, best') end
            in
              case scanSegs (segs, NONE) of
                NONE => cptsAcc
              | SOME (sBest, tBest, cpBest, _) =>
                  let
                    val newSegs =
                      List.concat (List.map (fn (s, t) =>
                        if s = sBest andalso t = tBest then [(s, cpBest), (cpBest, t)]
                        else [(s, t)]) segs)
                  in greedLoop (newSegs, cpBest :: cptsAcc, cnt + 1) end
            end

        val rawCpts = greedLoop ([(0, n)], [], 0)
        val arr = Array.fromList rawCpts
        val () = ArraySort.sortInPlace Int.compare arr
        val sortedCpts = List.tabulate (Array.length arr, fn i => Array.sub (arr, i))
      in
        buildResult (n, sortedCpts, beta, isMbic, segCost, segStats)
      end)
end
