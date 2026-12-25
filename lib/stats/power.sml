(* Effect-size estimators and exact noncentral power and sample-size solvers.

   Implements: POWER *)
structure Power :> POWER =
struct
  datatype t_test_kind =
      OneSampleT
    | TwoSampleT
    | PairedT

  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | Dist.DomainError msg => StatsError.fail (StatsError.InvalidDistribution, msg)
         | MathError.Error {kind, msg, ...} =>
             let
               val sc =
                 case kind of
                   MathError.Singular => StatsError.SingularMatrix
                 | MathError.DimensionMismatch => StatsError.ShapeMismatch
                 | MathError.Budget => StatsError.LimitExceeded
                 | MathError.Precision => StatsError.ConvergenceFailure
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, msg)
             end
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  fun checkFinite (name : string, x : real) : unit =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")
    else ()

  fun checkProbOpen (name : string, p : real) : unit =
    if not (Real.isFinite p) orelse p <= 0.0 orelse p >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ " must lie in (0, 1)")
    else ()

  fun checkFiniteVec (name : string, xs : real vector) : unit =
    let
      val n = Vector.length xs
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (Vector.sub (xs, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite value")
        else loop (i + 1)
    in
      loop 0
    end

  fun meanAndM2 (xs : real vector) : real * real =
    let
      val n = Vector.length xs
      fun loop (i, m, m2) =
        if i >= n then (m, m2)
        else
          let
            val x = Vector.sub (xs, i)
            val d1 = x - m
            val m' = m + d1 / Real.fromInt (i + 1)
            val d2 = x - m'
          in
            loop (i + 1, m', m2 + d1 * d2)
          end
    in
      loop (0, 0.0, 0.0)
    end

  fun clampProb p =
    if Real.isNan p then StatsError.fail (StatsError.InvalidInput, "NaN probability")
    else if p < 0.0 then 0.0
    else if p > 1.0 then 1.0
    else p

  (* ---- Effect-Size Estimators ---- *)

  fun cohensD (xs, ys) =
    translateBoundary (fn () =>
      let
        val nx = Vector.length xs
        val ny = Vector.length ys
        val () =
          if nx < 2 orelse ny < 2 then
            StatsError.fail (StatsError.InsufficientData, "cohensD requires at least 2 observations per group")
          else ()
        val () = (checkFiniteVec ("cohensD.xs", xs); checkFiniteVec ("cohensD.ys", ys))
        val (mx, ssx) = meanAndM2 xs
        val (my, ssy) = meanAndM2 ys
        val sp = Math.sqrt ((ssx + ssy) / Real.fromInt (nx + ny - 2))
        val () = if sp <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "cohensD: pooled standard deviation is zero")
        else ()
      in
        (mx - my) / sp
      end)

  fun hedgesG (xs, ys) =
    translateBoundary (fn () =>
      let
        val d = cohensD (xs, ys)
        val df = Real.fromInt (Vector.length xs + Vector.length ys - 2)
        val j =
          if df > 200.0 then 1.0 - 3.0 / (4.0 * df - 1.0)
          else
            Math.exp (Special.lgamma (0.5 * df) - 0.5 * Math.ln (0.5 * df) - Special.lgamma (0.5 * (df - 1.0)))
      in
        d * j
      end)

  fun glassDelta (treatment, control) =
    translateBoundary (fn () =>
      let
        val nt = Vector.length treatment
        val nc = Vector.length control
        val () =
          if nt < 1 then StatsError.fail (StatsError.EmptyData, "glassDelta: treatment must not be empty")
          else if nc < 2 then StatsError.fail (StatsError.InsufficientData, "glassDelta: control requires >= 2 observations")
          else ()
        val () = (checkFiniteVec ("glassDelta.treatment", treatment); checkFiniteVec ("glassDelta.control", control))
        val (mt, _) = meanAndM2 treatment
        val (mc, ssc) = meanAndM2 control
        val sc = Math.sqrt (ssc / Real.fromInt (nc - 1))
        val () = if sc <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "glassDelta: control standard deviation is zero")
        else ()
      in
        (mt - mc) / sc
      end)

  fun etaSquared {ssEffect, ssTotal} =
    translateBoundary (fn () =>
      let
        val () = (checkFinite ("etaSquared.ssEffect", ssEffect); checkFinite ("etaSquared.ssTotal", ssTotal))
        val () =
          if ssEffect < 0.0 orelse ssTotal <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "etaSquared requires ssEffect >= 0 and ssTotal > 0")
          else ()
      in
        ssEffect / ssTotal
      end)

  fun partialEtaSquared {ssEffect, ssError} =
    translateBoundary (fn () =>
      let
        val () = (checkFinite ("partialEtaSquared.ssEffect", ssEffect); checkFinite ("partialEtaSquared.ssError", ssError))
        val () =
          if ssEffect < 0.0 orelse ssError < 0.0 orelse (ssEffect + ssError) <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "partialEtaSquared requires non-negative SS with positive sum")
          else ()
      in
        ssEffect / (ssEffect + ssError)
      end)

  fun omegaSquared {ssEffect, dfEffect, msError, ssTotal} =
    translateBoundary (fn () =>
      let
        val () = (
          checkFinite ("omegaSquared.ssEffect", ssEffect);
          checkFinite ("omegaSquared.dfEffect", dfEffect);
          checkFinite ("omegaSquared.msError", msError);
          checkFinite ("omegaSquared.ssTotal", ssTotal)
        )
        val () =
          if ssEffect < 0.0 orelse dfEffect <= 0.0 orelse msError < 0.0 orelse (ssTotal + msError) <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "omegaSquared: invalid sums of squares or df")
          else ()
      in
        (ssEffect - dfEffect * msError) / (ssTotal + msError)
      end)

  fun cramersV tbl =
    translateBoundary (fn () =>
      let
        val r = Vector.length tbl
        val () = if r < 2 then StatsError.fail (StatsError.ShapeMismatch, "cramersV requires >= 2 rows") else ()
        val c = Vector.length (Vector.sub (tbl, 0))
        val () = if c < 2 then StatsError.fail (StatsError.ShapeMismatch, "cramersV requires >= 2 columns") else ()
        val total = Vector.foldl (fn (row, acc) =>
          acc + Vector.foldl (fn (v, a) => a + v) 0 row) 0 tbl
        val res = HypothesisTest.chiSqCont {correct = false, simulatePValue = false, nSim = 0, seed = 0w0} tbl
        val minDim = Int.min (r - 1, c - 1)
      in
        Math.sqrt (#statistic res / (Real.fromInt total * Real.fromInt minDim))
      end)

  fun cohensH (p1, p2) =
    translateBoundary (fn () =>
      let
        val () = (checkFinite ("cohensH.p1", p1); checkFinite ("cohensH.p2", p2))
        val () =
          if p1 < 0.0 orelse p1 > 1.0 orelse p2 < 0.0 orelse p2 > 1.0 then
            StatsError.fail (StatsError.InvalidInput, "cohensH: proportions must lie in [0, 1]")
          else ()
      in
        2.0 * Math.asin (Math.sqrt p1) - 2.0 * Math.asin (Math.sqrt p2)
      end)

  fun oddsRatio ((a, b), (c, d)) =
    translateBoundary (fn () =>
      let
        val () =
          if a < 0 orelse b < 0 orelse c < 0 orelse d < 0 then
            StatsError.fail (StatsError.InvalidInput, "oddsRatio: cell counts must be >= 0")
          else ()
        val num = Real.fromInt a * Real.fromInt d
        val den = Real.fromInt b * Real.fromInt c
      in
        if Real.== (den, 0.0) then
          if Real.== (num, 0.0) then StatsError.fail (StatsError.InvalidInput, "oddsRatio: 0/0 undefined")
          else Real.posInf
        else num / den
      end)

  (* ---- Exact Noncentral Power & Sample-Size Solvers ---- *)

  fun solveSampleSize (powerFn : real -> real, loInit : real, targetPower : real, maxHi : real) : real =
    let
      val pLo = powerFn loInit
    in
      if pLo >= targetPower then loInit
      else
        let
          fun findHi h =
            if h > maxHi then
              StatsError.fail (StatsError.ConvergenceFailure, "sampleSize solver exceeded maximum sample size")
            else if powerFn h >= targetPower then h
            else findHi (2.0 * h)
          val hi = findHi (Real.max (4.0, 2.0 * loInit))
        in
          #root (Optimize.brent {
            f = fn n => powerFn n - targetPower,
            a = loInit,
            b = hi,
            tol = 1.0e~8,
            maxIter = 120
          })
        end
    end

  fun powerTTest {kind, n, delta, sd, alpha, alternative} =
    translateBoundary (fn () =>
      let
        val () = (checkFinite ("powerTTest.n", n); checkFinite ("powerTTest.delta", delta); checkFinite ("powerTTest.sd", sd))
        val () = checkProbOpen ("powerTTest.alpha", alpha)
        val () =
          if n <= 1.0 then StatsError.fail (StatsError.InvalidConfig, "powerTTest: n must be > 1")
          else if sd <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "powerTTest: sd must be > 0")
          else ()
        val (df, ncpBase) =
          case kind of
            OneSampleT => (n - 1.0, Math.sqrt n)
          | PairedT => (n - 1.0, Math.sqrt n)
          | TwoSampleT => (2.0 * (n - 1.0), Math.sqrt (0.5 * n))
        val effDelta =
          case alternative of
            HypothesisTest.TwoSided => Real.abs delta
          | HypothesisTest.Greater => delta
          | HypothesisTest.Less => ~delta
        val ncp = ncpBase * effDelta / sd
        val dNct = StatsDist.NoncentralT {df = df, ncp = ncp}
        val dT = Dist.StudentT {df = df}
      in
        case alternative of
          HypothesisTest.TwoSided =>
            let val tCrit = Dist.quantile dT (1.0 - 0.5 * alpha)
            in clampProb (StatsDist.extSf dNct tCrit + StatsDist.extCdf dNct (~tCrit)) end
        | _ =>
            let val tCrit = Dist.quantile dT (1.0 - alpha)
            in clampProb (StatsDist.extSf dNct tCrit) end
      end)

  fun sampleSizeTTest {kind, power, delta, sd, alpha, alternative} =
    translateBoundary (fn () =>
      let
        val () = (checkProbOpen ("sampleSizeTTest.power", power); checkProbOpen ("sampleSizeTTest.alpha", alpha))
        val () = (checkFinite ("sampleSizeTTest.delta", delta); checkFinite ("sampleSizeTTest.sd", sd))
        val () =
          if sd <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "sampleSizeTTest: sd must be > 0")
          else ()
        val effDelta =
          case alternative of
            HypothesisTest.TwoSided => Real.abs delta
          | HypothesisTest.Greater => delta
          | HypothesisTest.Less => ~delta
        val () =
          if Real.== (effDelta, 0.0) then
            StatsError.fail (StatsError.InvalidConfig, "sampleSizeTTest: delta must be non-zero")
          else if effDelta < 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "sampleSizeTTest: effect delta must be positive in alternative direction")
          else if power <= alpha then
            StatsError.fail (StatsError.InvalidInput, "sampleSizeTTest: target power must exceed alpha")
          else ()
        val lo = 1.0001
      in
        solveSampleSize (fn n => powerTTest {kind = kind, n = n, delta = delta, sd = sd, alpha = alpha, alternative = alternative},
                         lo, power, 1.0e9)
      end)

  fun powerPropTest {n, p1, p2, alpha, alternative} =
    translateBoundary (fn () =>
      let
        val () = checkFinite ("powerPropTest.n", n)
        val () = if n <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "powerPropTest: n must be > 0") else ()
        val () = (checkProbOpen ("powerPropTest.p1", p1); checkProbOpen ("powerPropTest.p2", p2); checkProbOpen ("powerPropTest.alpha", alpha))
        val pbar = 0.5 * (p1 + p2)
        val sd0 = Math.sqrt (2.0 * pbar * (1.0 - pbar))
        val sd1 = Math.sqrt (p1 * (1.0 - p1) + p2 * (1.0 - p2))
        val sqN = Math.sqrt n
      in
        case alternative of
          HypothesisTest.TwoSided =>
            let
              val zCrit = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
              val d = Real.abs (p1 - p2)
            in
              clampProb (Dist.cdf stdNormal ((sqN * d - zCrit * sd0) / sd1)
                         + Dist.sf stdNormal ((sqN * d + zCrit * sd0) / sd1))
            end
        | HypothesisTest.Greater =>
            let
              val zCrit = Dist.quantile stdNormal (1.0 - alpha)
              val d = p1 - p2
            in
              clampProb (Dist.cdf stdNormal ((sqN * d - zCrit * sd0) / sd1))
            end
        | HypothesisTest.Less =>
            let
              val zCrit = Dist.quantile stdNormal (1.0 - alpha)
              val d = p2 - p1
            in
              clampProb (Dist.cdf stdNormal ((sqN * d - zCrit * sd0) / sd1))
            end
      end)

  fun sampleSizePropTest {power, p1, p2, alpha, alternative} =
    translateBoundary (fn () =>
      let
        val () = (checkProbOpen ("sampleSizePropTest.power", power);
                  checkProbOpen ("sampleSizePropTest.p1", p1);
                  checkProbOpen ("sampleSizePropTest.p2", p2);
                  checkProbOpen ("sampleSizePropTest.alpha", alpha))
        val effDiff =
          case alternative of
            HypothesisTest.TwoSided => Real.abs (p1 - p2)
          | HypothesisTest.Greater => p1 - p2
          | HypothesisTest.Less => p2 - p1
        val () =
          if effDiff <= 0.0 andalso power > alpha then
            StatsError.fail (StatsError.InvalidConfig, "sampleSizePropTest: proportions must differ in alternative direction")
          else if Real.== (effDiff, 0.0) then
            StatsError.fail (StatsError.InvalidConfig, "sampleSizePropTest: p1 and p2 must differ")
          else ()
      in
        solveSampleSize (fn n => powerPropTest {n = n, p1 = p1, p2 = p2, alpha = alpha, alternative = alternative},
                         1.0, power, 1.0e9)
      end)

  fun powerAnova {k, nPerGroup, fEffect, alpha} =
    translateBoundary (fn () =>
      let
        val () = (checkFinite ("powerAnova.nPerGroup", nPerGroup); checkFinite ("powerAnova.fEffect", fEffect))
        val () = checkProbOpen ("powerAnova.alpha", alpha)
        val () =
          if k < 2 then StatsError.fail (StatsError.InvalidConfig, "powerAnova: k must be >= 2")
          else if nPerGroup <= 1.0 then StatsError.fail (StatsError.InvalidConfig, "powerAnova: nPerGroup must be > 1")
          else if fEffect < 0.0 then StatsError.fail (StatsError.InvalidConfig, "powerAnova: fEffect must be >= 0")
          else ()
        val fk = Real.fromInt k
        val df1 = fk - 1.0
        val df2 = fk * (nPerGroup - 1.0)
        val ncp = fk * nPerGroup * fEffect * fEffect
        val fCrit = Dist.quantile (Dist.FisherF {df1 = df1, df2 = df2}) (1.0 - alpha)
      in
        clampProb (StatsDist.extSf (StatsDist.NoncentralF {df1 = df1, df2 = df2, ncp = ncp}) fCrit)
      end)

  fun sampleSizeAnova {k, power, fEffect, alpha} =
    translateBoundary (fn () =>
      let
        val () = (checkProbOpen ("sampleSizeAnova.power", power); checkProbOpen ("sampleSizeAnova.alpha", alpha))
        val () = checkFinite ("sampleSizeAnova.fEffect", fEffect)
        val () =
          if k < 2 then StatsError.fail (StatsError.InvalidConfig, "sampleSizeAnova: k must be >= 2")
          else if fEffect <= 0.0 then StatsError.fail (StatsError.InvalidConfig, "sampleSizeAnova: fEffect must be > 0")
          else ()
      in
        solveSampleSize (fn n => powerAnova {k = k, nPerGroup = n, fEffect = fEffect, alpha = alpha},
                         1.0001, power, 1.0e9)
      end)

  fun powerChiSq {w, n, df, alpha} =
    translateBoundary (fn () =>
      let
        val () = (checkFinite ("powerChiSq.w", w); checkFinite ("powerChiSq.n", n); checkFinite ("powerChiSq.df", df))
        val () = checkProbOpen ("powerChiSq.alpha", alpha)
        val () =
          if w < 0.0 orelse n <= 0.0 orelse df <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "powerChiSq requires w >= 0, n > 0, df > 0")
          else ()
        val ncp = n * w * w
        val chiCrit = Dist.quantile (Dist.ChiSquare {df = df}) (1.0 - alpha)
      in
        clampProb (StatsDist.extSf (StatsDist.NoncentralChiSquare {df = df, ncp = ncp}) chiCrit)
      end)

  fun sampleSizeChiSq {w, power, df, alpha} =
    translateBoundary (fn () =>
      let
        val () = (checkProbOpen ("sampleSizeChiSq.power", power); checkProbOpen ("sampleSizeChiSq.alpha", alpha))
        val () = (checkFinite ("sampleSizeChiSq.w", w); checkFinite ("sampleSizeChiSq.df", df))
        val () =
          if w <= 0.0 orelse df <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "sampleSizeChiSq requires w > 0 and df > 0")
          else ()
      in
        solveSampleSize (fn n => powerChiSq {w = w, n = n, df = df, alpha = alpha},
                         1.0, power, 1.0e9)
      end)

  fun powerCorrelation {r, n, alpha, alternative} =
    translateBoundary (fn () =>
      let
        val () = (checkFinite ("powerCorrelation.r", r); checkFinite ("powerCorrelation.n", n))
        val () = checkProbOpen ("powerCorrelation.alpha", alpha)
        val () =
          if Real.abs r >= 1.0 then StatsError.fail (StatsError.InvalidConfig, "powerCorrelation requires |r| < 1")
          else if n <= 3.0 then StatsError.fail (StatsError.InvalidConfig, "powerCorrelation requires n > 3")
          else ()
        val effR =
          case alternative of
            HypothesisTest.TwoSided => Real.abs r
          | HypothesisTest.Greater => r
          | HypothesisTest.Less => ~r
        val zr = 0.5 * Math.ln ((1.0 + effR) / (1.0 - effR)) + effR / (2.0 * (n - 1.0))
        val tail = case alternative of HypothesisTest.TwoSided => 0.5 * alpha | _ => alpha
        val tCrit = Dist.quantile (Dist.StudentT {df = n - 2.0}) (1.0 - tail)
        val rCrit = Math.sqrt ((tCrit * tCrit) / (tCrit * tCrit + n - 2.0))
        val zCrit = 0.5 * Math.ln ((1.0 + rCrit) / (1.0 - rCrit))
        val se = 1.0 / Math.sqrt (n - 3.0)
      in
        case alternative of
          HypothesisTest.TwoSided =>
            clampProb (Dist.sf stdNormal ((zCrit - zr) / se) + Dist.cdf stdNormal ((~zCrit - zr) / se))
        | _ =>
            clampProb (Dist.sf stdNormal ((zCrit - zr) / se))
      end)

  fun sampleSizeCorrelation {r, power, alpha, alternative} =
    translateBoundary (fn () =>
      let
        val () = (checkProbOpen ("sampleSizeCorrelation.power", power); checkProbOpen ("sampleSizeCorrelation.alpha", alpha))
        val () = checkFinite ("sampleSizeCorrelation.r", r)
        val () =
          if Real.abs r >= 1.0 then StatsError.fail (StatsError.InvalidConfig, "sampleSizeCorrelation requires |r| < 1")
          else ()
        val effR =
          case alternative of
            HypothesisTest.TwoSided => Real.abs r
          | HypothesisTest.Greater => r
          | HypothesisTest.Less => ~r
        val () =
          if effR <= 0.0 andalso power > alpha then
            StatsError.fail (StatsError.InvalidConfig, "sampleSizeCorrelation: r must be positive in alternative direction")
          else if Real.== (effR, 0.0) then
            StatsError.fail (StatsError.InvalidConfig, "sampleSizeCorrelation: r must be non-zero")
          else ()
      in
        solveSampleSize (fn n => powerCorrelation {r = r, n = n, alpha = alpha, alternative = alternative},
                         4.0, power, 1.0e9)
      end)
end
