(* Parametric, non-parametric, contingency, goodness-of-fit, post-hoc, and
   multiple-testing hypothesis tests with exact p-values and confidence intervals.

   Implements: HYPOTHESIS_TEST *)
structure HypothesisTest :> HYPOTHESIS_TEST =
struct
  datatype alternative = TwoSided | Less | Greater
  datatype anova_ss_type = TypeI | TypeII | TypeIII
  datatype levene_center = LeveneMean | LeveneMedian
  datatype prop_ci_method = Wilson | AgrestiCoull | ClopperPearson | Wald
  datatype cor_method = Pearson | Spearman | KendallTauB | KendallTauC
  datatype adjust_method =
      Bonferroni
    | Holm
    | Hochberg
    | Hommel
    | Sidak
    | BenjaminiHochberg
    | BenjaminiYekutieli
    | StoreyQ

  type test_result = {
    method : string,
    statistic : real,
    df : real option,
    pValue : real,
    ci : (real * real) option,
    estimate : real option,
    nullValue : real,
    alternative : alternative
  }

  type factorial_row = {
    term : string,
    df : int,
    sumSq : real,
    meanSq : real,
    fStat : real,
    pValue : real
  }

  type factorial_anova_result = {
    rows : factorial_row vector,
    residualDf : int,
    residualSs : real,
    residualMs : real,
    ssType : anova_ss_type
  }

  type rm_anova_result = {
    fStat : real,
    dfNum : real,
    dfDen : real,
    pValue : real,
    ggEpsilon : real,
    ggDfNum : real,
    ggDfDen : real,
    ggPValue : real,
    hfEpsilon : real,
    hfDfNum : real,
    hfDfDen : real,
    hfPValue : real
  }

  type posthoc_pair = {
    group1 : int,
    group2 : int,
    diff : real,
    se : real,
    statistic : real,
    df : real option,
    ci : (real * real) option,
    pValue : real
  }

  val lim = StatsLimits.default
  val sqrtTwo = Math.sqrt 2.0
  val invSqrtTwoPi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  val translateBoundary = StatsInternal.translateBoundary

  fun clampProb p =
    if Real.isNan p then StatsError.fail (StatsError.InvalidInput, "NaN probability")
    else if p < 0.0 then 0.0
    else if p > 1.0 then 1.0
    else p

  fun checkConfLevel (cl : real) : unit =
    if not (Real.isFinite cl) orelse cl <= 0.0 orelse cl >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, "confLevel must lie in (0, 1)")
    else ()

  fun checkFiniteReal (name : string, x : real) : unit =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")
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

  fun checkNonEmptyFinite (name : string, xs : real vector) : unit =
    if Vector.length xs = 0 then
      StatsError.fail (StatsError.EmptyData, name ^ " must not be empty")
    else
      checkFiniteVec (name, xs)

  fun meanAndVar (xs : real vector) : real * real * real =
    (* Welford single-pass mean, M2 (sum of squared deviations), and sample variance (n - 1). *)
    let
      val n = Vector.length xs
      fun loop (i, mean, m2) =
        if i >= n then (mean, m2)
        else
          let
            val x = Vector.sub (xs, i)
            val d1 = x - mean
            val mean' = mean + d1 / Real.fromInt (i + 1)
            val d2 = x - mean'
          in
            loop (i + 1, mean', m2 + d1 * d2)
          end
      val (m, m2) = loop (0, 0.0, 0.0)
      val v = if n > 1 then m2 / Real.fromInt (n - 1) else 0.0
    in
      (m, m2, v)
    end

  fun sortReals (xs : real vector) : real vector =
    let
      val n = Vector.length xs
      val arr = Array.tabulate (n, fn i => Vector.sub (xs, i))
    in
      ArraySort.sortInPlace Real.compare arr;
      Array.vector arr
    end

  val medianSorted = StatsInternal.medianSortedVec

  fun twoSidedCdf (cdfFn : real -> real, sfFn : real -> real, x : real) : real =
    clampProb (2.0 * Real.min (cdfFn x, sfFn x))

  fun normalPValue (alt : alternative, z : real) : real =
    case alt of
      TwoSided => clampProb (Special.erfc (Real.abs z / sqrtTwo))
    | Less => Dist.cdf stdNormal z
    | Greater => Dist.sf stdNormal z

  fun studentTPValue (alt : alternative, df : real, t : real) : real =
    let val d = Dist.StudentT {df = df}
    in
      case alt of
        TwoSided => clampProb (2.0 * Dist.sf d (Real.abs t))
      | Less => Dist.cdf d t
      | Greater => Dist.sf d t
    end

  fun normalCi (alt : alternative, confLevel : real, est : real, se : real) : real * real =
    let
      val alpha = 1.0 - confLevel
    in
      case alt of
        TwoSided =>
          let val q = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
          in (est - q * se, est + q * se) end
      | Less =>
          let val q = Dist.quantile stdNormal (1.0 - alpha)
          in (Real.negInf, est + q * se) end
      | Greater =>
          let val q = Dist.quantile stdNormal (1.0 - alpha)
          in (est - q * se, Real.posInf) end
    end

  fun studentTCi (alt : alternative, confLevel : real, df : real, est : real, se : real) : real * real =
    let
      val alpha = 1.0 - confLevel
      val d = Dist.StudentT {df = df}
    in
      case alt of
        TwoSided =>
          let val q = Dist.quantile d (1.0 - 0.5 * alpha)
          in (est - q * se, est + q * se) end
      | Less =>
          let val q = Dist.quantile d (1.0 - alpha)
          in (Real.negInf, est + q * se) end
      | Greater =>
          let val q = Dist.quantile d (1.0 - alpha)
          in (est - q * se, Real.posInf) end
    end

  (* ---- Rank helper with average midranks and tie correction sum (t^3 - t) ---- *)

  fun rankWithTies (xs : real vector) : real vector * real * int vector =
    let
      val n = Vector.length xs
      val idxArr = Array.tabulate (n, fn i => (Vector.sub (xs, i), i))
      val () = ArraySort.sortInPlace (fn ((a, _), (b, _)) => Real.compare (a, b)) idxArr
      val ranks = Array.array (n, 0.0)
      val tieSizes = ref []
      fun scan (i, tieSum) =
        if i >= n then tieSum
        else
          let
            val v = #1 (Array.sub (idxArr, i))
            fun findEnd j =
              if j < n andalso Real.== (#1 (Array.sub (idxArr, j)), v) then findEnd (j + 1)
              else j
            val j = findEnd (i + 1)
            val m = j - i
            val avgRank = 0.5 * (Real.fromInt (i + 1) + Real.fromInt j)
            fun fill k =
              if k >= j then ()
              else (Array.update (ranks, #2 (Array.sub (idxArr, k)), avgRank); fill (k + 1))
            val () = fill i
            val fm = Real.fromInt m
            val () = if m > 1 then tieSizes := m :: !tieSizes else ()
          in
            scan (j, tieSum + (fm * fm * fm - fm))
          end
      val tieSum = scan (0, 0.0)
    in
      (Array.vector ranks, tieSum, Vector.fromList (List.rev (!tieSizes)))
    end

  (* ---- Parametric Location & Scale Tests ---- *)

  fun tTestOneSample {mu, confLevel, alternative} xs =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("mu", mu)
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("xs", xs)
        val n = Vector.length xs
        val () =
          if n < 2 then
            StatsError.fail (StatsError.InsufficientData, "tTestOneSample requires at least 2 observations")
          else ()
        val (m, _, v) = meanAndVar xs
        val se = Math.sqrt (v / Real.fromInt n)
        val () =
          if se <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "tTestOneSample: data are constant (zero variance)")
          else ()
        val df = Real.fromInt (n - 1)
        val tStat = (m - mu) / se
        val pVal = studentTPValue (alternative, df, tStat)
        val ci = studentTCi (alternative, confLevel, df, m, se)
      in
        {
          method = "One Sample t-test",
          statistic = tStat,
          df = SOME df,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME m,
          nullValue = mu,
          alternative = alternative
        }
      end)

  fun tTestTwoSample {mu, equalVar, confLevel, alternative} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("mu", mu)
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("xs", xs)
        val () = checkNonEmptyFinite ("ys", ys)
        val nx = Vector.length xs
        val ny = Vector.length ys
        val () =
          if nx < 2 orelse ny < 2 then
            StatsError.fail (StatsError.InsufficientData, "tTestTwoSample requires at least 2 observations per sample")
          else ()
        val (mx, ssx, vx) = meanAndVar xs
        val (my, ssy, vy) = meanAndVar ys
        val fnx = Real.fromInt nx
        val fny = Real.fromInt ny
        val diff = mx - my
        val (se, df, meth) =
          if equalVar then
            let
              val dfv = Real.fromInt (nx + ny - 2)
              val sp2 = (ssx + ssy) / dfv
              val sev = Math.sqrt (sp2 * (1.0 / fnx + 1.0 / fny))
            in
              (sev, dfv, "Two Sample t-test")
            end
          else
            let
              val vxN = vx / fnx
              val vyN = vy / fny
              val s2 = vxN + vyN
              val sev = Math.sqrt s2
              val dfv =
                if s2 <= 0.0 then 0.0
                else (s2 * s2) / ((vxN * vxN) / Real.fromInt (nx - 1) + (vyN * vyN) / Real.fromInt (ny - 1))
            in
              (sev, dfv, "Welch Two Sample t-test")
            end
        val () =
          if se <= 0.0 orelse df <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "tTestTwoSample: zero standard error")
          else ()
        val tStat = (diff - mu) / se
        val pVal = studentTPValue (alternative, df, tStat)
        val ci = studentTCi (alternative, confLevel, df, diff, se)
      in
        {
          method = meth,
          statistic = tStat,
          df = SOME df,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME diff,
          nullValue = mu,
          alternative = alternative
        }
      end)

  fun tTestPaired {mu, confLevel, alternative} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("mu", mu)
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("xs", xs)
        val () = checkNonEmptyFinite ("ys", ys)
        val n = Vector.length xs
        val () =
          if n <> Vector.length ys then
            StatsError.fail (StatsError.ShapeMismatch, "tTestPaired: sample lengths must match")
          else if n < 2 then
            StatsError.fail (StatsError.InsufficientData, "tTestPaired requires at least 2 pairs")
          else ()
        val diffs = Vector.tabulate (n, fn i => Vector.sub (xs, i) - Vector.sub (ys, i))
        val res = tTestOneSample {mu = mu, confLevel = confLevel, alternative = alternative} diffs
      in
        {
          method = "Paired t-test",
          statistic = #statistic res,
          df = #df res,
          pValue = #pValue res,
          ci = #ci res,
          estimate = #estimate res,
          nullValue = mu,
          alternative = alternative
        }
      end)

  fun zTestOneSample {mu, sigma, confLevel, alternative} xs =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("mu", mu)
        val () = if not (Real.isFinite sigma) orelse sigma <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "zTestOneSample: sigma must be finite and > 0")
        else ()
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("xs", xs)
        val n = Vector.length xs
        val (m, _, _) = meanAndVar xs
        val se = sigma / Math.sqrt (Real.fromInt n)
        val zStat = (m - mu) / se
        val pVal = normalPValue (alternative, zStat)
        val ci = normalCi (alternative, confLevel, m, se)
      in
        {
          method = "One Sample z-test",
          statistic = zStat,
          df = NONE,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME m,
          nullValue = mu,
          alternative = alternative
        }
      end)

  fun zTestTwoSample {mu, sigmaX, sigmaY, confLevel, alternative} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("mu", mu)
        val () = if not (Real.isFinite sigmaX) orelse sigmaX <= 0.0 orelse not (Real.isFinite sigmaY) orelse sigmaY <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "zTestTwoSample: sigmaX and sigmaY must be finite and > 0")
        else ()
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("xs", xs)
        val () = checkNonEmptyFinite ("ys", ys)
        val (mx, _, _) = meanAndVar xs
        val (my, _, _) = meanAndVar ys
        val diff = mx - my
        val se = Math.sqrt ((sigmaX * sigmaX) / Real.fromInt (Vector.length xs)
                          + (sigmaY * sigmaY) / Real.fromInt (Vector.length ys))
        val zStat = (diff - mu) / se
        val pVal = normalPValue (alternative, zStat)
        val ci = normalCi (alternative, confLevel, diff, se)
      in
        {
          method = "Two Sample z-test",
          statistic = zStat,
          df = NONE,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME diff,
          nullValue = mu,
          alternative = alternative
        }
      end)

  (* ---- One-Way, Welch, Factorial & Repeated-Measures ANOVA ---- *)

  fun validateGroups (name : string, minPerGroup : int, groups : real vector vector) : unit =
    let
      val k = Vector.length groups
      val () =
        if k < 2 then
          StatsError.fail (StatsError.InsufficientData, name ^ " requires at least 2 groups")
        else ()
      fun checkG i =
        if i >= k then ()
        else
          let val g = Vector.sub (groups, i)
          in
            if Vector.length g = 0 then
              StatsError.fail (StatsError.EmptyData, name ^ ": group " ^ Int.toString i ^ " is empty")
            else if Vector.length g < minPerGroup then
              StatsError.fail (StatsError.InsufficientData, name ^ ": group " ^ Int.toString i ^ " has too few observations")
            else
              (checkFiniteVec (name, g); checkG (i + 1))
          end
    in
      checkG 0
    end

  fun anovaOneWayStats (groups : real vector vector) =
    let
      val k = Vector.length groups
      val stats = Vector.tabulate (k, fn i =>
        let
          val g = Vector.sub (groups, i)
          val n = Vector.length g
          val (m, m2, _) = meanAndVar g
        in
          (n, m, m2)
        end)
      val totalN = Vector.foldl (fn ((n, _, _), acc) => acc + n) 0 stats
      val grandSum = Vector.foldl (fn ((n, m, _), acc) => acc + Real.fromInt n * m) 0.0 stats
      val grandMean = grandSum / Real.fromInt totalN
      val ssb = Vector.foldl (fn ((n, m, _), acc) =>
        let val d = m - grandMean in acc + Real.fromInt n * d * d end) 0.0 stats
      val ssw = Vector.foldl (fn ((_, _, m2), acc) => acc + m2) 0.0 stats
      val dfB = k - 1
      val dfW = totalN - k
      val () =
        if dfW <= 0 then
          StatsError.fail (StatsError.InsufficientData, "anovaOneWay: residual degrees of freedom <= 0")
        else if ssw <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "anovaOneWay: within-group sum of squares is zero")
        else ()
      val msb = ssb / Real.fromInt dfB
      val msw = ssw / Real.fromInt dfW
      val fStat = msb / msw
    in
      {stats = stats, totalN = totalN, dfB = dfB, dfW = dfW, ssb = ssb, ssw = ssw, msb = msb, msw = msw, fStat = fStat}
    end

  fun anovaOneWay groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("anovaOneWay", 1, groups)
        val {dfB, dfW, fStat, ...} = anovaOneWayStats groups
        val df1 = Real.fromInt dfB
        val df2 = Real.fromInt dfW
        val pVal = Dist.sf (Dist.FisherF {df1 = df1, df2 = df2}) fStat
      in
        {
          method = "One-way analysis of means (equal variances)",
          statistic = fStat,
          df = SOME df1,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 1.0,
          alternative = Greater
        }
      end)

  fun anovaWelch groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("anovaWelch", 2, groups)
        val k = Vector.length groups
        val fk = Real.fromInt k
        val info = Vector.tabulate (k, fn i =>
          let
            val g = Vector.sub (groups, i)
            val n = Vector.length g
            val (m, _, v) = meanAndVar g
            val () =
              if v <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "anovaWelch: zero variance in group " ^ Int.toString i)
              else ()
            val w = Real.fromInt n / v
          in
            (n, m, w)
          end)
        val sumW = Vector.foldl (fn ((_, _, w), acc) => acc + w) 0.0 info
        val grandMean = Vector.foldl (fn ((_, m, w), acc) => acc + w * m) 0.0 info / sumW
        val num = Vector.foldl (fn ((_, m, w), acc) =>
          let val d = m - grandMean in acc + w * d * d end) 0.0 info / (fk - 1.0)
        val term = Vector.foldl (fn ((n, _, w), acc) =>
          let val r = 1.0 - w / sumW
          in acc + (r * r) / Real.fromInt (n - 1) end) 0.0 info
        val lam = (2.0 * (fk - 2.0) / (fk * fk - 1.0)) * term
        val fStat = num / (1.0 + lam)
        val df1 = fk - 1.0
        val df2 = (fk * fk - 1.0) / (3.0 * term)
        val pVal = Dist.sf (Dist.FisherF {df1 = df1, df2 = df2}) fStat
      in
        {
          method = "One-way analysis of means (not assuming equal variances)",
          statistic = fStat,
          df = SOME df1,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 1.0,
          alternative = Greater
        }
      end)

  (* Helper: compute RSS and effective rank of fitting y ~ X (where X is [n, p]) via pivoted QR. *)
  fun qrProjection (y : RealVector.vector, cols : RealVector.vector list) : int * real =
    let
      val n = RealVector.length y
      val p = List.length cols
      val yTens = Tensor.fromRealVector ([n, 1], y)
    in
      if p = 0 then
        let
          val rss = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 y
        in
          (0, rss)
        end
      else
        let
          val colArr = RealArray.array (n * p, 0.0)
          fun fillCol (j, []) = ()
            | fillCol (j, c :: cs) =
                let
                  fun fillRow i =
                    if i >= n then ()
                    else (RealArray.update (colArr, i * p + j, RealVector.sub (c, i)); fillRow (i + 1))
                in
                  fillRow 0;
                  fillCol (j + 1, cs)
                end
          val () = fillCol (0, cols)
          val xTens = Tensor.fromRealVector ([n, p], RealArray.vector colArr)
          val {q, r, ...} = Lapack.qrPivoted {mode = Lapack.QrReduced} xTens
          val m = Int.min (n, p)
          val rVec = Tensor.toRealVector r
          val rMax =
            let
              fun mx (i, best) =
                if i >= m then best
                else mx (i + 1, Real.max (best, Real.abs (RealVector.sub (rVec, i * p + i))))
            in
              mx (0, 0.0)
            end
          val tol = 1.0e~11 * Real.fromInt (Int.max (n, p)) * Real.max (1.0, rMax)
          fun findRank i =
            if i >= m then m
            else if Real.abs (RealVector.sub (rVec, i * p + i)) <= tol then i
            else findRank (i + 1)
          val rk = findRank 0
          val yNormSq = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 y
        in
          if rk = 0 then (0, yNormSq)
          else
            let
              val qSub = Tensor.slice (q, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME rk, step = NONE}])
              val qtY = Blas.matmul (Tensor.transpose2d qSub, yTens)
              val fitted = Blas.matmul (qSub, qtY)
              val fitVec = Tensor.toRealVector fitted
              fun sumResidSq (i, acc) =
                if i >= n then acc
                else
                  let val r = RealVector.sub (y, i) - RealVector.sub (fitVec, i)
                  in sumResidSq (i + 1, acc + r * r) end
            in
              (rk, sumResidSq (0, 0.0))
            end
        end
    end

  fun anovaFactorial {ssType} {y, factors} =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("y", y)
        val n = Vector.length y
        val k = Vector.length factors
        val () =
          if k = 0 then StatsError.fail (StatsError.InsufficientData, "anovaFactorial requires at least 1 factor")
          else if k > 10 then StatsError.fail (StatsError.LimitExceeded, "anovaFactorial supports at most 10 factors")
          else ()
        (* Map each factor's arbitrary integer codes to 0..L_j-1 and build sum-to-zero contrast columns. *)
        fun encodeFactor fi =
          let
            val fVec = Vector.sub (factors, fi)
            val () =
              if Vector.length fVec <> n then
                StatsError.fail (StatsError.ShapeMismatch, "anovaFactorial: factor length mismatch")
              else ()
            val sortedCodes =
              let
                val a = Array.tabulate (n, fn i => Vector.sub (fVec, i))
                val () = ArraySort.sortInPlace Int.compare a
                fun dedup (i, acc) =
                  if i >= n then List.rev acc
                  else
                    let val v = Array.sub (a, i)
                    in
                      case acc of
                        [] => dedup (i + 1, [v])
                      | h :: _ => if v = h then dedup (i + 1, acc) else dedup (i + 1, v :: acc)
                    end
              in
                Vector.fromList (dedup (0, []))
              end
            val nLevels = Vector.length sortedCodes
            val () =
              if nLevels < 2 then
                StatsError.fail (StatsError.InvalidInput, "anovaFactorial: factor " ^ Int.toString fi ^ " has fewer than 2 levels")
              else ()
            fun levelIndex v =
              let
                fun bsearch (lo, hi) =
                  let
                    val mid = (lo + hi) div 2
                    val mv = Vector.sub (sortedCodes, mid)
                  in
                    if v = mv then mid
                    else if v < mv then bsearch (lo, mid - 1)
                    else bsearch (mid + 1, hi)
                  end
              in
                bsearch (0, nLevels - 1)
              end
            val mapped = Vector.tabulate (n, fn i => levelIndex (Vector.sub (fVec, i)))
            val lastLvl = nLevels - 1
            val cols = List.tabulate (lastLvl, fn c =>
              RealVector.tabulate (n, fn i =>
                let val lv = Vector.sub (mapped, i)
                in if lv = c then 1.0 else if lv = lastLvl then ~1.0 else 0.0 end))
          in
            cols
          end
        val factorCols = Vector.tabulate (k, encodeFactor)
        (* Pre-check projected full factorial design column count before materializing interaction columns. *)
        val projectedTotalCols =
          Vector.foldl (fn (cols, acc) => IntInf.* (acc, IntInf.fromInt (1 + List.length cols)))
            (IntInf.fromInt 1) factorCols
        val () =
          if projectedTotalCols > IntInf.fromInt (#maxFeatures lim) then
            StatsError.fail (StatsError.LimitExceeded, "anovaFactorial: design columns exceed maxFeatures")
          else ()
        (* Generate all non-empty subsets of {0, ..., k - 1} ordered by subset size (hierarchical). *)
        fun popcount m =
          let fun loop (x, c) = if x = 0 then c else loop (x div 2, c + (x mod 2))
          in loop (m, 0) end
        fun subsetIndices m =
          let
            fun loop (i, acc) =
              if i >= k then List.rev acc
              else if (Word.toInt (Word.andb (Word.fromInt m, Word.<< (0w1, Word.fromInt i)))) <> 0 then
                loop (i + 1, i :: acc)
              else loop (i + 1, acc)
          in
            loop (0, [])
          end
        val nTerms = Word.toInt (Word.<< (0w1, Word.fromInt k)) - 1
        val masksSorted =
          let
            val a = Array.tabulate (nTerms, fn i => i + 1)
            val () = ArraySort.sortInPlace (fn (m1, m2) =>
              case Int.compare (popcount m1, popcount m2) of
                EQUAL => Int.compare (m1, m2)
              | ord => ord) a
          in
            Array.vector a
          end
        fun hadamardCols (cs1 : RealVector.vector list, cs2 : RealVector.vector list) : RealVector.vector list =
          List.concat (List.map (fn c1 =>
            List.map (fn c2 =>
              RealVector.tabulate (n, fn i => RealVector.sub (c1, i) * RealVector.sub (c2, i))) cs2) cs1)
        fun termCols mask =
          let
            val idxs = subsetIndices mask
            fun combine [] = []
              | combine [i] = Vector.sub (factorCols, i)
              | combine (i :: rest) = hadamardCols (Vector.sub (factorCols, i), combine rest)
          in
            combine idxs
          end
        fun termName mask =
          String.concatWith ":" (List.map (fn i => "F" ^ Int.toString i) (subsetIndices mask))
        val terms = Vector.tabulate (nTerms, fn ti =>
          let val m = Vector.sub (masksSorted, ti)
          in {mask = m, name = termName m, cols = termCols m} end)
        val totalCols = Vector.foldl (fn ({cols, ...}, acc) => acc + List.length cols) 1 terms
        val () =
          if totalCols > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "anovaFactorial: design columns exceed maxFeatures")
          else ()
        val intercept = RealVector.tabulate (n, fn _ => 1.0)
        val (yMean, _, _) = meanAndVar y
        val yVec = RealVector.tabulate (n, fn i => Vector.sub (y, i) - yMean)
        val allTermCols = List.concat (List.tabulate (nTerms, fn ti => #cols (Vector.sub (terms, ti))))
        val (fullRank, rssFull) = qrProjection (yVec, intercept :: allTermCols)
        val dfRes = n - fullRank
        val () =
          if dfRes <= 0 then
            StatsError.fail (StatsError.InsufficientData, "anovaFactorial: residual degrees of freedom <= 0")
          else ()
        val msRes = rssFull / Real.fromInt dfRes
        fun isSubset (a, b) = Word.andb (Word.fromInt a, Word.fromInt b) = Word.fromInt a
        val rows =
          case ssType of
            TypeI =>
              let
                fun step (ti, prevCols, prevRank, prevRss, acc) =
                  if ti >= nTerms then Vector.fromList (List.rev acc)
                  else
                    let
                      val {name, cols, ...} = Vector.sub (terms, ti)
                      val curCols = prevCols @ cols
                      val (curRank, curRss) = qrProjection (yVec, curCols)
                      val dfT = Int.max (0, curRank - prevRank)
                      val ssT = Real.max (0.0, prevRss - curRss)
                      val msT = if dfT > 0 then ssT / Real.fromInt dfT else 0.0
                      val fT = if dfT > 0 andalso msRes > 0.0 then msT / msRes else 0.0
                      val pT =
                        if dfT > 0 andalso msRes > 0.0 then
                          Dist.sf (Dist.FisherF {df1 = Real.fromInt dfT, df2 = Real.fromInt dfRes}) fT
                        else 1.0
                      val row = {term = name, df = dfT, sumSq = ssT, meanSq = msT, fStat = fT, pValue = pT}
                    in
                      step (ti + 1, curCols, curRank, curRss, row :: acc)
                    end
                val (rk0, rss0) = qrProjection (yVec, [intercept])
              in
                step (0, [intercept], rk0, rss0, [])
              end
          | TypeII =>
              Vector.tabulate (nTerms, fn ti =>
                let
                  val {mask, name, ...} = Vector.sub (terms, ti)
                  (* Model M_with: all terms that do NOT strictly contain `mask`. *)
                  val withCols = intercept :: List.concat (List.tabulate (nTerms, fn tj =>
                    let val tjRec = Vector.sub (terms, tj)
                    in
                      if #mask tjRec <> mask andalso isSubset (mask, #mask tjRec) then []
                      else #cols tjRec
                    end))
                  (* Model M_without: same except also drop `mask`. *)
                  val withoutCols = intercept :: List.concat (List.tabulate (nTerms, fn tj =>
                    let val tjRec = Vector.sub (terms, tj)
                    in
                      if isSubset (mask, #mask tjRec) then []
                      else #cols tjRec
                    end))
                  val (rkW, rssW) = qrProjection (yVec, withCols)
                  val (rkWo, rssWo) = qrProjection (yVec, withoutCols)
                  val dfT = Int.max (0, rkW - rkWo)
                  val ssT = Real.max (0.0, rssWo - rssW)
                  val msT = if dfT > 0 then ssT / Real.fromInt dfT else 0.0
                  val fT = if dfT > 0 andalso msRes > 0.0 then msT / msRes else 0.0
                  val pT =
                    if dfT > 0 andalso msRes > 0.0 then
                      Dist.sf (Dist.FisherF {df1 = Real.fromInt dfT, df2 = Real.fromInt dfRes}) fT
                    else 1.0
                in
                  {term = name, df = dfT, sumSq = ssT, meanSq = msT, fStat = fT, pValue = pT}
                end)
          | TypeIII =>
              Vector.tabulate (nTerms, fn ti =>
                let
                  val {mask, name, ...} = Vector.sub (terms, ti)
                  val withoutCols = intercept :: List.concat (List.tabulate (nTerms, fn tj =>
                    let val tjRec = Vector.sub (terms, tj)
                    in if #mask tjRec = mask then [] else #cols tjRec end))
                  val (rkWo, rssWo) = qrProjection (yVec, withoutCols)
                  val dfT = Int.max (0, fullRank - rkWo)
                  val ssT = Real.max (0.0, rssWo - rssFull)
                  val msT = if dfT > 0 then ssT / Real.fromInt dfT else 0.0
                  val fT = if dfT > 0 andalso msRes > 0.0 then msT / msRes else 0.0
                  val pT =
                    if dfT > 0 andalso msRes > 0.0 then
                      Dist.sf (Dist.FisherF {df1 = Real.fromInt dfT, df2 = Real.fromInt dfRes}) fT
                    else 1.0
                in
                  {term = name, df = dfT, sumSq = ssT, meanSq = msT, fStat = fT, pValue = pT}
                end)
      in
        {
          rows = rows,
          residualDf = dfRes,
          residualSs = rssFull,
          residualMs = msRes,
          ssType = ssType
        }
      end)

  fun anovaRepeatedMeasures (subjects : real vector vector) : rm_anova_result =
    translateBoundary (fn () =>
      let
        val nSubj = Vector.length subjects
        val () =
          if nSubj < 2 then
            StatsError.fail (StatsError.InsufficientData, "anovaRepeatedMeasures requires at least 2 subjects")
          else ()
        val kCond = Vector.length (Vector.sub (subjects, 0))
        val () =
          if kCond < 2 then
            StatsError.fail (StatsError.InsufficientData, "anovaRepeatedMeasures requires at least 2 conditions")
          else ()
        val () =
          let
            fun checkRow i =
              if i >= nSubj then ()
              else
                let val row = Vector.sub (subjects, i)
                in
                  if Vector.length row <> kCond then
                    StatsError.fail (StatsError.ShapeMismatch, "anovaRepeatedMeasures: subject row lengths must match")
                  else (checkFiniteVec ("anovaRepeatedMeasures", row); checkRow (i + 1))
                end
          in
            checkRow 0
          end
        val fnSubj = Real.fromInt nSubj
        val fkCond = Real.fromInt kCond
        val subjMeans = Vector.tabulate (nSubj, fn i =>
          Vector.foldl (op +) 0.0 (Vector.sub (subjects, i)) / fkCond)
        val condMeans = Vector.tabulate (kCond, fn j =>
          let
            fun sumCol (i, acc) =
              if i >= nSubj then acc
              else sumCol (i + 1, acc + Vector.sub (Vector.sub (subjects, i), j))
          in
            sumCol (0, 0.0) / fnSubj
          end)
        val grandMean = Vector.foldl (op +) 0.0 condMeans / fkCond
        val ssCond = fnSubj * Vector.foldl (fn (m, acc) => let val d = m - grandMean in acc + d * d end) 0.0 condMeans
        val ssError =
          let
            fun loopI (i, acc) =
              if i >= nSubj then acc
              else
                let
                  val si = Vector.sub (subjMeans, i)
                  val row = Vector.sub (subjects, i)
                  fun loopJ (j, accJ) =
                    if j >= kCond then accJ
                    else
                      let val r = Vector.sub (row, j) - si - Vector.sub (condMeans, j) + grandMean
                      in loopJ (j + 1, accJ + r * r) end
                in
                  loopI (i + 1, loopJ (0, acc))
                end
          in
            loopI (0, 0.0)
          end
        val dfNumInt = kCond - 1
        val dfDenInt = (nSubj - 1) * (kCond - 1)
        val dfNum = Real.fromInt dfNumInt
        val dfDen = Real.fromInt dfDenInt
        val () =
          if ssError <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "anovaRepeatedMeasures: residual sum of squares is zero")
          else ()
        val fStat = (ssCond / dfNum) / (ssError / dfDen)
        val pVal = Dist.sf (Dist.FisherF {df1 = dfNum, df2 = dfDen}) fStat
        (* Sample covariance matrix S across conditions [kCond, kCond], then double-center S. *)
        val covS = Array2.array (kCond, kCond, 0.0)
        val () =
          let
            fun fillI i =
              if i >= kCond then ()
              else
                let
                  val mi = Vector.sub (condMeans, i)
                  fun fillJ j =
                    if j >= kCond then ()
                    else
                      let
                        val mj = Vector.sub (condMeans, j)
                        fun sumS (s, acc) =
                          if s >= nSubj then acc
                          else
                            let val r = Vector.sub (subjects, s)
                            in sumS (s + 1, acc + (Vector.sub (r, i) - mi) * (Vector.sub (r, j) - mj)) end
                        val v = sumS (0, 0.0) / Real.fromInt (nSubj - 1)
                      in
                        Array2.update (covS, i, j, v);
                        Array2.update (covS, j, i, v);
                        fillJ (j + 1)
                      end
                in
                  fillJ i;
                  fillI (i + 1)
                end
          in
            fillI 0
          end
        val rowMeanS = Vector.tabulate (kCond, fn i =>
          let fun s (j, acc) = if j >= kCond then acc else s (j + 1, acc + Array2.sub (covS, i, j))
          in s (0, 0.0) / fkCond end)
        val grandMeanS = Vector.foldl (op +) 0.0 rowMeanS / fkCond
        (* Trace of double-centered S equals sum_i (S_ii - 2*rowMeanS_i + grandMeanS);
           Trace of (double-centered S)^2 equals sum_{i,j} (S_ij - rowMeanS_i - rowMeanS_j + grandMeanS)^2. *)
        val (trM, trM2) =
          let
            fun loopI (i, accTr, accTr2) =
              if i >= kCond then (accTr, accTr2)
              else
                let
                  val mi = Vector.sub (rowMeanS, i)
                  val accTr' = accTr + (Array2.sub (covS, i, i) - 2.0 * mi + grandMeanS)
                  fun loopJ (j, acc2) =
                    if j >= kCond then acc2
                    else
                      let val d = Array2.sub (covS, i, j) - mi - Vector.sub (rowMeanS, j) + grandMeanS
                      in loopJ (j + 1, acc2 + d * d) end
                in
                  loopI (i + 1, accTr', loopJ (0, accTr2))
                end
          in
            loopI (0, 0.0, 0.0)
          end
        val ggEps =
          if kCond = 2 orelse trM2 <= 0.0 then 1.0
          else Real.max (1.0 / dfNum, Real.min (1.0, (trM * trM) / (dfNum * trM2)))
        val hfEps =
          if kCond = 2 then 1.0
          else
            let
              val numHf = fnSubj * dfNum * ggEps - 2.0
              val denHf = dfNum * (Real.fromInt (nSubj - 1) - dfNum * ggEps)
              val raw = if denHf <= 0.0 then 1.0 else numHf / denHf
            in
              Real.max (ggEps, Real.min (1.0, raw))
            end
        val ggDfNum = ggEps * dfNum
        val ggDfDen = ggEps * dfDen
        val ggPVal = Dist.sf (Dist.FisherF {df1 = ggDfNum, df2 = ggDfDen}) fStat
        val hfDfNum = hfEps * dfNum
        val hfDfDen = hfEps * dfDen
        val hfPVal = Dist.sf (Dist.FisherF {df1 = hfDfNum, df2 = hfDfDen}) fStat
      in
        {
          fStat = fStat,
          dfNum = dfNum,
          dfDen = dfDen,
          pValue = pVal,
          ggEpsilon = ggEps,
          ggDfNum = ggDfNum,
          ggDfDen = ggDfDen,
          ggPValue = ggPVal,
          hfEpsilon = hfEps,
          hfDfNum = hfDfNum,
          hfDfDen = hfDfDen,
          hfPValue = hfPVal
        }
      end)

  (* ---- Studentized Range (ptukey/qtukey) & Multivariate-t (Dunnett) Quadrature ---- *)

  val gl32 = Integrate.gaussLegendre 32

  fun glIntegrate (a : real, b : real, f : real -> real) : real =
    let
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)
      val nodes = #nodes gl32
      val weights = #weights gl32
      val n = RealVector.length nodes
      fun loop (i, acc) =
        if i >= n then acc
        else
          let
            val x = mid + half * RealVector.sub (nodes, i)
            val w = RealVector.sub (weights, i)
          in
            loop (i + 1, acc + w * f x)
          end
    in
      half * loop (0, 0.0)
    end

  fun chiScaleRange (df : real) : real * real =
    let
      val d = Dist.ChiSquare {df = df}
      val loChi = Real.max (1.0e~12, Dist.quantile d 1.0e~10)
      val hiChi = Dist.quantile d (1.0 - 1.0e~10)
    in
      (Math.sqrt (loChi / df), Math.sqrt (hiChi / df))
    end

  fun chiScaleLogNorm (df : real) : real =
    let val halfDf = 0.5 * df
    in Math.ln 2.0 + halfDf * Math.ln halfDf - Special.lgamma halfDf end

  fun chiScalePdf (df : real, logNorm : real, s : real) : real =
    if s <= 0.0 then 0.0
    else Math.exp (logNorm + (df - 1.0) * Math.ln s - 0.5 * df * s * s)

  fun ptukeyInf (q : real, k : int) : real =
    if q <= 0.0 then 0.0
    else
      let
        val fk = Real.fromInt k
        fun integrand z =
          let
            val phi = invSqrtTwoPi * Math.exp (~0.5 * z * z)
            val diff = clampProb (Dist.cdf stdNormal (z + q) - Dist.cdf stdNormal z)
          in
            if diff <= 0.0 then 0.0
            else phi * Math.pow (diff, fk - 1.0)
          end
        val integral =
          glIntegrate (~8.5, ~2.5, integrand)
          + glIntegrate (~2.5, 2.5, integrand)
          + glIntegrate (2.5, 8.5, integrand)
      in
        clampProb (fk * integral)
      end

  fun ptukey (q : real, k : int, df : real) : real =
    if q <= 0.0 then 0.0
    else if not (Real.isFinite df) orelse df > 1.0e7 then ptukeyInf (q, k)
    else
      let
        val (sLo, sHi) = chiScaleRange df
        val logNorm = chiScaleLogNorm df
        fun fS s = chiScalePdf (df, logNorm, s) * ptukeyInf (q * s, k)
        val res =
          if sLo < 1.0 andalso 1.0 < sHi then
            glIntegrate (sLo, 1.0, fS) + glIntegrate (1.0, sHi, fS)
          else
            glIntegrate (sLo, sHi, fS)
      in
        clampProb res
      end

  fun qtukey (p : real, k : int, df : real) : real =
    if p <= 0.0 then 0.0
    else if p >= 1.0 then Real.posInf
    else
      let
        fun expandHi (h, steps) =
          if ptukey (h, k, df) >= p orelse steps >= 40 then h
          else expandHi (2.0 * h, steps + 1)
        val hi = expandHi (4.0, 0)
      in
        if ptukey (hi, k, df) < p then hi
        else
          #root (Optimize.brent {
            f = fn q => ptukey (q, k, df) - p,
            a = 0.0,
            b = hi,
            tol = 1.0e~10,
            maxIter = 100
          })
      end

  fun dunnettInner (alt : alternative, c : real, s : real, lambdas : real vector) : real =
    let
      val m = Vector.length lambdas
      val cs = c * s
    in
      if alt = TwoSided andalso cs <= 0.0 then 0.0
      else
        let
          fun integrand z =
            let
              val phi = invSqrtTwoPi * Math.exp (~0.5 * z * z)
              fun prodLoop (i, acc) =
                if i >= m then acc
                else if acc <= 0.0 then 0.0
                else
                  let
                    val lam = Vector.sub (lambdas, i)
                    val den = Math.sqrt (Real.max (1.0e~15, 1.0 - lam * lam))
                    val term =
                      case alt of
                        TwoSided =>
                          clampProb (Dist.cdf stdNormal ((cs + lam * z) / den)
                                     - Dist.cdf stdNormal ((~cs + lam * z) / den))
                      | Greater => Dist.cdf stdNormal ((cs + lam * z) / den)
                      | Less => Dist.cdf stdNormal ((cs + lam * z) / den)
                  in
                    prodLoop (i + 1, acc * term)
                  end
            in
              phi * prodLoop (0, 1.0)
            end
          val (hiMax, hiMin) =
            Vector.foldl (fn (lam, (mx, mn)) =>
              if lam > 0.7 then (Real.max (mx, lam), Real.min (mn, lam))
              else (mx, mn)) (0.0, 2.0) lambdas
          val keyLams =
            if hiMax <= 0.7 then []
            else if hiMax - hiMin > 0.05 then [hiMax, hiMin]
            else [hiMax]
          fun addPt (p, acc) =
            if p > ~8.5 andalso p < 8.5 then p :: acc else acc
          fun addCenter (center, w, acc) =
            addPt (center + w, addPt (center, addPt (center - w, acc)))
          val rawPts =
            List.foldl (fn (lam, acc) =>
              let
                val z0 = cs / lam
                val den = Math.sqrt (Real.max (1.0e~15, 1.0 - lam * lam))
                val w = 4.0 * den / lam
              in
                case alt of
                  TwoSided => addCenter (z0, w, addCenter (~z0, w, acc))
                | Greater => addCenter (~z0, w, acc)
                | Less => addCenter (~z0, w, acc)
              end) [~8.5, ~3.5, ~1.5, 0.0, 1.5, 3.5, 8.5] keyLams
          fun insertReal (x : real, []) = [x]
            | insertReal (x, y :: ys) =
                if x <= y then x :: y :: ys else y :: insertReal (x, ys)
          val sortedPts = List.foldl insertReal [] rawPts
          fun sumPanels (prev, []) =
                if prev < 8.5 then glIntegrate (prev, 8.5, integrand) else 0.0
            | sumPanels (prev, p :: rest) =
                if p - prev <= 0.02 then sumPanels (prev, rest)
                else glIntegrate (prev, p, integrand) + sumPanels (p, rest)
          val integral =
            case sortedPts of
              [] => 0.0
            | first :: rest => sumPanels (first, rest)
        in
          clampProb integral
        end
    end

  fun pDunnett (alt : alternative, stat : real, df : real, lambdas : real vector) : real =
    let
      val c =
        case alt of
          TwoSided => Real.abs stat
        | Greater => stat
        | Less => ~stat
    in
      if alt = TwoSided andalso c <= 0.0 then 1.0
      else
        let
          val (sLo, sHi) = chiScaleRange df
          val logNorm = chiScaleLogNorm df
          fun fS s = chiScalePdf (df, logNorm, s) * dunnettInner (alt, c, s, lambdas)
          val cdfVal =
            if sLo < 1.0 andalso 1.0 < sHi then
              glIntegrate (sLo, 1.0, fS) + glIntegrate (1.0, sHi, fS)
            else
              glIntegrate (sLo, sHi, fS)
        in
          clampProb (1.0 - cdfVal)
        end
    end

  fun qDunnett (alt : alternative, confLevel : real, df : real, lambdas : real vector) : real =
    let
      val alpha = 1.0 - confLevel
      fun pFun c = pDunnett (alt, case alt of Less => ~c | _ => c, df, lambdas)
      fun expandHi (h, steps) =
        if pFun h <= alpha orelse steps >= 40 then h
        else expandHi (2.0 * h, steps + 1)
      val hi = expandHi (4.0, 0)
    in
      if pFun hi > alpha then hi
      else
        #root (Optimize.brent {
          f = fn c => pFun c - alpha,
          a = 0.0,
          b = hi,
          tol = 1.0e~10,
          maxIter = 100
        })
    end

  (* ---- Post-hoc Multiple Comparisons ---- *)

  fun tukeyHsd {confLevel} groups =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val () = validateGroups ("tukeyHsd", 1, groups)
        val {stats, dfW, msw, ...} = anovaOneWayStats groups
        val k = Vector.length groups
        val df = Real.fromInt dfW
        val qCrit = qtukey (confLevel, k, df)
        val pairs = ref []
        fun loopI i =
          if i >= k then ()
          else
            let
              val (ni, mi, _) = Vector.sub (stats, i)
              fun loopJ j =
                if j >= k then ()
                else
                  let
                    val (nj, mj, _) = Vector.sub (stats, j)
                    val diff = mj - mi
                    val se = Math.sqrt (0.5 * msw * (1.0 / Real.fromInt ni + 1.0 / Real.fromInt nj))
                    val qStat = Real.abs diff / se
                    val half = qCrit * se
                    val pVal = clampProb (1.0 - ptukey (qStat, k, df))
                    val entry : posthoc_pair = {
                      group1 = i,
                      group2 = j,
                      diff = diff,
                      se = se,
                      statistic = qStat,
                      df = SOME df,
                      ci = SOME (diff - half, diff + half),
                      pValue = pVal
                    }
                  in
                    pairs := entry :: !pairs;
                    loopJ (j + 1)
                  end
            in
              loopJ (i + 1);
              loopI (i + 1)
            end
      in
        loopI 0;
        Vector.fromList (List.rev (!pairs))
      end)

  fun dunnettTest {control, confLevel, alternative} groups =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val () = validateGroups ("dunnettTest", 1, groups)
        val k = Vector.length groups
        val () =
          if control < 0 orelse control >= k then
            StatsError.fail (StatsError.InvalidConfig, "dunnettTest: control index out of bounds")
          else ()
        val {stats, dfW, msw, ...} = anovaOneWayStats groups
        val df = Real.fromInt dfW
        val (n0, m0, _) = Vector.sub (stats, control)
        val fn0 = Real.fromInt n0
        val treatIdxs = List.filter (fn i => i <> control) (List.tabulate (k, fn i => i))
        val lambdas = Vector.fromList (List.map (fn i =>
          let val ni = Real.fromInt (#1 (Vector.sub (stats, i)))
          in Math.sqrt (ni / (ni + fn0)) end) treatIdxs)
        val crit = qDunnett (alternative, confLevel, df, lambdas)
      in
        Vector.fromList (List.map (fn i =>
          let
            val (ni, mi, _) = Vector.sub (stats, i)
            val diff = mi - m0
            val se = Math.sqrt (msw * (1.0 / Real.fromInt ni + 1.0 / fn0))
            val tStat = diff / se
            val pVal = pDunnett (alternative, tStat, df, lambdas)
            val ci =
              case alternative of
                TwoSided => (diff - crit * se, diff + crit * se)
              | Less => (Real.negInf, diff + crit * se)
              | Greater => (diff - crit * se, Real.posInf)
          in
            {
              group1 = i,
              group2 = control,
              diff = diff,
              se = se,
              statistic = tStat,
              df = SOME df,
              ci = SOME ci,
              pValue = pVal
            }
          end) treatIdxs)
      end)

  fun gamesHowell {confLevel} groups =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val () = validateGroups ("gamesHowell", 2, groups)
        val k = Vector.length groups
        val stats = Vector.tabulate (k, fn i =>
          let
            val g = Vector.sub (groups, i)
            val n = Vector.length g
            val (m, _, v) = meanAndVar g
            val () =
              if v <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "gamesHowell: zero variance in group " ^ Int.toString i)
              else ()
          in
            (n, m, v)
          end)
        val pairs = ref []
        fun loopI i =
          if i >= k then ()
          else
            let
              val (ni, mi, vi) = Vector.sub (stats, i)
              val viN = vi / Real.fromInt ni
              fun loopJ j =
                if j >= k then ()
                else
                  let
                    val (nj, mj, vj) = Vector.sub (stats, j)
                    val vjN = vj / Real.fromInt nj
                    val diff = mj - mi
                    val s2 = viN + vjN
                    val se = Math.sqrt (0.5 * s2)
                    val df = (s2 * s2) / ((viN * viN) / Real.fromInt (ni - 1) + (vjN * vjN) / Real.fromInt (nj - 1))
                    val qStat = Real.abs diff / se
                    val qCrit = qtukey (confLevel, k, df)
                    val half = qCrit * se
                    val pVal = clampProb (1.0 - ptukey (qStat, k, df))
                    val entry : posthoc_pair = {
                      group1 = i,
                      group2 = j,
                      diff = diff,
                      se = se,
                      statistic = qStat,
                      df = SOME df,
                      ci = SOME (diff - half, diff + half),
                      pValue = pVal
                    }
                  in
                    pairs := entry :: !pairs;
                    loopJ (j + 1)
                  end
            in
              loopJ (i + 1);
              loopI (i + 1)
            end
      in
        loopI 0;
        Vector.fromList (List.rev (!pairs))
      end)

  (* ---- Variance Tests ---- *)

  fun fTestVar {ratio, confLevel, alternative} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = if not (Real.isFinite ratio) orelse ratio <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "fTestVar: ratio must be finite and > 0")
        else ()
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("xs", xs)
        val () = checkNonEmptyFinite ("ys", ys)
        val nx = Vector.length xs
        val ny = Vector.length ys
        val () =
          if nx < 2 orelse ny < 2 then
            StatsError.fail (StatsError.InsufficientData, "fTestVar requires at least 2 observations per sample")
          else ()
        val (_, _, vx) = meanAndVar xs
        val (_, _, vy) = meanAndVar ys
        val () =
          if vx <= 0.0 orelse vy <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "fTestVar: zero sample variance")
          else ()
        val est = vx / vy
        val fStat = est / ratio
        val df1 = Real.fromInt (nx - 1)
        val df2 = Real.fromInt (ny - 1)
        val d = Dist.FisherF {df1 = df1, df2 = df2}
        val pVal =
          case alternative of
            TwoSided => twoSidedCdf (Dist.cdf d, Dist.sf d, fStat)
          | Less => Dist.cdf d fStat
          | Greater => Dist.sf d fStat
        val alpha = 1.0 - confLevel
        val ci =
          case alternative of
            TwoSided =>
              (est / Dist.quantile d (1.0 - 0.5 * alpha),
               est / Dist.quantile d (0.5 * alpha))
          | Less => (0.0, est / Dist.quantile d alpha)
          | Greater => (est / Dist.quantile d (1.0 - alpha), Real.posInf)
      in
        {
          method = "F test to compare two variances",
          statistic = fStat,
          df = SOME df1,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME est,
          nullValue = ratio,
          alternative = alternative
        }
      end)

  fun leveneTest {center} groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("leveneTest", 1, groups)
        val k = Vector.length groups
        val zGroups = Vector.tabulate (k, fn i =>
          let
            val g = Vector.sub (groups, i)
            val c =
              case center of
                LeveneMean => #1 (meanAndVar g)
              | LeveneMedian => medianSorted (sortReals g)
          in
            Vector.tabulate (Vector.length g, fn j => Real.abs (Vector.sub (g, j) - c))
          end)
        val totalN = Vector.foldl (fn (g, acc) => acc + Vector.length g) 0 zGroups
        val () =
          if totalN <= k then
            StatsError.fail (StatsError.InsufficientData, "leveneTest: insufficient observations")
          else ()
        val res = anovaOneWay zGroups
        val name =
          case center of
            LeveneMean => "Levene's Test for Homogeneity of Variance (center = mean)"
          | LeveneMedian => "Brown-Forsythe Test for Homogeneity of Variance (center = median)"
      in
        {
          method = name,
          statistic = #statistic res,
          df = #df res,
          pValue = #pValue res,
          ci = NONE,
          estimate = NONE,
          nullValue = 1.0,
          alternative = Greater
        }
      end)

  fun bartlettTest groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("bartlettTest", 2, groups)
        val k = Vector.length groups
        val info = Vector.tabulate (k, fn i =>
          let
            val g = Vector.sub (groups, i)
            val n = Vector.length g
            val (_, ss, v) = meanAndVar g
            val () =
              if v <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "bartlettTest: zero variance in group " ^ Int.toString i)
              else ()
          in
            (Real.fromInt (n - 1), ss, v)
          end)
        val sumDf = Vector.foldl (fn ((dfi, _, _), acc) => acc + dfi) 0.0 info
        val sumSs = Vector.foldl (fn ((_, ss, _), acc) => acc + ss) 0.0 info
        val sp2 = sumSs / sumDf
        val sumDfLnV = Vector.foldl (fn ((dfi, _, v), acc) => acc + dfi * Math.ln v) 0.0 info
        val sumInvDf = Vector.foldl (fn ((dfi, _, _), acc) => acc + 1.0 / dfi) 0.0 info
        val fk = Real.fromInt k
        val denom = 1.0 + (sumInvDf - 1.0 / sumDf) / (3.0 * (fk - 1.0))
        val stat = (sumDf * Math.ln sp2 - sumDfLnV) / denom
        val df = fk - 1.0
        val pVal = Dist.sf (Dist.ChiSquare {df = df}) stat
      in
        {
          method = "Bartlett test of homogeneity of variances",
          statistic = stat,
          df = SOME df,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  fun flignerKilleenTest groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("flignerKilleenTest", 1, groups)
        val k = Vector.length groups
        val absList = ref []
        val groupSizes = Vector.tabulate (k, fn i => Vector.length (Vector.sub (groups, i)))
        val totalN = Vector.foldl (op +) 0 groupSizes
        val () =
          if totalN <= k then
            StatsError.fail (StatsError.InsufficientData, "flignerKilleenTest: insufficient observations")
          else ()
        val () =
          let
            fun addGroup i =
              if i >= k then ()
              else
                let
                  val g = Vector.sub (groups, i)
                  val med = medianSorted (sortReals g)
                  val ng = Vector.length g
                  fun addObs j =
                    if j >= ng then ()
                    else (absList := Real.abs (Vector.sub (g, j) - med) :: !absList; addObs (j + 1))
                in
                  addObs 0;
                  addGroup (i + 1)
                end
          in
            addGroup 0
          end
        val allAbs = Vector.fromList (List.rev (!absList))
        val (ranks, _, _) = rankWithTies allAbs
        val fnTot = Real.fromInt totalN
        val scores = Vector.tabulate (totalN, fn i =>
          Dist.quantile stdNormal (0.5 + Vector.sub (ranks, i) / (2.0 * (fnTot + 1.0))))
        val (aBar, _, aVar) = meanAndVar scores
        val () =
          if aVar <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "flignerKilleenTest: zero score variance")
          else ()
        val (sumTerm, _) = Vector.foldl (fn (ni, (acc, offset)) =>
          let
            val fni = Real.fromInt ni
            fun sumG (j, s) =
              if j >= ni then s
              else sumG (j + 1, s + Vector.sub (scores, offset + j))
            val ai = sumG (0, 0.0) / fni
            val d = ai - aBar
          in
            (acc + fni * d * d, offset + ni)
          end) (0.0, 0) groupSizes
        val stat = sumTerm / aVar
        val df = Real.fromInt (k - 1)
        val pVal = Dist.sf (Dist.ChiSquare {df = df}) stat
      in
        {
          method = "Fligner-Killeen test of homogeneity of variances",
          statistic = stat,
          df = SOME df,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  (* ---- Proportions & Exact Binomial ---- *)

  fun propCi method {confLevel} (x, n) =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val () =
          if n <= 0 then StatsError.fail (StatsError.InvalidInput, "propCi: trials n must be > 0")
          else if x < 0 orelse x > n then StatsError.fail (StatsError.InvalidInput, "propCi: successes must lie in [0, n]")
          else ()
        val alpha = 1.0 - confLevel
        val fx = Real.fromInt x
        val fnr = Real.fromInt n
        val p = fx / fnr
        val z = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
        val z2 = z * z
      in
        case method of
          Wald =>
            let val se = Math.sqrt (p * (1.0 - p) / fnr)
            in (Real.max (0.0, p - z * se), Real.min (1.0, p + z * se)) end
        | Wilson =>
            let
              val denom = 1.0 + z2 / fnr
              val center = (p + z2 / (2.0 * fnr)) / denom
              val half = (z * Math.sqrt ((p * (1.0 - p) + z2 / (4.0 * fnr)) / fnr)) / denom
            in
              (Real.max (0.0, center - half), Real.min (1.0, center + half))
            end
        | AgrestiCoull =>
            let
              val nTilde = fnr + z2
              val pTilde = (fx + 0.5 * z2) / nTilde
              val half = z * Math.sqrt (pTilde * (1.0 - pTilde) / nTilde)
            in
              (Real.max (0.0, pTilde - half), Real.min (1.0, pTilde + half))
            end
        | ClopperPearson =>
            let
              val lo =
                if x = 0 then 0.0
                else Dist.quantile (Dist.BetaDist {alpha = fx, beta = Real.fromInt (n - x + 1)}) (0.5 * alpha)
              val hi =
                if x = n then 1.0
                else Dist.quantile (Dist.BetaDist {alpha = Real.fromInt (x + 1), beta = Real.fromInt (n - x)}) (1.0 - 0.5 * alpha)
            in
              (lo, hi)
            end
      end)

  fun propTest {p0, confLevel, alternative, correct} (x, n) =
    translateBoundary (fn () =>
      let
        val () = if not (Real.isFinite p0) orelse p0 <= 0.0 orelse p0 >= 1.0 then
          StatsError.fail (StatsError.InvalidConfig, "propTest: p0 must lie in (0, 1)")
        else ()
        val () = checkConfLevel confLevel
        val () =
          if n <= 0 then StatsError.fail (StatsError.InvalidInput, "propTest: trials must be > 0")
          else if x < 0 orelse x > n then StatsError.fail (StatsError.InvalidInput, "propTest: successes must lie in [0, n]")
          else ()
        val fnr = Real.fromInt n
        val fx = Real.fromInt x
        val phat = fx / fnr
        val se0 = Math.sqrt (p0 * (1.0 - p0) / fnr)
        val delta = phat - p0
        val yates = if correct then Real.min (0.5 / fnr, Real.abs delta) else 0.0
        val adjDelta =
          if Real.== (delta, 0.0) then 0.0
          else if delta > 0.0 then delta - yates
          else delta + yates
        val zStat = adjDelta / se0
        val chi2 = zStat * zStat
        val pVal = normalPValue (alternative, zStat)
        val ci =
          let
            val alpha = 1.0 - confLevel
            val zCrit =
              case alternative of
                TwoSided => Dist.quantile stdNormal (1.0 - 0.5 * alpha)
              | _ => Dist.quantile stdNormal (1.0 - alpha)
            fun wilsonBound (loFlag, z) =
              let
                val z2 = z * z
                val denom = 1.0 + z2 / fnr
                val center = (phat + z2 / (2.0 * fnr)) / denom
                val half = (z * Math.sqrt ((phat * (1.0 - phat) + z2 / (4.0 * fnr)) / fnr)) / denom
              in
                if loFlag then Real.max (0.0, center - half) else Real.min (1.0, center + half)
              end
          in
            case alternative of
              TwoSided => (wilsonBound (true, zCrit), wilsonBound (false, zCrit))
            | Less => (0.0, wilsonBound (false, zCrit))
            | Greater => (wilsonBound (true, zCrit), 1.0)
          end
      in
        {
          method = "1-sample proportions test" ^ (if correct then " with continuity correction" else " without continuity correction"),
          statistic = chi2,
          df = SOME 1.0,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME phat,
          nullValue = p0,
          alternative = alternative
        }
      end)

  fun propTestTwoSample {confLevel, alternative, correct} ((x1, n1), (x2, n2)) =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val () =
          if n1 <= 0 orelse n2 <= 0 then
            StatsError.fail (StatsError.InvalidInput, "propTestTwoSample: sample sizes must be > 0")
          else if x1 < 0 orelse x1 > n1 orelse x2 < 0 orelse x2 > n2 then
            StatsError.fail (StatsError.InvalidInput, "propTestTwoSample: counts out of bounds")
          else ()
        val fn1 = Real.fromInt n1
        val fn2 = Real.fromInt n2
        val p1 = Real.fromInt x1 / fn1
        val p2 = Real.fromInt x2 / fn2
        val diff = p1 - p2
        val pPool = Real.fromInt (x1 + x2) / Real.fromInt (n1 + n2)
        val sePool = Math.sqrt (pPool * (1.0 - pPool) * (1.0 / fn1 + 1.0 / fn2))
        val () =
          if sePool <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "propTestTwoSample: pooled variance is zero")
          else ()
        val yates = if correct then Real.min (0.5 * (1.0 / fn1 + 1.0 / fn2), Real.abs diff) else 0.0
        val adjDiff =
          if Real.== (diff, 0.0) then 0.0
          else if diff > 0.0 then diff - yates
          else diff + yates
        val zStat = adjDiff / sePool
        val chi2 = zStat * zStat
        val pVal = normalPValue (alternative, zStat)
        val seUnpool = Math.sqrt (p1 * (1.0 - p1) / fn1 + p2 * (1.0 - p2) / fn2)
        val (lo0, hi0) = normalCi (alternative, confLevel, diff, seUnpool)
        val ci = (Real.max (~1.0, lo0), Real.min (1.0, hi0))
      in
        {
          method = "2-sample test for equality of proportions" ^ (if correct then " with continuity correction" else " without continuity correction"),
          statistic = chi2,
          df = SOME 1.0,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME diff,
          nullValue = 0.0,
          alternative = alternative
        }
      end)

  fun binomTestExact {p, confLevel, alternative} (x, n) =
    translateBoundary (fn () =>
      let
        val () = if not (Real.isFinite p) orelse p < 0.0 orelse p > 1.0 then
          StatsError.fail (StatsError.InvalidConfig, "binomTestExact: p must lie in [0, 1]")
        else ()
        val () = checkConfLevel confLevel
        val () =
          if n <= 0 then StatsError.fail (StatsError.InvalidInput, "binomTestExact: trials n must be > 0")
          else if x < 0 orelse x > n then StatsError.fail (StatsError.InvalidInput, "binomTestExact: successes out of range")
          else ()
        val d = Dist.Binomial {n = n, p = p}
        val pVal =
          case alternative of
            Less => Dist.discreteCdf d x
          | Greater => if x = 0 then 1.0 else Dist.discreteSf d (x - 1)
          | TwoSided =>
              if Real.== (p, 0.0) then (if x = 0 then 1.0 else 0.0)
              else if Real.== (p, 1.0) then (if x = n then 1.0 else 0.0)
              else
                let
                  val pObs = Dist.pmf d x * (1.0 + 1.0e~7)
                  fun sumP (k, acc) =
                    if k > n then acc
                    else
                      let val pk = Dist.pmf d k
                      in sumP (k + 1, if pk <= pObs then acc + pk else acc) end
                in
                  clampProb (sumP (0, 0.0))
                end
        val alpha = 1.0 - confLevel
        val ci =
          case alternative of
            TwoSided => propCi ClopperPearson {confLevel = confLevel} (x, n)
          | Less =>
              let val hi = if x = n then 1.0 else Dist.quantile (Dist.BetaDist {alpha = Real.fromInt (x + 1), beta = Real.fromInt (n - x)}) (1.0 - alpha)
              in (0.0, hi) end
          | Greater =>
              let val lo = if x = 0 then 0.0 else Dist.quantile (Dist.BetaDist {alpha = Real.fromInt x, beta = Real.fromInt (n - x + 1)}) alpha
              in (lo, 1.0) end
      in
        {
          method = "Exact binomial test",
          statistic = Real.fromInt x,
          df = SOME (Real.fromInt n),
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME (Real.fromInt x / Real.fromInt n),
          nullValue = p,
          alternative = alternative
        }
      end)

  (* ---- Correlation Tests ---- *)

  (* Knight (1966) O(n log n) Kendall score S = C - D, tie pair counts, distinct counts, and tie-group sizes. *)
  fun knightKendallStats (xs : real vector, ys : real vector) : {
    s : IntInf.int,
    tot : IntInf.int,
    tx : IntInf.int,
    ty : IntInf.int,
    kx : int,
    ky : int,
    tieSizesX : int vector,
    tieSizesY : int vector
  } =
    let
      val n = Vector.length xs
      val pairs = Array.tabulate (n, fn i => (Vector.sub (xs, i), Vector.sub (ys, i)))
      val () = ArraySort.sortInPlace (fn ((x1, y1), (x2, y2)) =>
        case Real.compare (x1, x2) of
          EQUAL => Real.compare (y1, y2)
        | ord => ord) pairs
      fun scanX (i, tx, txy, kx, tsX) =
        if i >= n then (tx, txy, kx, Vector.fromList (List.rev tsX))
        else
          let
            val xi = #1 (Array.sub (pairs, i))
            fun findEndX j =
              if j < n andalso Real.== (#1 (Array.sub (pairs, j)), xi) then findEndX (j + 1) else j
            val jEnd = findEndX (i + 1)
            val m = jEnd - i
            val tx' = tx + IntInf.fromInt m * IntInf.fromInt (m - 1) div 2
            val tsX' = if m > 1 then m :: tsX else tsX
            fun scanXY (k, accXY) =
              if k >= jEnd then accXY
              else
                let
                  val yk = #2 (Array.sub (pairs, k))
                  fun findEndY l =
                    if l < jEnd andalso Real.== (#2 (Array.sub (pairs, l)), yk) then findEndY (l + 1) else l
                  val lEnd = findEndY (k + 1)
                  val mxy = lEnd - k
                in
                  scanXY (lEnd, accXY + IntInf.fromInt mxy * IntInf.fromInt (mxy - 1) div 2)
                end
          in
            scanX (jEnd, tx', if m > 1 then scanXY (i, txy) else txy, kx + 1, tsX')
          end
      val (tx, txy, kx, tieSizesX) = scanX (0, 0, 0, 0, [])
      val yArr = RealArray.tabulate (n, fn i => #2 (Array.sub (pairs, i)))
      val tmp = RealArray.array (n, 0.0)
      fun mergeSort (lo, hi) : IntInf.int =
        if hi - lo <= 1 then 0
        else
          let
            val mid = lo + (hi - lo) div 2
            val invL = mergeSort (lo, mid)
            val invR = mergeSort (mid, hi)
            fun merge (i, j, k, inv) =
              if i >= mid andalso j >= hi then inv
              else if i >= mid then
                (RealArray.update (tmp, k, RealArray.sub (yArr, j)); merge (i, j + 1, k + 1, inv))
              else if j >= hi then
                (RealArray.update (tmp, k, RealArray.sub (yArr, i)); merge (i + 1, j, k + 1, inv))
              else if RealArray.sub (yArr, i) <= RealArray.sub (yArr, j) then
                (RealArray.update (tmp, k, RealArray.sub (yArr, i)); merge (i + 1, j, k + 1, inv))
              else
                (RealArray.update (tmp, k, RealArray.sub (yArr, j));
                 merge (i, j + 1, k + 1, inv + IntInf.fromInt (mid - i)))
            val invM = merge (lo, mid, lo, invL + invR)
            fun copyBack k =
              if k >= hi then ()
              else (RealArray.update (yArr, k, RealArray.sub (tmp, k)); copyBack (k + 1))
          in
            copyBack lo;
            invM
          end
      val disc = mergeSort (0, n)
      fun scanY (i, ty, ky, tsY) =
        if i >= n then (ty, ky, Vector.fromList (List.rev tsY))
        else
          let
            val yi = RealArray.sub (yArr, i)
            fun findEndY j =
              if j < n andalso Real.== (RealArray.sub (yArr, j), yi) then findEndY (j + 1) else j
            val jEnd = findEndY (i + 1)
            val m = jEnd - i
          in
            scanY (jEnd, ty + IntInf.fromInt m * IntInf.fromInt (m - 1) div 2,
                   ky + 1, if m > 1 then m :: tsY else tsY)
          end
      val (ty, ky, tieSizesY) = scanY (0, 0, 0, [])
      val tot = IntInf.fromInt n * IntInf.fromInt (n - 1) div 2
      val s = tot - tx - ty + txy - 2 * disc
    in
      {s = s, tot = tot, tx = tx, ty = ty, kx = kx, ky = ky, tieSizesX = tieSizesX, tieSizesY = tieSizesY}
    end

  fun kendallAsymptoticVar (n : int, tx : IntInf.int, ty : IntInf.int, tieSizesX : int vector, tieSizesY : int vector) : real =
    let
      val fnr = Real.fromInt n
      val v0 = fnr * (fnr - 1.0) * (2.0 * fnr + 5.0)
      val vt = Vector.foldl (fn (m, acc) =>
        let val fm = Real.fromInt m in acc + fm * (fm - 1.0) * (2.0 * fm + 5.0) end) 0.0 tieSizesX
      val vu = Vector.foldl (fn (m, acc) =>
        let val fm = Real.fromInt m in acc + fm * (fm - 1.0) * (2.0 * fm + 5.0) end) 0.0 tieSizesY
      val tx2 = Vector.foldl (fn (m, acc) =>
        let val fm = Real.fromInt m in acc + fm * (fm - 1.0) * (fm - 2.0) end) 0.0 tieSizesX
      val ty2 = Vector.foldl (fn (m, acc) =>
        let val fm = Real.fromInt m in acc + fm * (fm - 1.0) * (fm - 2.0) end) 0.0 tieSizesY
      val v1 = (Real.fromLargeInt tx * 2.0) * (Real.fromLargeInt ty * 2.0) / (2.0 * fnr * (fnr - 1.0))
      val v2 = if n > 2 then (tx2 * ty2) / (9.0 * fnr * (fnr - 1.0) * (fnr - 2.0)) else 0.0
    in
      (v0 - vt - vu) / 18.0 + v1 + v2
    end

  fun corTest {method, confLevel, alternative} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("xs", xs)
        val () = checkNonEmptyFinite ("ys", ys)
        val n = Vector.length xs
        val () =
          if n <> Vector.length ys then
            StatsError.fail (StatsError.ShapeMismatch, "corTest: sample lengths must match")
          else ()
        val fnr = Real.fromInt n
      in
        case method of
          Pearson =>
            let
              val () = if n < 3 then
                StatsError.fail (StatsError.InsufficientData, "corTest Pearson requires at least 3 observations")
              else ()
              val (mx, ssx, _) = meanAndVar xs
              val (my, ssy, _) = meanAndVar ys
              val sxy =
                let
                  fun loop (i, acc) =
                    if i >= n then acc
                    else loop (i + 1, acc + (Vector.sub (xs, i) - mx) * (Vector.sub (ys, i) - my))
                in
                  loop (0, 0.0)
                end
              val () = if ssx <= 0.0 orelse ssy <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "corTest Pearson: zero standard deviation")
              else ()
              val r = Real.max (~1.0, Real.min (1.0, sxy / Math.sqrt (ssx * ssy)))
              val df = Real.fromInt (n - 2)
              val tStat =
                if Real.abs r >= 1.0 then
                  if r > 0.0 then Real.posInf else Real.negInf
                else r * Math.sqrt (df / (1.0 - r * r))
              val pVal =
                if not (Real.isFinite tStat) then
                  (case alternative of
                    TwoSided => 0.0
                  | Less => if tStat < 0.0 then 0.0 else 1.0
                  | Greater => if tStat > 0.0 then 0.0 else 1.0)
                else studentTPValue (alternative, df, tStat)
              val ci =
                if n <= 3 orelse Real.abs r >= 1.0 then (r, r)
                else
                  let
                    val z = 0.5 * Math.ln ((1.0 + r) / (1.0 - r))
                    val seZ = 1.0 / Math.sqrt (fnr - 3.0)
                    val (zLo, zHi) = normalCi (alternative, confLevel, z, seZ)
                    fun tanhBound v =
                      if Real.== (v, Real.negInf) then ~1.0
                      else if Real.== (v, Real.posInf) then 1.0
                      else Math.tanh v
                  in
                    (tanhBound zLo, tanhBound zHi)
                  end
            in
              {
                method = "Pearson's product-moment correlation",
                statistic = tStat,
                df = SOME df,
                pValue = pVal,
                ci = SOME ci,
                estimate = SOME r,
                nullValue = 0.0,
                alternative = alternative
              }
            end
        | Spearman =>
            let
              val () = if n < 3 then
                StatsError.fail (StatsError.InsufficientData, "corTest Spearman requires at least 3 observations")
              else ()
              val (rx, _, _) = rankWithTies xs
              val (ry, _, _) = rankWithTies ys
              val (mx, ssx, _) = meanAndVar rx
              val (my, ssy, _) = meanAndVar ry
              val sxy =
                let
                  fun loop (i, acc) =
                    if i >= n then acc
                    else loop (i + 1, acc + (Vector.sub (rx, i) - mx) * (Vector.sub (ry, i) - my))
                in
                  loop (0, 0.0)
                end
              val () = if ssx <= 0.0 orelse ssy <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "corTest Spearman: zero rank variance")
              else ()
              val rho = Real.max (~1.0, Real.min (1.0, sxy / Math.sqrt (ssx * ssy)))
              val df = Real.fromInt (n - 2)
              val tStat =
                if Real.abs rho >= 1.0 then
                  if rho > 0.0 then Real.posInf else Real.negInf
                else rho * Math.sqrt (df / (1.0 - rho * rho))
              val pVal =
                if not (Real.isFinite tStat) then
                  (case alternative of
                    TwoSided => 0.0
                  | Less => if tStat < 0.0 then 0.0 else 1.0
                  | Greater => if tStat > 0.0 then 0.0 else 1.0)
                else studentTPValue (alternative, df, tStat)
            in
              {
                method = "Spearman's rank correlation rho",
                statistic = rho,
                df = SOME df,
                pValue = pVal,
                ci = NONE,
                estimate = SOME rho,
                nullValue = 0.0,
                alternative = alternative
              }
            end
        | KendallTauB =>
            let
              val () = if n < 2 then
                StatsError.fail (StatsError.InsufficientData, "corTest KendallTauB requires at least 2 observations")
              else ()
              val {s = sInf, tot, tx, ty, tieSizesX, tieSizesY, ...} = knightKendallStats (xs, ys)
              val n1 = tot - tx
              val n2 = tot - ty
              val () = if n1 <= 0 orelse n2 <= 0 then
                StatsError.fail (StatsError.InvalidInput, "corTest KendallTauB: all values are tied in one variable")
              else ()
              val s = Real.fromLargeInt sInf
              val tau = s / Math.sqrt (Real.fromLargeInt n1 * Real.fromLargeInt n2)
              val varS = kendallAsymptoticVar (n, tx, ty, tieSizesX, tieSizesY)
              val zStat = if varS > 0.0 then s / Math.sqrt varS else 0.0
              val pVal = normalPValue (alternative, zStat)
            in
              {
                method = "Kendall's rank correlation tau-b",
                statistic = zStat,
                df = NONE,
                pValue = pVal,
                ci = NONE,
                estimate = SOME tau,
                nullValue = 0.0,
                alternative = alternative
              }
            end
        | KendallTauC =>
            let
              val () = if n < 2 then
                StatsError.fail (StatsError.InsufficientData, "corTest KendallTauC requires at least 2 observations")
              else ()
              val {s = sInf, tx, ty, kx, ky, tieSizesX, tieSizesY, ...} = knightKendallStats (xs, ys)
              val m = Int.min (kx, ky)
              val () = if m < 2 then
                StatsError.fail (StatsError.InvalidInput, "corTest KendallTauC: all values are tied in one variable")
              else ()
              val s = Real.fromLargeInt sInf
              val fm = Real.fromInt m
              val tauc = (2.0 * fm * s) / (fnr * fnr * (fm - 1.0))
              val varS = kendallAsymptoticVar (n, tx, ty, tieSizesX, tieSizesY)
              val zStat = if varS > 0.0 then s / Math.sqrt varS else 0.0
              val pVal = normalPValue (alternative, zStat)
            in
              {
                method = "Kendall's rank correlation tau-c",
                statistic = zStat,
                df = NONE,
                pValue = pVal,
                ci = NONE,
                estimate = SOME tauc,
                nullValue = 0.0,
                alternative = alternative
              }
            end
      end)

  (* ---- Contingency Tables & Fisher's Exact Tests ---- *)

  fun validateTable (name : string, tbl : int vector vector) : int * int * int vector * int vector * int =
    let
      val r = Vector.length tbl
      val () = if r < 2 then StatsError.fail (StatsError.ShapeMismatch, name ^ ": requires >= 2 rows") else ()
      val c = Vector.length (Vector.sub (tbl, 0))
      val () = if c < 2 then StatsError.fail (StatsError.ShapeMismatch, name ^ ": requires >= 2 columns") else ()
      val rowSums = Array.array (r, 0)
      val colSums = Array.array (c, 0)
      val total = ref 0
      fun scanI i =
        if i >= r then ()
        else
          let
            val row = Vector.sub (tbl, i)
            val () = if Vector.length row <> c then
              StatsError.fail (StatsError.ShapeMismatch, name ^ ": ragged contingency table")
            else ()
            fun scanJ j =
              if j >= c then ()
              else
                let val v = Vector.sub (row, j)
                in
                  if v < 0 then
                    StatsError.fail (StatsError.InvalidInput, name ^ ": negative cell count")
                  else (
                    Array.update (rowSums, i, Array.sub (rowSums, i) + v);
                    Array.update (colSums, j, Array.sub (colSums, j) + v);
                    total := !total + v;
                    scanJ (j + 1)
                  )
                end
          in
            scanJ 0;
            scanI (i + 1)
          end
      val () = scanI 0
      val () = if !total <= 0 then StatsError.fail (StatsError.EmptyData, name ^ ": empty contingency table") else ()
      val () = Array.app (fn s => if s <= 0 then StatsError.fail (StatsError.InvalidInput, name ^ ": zero row marginal") else ()) rowSums
      val () = Array.app (fn s => if s <= 0 then StatsError.fail (StatsError.InvalidInput, name ^ ": zero column marginal") else ()) colSums
    in
      (r, c, Array.vector rowSums, Array.vector colSums, !total)
    end

  fun makeLogFactFn (total : int) : int -> real =
    if total <= 100000 then
      let val logFact = RealVector.tabulate (total + 1, fn i => Special.lgamma (Real.fromInt i + 1.0))
      in fn k => RealVector.sub (logFact, k) end
    else
      fn k => if k <= 1 then 0.0 else Special.lgamma (Real.fromInt k + 1.0)

  (* Patefield's rcont2 algorithm sampling a uniform random r x c contingency table with fixed margins. *)
  fun patefieldStep (rowSums : int vector, colSums : int vector, total : int, lf : int -> real, g : Random.gen) : int vector vector * Random.gen =
    let
      val nrow = Vector.length rowSums
      val ncol = Vector.length colSums
      val jwork = Array.tabulate (ncol, fn j => Vector.sub (colSums, j))
      val matrix = Array2.array (nrow, ncol, 0)
      val jc = ref total
      val genRef = ref g
      fun nextRand () =
        let val (u, g') = Random.real (!genRef)
        in genRef := g'; u end
      fun sampleRow l =
        let
          val id = ref (Vector.sub (rowSums, l))
          val ib = ref (!jc - !id)
          val j = ref 0
          val done = ref false
          fun loopCols () =
            if !j >= ncol - 1 orelse !done then ()
            else
              let
                val jc_val = !jc
                val id_val = !id
                val ib_val = !ib
                val j_idx = !j
                val idSum = Array.sub (jwork, j_idx)
                val lo = Int.max (0, id_val + idSum - jc_val)
                val hi = Int.min (id_val, idSum)
                val rawMode = Real.round (Real.fromInt id_val * Real.fromInt idSum / Real.fromInt jc_val)
                val mode = if rawMode < lo then lo else if rawMode > hi then hi else rawMode
                val x1 = lf idSum + lf (jc_val - idSum) + lf id_val + lf ib_val - lf jc_val
                val pMode = Math.exp (x1 - lf mode - lf (id_val - mode) - lf (idSum - mode) - lf (ib_val - idSum + mode))
                val u = nextRand ()
                val pUp = ref pMode
                val pDn = ref pMode
                val kUp = ref mode
                val kDn = ref mode
                val acc = ref pMode
                fun iter () =
                  if !kUp >= hi andalso !kDn <= lo then mode
                  else
                    let
                      val hitUp =
                        if !kUp < hi then
                          let
                            val ku = !kUp
                            val ku1 = ku + 1
                            val num = Real.fromInt (id_val - ku) * Real.fromInt (idSum - ku)
                            val den = Real.fromInt ku1 * Real.fromInt (ib_val - idSum + ku1)
                            val pu' = (!pUp) * num / den
                          in
                            pUp := pu'; kUp := ku1; acc := !acc + pu'; u <= !acc
                          end
                        else false
                    in
                      if hitUp then !kUp
                      else if !kDn > lo then
                        let
                          val kd = !kDn
                          val kd1 = kd - 1
                          val num = Real.fromInt kd * Real.fromInt (ib_val - idSum + kd)
                          val den = Real.fromInt (id_val - kd1) * Real.fromInt (idSum - kd1)
                          val pd' = (!pDn) * num / den
                        in
                          pDn := pd'; kDn := kd1; acc := !acc + pd';
                          if u <= !acc then !kDn else iter ()
                        end
                      else iter ()
                    end
                val chosen = if lo = hi orelse u <= pMode then mode else iter ()
              in
                Array2.update (matrix, l, j_idx, chosen);
                Array.update (jwork, j_idx, idSum - chosen);
                jc := jc_val - idSum;
                id := id_val - chosen;
                ib := ib_val - (idSum - chosen);
                j := j_idx + 1;
                if !id = 0 then
                  let fun zeroRest k = if k >= ncol then () else (Array2.update (matrix, l, k, 0); zeroRest (k + 1))
                  in zeroRest (!j); done := true end
                else ();
                loopCols ()
              end
          val () = loopCols ()
        in
          if not (!done) then
            let val jLast = ncol - 1
            in
              Array2.update (matrix, l, jLast, !id);
              Array.update (jwork, jLast, Array.sub (jwork, jLast) - !id)
            end
          else ();
          let
            fun sumColRem (cIdx, acc) =
              if cIdx >= ncol then acc
              else sumColRem (cIdx + 1, acc + Array.sub (jwork, cIdx))
          in
            jc := sumColRem (0, 0)
          end
        end
      fun loopRows l =
        if l >= nrow - 1 then
          let fun fillLast cIdx =
            if cIdx >= ncol then ()
            else (Array2.update (matrix, nrow - 1, cIdx, Array.sub (jwork, cIdx)); fillLast (cIdx + 1))
          in fillLast 0 end
        else (sampleRow l; loopRows (l + 1))
      val () = loopRows 0
      val res = Vector.tabulate (nrow, fn i =>
        Vector.tabulate (ncol, fn j => Array2.sub (matrix, i, j)))
    in
      (res, !genRef)
    end

  fun chiSqTest {probs} counts =
    translateBoundary (fn () =>
      let
        val k = Vector.length counts
        val () = if k < 2 then StatsError.fail (StatsError.InsufficientData, "chiSqTest requires >= 2 categories") else ()
        val total = Vector.foldl (fn (c, acc) =>
          if c < 0 then StatsError.fail (StatsError.InvalidInput, "chiSqTest: negative count")
          else acc + c) 0 counts
        val () = if total <= 0 then StatsError.fail (StatsError.EmptyData, "chiSqTest: total count must be > 0") else ()
        val fnTot = Real.fromInt total
        val ps =
          case probs of
            NONE => Vector.tabulate (k, fn _ => 1.0 / Real.fromInt k)
          | SOME pv =>
              let
                val () = if Vector.length pv <> k then
                  StatsError.fail (StatsError.ShapeMismatch, "chiSqTest: probs length mismatch")
                else ()
                val () = checkFiniteVec ("chiSqTest.probs", pv)
                val s = Vector.foldl (fn (p, acc) =>
                  if p <= 0.0 then StatsError.fail (StatsError.InvalidInput, "chiSqTest: probabilities must be > 0")
                  else acc + p) 0.0 pv
                val () = if Real.abs (s - 1.0) > 1.0e~6 then
                  StatsError.fail (StatsError.InvalidInput, "chiSqTest: probabilities must sum to 1")
                else ()
              in
                Vector.map (fn p => p / s) pv
              end
        val stat =
          let
            fun loop (i, acc) =
              if i >= k then acc
              else
                let
                  val obs = Real.fromInt (Vector.sub (counts, i))
                  val exp = fnTot * Vector.sub (ps, i)
                  val d = obs - exp
                in
                  loop (i + 1, acc + (d * d) / exp)
                end
          in
            loop (0, 0.0)
          end
        val df = Real.fromInt (k - 1)
        val pVal = Dist.sf (Dist.ChiSquare {df = df}) stat
      in
        {
          method = "Chi-squared test for given probabilities",
          statistic = stat,
          df = SOME df,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  fun pearsonChiSqStat (r : int, c : int, rowSums : int vector, colSums : int vector, total : int, tbl : int vector vector, yates : bool) : real =
    let
      val fnTot = Real.fromInt total
      val corr = if yates andalso r = 2 andalso c = 2 then 0.5 else 0.0
      fun loopI (i, acc) =
        if i >= r then acc
        else
          let
            val ri = Real.fromInt (Vector.sub (rowSums, i))
            val row = Vector.sub (tbl, i)
            fun loopJ (j, accJ) =
              if j >= c then accJ
              else
                let
                  val obs = Real.fromInt (Vector.sub (row, j))
                  val exp = (ri * Real.fromInt (Vector.sub (colSums, j))) / fnTot
                  val d = Real.max (0.0, Real.abs (obs - exp) - corr)
                in
                  loopJ (j + 1, accJ + (d * d) / exp)
                end
          in
            loopI (i + 1, loopJ (0, acc))
          end
    in
      loopI (0, 0.0)
    end

  fun chiSqCont {correct, simulatePValue, nSim, seed} tbl =
    translateBoundary (fn () =>
      let
        val (r, c, rowSums, colSums, total) = validateTable ("chiSqCont", tbl)
        val yates = correct andalso r = 2 andalso c = 2 andalso not simulatePValue
        val stat = pearsonChiSqStat (r, c, rowSums, colSums, total, tbl, yates)
        val df = Real.fromInt ((r - 1) * (c - 1))
      in
        if simulatePValue then
          let
            val () =
              if nSim <= 0 then StatsError.fail (StatsError.InvalidConfig, "chiSqCont: nSim must be > 0")
              else if nSim > #maxExactStates lim then
                StatsError.fail (StatsError.LimitExceeded, "chiSqCont: nSim exceeds maxExactStates")
              else ()
            val lf = makeLogFactFn total
            fun simLoop (b, geCount, g) =
              if b >= nSim then geCount
              else
                let
                  val (simTbl, g') = patefieldStep (rowSums, colSums, total, lf, g)
                  val simStat = pearsonChiSqStat (r, c, rowSums, colSums, total, simTbl, false)
                  val ge' = if simStat >= stat * (1.0 - 1.0e~12) then geCount + 1 else geCount
                in
                  simLoop (b + 1, ge', g')
                end
            val geCount = simLoop (0, 0, Random.fromSeed seed)
            val pVal = Real.fromInt (geCount + 1) / Real.fromInt (nSim + 1)
          in
            {
              method = "Pearson's Chi-squared test with simulated p-value",
              statistic = stat,
              df = NONE,
              pValue = pVal,
              ci = NONE,
              estimate = NONE,
              nullValue = 0.0,
              alternative = Greater
            }
          end
        else
          let val pVal = Dist.sf (Dist.ChiSquare {df = df}) stat
          in
            {
              method = "Pearson's Chi-squared test" ^ (if yates then " with Yates' continuity correction" else ""),
              statistic = stat,
              df = SOME df,
              pValue = pVal,
              ci = NONE,
              estimate = NONE,
              nullValue = 0.0,
              alternative = Greater
            }
          end
      end)

  fun gTest {williams} tbl =
    translateBoundary (fn () =>
      let
        val (r, c, rowSums, colSums, total) = validateTable ("gTest", tbl)
        val fnTot = Real.fromInt total
        fun loopI (i, acc) =
          if i >= r then acc
          else
            let
              val ri = Real.fromInt (Vector.sub (rowSums, i))
              val row = Vector.sub (tbl, i)
              fun loopJ (j, accJ) =
                if j >= c then accJ
                else
                  let
                    val oij = Vector.sub (row, j)
                  in
                    if oij <= 0 then loopJ (j + 1, accJ)
                    else
                      let
                        val obs = Real.fromInt oij
                        val exp = (ri * Real.fromInt (Vector.sub (colSums, j))) / fnTot
                      in
                        loopJ (j + 1, accJ + obs * Math.ln (obs / exp))
                      end
                  end
            in
              loopI (i + 1, loopJ (0, acc))
            end
        val rawG = 2.0 * loopI (0, 0.0)
        val stat =
          if not williams then rawG
          else
            let
              val sumInvR = Vector.foldl (fn (ri, acc) => acc + 1.0 / Real.fromInt ri) 0.0 rowSums
              val sumInvC = Vector.foldl (fn (cj, acc) => acc + 1.0 / Real.fromInt cj) 0.0 colSums
              val q = 1.0 + ((fnTot * sumInvR - 1.0) * (fnTot * sumInvC - 1.0)) / (6.0 * fnTot * Real.fromInt ((r - 1) * (c - 1)))
            in
              rawG / q
            end
        val df = Real.fromInt ((r - 1) * (c - 1))
        val pVal = Dist.sf (Dist.ChiSquare {df = df}) stat
      in
        {
          method = "Log-likelihood ratio G-test" ^ (if williams then " with Williams' correction" else ""),
          statistic = stat,
          df = SOME df,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  fun fisherExact2x2 {orNull, confLevel, alternative} ((a, b), (c, d)) =
    translateBoundary (fn () =>
      let
        val () = if not (Real.isFinite orNull) orelse orNull <= 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "fisherExact2x2: orNull must be finite and > 0")
        else ()
        val () = checkConfLevel confLevel
        val () =
          if a < 0 orelse b < 0 orelse c < 0 orelse d < 0 then
            StatsError.fail (StatsError.InvalidInput, "fisherExact2x2: counts must be >= 0")
          else ()
        val r1 = a + b
        val r2 = c + d
        val c1 = a + c
        val n = r1 + r2
        val () =
          if n = 0 orelse r1 = 0 orelse r2 = 0 orelse c1 = 0 orelse (b + d) = 0 then
            StatsError.fail (StatsError.InvalidInput, "fisherExact2x2: table marginals must be > 0")
          else ()
        val lo = Int.max (0, r1 + c1 - n)
        val hi = Int.min (r1, c1)
        val m = hi - lo + 1
        val () =
          if m > #maxExactStates lim then
            StatsError.fail (StatsError.LimitExceeded, "fisherExact2x2: support size exceeds maxExactStates")
          else ()
        val logCoefs = RealVector.tabulate (m, fn idx =>
          let val k = lo + idx
          in
            Special.lgamma (Real.fromInt r1 + 1.0)
            - Special.lgamma (Real.fromInt k + 1.0)
            - Special.lgamma (Real.fromInt (r1 - k) + 1.0)
            + Special.lgamma (Real.fromInt r2 + 1.0)
            - Special.lgamma (Real.fromInt (c1 - k) + 1.0)
            - Special.lgamma (Real.fromInt (r2 - c1 + k) + 1.0)
          end)
        fun probsAtLogOr lor =
          let
            val lps = RealVector.tabulate (m, fn idx =>
              RealVector.sub (logCoefs, idx) + Real.fromInt (lo + idx) * lor)
            val mx = RealVector.foldl Real.max Real.negInf lps
            val exps = RealVector.map (fn lp => Math.exp (lp - mx)) lps
            val s = RealVector.foldl (op +) 0.0 exps
          in
            RealVector.map (fn e => e / s) exps
          end
        val psNull = probsAtLogOr (Math.ln orNull)
        val obsIdx = a - lo
        val pVal =
          case alternative of
            Less =>
              let fun s (i, acc) = if i > obsIdx then acc else s (i + 1, acc + RealVector.sub (psNull, i))
              in clampProb (s (0, 0.0)) end
          | Greater =>
              let fun s (i, acc) = if i >= m then acc else s (i + 1, acc + RealVector.sub (psNull, i))
              in clampProb (s (obsIdx, 0.0)) end
          | TwoSided =>
              let
                val pObs = RealVector.sub (psNull, obsIdx) * (1.0 + 1.0e~7)
                fun s (i, acc) =
                  if i >= m then acc
                  else
                    let val pi = RealVector.sub (psNull, i)
                    in s (i + 1, if pi <= pObs then acc + pi else acc) end
              in
                clampProb (s (0, 0.0))
              end
        fun meanAtLogOr lor =
          let
            val ps = probsAtLogOr lor
            fun s (i, acc) =
              if i >= m then acc
              else s (i + 1, acc + Real.fromInt (lo + i) * RealVector.sub (ps, i))
          in
            s (0, 0.0)
          end
        val fa = Real.fromInt a
        val orEst =
          if a = lo then 0.0
          else if a = hi then Real.posInf
          else
            let
              fun bracketLo (x, step, k) =
                if meanAtLogOr x <= fa orelse k >= 60 then x
                else bracketLo (x - step, step * 2.0, k + 1)
              fun bracketHi (x, step, k) =
                if meanAtLogOr x >= fa orelse k >= 60 then x
                else bracketHi (x + step, step * 2.0, k + 1)
              val bl = bracketLo (~4.0, 4.0, 0)
              val bh = bracketHi (4.0, 4.0, 0)
              val lor = #root (Optimize.brent {
                f = fn x => meanAtLogOr x - fa,
                a = bl,
                b = bh,
                tol = 1.0e~12,
                maxIter = 120
              })
            in
              Math.exp lor
            end
        fun upperTailAt lor =
          let
            val ps = probsAtLogOr lor
            fun s (i, acc) = if i >= m then acc else s (i + 1, acc + RealVector.sub (ps, i))
          in
            s (obsIdx, 0.0)
          end
        fun lowerTailAt lor =
          let
            val ps = probsAtLogOr lor
            fun s (i, acc) = if i > obsIdx then acc else s (i + 1, acc + RealVector.sub (ps, i))
          in
            s (0, 0.0)
          end
        fun solveLowerAlpha target =
          if a = lo then 0.0
          else
            let
              fun brLo (x, step, k) =
                if upperTailAt x <= target orelse k >= 60 then x
                else brLo (x - step, step * 2.0, k + 1)
              fun brHi (x, step, k) =
                if upperTailAt x >= target orelse k >= 60 then x
                else brHi (x + step, step * 2.0, k + 1)
              val bl = brLo (~6.0, 6.0, 0)
              val bh = brHi (6.0, 6.0, 0)
              val lor = #root (Optimize.brent {
                f = fn x => upperTailAt x - target,
                a = bl,
                b = bh,
                tol = 1.0e~11,
                maxIter = 120
              })
            in
              Math.exp lor
            end
        fun solveUpperAlpha target =
          if a = hi then Real.posInf
          else
            let
              fun brLo (x, step, k) =
                if lowerTailAt x >= target orelse k >= 60 then x
                else brLo (x - step, step * 2.0, k + 1)
              fun brHi (x, step, k) =
                if lowerTailAt x <= target orelse k >= 60 then x
                else brHi (x + step, step * 2.0, k + 1)
              val bl = brLo (~6.0, 6.0, 0)
              val bh = brHi (6.0, 6.0, 0)
              val lor = #root (Optimize.brent {
                f = fn x => lowerTailAt x - target,
                a = bl,
                b = bh,
                tol = 1.0e~11,
                maxIter = 120
              })
            in
              Math.exp lor
            end
        val alpha = 1.0 - confLevel
        val ci =
          case alternative of
            TwoSided => (solveLowerAlpha (0.5 * alpha), solveUpperAlpha (0.5 * alpha))
          | Less => (0.0, solveUpperAlpha alpha)
          | Greater => (solveLowerAlpha alpha, Real.posInf)
      in
        {
          method = "Fisher's Exact Test for Count Data",
          statistic = fa,
          df = NONE,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME orEst,
          nullValue = orNull,
          alternative = alternative
        }
      end)

  (* Pre-allocation exact-state lower bound for r x c contingency tables using IntInf.int. *)
  fun intInfBinom (n : int, k : int) : IntInf.int =
    if k < 0 orelse k > n then 0
    else
      let
        val kk = Int.min (k, n - k)
        fun loop (i, acc) =
          if i >= kk then acc
          else loop (i + 1, (acc * IntInf.fromInt (n - i)) div IntInf.fromInt (i + 1))
      in
        loop (0, 1)
      end

  (* Exact count of non-negative integer vectors x[0..c-1] with x[j] <= cap[j] and sum x = s,
     computed via inclusion-exclusion in O(2^c) without heap allocation for small c. *)
  fun exactBoundedCompositions (s : int, caps : int vector) : IntInf.int =
    let
      val c = Vector.length caps
    in
      if c > 12 then 1
      else
        let
          val nMasks = Word.toInt (Word.<< (0w1, Word.fromInt c))
          fun loop (mask, acc) =
            if mask >= nMasks then acc
            else
              let
                fun sumAndBits (j, bits, excess) =
                  if j >= c then (bits, excess)
                  else if (Word.toInt (Word.andb (Word.fromInt mask, Word.<< (0w1, Word.fromInt j)))) <> 0 then
                    sumAndBits (j + 1, bits + 1, excess + Vector.sub (caps, j) + 1)
                  else sumAndBits (j + 1, bits, excess)
                val (bits, excess) = sumAndBits (0, 0, 0)
                val rem = s - excess
                val term = if rem < 0 then 0 else intInfBinom (rem + c - 1, c - 1)
                val acc' = if bits mod 2 = 0 then acc + term else acc - term
              in
                loop (mask + 1, acc')
              end
        in
          loop (0, 0)
        end
    end

  fun lowerBoundRxCStates (rowSums : int vector, colSums : int vector, total : int) : IntInf.int =
    let
      val r = Vector.length rowSums
      val c = Vector.length colSums
      fun maxCellSpan (i, best) =
        if i >= r then best
        else
          let
            val ri = Vector.sub (rowSums, i)
            fun inner (j, b) =
              if j >= c then b
              else
                let
                  val cj = Vector.sub (colSums, j)
                  val span = Int.min (ri, cj) - Int.max (0, ri + cj - total) + 1
                in
                  inner (j + 1, if IntInf.fromInt span > b then IntInf.fromInt span else b)
                end
          in
            maxCellSpan (i + 1, inner (0, best))
          end
      val singleBest = maxCellSpan (0, 1)
      val row0Choices = exactBoundedCompositions (Vector.sub (rowSums, 0), colSums)
      val col0Choices = exactBoundedCompositions (Vector.sub (colSums, 0), rowSums)
    in
      IntInf.max (singleBest, IntInf.max (row0Choices, col0Choices))
    end

  fun fisherExactRxCWithLimits (lim : StatsLimits.t) {exactOnly, seed} tbl =
    translateBoundary (fn () =>
      let
        val (r, c, rowSums, colSums, total) = validateTable ("fisherExactRxC", tbl)
        val maxStates = #maxExactStates lim
        val () =
          if maxStates <= 0 then
            StatsError.fail (StatsError.LimitExceeded, "fisherExactRxC: maxExactStates must be > 0")
          else ()
        val lbStates = lowerBoundRxCStates (rowSums, colSums, total)
        val maxStatesInf = IntInf.fromInt maxStates
        val () =
          if exactOnly andalso lbStates > maxStatesInf then
            StatsError.fail (StatsError.LimitExceeded,
              "fisherExactRxC: exact table count exceeds maxExactStates (" ^ Int.toString maxStates ^ ")")
          else ()
        val lf = makeLogFactFn total
        val logConst =
          Vector.foldl (fn (ri, acc) => acc + lf ri) 0.0 rowSums
          + Vector.foldl (fn (cj, acc) => acc + lf cj) 0.0 colSums
          - lf total
        val obsLogP =
          let
            fun sumCells (i, acc) =
              if i >= r then acc
              else
                let
                  val row = Vector.sub (tbl, i)
                  fun sumRow (j, a) = if j >= c then a else sumRow (j + 1, a + lf (Vector.sub (row, j)))
                in
                  sumCells (i + 1, sumRow (0, acc))
                end
          in
            logConst - sumCells (0, 0.0)
          end
        val cutoffLogP = obsLogP + 1.0e~7
        (* Recursive exact enumeration in O(r * c) workspace bounded by maxStates. *)
        exception HitStateLimit
        fun runExact () =
          let
            val colRem = Array.tabulate (c, fn j => Vector.sub (colSums, j))
            val sufColRem = Array.array (c + 1, 0)
            val stateCount = ref 0
            val pAcc = ref 0.0
            fun updateSuffix () =
              let
                fun loop j =
                  if j < 0 then ()
                  else (Array.update (sufColRem, j, Array.sub (sufColRem, j + 1) + Array.sub (colRem, j)); loop (j - 1))
              in
                Array.update (sufColRem, c, 0);
                loop (c - 1)
              end
            fun dfs (i, j, rowRem, logDen) =
              if i = r - 1 then
                (* Last row is uniquely determined by colRem. *)
                let
                  fun lastDen (jj, ld) =
                    if jj >= c then ld
                    else lastDen (jj + 1, ld + lf (Array.sub (colRem, jj)))
                  val ld = lastDen (0, logDen)
                  val cCount = !stateCount + 1
                  val () = stateCount := cCount
                  val () = if cCount > maxStates then raise HitStateLimit else ()
                  val lp = logConst - ld
                in
                  if lp <= cutoffLogP then pAcc := !pAcc + Math.exp lp else ()
                end
              else if j = c - 1 then
                let
                  val v = rowRem
                  val cj = Array.sub (colRem, j)
                in
                  if v <= cj then (
                    Array.update (colRem, j, cj - v);
                    dfs (i + 1, 0, Vector.sub (rowSums, i + 1), logDen + lf v);
                    Array.update (colRem, j, cj)
                  ) else ()
                end
              else
                let
                  val () = if j = 0 then updateSuffix () else ()
                  val cj = Array.sub (colRem, j)
                  val sufAfter = Array.sub (sufColRem, j + 1)
                  val lo = Int.max (0, rowRem - sufAfter)
                  val hi = Int.min (rowRem, cj)
                  fun loopV v =
                    if v > hi then ()
                    else (
                      Array.update (colRem, j, cj - v);
                      dfs (i, j + 1, rowRem - v, logDen + lf v);
                      Array.update (colRem, j, cj);
                      loopV (v + 1)
                    )
                in
                  loopV lo
                end
          in
            dfs (0, 0, Vector.sub (rowSums, 0), 0.0);
            clampProb (!pAcc)
          end
        fun runMonteCarlo () =
          let
            val nSim = Int.min (10000, maxStates)
            fun tableLogP t =
              let
                fun sc (i, acc) =
                  if i >= r then acc
                  else
                    let
                      val row = Vector.sub (t, i)
                      fun sr (j, a) = if j >= c then a else sr (j + 1, a + lf (Vector.sub (row, j)))
                    in
                      sc (i + 1, sr (0, acc))
                    end
              in
                logConst - sc (0, 0.0)
              end
            fun simLoop (b, leCount, g) =
              if b >= nSim then leCount
              else
                let
                  val (simTbl, g') = patefieldStep (rowSums, colSums, total, lf, g)
                  val lp = tableLogP simTbl
                  val le' = if lp <= cutoffLogP then leCount + 1 else leCount
                in
                  simLoop (b + 1, le', g')
                end
            val leCount = simLoop (0, 0, Random.fromSeed seed)
          in
            Real.fromInt (leCount + 1) / Real.fromInt (nSim + 1)
          end
      in
        if lbStates > maxStatesInf then
          if exactOnly then
            StatsError.fail (StatsError.LimitExceeded,
              "fisherExactRxC: exact table count exceeds maxExactStates (" ^ Int.toString maxStates ^ ")")
          else
            {
              method = "Fisher's Exact Test for Count Data with simulated p-value",
              statistic = Real.posInf,
              df = NONE,
              pValue = runMonteCarlo (),
              ci = NONE,
              estimate = NONE,
              nullValue = 1.0,
              alternative = TwoSided
            }
        else
          let
            val pExactOpt = (SOME (runExact ())) handle HitStateLimit => NONE
          in
            case pExactOpt of
              SOME pVal =>
                {
                  method = "Fisher's Exact Test for Count Data",
                  statistic = Real.posInf,
                  df = NONE,
                  pValue = pVal,
                  ci = NONE,
                  estimate = NONE,
                  nullValue = 1.0,
                  alternative = TwoSided
                }
            | NONE =>
                if exactOnly then
                  StatsError.fail (StatsError.LimitExceeded,
                    "fisherExactRxC: exact table count exceeded maxExactStates (" ^ Int.toString maxStates ^ ")")
                else
                  {
                    method = "Fisher's Exact Test for Count Data with simulated p-value",
                    statistic = Real.posInf,
                    df = NONE,
                    pValue = runMonteCarlo (),
                    ci = NONE,
                    estimate = NONE,
                    nullValue = 1.0,
                    alternative = TwoSided
                  }
          end
      end)

  fun fisherExactRxC {seed} tbl =
    fisherExactRxCWithLimits lim {exactOnly = false, seed = seed} tbl

  fun mcnemarTest {correct} ((a, b), (c, d)) =
    translateBoundary (fn () =>
      let
        val () =
          if a < 0 orelse b < 0 orelse c < 0 orelse d < 0 then
            StatsError.fail (StatsError.InvalidInput, "mcnemarTest: cell counts must be >= 0")
          else ()
        val denom = b + c
        val () =
          if denom <= 0 then
            StatsError.fail (StatsError.InvalidInput, "mcnemarTest: discordant pairs (b + c) must be > 0")
          else ()
        val diff = Real.abs (Real.fromInt (b - c))
        val adj = if correct then Real.max (0.0, diff - 1.0) else diff
        val stat = (adj * adj) / Real.fromInt denom
        val pVal = Dist.sf (Dist.ChiSquare {df = 1.0}) stat
      in
        {
          method = "McNemar's Chi-squared test" ^ (if correct then " with continuity correction" else ""),
          statistic = stat,
          df = SOME 1.0,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 1.0,
          alternative = TwoSided
        }
      end)

  fun cochranMantelHaenszel {correct, confLevel, alternative} strata =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val k = Vector.length strata
        val () = if k = 0 then StatsError.fail (StatsError.EmptyData, "cochranMantelHaenszel: strata must not be empty") else ()
        fun accum (i, sumNum, sumVar, sumR, sumS) =
          if i >= k then (sumNum, sumVar, sumR, sumS)
          else
            let
              val ((a, b), (c, d)) = Vector.sub (strata, i)
              val () = if a < 0 orelse b < 0 orelse c < 0 orelse d < 0 then
                StatsError.fail (StatsError.InvalidInput, "cochranMantelHaenszel: negative count")
              else ()
              val n = a + b + c + d
            in
              if n = 0 then accum (i + 1, sumNum, sumVar, sumR, sumS)
              else
                let
                  val fa = Real.fromInt a
                  val fb = Real.fromInt b
                  val fc = Real.fromInt c
                  val fd = Real.fromInt d
                  val fnk = Real.fromInt n
                  val r1 = fa + fb
                  val r2 = fc + fd
                  val c1 = fa + fc
                  val c2 = fb + fd
                  val expA = r1 * c1 / fnk
                  val varA = if n > 1 then (r1 * r2 * c1 * c2) / (fnk * fnk * (fnk - 1.0)) else 0.0
                  val rVal = fa * fd / fnk
                  val sVal = fb * fc / fnk
                in
                  accum (i + 1, sumNum + (fa - expA), sumVar + varA, sumR + rVal, sumS + sVal)
                end
            end
        val (num, varSum, sumR, sumS) = accum (0, 0.0, 0.0, 0.0, 0.0)
        val () = if varSum <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "cochranMantelHaenszel: total variance is zero")
        else ()
        val yates = if correct then Real.min (0.5, Real.abs num) else 0.0
        val adjNum = if num > 0.0 then num - yates else if num < 0.0 then num + yates else 0.0
        val stat = (adjNum * adjNum) / varSum
        val zSigned = adjNum / Math.sqrt varSum
        val pVal =
          case alternative of
            TwoSided => Dist.sf (Dist.ChiSquare {df = 1.0}) stat
          | Less => normalPValue (Less, zSigned)
          | Greater => normalPValue (Greater, zSigned)
        val orEst = if sumS <= 0.0 then Real.posInf else sumR / sumS
        (* Robins-Breslow-Greenland variance of log(OR_MH). *)
        val ciOpt =
          if sumR <= 0.0 orelse sumS <= 0.0 then NONE
          else
            let
              fun rbgLoop (i, sP, sQ, sPR, sPS, sQR, sQS) =
                if i >= k then (sP, sQ, sPR, sPS, sQR, sQS)
                else
                  let
                    val ((a, b), (c, d)) = Vector.sub (strata, i)
                    val n = a + b + c + d
                  in
                    if n = 0 then rbgLoop (i + 1, sP, sQ, sPR, sPS, sQR, sQS)
                    else
                      let
                        val fnk = Real.fromInt n
                        val p = Real.fromInt (a + d) / fnk
                        val q = Real.fromInt (b + c) / fnk
                        val r = Real.fromInt a * Real.fromInt d / fnk
                        val s = Real.fromInt b * Real.fromInt c / fnk
                      in
                        rbgLoop (i + 1, sP + p, sQ + q, sPR + p * r, sPS + p * s, sQR + q * r, sQS + q * s)
                      end
                  end
              val (_, _, sPR, sPS, sQR, sQS) = rbgLoop (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
              val varLogOr =
                sPR / (2.0 * sumR * sumR)
                + (sPS + sQR) / (2.0 * sumR * sumS)
                + sQS / (2.0 * sumS * sumS)
              val seLogOr = Math.sqrt (Real.max (0.0, varLogOr))
              val (lLo, lHi) = normalCi (alternative, confLevel, Math.ln orEst, seLogOr)
            in
              SOME (if Real.== (lLo, Real.negInf) then 0.0 else Math.exp lLo,
                    if Real.== (lHi, Real.posInf) then Real.posInf else Math.exp lHi)
            end
      in
        {
          method = "Mantel-Haenszel chi-squared test" ^ (if correct then " with continuity correction" else ""),
          statistic = stat,
          df = SOME 1.0,
          pValue = pVal,
          ci = ciOpt,
          estimate = SOME orEst,
          nullValue = 1.0,
          alternative = alternative
        }
      end)

  (* ---- Normality & Goodness-of-Fit Tests ---- *)

  fun shapiroWilk xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("shapiroWilk", xs)
        val n = Vector.length xs
        val () =
          if n < 3 then StatsError.fail (StatsError.InsufficientData, "shapiroWilk requires at least 3 observations")
          else if n > 5000 then StatsError.fail (StatsError.LimitExceeded, "shapiroWilk requires n <= 5000")
          else ()
        val s = sortReals xs
        val rng = Vector.sub (s, n - 1) - Vector.sub (s, 0)
        val () = if rng <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "shapiroWilk: all x values are identical")
        else ()
        val xMid = Vector.sub (s, 0)
        val shifted = Vector.tabulate (n, fn i => (Vector.sub (s, i) - xMid) / rng)
        val (_, ssx, _) = meanAndVar shifted
        val fnr = Real.fromInt n
        val a = Array.array (n, 0.0)
        fun polyEval (cs, x) = List.foldr (fn (c, acc) => c + x * acc) 0.0 cs
        val () =
          if n = 3 then
            let val v = 1.0 / sqrtTwo
            in
              Array.update (a, 2, v);
              Array.update (a, 1, 0.0);
              Array.update (a, 0, ~v)
            end
          else
            let
              val m = Vector.tabulate (n, fn i =>
                Dist.quantile stdNormal ((Real.fromInt (i + 1) - 0.375) / (fnr + 0.25)))
              val ssqM = Vector.foldl (fn (v, acc) => acc + v * v) 0.0 m
              val rsq = Math.sqrt ssqM
              val u = 1.0 / Math.sqrt fnr
              val mn1 = Vector.sub (m, n - 1)
              val an1 = polyEval ([mn1 / rsq, 0.221157, ~0.147981, ~2.071190, 4.434685, ~2.706056], u)
              val () = (Array.update (a, n - 1, an1); Array.update (a, 0, ~an1))
            in
              if n <= 5 then
                let
                  val phi = (ssqM - 2.0 * mn1 * mn1) / (1.0 - 2.0 * an1 * an1)
                  val sphi = Math.sqrt phi
                  fun fill i =
                    if i >= n - 1 then ()
                    else (Array.update (a, i, Vector.sub (m, i) / sphi); fill (i + 1))
                in
                  fill 1
                end
              else
                let
                  val mn2 = Vector.sub (m, n - 2)
                  val an2 = polyEval ([mn2 / rsq, 0.042981, ~0.293762, ~1.752461, 5.682633, ~3.582633], u)
                  val phi = (ssqM - 2.0 * mn1 * mn1 - 2.0 * mn2 * mn2) / (1.0 - 2.0 * an1 * an1 - 2.0 * an2 * an2)
                  val sphi = Math.sqrt phi
                  fun fill i =
                    if i >= n - 2 then ()
                    else (Array.update (a, i, Vector.sub (m, i) / sphi); fill (i + 1))
                in
                  Array.update (a, n - 2, an2);
                  Array.update (a, 1, ~an2);
                  fill 2
                end
            end
        val sumAX =
          let
            fun loop (i, acc) =
              if i >= n then acc
              else loop (i + 1, acc + Array.sub (a, i) * Vector.sub (shifted, i))
          in
            loop (0, 0.0)
          end
        val w = Real.max (0.0, Real.min (1.0, (sumAX * sumAX) / ssx))
        val pVal =
          if n = 3 then
            let
              val p = 1.0 - (6.0 / Math.pi) * Math.acos (Math.sqrt (Real.max (0.75, w)))
            in
              clampProb p
            end
          else if n <= 11 then
            let
              val gamma = 0.459 * fnr - 2.273
              val w1 = 1.0 - w
            in
              if w1 <= 0.0 then 1.0
              else
                let
                  val l1w = Math.ln w1
                in
                  if l1w >= gamma then 0.0
                  else
                    let
                      val y = ~(Math.ln (gamma - l1w))
                      val mu = polyEval ([0.5440, ~0.39978, 0.025054, ~0.0006714], fnr)
                      val sd = Math.exp (polyEval ([1.3822, ~0.77857, 0.062767, ~0.0020322], fnr))
                      val z = (y - mu) / sd
                    in
                      Dist.sf stdNormal z
                    end
                end
            end
          else
            let
              val w1 = 1.0 - w
            in
              if w1 <= 0.0 then 1.0
              else
                let
                  val lnn = Math.ln fnr
                  val y = Math.ln w1
                  val mu = polyEval ([~1.5861, ~0.31082, ~0.083751, 0.0038915], lnn)
                  val sd = Math.exp (polyEval ([~0.4803, ~0.082676, 0.0030302], lnn))
                  val z = (y - mu) / sd
                in
                  Dist.sf stdNormal z
                end
            end
      in
        {
          method = "Shapiro-Wilk normality test",
          statistic = w,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 1.0,
          alternative = Less
        }
      end)

  fun andersonDarling xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("andersonDarling", xs)
        val n = Vector.length xs
        val () = if n < 4 then
          StatsError.fail (StatsError.InsufficientData, "andersonDarling requires at least 4 observations")
        else ()
        val (m, _, v) = meanAndVar xs
        val () = if v <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "andersonDarling: zero variance")
        else ()
        val sd = Math.sqrt v
        val s = sortReals xs
        val z = Vector.tabulate (n, fn i => (Vector.sub (s, i) - m) / sd)
        val sumTerm =
          let
            fun loop (i, acc) =
              if i >= n then acc
              else
                let
                  val logF = Special.logNdtr (Vector.sub (z, i))
                  val log1mF = Special.logNdtr (~(Vector.sub (z, n - 1 - i)))
                in
                  loop (i + 1, acc + Real.fromInt (2 * i + 1) * (logF + log1mF))
                end
          in
            loop (0, 0.0)
          end
        val fnr = Real.fromInt n
        val a2 = Real.max (0.0, ~fnr - sumTerm / fnr)
        val a2Star = a2 * (1.0 + 0.75 / fnr + 2.25 / (fnr * fnr))
        val pVal =
          if a2Star >= 0.6 then
            clampProb (Math.exp (1.2937 - 5.709 * a2Star + 0.0186 * a2Star * a2Star))
          else if a2Star > 0.34 then
            clampProb (Math.exp (0.9177 - 4.279 * a2Star - 1.38 * a2Star * a2Star))
          else if a2Star > 0.2 then
            clampProb (1.0 - Math.exp (~8.318 + 42.796 * a2Star - 59.938 * a2Star * a2Star))
          else
            clampProb (1.0 - Math.exp (~13.436 + 101.14 * a2Star - 223.73 * a2Star * a2Star))
      in
        {
          method = "Anderson-Darling normality test",
          statistic = a2,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  fun sampleMomentsSkewKurt (xs : real vector) : real * real * real =
    let
      val n = Vector.length xs
      val fnr = Real.fromInt n
      val (m, _, _) = meanAndVar xs
      fun loop (i, m2, m3, m4) =
        if i >= n then (m2 / fnr, m3 / fnr, m4 / fnr)
        else
          let
            val d = Vector.sub (xs, i) - m
            val d2 = d * d
          in
            loop (i + 1, m2 + d2, m3 + d2 * d, m4 + d2 * d2)
          end
      val (m2, m3, m4) = loop (0, 0.0, 0.0, 0.0)
      val () = if m2 <= 0.0 then
        StatsError.fail (StatsError.InvalidInput, "zero variance in sample")
      else ()
      val skew = m3 / Math.pow (m2, 1.5)
      val kurt = m4 / (m2 * m2)
    in
      (m2, skew, kurt)
    end

  fun jarqueBera xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("jarqueBera", xs)
        val n = Vector.length xs
        val () = if n < 3 then StatsError.fail (StatsError.InsufficientData, "jarqueBera requires >= 3 observations") else ()
        val (_, skew, kurt) = sampleMomentsSkewKurt xs
        val exKurt = kurt - 3.0
        val jb = (Real.fromInt n / 6.0) * (skew * skew + 0.25 * exKurt * exKurt)
        val pVal = Dist.sf (Dist.ChiSquare {df = 2.0}) jb
      in
        {
          method = "Jarque-Bera normality test",
          statistic = jb,
          df = SOME 2.0,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  fun dagostinoPearson xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("dagostinoPearson", xs)
        val n = Vector.length xs
        val () = if n < 8 then StatsError.fail (StatsError.InsufficientData, "dagostinoPearson requires >= 8 observations") else ()
        val fnr = Real.fromInt n
        val (_, b1, b2) = sampleMomentsSkewKurt xs
        (* D'Agostino (1970) skewness normal approximation Z1 *)
        val y = b1 * Math.sqrt (((fnr + 1.0) * (fnr + 3.0)) / (6.0 * (fnr - 2.0)))
        val beta2 = (3.0 * (fnr * fnr + 27.0 * fnr - 70.0) * (fnr + 1.0) * (fnr + 3.0))
                  / ((fnr - 2.0) * (fnr + 5.0) * (fnr + 7.0) * (fnr + 9.0))
        val w2 = ~1.0 + Math.sqrt (2.0 * (beta2 - 1.0))
        val delta = 1.0 / Math.sqrt (0.5 * Math.ln w2)
        val alpha = Math.sqrt (2.0 / (w2 - 1.0))
        val ya = y / alpha
        val z1 = delta * Math.ln (ya + Math.sqrt (ya * ya + 1.0))
        (* Anscombe & Glynn (1983) kurtosis normal approximation Z2 *)
        val eB2 = 3.0 * (fnr - 1.0) / (fnr + 1.0)
        val varB2 = (24.0 * fnr * (fnr - 2.0) * (fnr - 3.0)) / ((fnr + 1.0) * (fnr + 1.0) * (fnr + 3.0) * (fnr + 5.0))
        val x = (b2 - eB2) / Math.sqrt varB2
        val sqBeta1 =
          (6.0 * (fnr * fnr - 5.0 * fnr + 2.0) / ((fnr + 7.0) * (fnr + 9.0)))
          * Math.sqrt ((6.0 * (fnr + 3.0) * (fnr + 5.0)) / (fnr * (fnr - 2.0) * (fnr - 3.0)))
        val a = 6.0 + (8.0 / sqBeta1) * (2.0 / sqBeta1 + Math.sqrt (1.0 + 4.0 / (sqBeta1 * sqBeta1)))
        val term1 = 1.0 - 2.0 / (9.0 * a)
        val denom = 1.0 + x * Math.sqrt (2.0 / (a - 4.0))
        val term2 =
          if Real.abs denom < 1.0e~300 then
            if denom >= 0.0 then Real.posInf else Real.negInf
          else
            let val q = (1.0 - 2.0 / a) / denom
            in
              if q >= 0.0 then Math.pow (q, 1.0 / 3.0)
              else ~(Math.pow (~q, 1.0 / 3.0))
            end
        val z2 = (term1 - term2) / Math.sqrt (2.0 / (9.0 * a))
        val k2 = z1 * z1 + z2 * z2
        val pVal = Math.exp (~0.5 * k2)
      in
        {
          method = "D'Agostino-Pearson K^2 normality test",
          statistic = k2,
          df = SOME 2.0,
          pValue = clampProb pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  fun lilliefors xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("lilliefors", xs)
        val n = Vector.length xs
        val () = if n < 5 then StatsError.fail (StatsError.InsufficientData, "lilliefors requires >= 5 observations") else ()
        val (m, _, v) = meanAndVar xs
        val () = if v <= 0.0 then StatsError.fail (StatsError.InvalidInput, "lilliefors: zero variance") else ()
        val sd = Math.sqrt v
        val s = sortReals xs
        val fnr = Real.fromInt n
        fun maxDiff (i, best) =
          if i >= n then best
          else
            let
              val fi = Dist.cdf stdNormal ((Vector.sub (s, i) - m) / sd)
              val dp = Real.fromInt (i + 1) / fnr - fi
              val dm = fi - Real.fromInt i / fnr
            in
              maxDiff (i + 1, Real.max (best, Real.max (dp, dm)))
            end
        val dStat = maxDiff (0, 0.0)
        (* Dallal-Wilkinson (1986) / R nortest::lillie.test approximation *)
        val nEff = if n > 100 then 100.0 else fnr
        val dEff = if n > 100 then dStat * Math.pow (fnr / 100.0, 0.49) else dStat
        val z = dEff * (Math.sqrt nEff - 0.01 + 0.85 / Math.sqrt nEff)
        val pVal =
          if z <= 0.302 then 1.0
          else if z <= 0.500 then
            2.76773 - 19.828315 * z + 80.709644 * z * z - 138.55152 * z * z * z + 81.218052 * z * z * z * z
          else if z <= 0.900 then
            ~4.901232 + 40.662806 * z - 97.490286 * z * z + 94.029866 * z * z * z - 32.355711 * z * z * z * z
          else
            Math.exp (~(7.01256 * dEff * dEff * (nEff + 2.78019))
                      + 2.99587 * dEff * Math.sqrt (nEff + 2.78019)
                      - 0.122119 + 0.974598 / Math.sqrt nEff + 1.67997 / nEff)
      in
        {
          method = "Lilliefors (Kolmogorov-Smirnov) normality test",
          statistic = dStat,
          df = NONE,
          pValue = clampProb pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  (* ---- Kolmogorov-Smirnov 1-sample (Marsaglia-Tsang-Wang) & 2-sample (Kim-Jennrich) ---- *)

  fun matMulScaled (a : RealArray.array, b : RealArray.array, c : RealArray.array, m : int) : unit =
    let
      fun loopI i =
        if i >= m then ()
        else
          let
            val rowOff = i * m
            fun loopJ j =
              if j >= m then ()
              else
                let
                  fun loopK (k, acc) =
                    if k >= m then acc
                    else loopK (k + 1, acc + RealArray.sub (a, rowOff + k) * RealArray.sub (b, k * m + j))
                in
                  RealArray.update (c, rowOff + j, loopK (0, 0.0));
                  loopJ (j + 1)
                end
          in
            loopJ 0;
            loopI (i + 1)
          end
    in
      loopI 0
    end

  fun ks1AsymptoticTwoSided (n : int, d : real) : real =
    let
      val z = d * Math.sqrt (Real.fromInt n)
    in
      if z <= 0.0 then 1.0
      else if z >= 4.5 then 0.0
      else
        let
          val x = ~2.0 * z * z
          fun loop (k, sgn, acc) =
            if k > 200 then acc
            else
              let
                val fk = Real.fromInt k
                val term = sgn * Math.exp (x * fk * fk)
                val acc' = acc + term
              in
                if Real.abs term <= 1.0e~15 * (Real.abs acc' + 1.0e~300) then acc'
                else loop (k + 1, ~sgn, acc')
              end
        in
          clampProb (2.0 * loop (1, 1.0, 0.0))
        end
    end

  (* Marsaglia-Tsang-Wang (2003) exact K(n, d) = P(D_n < d), returning 1 - K(n, d). *)
  fun ks1ExactTwoSided (n : int, d : real) : real =
    let
      val fnr = Real.fromInt n
      val s = fnr * d * d
    in
      if d <= 0.0 then 1.0
      else if d >= 1.0 then 0.0
      else if n > 140 andalso s > 7.546 then ks1AsymptoticTwoSided (n, d)
      else if n > 2000 then ks1AsymptoticTwoSided (n, d)
      else
        let
          val k = Real.floor (fnr * d) + 1
          val h = Real.fromInt k - fnr * d
          val m = 2 * k - 1
        in
          if m > 350 then ks1AsymptoticTwoSided (n, d)
          else
            let
              val H = RealArray.array (m * m, 0.0)
              val Q = RealArray.array (m * m, 0.0)
              val tmp = RealArray.array (m * m, 0.0)
              val () =
                let
                  fun fillI i =
                    if i >= m then ()
                    else
                      let fun fillJ j =
                        if j >= m then ()
                        else
                          let val diff = i - j + 1
                          in
                            if diff >= 0 then RealArray.update (H, i * m + j, 1.0) else ();
                            fillJ (j + 1)
                          end
                      in fillJ 0; fillI (i + 1) end
                in
                  fillI 0
                end
              val () =
                let
                  fun subPow (i, hp) =
                    if i >= m then ()
                    else
                      let val hp' = hp * h
                      in
                        RealArray.update (H, i * m, RealArray.sub (H, i * m) - hp');
                        RealArray.update (H, (m - 1) * m + (m - 1 - i),
                          RealArray.sub (H, (m - 1) * m + (m - 1 - i)) - hp');
                        subPow (i + 1, hp')
                      end
                in
                  subPow (0, 1.0)
                end
              val () =
                if 2.0 * h - 1.0 > 0.0 then
                  RealArray.update (H, (m - 1) * m,
                    RealArray.sub (H, (m - 1) * m) + Math.pow (2.0 * h - 1.0, Real.fromInt m))
                else ()
              val () =
                let
                  fun divFactI i =
                    if i >= m then ()
                    else
                      let fun divFactJ j =
                        if j >= m then ()
                        else
                          let val diff = i - j + 1
                          in
                            if diff > 1 then
                              let
                                val cur = RealArray.sub (H, i * m + j)
                                fun dLoop (t, v) = if t > diff then v else dLoop (t + 1, v / Real.fromInt t)
                              in
                                RealArray.update (H, i * m + j, dLoop (2, cur))
                              end
                            else ();
                            divFactJ (j + 1)
                          end
                      in divFactJ 0; divFactI (i + 1) end
                in
                  divFactI 0
                end
              (* Matrix power H^n with power-of-10^140 scaling matching Marsaglia-Tsang-Wang. *)
              val () =
                let
                  fun initQ i =
                    if i >= m then ()
                    else (RealArray.update (Q, i * m + i, 1.0); initQ (i + 1))
                in
                  initQ 0
                end
              fun maybeScale (mat, eMat) =
                let
                  val midVal = RealArray.sub (mat, (k - 1) * m + (k - 1))
                in
                  if midVal > 1.0e140 then
                    let
                      val len = m * m
                      fun scaleLoop idx =
                        if idx >= len then ()
                        else (RealArray.update (mat, idx, RealArray.sub (mat, idx) * 1.0e~140); scaleLoop (idx + 1))
                    in
                      scaleLoop 0;
                      eMat + 140
                    end
                  else if midVal > 0.0 andalso midVal < 1.0e~140 then
                    let
                      val len = m * m
                      fun scaleLoop idx =
                        if idx >= len then ()
                        else (RealArray.update (mat, idx, RealArray.sub (mat, idx) * 1.0e140); scaleLoop (idx + 1))
                    in
                      scaleLoop 0;
                      eMat - 140
                    end
                  else eMat
                end
              fun copyArr (src, dst) =
                let val len = m * m
                    fun lp idx = if idx >= len then () else (RealArray.update (dst, idx, RealArray.sub (src, idx)); lp (idx + 1))
                in lp 0 end
              fun matPow (p, eH, eQ) =
                if p = 0 then eQ
                else
                  let
                    val eQ' =
                      if p mod 2 = 1 then (
                        matMulScaled (Q, H, tmp, m);
                        copyArr (tmp, Q);
                        maybeScale (Q, eQ + eH)
                      ) else eQ
                    val pNext = p div 2
                  in
                    if pNext = 0 then eQ'
                    else (
                      matMulScaled (H, H, tmp, m);
                      copyArr (tmp, H);
                      matPow (pNext, maybeScale (H, 2 * eH), eQ')
                    )
                  end
              val eQ = matPow (n, 0, 0)
              (* Multiply Q_{k-1, k-1} by n! / n^n * 10^eQ. *)
              val s0 = RealArray.sub (Q, (k - 1) * m + (k - 1))
              fun mulFact (i, v, e) =
                if i > n then (v, e)
                else
                  let
                    val v' = v * (Real.fromInt i / fnr)
                  in
                    if v' < 1.0e~140 then mulFact (i + 1, v' * 1.0e140, e - 140)
                    else mulFact (i + 1, v', e)
                  end
              val (sFinal, eFinal) = mulFact (1, s0, eQ)
              val cdfVal = sFinal * Math.pow (10.0, Real.fromInt eFinal)
            in
              clampProb (1.0 - cdfVal)
            end
        end
    end

  fun ks1ExactOneSided (n : int, d : real) : real =
    if d <= 0.0 then 1.0
    else if d >= 1.0 then 0.0
    else if n > 500 then clampProb (Math.exp (~2.0 * Real.fromInt n * d * d))
    else
      let
        val fnr = Real.fromInt n
        val jMax = Real.floor (fnr * (1.0 - d))
        fun term j =
          let
            val fj = Real.fromInt j
            val a = 1.0 - d - fj / fnr
            val b = d + fj / fnr
          in
            if a <= 0.0 orelse b <= 0.0 then 0.0
            else
              let
                val lbc = Special.lgamma (fnr + 1.0) - Special.lgamma (fj + 1.0) - Special.lgamma (fnr - fj + 1.0)
                val lp = lbc + (fnr - fj) * Math.ln a + (fj - 1.0) * Math.ln b
              in
                Math.exp lp
              end
          end
        fun sumLoop (j, acc) = if j > jMax then acc else sumLoop (j + 1, acc + term j)
      in
        clampProb (d * sumLoop (0, 0.0))
      end

  fun ksTest1Sample {cdf, alternative} xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("ksTest1Sample", xs)
        val n = Vector.length xs
        val s = sortReals xs
        val fnr = Real.fromInt n
        fun scan (i, dp, dm) =
          if i >= n then (dp, dm)
          else
            let
              val fi = cdf (Vector.sub (s, i))
              val () =
                if not (Real.isFinite fi) orelse fi < 0.0 orelse fi > 1.0 then
                  StatsError.fail (StatsError.InvalidInput, "ksTest1Sample: cdf returned invalid probability")
                else ()
              val dp' = Real.max (dp, Real.fromInt (i + 1) / fnr - fi)
              val dm' = Real.max (dm, fi - Real.fromInt i / fnr)
            in
              scan (i + 1, dp', dm')
            end
        val (dPlus, dMinus) = scan (0, 0.0, 0.0)
        val (stat, pVal) =
          case alternative of
            TwoSided => let val d = Real.max (dPlus, dMinus) in (d, ks1ExactTwoSided (n, d)) end
          | Greater => (dPlus, ks1ExactOneSided (n, dPlus))
          | Less => (dMinus, ks1ExactOneSided (n, dMinus))
      in
        {
          method = "Exact one-sample Kolmogorov-Smirnov test",
          statistic = stat,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = alternative
        }
      end)

  fun ksTest2Sample {alternative, exact} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("ksTest2Sample.xs", xs)
        val () = checkNonEmptyFinite ("ksTest2Sample.ys", ys)
        val nx = Vector.length xs
        val ny = Vector.length ys
        val sx = sortReals xs
        val sy = sortReals ys
        val fnx = Real.fromInt nx
        val fny = Real.fromInt ny
        (* Compute exact D+ and D- over merged sorted grid. *)
        fun walk (ix, iy, dp, dm, hasTies) =
          if ix >= nx andalso iy >= ny then (dp, dm, hasTies)
          else
            let
              val vx = if ix < nx then Vector.sub (sx, ix) else Real.posInf
              val vy = if iy < ny then Vector.sub (sy, iy) else Real.posInf
              val v = Real.min (vx, vy)
              fun advX i = if i < nx andalso Real.== (Vector.sub (sx, i), v) then advX (i + 1) else i
              fun advY j = if j < ny andalso Real.== (Vector.sub (sy, j), v) then advY (j + 1) else j
              val ix' = advX ix
              val iy' = advY iy
              val tiesHere = (ix' - ix + iy' - iy) > 1
              val fx = Real.fromInt ix' / fnx
              val fy = Real.fromInt iy' / fny
            in
              walk (ix', iy', Real.max (dp, fx - fy), Real.max (dm, fy - fx), hasTies orelse tiesHere)
            end
        val (dPlus, dMinus, hasTies) = walk (0, 0, 0.0, 0.0, false)
        val dStat =
          case alternative of
            TwoSided => Real.max (dPlus, dMinus)
          | Greater => dPlus
          | Less => dMinus
        val useExact =
          if hasTies then false
          else
            let
              val statesInf = IntInf.* (IntInf.fromInt (nx + 1), IntInf.fromInt (ny + 1))
            in
              case exact of
                SOME b => b andalso statesInf <= IntInf.fromInt (#maxExactStates lim)
              | NONE => IntInf.* (IntInf.fromInt nx, IntInf.fromInt ny) <= IntInf.fromInt 10000
            end
        val pVal =
          if useExact then
            (* Kim-Jennrich normalized probability DP V(i, j) = U(i, j) / C(i+j, i). *)
            let
              val prev = Array.array (ny + 1, 0.0)
              val curr = Array.array (ny + 1, 0.0)
              val eps = 1.0e~12
              fun ok (i, j) =
                let val diff = Real.fromInt i / fnx - Real.fromInt j / fny
                in
                  case alternative of
                    TwoSided => Real.abs diff < dStat - eps
                  | Greater => diff < dStat - eps
                  | Less => ~diff < dStat - eps
                end
              fun initJ j =
                if j > ny then ()
                else (Array.update (prev, j, if ok (0, j) then 1.0 else 0.0); initJ (j + 1))
              val () = initJ 0
              fun rowLoop i =
                if i > nx then ()
                else
                  let
                    val () = Array.update (curr, 0, if ok (i, 0) then Array.sub (prev, 0) else 0.0)
                    fun colLoop j =
                      if j > ny then ()
                      else
                        let
                          val v =
                            if not (ok (i, j)) then 0.0
                            else
                              let val tot = Real.fromInt (i + j)
                              in (Real.fromInt i / tot) * Array.sub (prev, j)
                                 + (Real.fromInt j / tot) * Array.sub (curr, j - 1)
                              end
                        in
                          Array.update (curr, j, v);
                          colLoop (j + 1)
                        end
                    val () = colLoop 1
                    fun copyRow j = if j > ny then () else (Array.update (prev, j, Array.sub (curr, j)); copyRow (j + 1))
                    val () = copyRow 0
                  in
                    rowLoop (i + 1)
                  end
              val () = rowLoop 1
            in
              clampProb (1.0 - Array.sub (prev, ny))
            end
          else
            let
              val nEff = (fnx * fny) / (fnx + fny)
              val z = dStat * Math.sqrt nEff
            in
              case alternative of
                TwoSided =>
                  if z <= 0.0 then 1.0
                  else if z >= 4.5 then 0.0
                  else
                    let
                      val x = ~2.0 * z * z
                      fun lp (k, sgn, acc) =
                        if k > 200 then acc
                        else
                          let
                            val fk = Real.fromInt k
                            val t = sgn * Math.exp (x * fk * fk)
                            val acc' = acc + t
                          in
                            if Real.abs t <= 1.0e~15 * (Real.abs acc' + 1.0e~300) then acc'
                            else lp (k + 1, ~sgn, acc')
                          end
                    in
                      clampProb (2.0 * lp (1, 1.0, 0.0))
                    end
              | _ => clampProb (Math.exp (~2.0 * z * z))
            end
      in
        {
          method = (if useExact then "Exact two-sample" else "Asymptotic two-sample") ^ " Kolmogorov-Smirnov test",
          statistic = dStat,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = alternative
        }
      end)

  fun cramerVonMises {cdf} xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("cramerVonMises", xs)
        val n = Vector.length xs
        val s = sortReals xs
        val fnr = Real.fromInt n
        fun sumSq (i, acc) =
          if i >= n then acc
          else
            let
              val ui = cdf (Vector.sub (s, i))
              val () = if not (Real.isFinite ui) orelse ui < 0.0 orelse ui > 1.0 then
                StatsError.fail (StatsError.InvalidInput, "cramerVonMises: cdf returned invalid probability")
              else ()
              val d = ui - (2.0 * Real.fromInt i + 1.0) / (2.0 * fnr)
            in
              sumSq (i + 1, acc + d * d)
            end
        val tStat = 1.0 / (12.0 * fnr) + sumSq (0, 0.0)
        (* Csorgo & Faraway (1996) / Anderson-Darling (1952) exact asymptotic series for P(omega^2 > x). *)
        val pVal =
          if tStat <= 0.0 then 1.0
          else if tStat > 12.0 then 0.0
          else
            let
              fun cdfSeriesPos (k, acc) =
                if k > 80 then acc
                else
                  let
                    val fk = Real.fromInt k
                    val a = 4.0 * fk + 1.0
                    val w = (a * a) / (16.0 * tStat)
                  in
                    if w > 700.0 then acc
                    else
                      let
                        val binomHalf = Math.exp (Special.lgamma (fk + 0.5) - Special.lgamma (fk + 1.0) - 0.5 * Math.ln Math.pi)
                        val ke = Special.besselKe (0.25, w)
                        val tm = binomHalf * Math.sqrt a * Math.exp (~2.0 * w) * ke
                        val acc' = acc + tm
                      in
                        if Real.abs tm <= 1.0e~15 * (Real.abs acc' + 1.0e~300) then acc'
                        else cdfSeriesPos (k + 1, acc')
                      end
                  end
              val cdfExact = clampProb (cdfSeriesPos (0, 0.0) / (Math.pi * Math.sqrt tStat))
            in
              clampProb (1.0 - cdfExact)
            end
      in
        {
          method = "Cramer-von Mises goodness-of-fit test",
          statistic = tStat,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  (* ---- Non-Parametric Tests ---- *)

  (* Johnson-Mizoguchi O((m+n) log(range)) exact k-th smallest pairwise difference x[i] - y[j],
     where sx and sy are ascending and 1 <= k <= m * n. *)
  fun kthPairwiseDiff (sx : real vector, sy : real vector, k : IntInf.int) : real =
    let
      val m = Vector.length sx
      val n = Vector.length sy
      fun countLe (t : real) : IntInf.int =
        let
          (* Since sy is ascending, as j increases, x[i] - y[j] decreases:
             x[i] - y[j] <= t for j >= j_cut(i), and as i increases, j_cut(i) increases. *)
          fun walk (i, j, acc) =
            if i >= m then acc
            else
              let
                fun adv j0 =
                  if j0 < n andalso Vector.sub (sx, i) - Vector.sub (sy, j0) > t then adv (j0 + 1)
                  else j0
                val j' = adv j
              in
                walk (i + 1, j', acc + IntInf.fromInt (n - j'))
              end
        in
          walk (0, 0, 0)
        end
      val loInit = Vector.sub (sx, 0) - Vector.sub (sy, n - 1)
      val hiInit = Vector.sub (sx, m - 1) - Vector.sub (sy, 0)
      fun bsearch (lo, hi, iter) =
        if iter >= 90 orelse hi - lo <= 1.0e~14 * Real.max (1.0, Real.max (Real.abs lo, Real.abs hi)) then
          0.5 * (lo + hi)
        else
          let
            val mid = 0.5 * (lo + hi)
          in
            if countLe mid >= k then bsearch (lo, mid, iter + 1)
            else bsearch (mid, hi, iter + 1)
          end
    in
      if loInit >= hiInit then loInit
      else bsearch (loInit, hiInit, 0)
    end

  fun mannWhitneyU {confLevel, alternative, exact, correct} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("mannWhitneyU.xs", xs)
        val () = checkNonEmptyFinite ("mannWhitneyU.ys", ys)
        val nx = Vector.length xs
        val ny = Vector.length ys
        val tot = nx + ny
        val combined = Vector.tabulate (tot, fn i => if i < nx then Vector.sub (xs, i) else Vector.sub (ys, i - nx))
        val (ranks, tieSum, tieSizes) = rankWithTies combined
        val hasTies = Vector.length tieSizes > 0
        val rX =
          let fun s (i, acc) = if i >= nx then acc else s (i + 1, acc + Vector.sub (ranks, i))
          in s (0, 0.0) end
        val fnx = Real.fromInt nx
        val fny = Real.fromInt ny
        val fnTot = Real.fromInt tot
        val u1 = rX - 0.5 * fnx * (fnx + 1.0)
        val u2 = fnx * fny - u1
        val useExact =
          if hasTies then false
          else
            case exact of
              SOME b => b andalso tot <= 60
            | NONE => tot <= 60
        (* Exact DP p(i, j, u) for tie-free Mann-Whitney U_1 in [0, i*j]. *)
        fun exactPmfs () : RealVector.vector =
          let
            val maxU = nx * ny
            val stride = maxU + 1
            (* dp[j * stride + u] for current i; i = 0 has dp[j * stride + 0] = 1.0. *)
            val prev = Array.array ((ny + 1) * stride, 0.0)
            val curr = Array.array ((ny + 1) * stride, 0.0)
            val () =
              let fun initJ j = if j > ny then () else (Array.update (prev, j * stride, 1.0); initJ (j + 1))
              in initJ 0 end
            fun loopI i =
              if i > nx then ()
              else
                let
                  val fi = Real.fromInt i
                  val () = Array.update (curr, 0, 1.0)
                  fun clearZeroU u = if u > maxU then () else (Array.update (curr, u, 0.0); clearZeroU (u + 1))
                  val () = clearZeroU 1
                  fun loopJ j =
                    if j > ny then ()
                    else
                      let
                        val fj = Real.fromInt j
                        val ij = fi + fj
                        val pX = fi / ij
                        val pY = fj / ij
                        val rowOff = j * stride
                        val curMax = i * j
                        fun loopU u =
                          if u > maxU then ()
                          else if u > curMax then (Array.update (curr, rowOff + u, 0.0); loopU (u + 1))
                          else
                            let
                              val fromX = if u >= j then Array.sub (prev, rowOff + (u - j)) else 0.0
                              val fromY = Array.sub (curr, (j - 1) * stride + u)
                            in
                              Array.update (curr, rowOff + u, pX * fromX + pY * fromY);
                              loopU (u + 1)
                            end
                      in
                        loopU 0;
                        loopJ (j + 1)
                      end
                  val () = loopJ 1
                  val totLen = (ny + 1) * stride
                  fun copyArr idx = if idx >= totLen then () else (Array.update (prev, idx, Array.sub (curr, idx)); copyArr (idx + 1))
                in
                  copyArr 0;
                  loopI (i + 1)
                end
            val () = loopI 1
            val off = ny * stride
          in
            RealVector.tabulate (stride, fn u => Array.sub (prev, off + u))
          end
        val (pVal, pmfOpt) =
          if useExact then
            let
              val pmfs = exactPmfs ()
              val uInt = Real.round u1
              fun sumLe (u, acc) = if u > uInt then acc else sumLe (u + 1, acc + RealVector.sub (pmfs, u))
              fun sumGe (u, acc) = if u >= RealVector.length pmfs then acc else sumGe (u + 1, acc + RealVector.sub (pmfs, u))
              val p =
                case alternative of
                  Less => clampProb (sumLe (0, 0.0))
                | Greater => clampProb (sumGe (uInt, 0.0))
                | TwoSided =>
                    let
                      val uMin = Int.min (uInt, nx * ny - uInt)
                      fun sumMin (u, acc) = if u > uMin then acc else sumMin (u + 1, acc + RealVector.sub (pmfs, u))
                    in
                      if uInt * 2 = nx * ny then 1.0 else clampProb (2.0 * sumMin (0, 0.0))
                    end
            in
              (p, SOME pmfs)
            end
          else
            let
              val muU = 0.5 * fnx * fny
              val varU =
                if fnTot <= 1.0 then 0.0
                else (fnx * fny / 12.0) * ((fnTot + 1.0) - tieSum / (fnTot * (fnTot - 1.0)))
              val () = if varU <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "mannWhitneyU: all values are identical")
              else ()
              val sdU = Math.sqrt varU
              val diff = u1 - muU
              val corr =
                if not correct then 0.0
                else
                  case alternative of
                    TwoSided =>
                      if diff > 0.0 then Real.min (0.5, diff)
                      else if diff < 0.0 then Real.max (~0.5, diff)
                      else 0.0
                  | Greater => 0.5
                  | Less => ~0.5
              val z = (diff - corr) / sdU
            in
              (normalPValue (alternative, z), NONE)
            end
        (* Hodges-Lehmann estimate and exact/asymptotic CI via kthPairwiseDiff. *)
        val sx = sortReals xs
        val sy = sortReals ys
        val totPairs = IntInf.fromInt nx * IntInf.fromInt ny
        val hlEst =
          if IntInf.rem (totPairs, 2) = 1 then
            kthPairwiseDiff (sx, sy, (totPairs + 1) div 2)
          else
            let val half = totPairs div 2
            in 0.5 * (kthPairwiseDiff (sx, sy, half) + kthPairwiseDiff (sx, sy, half + 1)) end
        val ci =
          let
            val alpha = 1.0 - confLevel
            val targetTail = case alternative of TwoSided => 0.5 * alpha | _ => alpha
            val cCrit =
              case pmfOpt of
                SOME pmfs =>
                  let
                    val len = RealVector.length pmfs
                    fun findC (u, cum) =
                      if u >= len - 1 then u
                      else
                        let val cum' = cum + RealVector.sub (pmfs, u)
                        in if cum' > targetTail + 1.0e~12 then u else findC (u + 1, cum') end
                  in
                    Int.max (1, findC (0, 0.0))
                  end
              | NONE =>
                  let
                    val muU = 0.5 * fnx * fny
                    val varU = (fnx * fny / 12.0) * ((fnTot + 1.0) - tieSum / (fnTot * (fnTot - 1.0)))
                    val sdU = Math.sqrt varU
                    val zq = Dist.quantile stdNormal (1.0 - targetTail)
                    val cRaw = Real.floor (muU - zq * sdU + (if correct then 0.5 else 0.0))
                  in
                    Int.max (1, cRaw)
                  end
            val kLo = IntInf.fromInt cCrit
            val kHi = totPairs + 1 - IntInf.fromInt cCrit
            val loVal = if kLo > totPairs then Vector.sub (sx, nx - 1) - Vector.sub (sy, 0) else kthPairwiseDiff (sx, sy, kLo)
            val hiVal = if kHi < 1 then Vector.sub (sx, 0) - Vector.sub (sy, ny - 1) else kthPairwiseDiff (sx, sy, kHi)
          in
            case alternative of
              TwoSided => (Real.min (loVal, hiVal), Real.max (loVal, hiVal))
            | Less => (Real.negInf, hiVal)
            | Greater => (loVal, Real.posInf)
          end
        val _ = u2
      in
        {
          method = "Wilcoxon rank sum" ^ (if useExact then " exact test" else if correct then " test with continuity correction" else " test"),
          statistic = u1,
          df = NONE,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME hlEst,
          nullValue = 0.0,
          alternative = alternative
        }
      end)

  fun kthWalshAverage (sd : real vector, k : IntInf.int) : real =
    let
      val n = Vector.length sd
      (* Count pairs (i <= j) with 0.5 * (sd[i] + sd[j]) <= t, i.e. sd[i] + sd[j] <= 2t. *)
      fun countLe t =
        let
          val twoT = 2.0 * t
          fun walk (i, j, acc) =
            if i >= n orelse j < i then acc
            else if Vector.sub (sd, i) + Vector.sub (sd, j) <= twoT then
              walk (i + 1, j, acc + IntInf.fromInt (j - i + 1))
            else
              walk (i, j - 1, acc)
        in
          walk (0, n - 1, 0)
        end
      val loInit = Vector.sub (sd, 0)
      val hiInit = Vector.sub (sd, n - 1)
      fun bsearch (lo, hi, iter) =
        if iter >= 90 orelse hi - lo <= 1.0e~14 * Real.max (1.0, Real.max (Real.abs lo, Real.abs hi)) then
          0.5 * (lo + hi)
        else
          let val mid = 0.5 * (lo + hi)
          in
            if countLe mid >= k then bsearch (lo, mid, iter + 1)
            else bsearch (mid, hi, iter + 1)
          end
    in
      if loInit >= hiInit then loInit else bsearch (loInit, hiInit, 0)
    end

  fun wilcoxonSignedRank {mu, confLevel, alternative, exact, correct} xs =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("mu", mu)
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("wilcoxonSignedRank", xs)
        val nOrig = Vector.length xs
        val nzObsList = List.filter (fn x => not (Real.== (x - mu, 0.0))) (List.tabulate (nOrig, fn i => Vector.sub (xs, i)))
        val n = List.length nzObsList
        val () = if n = 0 then
          StatsError.fail (StatsError.InsufficientData, "wilcoxonSignedRank: all observations equal mu")
        else ()
        val nzObs = Vector.fromList nzObsList
        val diffs = Vector.map (fn x => x - mu) nzObs
        val absDiffs = Vector.map Real.abs diffs
        val (ranks, tieSum, tieSizes) = rankWithTies absDiffs
        val hasZeros = n < nOrig
        val hasTies = Vector.length tieSizes > 0
        val wPlus =
          let
            fun s (i, acc) =
              if i >= n then acc
              else if Vector.sub (diffs, i) > 0.0 then s (i + 1, acc + Vector.sub (ranks, i))
              else s (i + 1, acc)
          in
            s (0, 0.0)
          end
        val useExact =
          if hasTies orelse hasZeros then false
          else
            case exact of
              SOME b => b andalso n <= 50
            | NONE => n <= 50
        fun exactSignRankPmfs () : RealVector.vector =
          let
            val maxW = n * (n + 1) div 2
            val dp = RealArray.array (maxW + 1, 0.0)
            val () = RealArray.update (dp, 0, 1.0)
            fun loopK k =
              if k > n then ()
              else
                let
                  val kMax = k * (k + 1) div 2
                  fun loopW w =
                    if w < 0 then ()
                    else
                      let
                        val a = RealArray.sub (dp, w)
                        val b = if w >= k then RealArray.sub (dp, w - k) else 0.0
                      in
                        RealArray.update (dp, w, 0.5 * (a + b));
                        loopW (w - 1)
                      end
                in
                  loopW kMax;
                  loopK (k + 1)
                end
            val () = loopK 1
          in
            RealArray.vector dp
          end
        val fnr = Real.fromInt n
        val (pVal, pmfOpt) =
          if useExact then
            let
              val pmfs = exactSignRankPmfs ()
              val wInt = Real.round wPlus
              val maxW = n * (n + 1) div 2
              fun sumLe (w, acc) = if w > wInt then acc else sumLe (w + 1, acc + RealVector.sub (pmfs, w))
              fun sumGe (w, acc) = if w > maxW then acc else sumGe (w + 1, acc + RealVector.sub (pmfs, w))
              val p =
                case alternative of
                  Less => clampProb (sumLe (0, 0.0))
                | Greater => clampProb (sumGe (wInt, 0.0))
                | TwoSided =>
                    let
                      val wMin = Int.min (wInt, maxW - wInt)
                      fun sumMin (w, acc) = if w > wMin then acc else sumMin (w + 1, acc + RealVector.sub (pmfs, w))
                    in
                      if wInt * 2 = maxW then 1.0 else clampProb (2.0 * sumMin (0, 0.0))
                    end
            in
              (p, SOME pmfs)
            end
          else
            let
              val muW = 0.25 * fnr * (fnr + 1.0)
              val varW = (fnr * (fnr + 1.0) * (2.0 * fnr + 1.0) - 0.5 * tieSum) / 24.0
              val () = if varW <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "wilcoxonSignedRank: zero rank variance")
              else ()
              val sdW = Math.sqrt varW
              val diff = wPlus - muW
              val corr =
                if not correct then 0.0
                else
                  case alternative of
                    TwoSided =>
                      if diff > 0.0 then Real.min (0.5, diff)
                      else if diff < 0.0 then Real.max (~0.5, diff)
                      else 0.0
                  | Greater => 0.5
                  | Less => ~0.5
              val z = (diff - corr) / sdW
            in
              (normalPValue (alternative, z), NONE)
            end
        val sdOrig = sortReals nzObs
        val nWalsh = IntInf.fromInt n * IntInf.fromInt (n + 1) div 2
        val hlEst =
          if IntInf.rem (nWalsh, 2) = 1 then
            kthWalshAverage (sdOrig, (nWalsh + 1) div 2)
          else
            let val half = nWalsh div 2
            in 0.5 * (kthWalshAverage (sdOrig, half) + kthWalshAverage (sdOrig, half + 1)) end
        val ci =
          let
            val alpha = 1.0 - confLevel
            val targetTail = case alternative of TwoSided => 0.5 * alpha | _ => alpha
            val cCrit =
              case pmfOpt of
                SOME pmfs =>
                  let
                    val len = RealVector.length pmfs
                    fun findC (w, cum) =
                      if w >= len - 1 then w
                      else
                        let val cum' = cum + RealVector.sub (pmfs, w)
                        in if cum' > targetTail + 1.0e~12 then w else findC (w + 1, cum') end
                  in
                    Int.max (1, findC (0, 0.0))
                  end
              | NONE =>
                  let
                    val muW = 0.25 * fnr * (fnr + 1.0)
                    val varW = (fnr * (fnr + 1.0) * (2.0 * fnr + 1.0) - 0.5 * tieSum) / 24.0
                    val () = if varW <= 0.0 then
                      StatsError.fail (StatsError.InvalidInput, "wilcoxonSignedRank: zero rank variance")
                    else ()
                    val sdW = Math.sqrt varW
                    val zq = Dist.quantile stdNormal (1.0 - targetTail)
                    val cRaw = Real.ceil (muW - zq * sdW - (if correct then 0.5 else 0.0))
                  in
                    Int.max (1, cRaw)
                  end
            val kLo = IntInf.fromInt cCrit
            val kHi = nWalsh + 1 - IntInf.fromInt cCrit
            val loVal = if kLo > nWalsh then Vector.sub (sdOrig, n - 1) else kthWalshAverage (sdOrig, kLo)
            val hiVal = if kHi < 1 then Vector.sub (sdOrig, 0) else kthWalshAverage (sdOrig, kHi)
          in
            case alternative of
              TwoSided => (Real.min (loVal, hiVal), Real.max (loVal, hiVal))
            | Less => (Real.negInf, hiVal)
            | Greater => (loVal, Real.posInf)
          end
      in
        {
          method = "Wilcoxon signed rank" ^ (if useExact then " exact test" else if correct then " test with continuity correction" else " test"),
          statistic = wPlus,
          df = NONE,
          pValue = pVal,
          ci = SOME ci,
          estimate = SOME hlEst,
          nullValue = mu,
          alternative = alternative
        }
      end)

  fun wilcoxonSignedRankPaired {mu, confLevel, alternative, exact, correct} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("wilcoxonSignedRankPaired.xs", xs)
        val () = checkNonEmptyFinite ("wilcoxonSignedRankPaired.ys", ys)
        val n = Vector.length xs
        val () = if n <> Vector.length ys then
          StatsError.fail (StatsError.ShapeMismatch, "wilcoxonSignedRankPaired: sample lengths must match")
        else ()
        val diffs = Vector.tabulate (n, fn i => Vector.sub (xs, i) - Vector.sub (ys, i))
        val res = wilcoxonSignedRank {mu = mu, confLevel = confLevel, alternative = alternative, exact = exact, correct = correct} diffs
      in
        {
          method = "Paired " ^ #method res,
          statistic = #statistic res,
          df = NONE,
          pValue = #pValue res,
          ci = #ci res,
          estimate = #estimate res,
          nullValue = mu,
          alternative = alternative
        }
      end)

  fun kruskalWallisStats (groups : real vector vector) =
    let
      val k = Vector.length groups
      val groupSizes = Vector.tabulate (k, fn i => Vector.length (Vector.sub (groups, i)))
      val totalN = Vector.foldl (op +) 0 groupSizes
      val combined =
        let
          val arr = Array.array (totalN, 0.0)
          fun fillG (i, off) =
            if i >= k then ()
            else
              let
                val g = Vector.sub (groups, i)
                val ng = Vector.length g
                fun fillObs j = if j >= ng then () else (Array.update (arr, off + j, Vector.sub (g, j)); fillObs (j + 1))
              in
                fillObs 0;
                fillG (i + 1, off + ng)
              end
          val () = fillG (0, 0)
        in
          Array.vector arr
        end
      val (ranks, tieSum, _) = rankWithTies combined
      val fnTot = Real.fromInt totalN
      val denomTie = 1.0 - tieSum / (fnTot * fnTot * fnTot - fnTot)
      val () = if denomTie <= 0.0 then
        StatsError.fail (StatsError.InvalidInput, "kruskalWallis: all observations are identical")
      else ()
      val (meanRanks, sumSqRank, _) =
        Vector.foldl (fn (ni, (mrs, acc, off)) =>
          let
            fun sumR (j, s) = if j >= ni then s else sumR (j + 1, s + Vector.sub (ranks, off + j))
            val rSum = sumR (0, 0.0)
            val fni = Real.fromInt ni
          in
            ((rSum / fni) :: mrs, acc + (rSum * rSum) / fni, off + ni)
          end) ([], 0.0, 0) groupSizes
      val hRaw = (12.0 / (fnTot * (fnTot + 1.0))) * sumSqRank - 3.0 * (fnTot + 1.0)
      val hStat = hRaw / denomTie
    in
      (hStat, totalN, tieSum, groupSizes, Vector.fromList (List.rev meanRanks))
    end

  fun kruskalWallis groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("kruskalWallis", 1, groups)
        val k = Vector.length groups
        val (hStat, _, _, _, _) = kruskalWallisStats groups
        val df = Real.fromInt (k - 1)
        val pVal = Dist.sf (Dist.ChiSquare {df = df}) hStat
      in
        {
          method = "Kruskal-Wallis rank sum test",
          statistic = hStat,
          df = SOME df,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  (* ---- Multiple Testing Adjustment (`pAdjust`) ---- *)

  fun pAdjust method ps =
    translateBoundary (fn () =>
      let
        val m = Vector.length ps
        val () =
          let
            fun check i =
              if i >= m then ()
              else
                let val p = Vector.sub (ps, i)
                in
                  if not (Real.isFinite p) orelse p < 0.0 orelse p > 1.0 then
                    StatsError.fail (StatsError.InvalidInput, "pAdjust: p-value must lie in [0, 1]")
                  else check (i + 1)
                end
          in
            check 0
          end
      in
        if m = 0 then ps
        else if m = 1 then Vector.tabulate (1, fn _ => Vector.sub (ps, 0))
        else
          let
            val fm = Real.fromInt m
            val out = Array.array (m, 1.0)
            fun sortedIndices desc =
              let
                val a = Array.tabulate (m, fn i => (Vector.sub (ps, i), i))
                val () = ArraySort.sortInPlace (fn ((pa, ia), (pb, ib)) =>
                  let val c = if desc then Real.compare (pb, pa) else Real.compare (pa, pb)
                  in case c of EQUAL => Int.compare (ia, ib) | _ => c end) a
              in
                Array.vector a
              end
          in
            case method of
              Bonferroni => Vector.map (fn p => Real.min (1.0, fm * p)) ps
            | Sidak =>
                Vector.map (fn p =>
                  if Real.>= (p, 1.0) then 1.0
                  else clampProb (~(Special.expm1 (fm * Special.log1p (~p))))) ps
            | Holm =>
                let
                  val ord = sortedIndices false
                  fun step (k, prevMax) =
                    if k >= m then ()
                    else
                      let
                        val (pk, idx) = Vector.sub (ord, k)
                        val adj = Real.min (1.0, Real.max (prevMax, Real.fromInt (m - k) * pk))
                      in
                        Array.update (out, idx, adj);
                        step (k + 1, adj)
                      end
                in
                  step (0, 0.0);
                  Array.vector out
                end
            | Hochberg =>
                let
                  val ord = sortedIndices true
                  fun step (k, prevMin) =
                    if k >= m then ()
                    else
                      let
                        val (pk, idx) = Vector.sub (ord, k)
                        val adj = Real.min (prevMin, Real.fromInt (k + 1) * pk)
                      in
                        Array.update (out, idx, adj);
                        step (k + 1, adj)
                      end
                in
                  step (0, 1.0);
                  Array.vector out
                end
            | Hommel =>
                if m = 2 then
                  let
                    val ord = sortedIndices true
                    fun step (k, prevMin) =
                      if k >= m then ()
                      else
                        let
                          val (pk, idx) = Vector.sub (ord, k)
                          val adj = Real.min (prevMin, Real.fromInt (k + 1) * pk)
                        in
                          Array.update (out, idx, adj);
                          step (k + 1, adj)
                        end
                  in
                    step (0, 1.0);
                    Array.vector out
                  end
                else
                let
                  val ord = sortedIndices false
                  val pSorted = RealVector.tabulate (m, fn k => #1 (Vector.sub (ord, k)))
                  (* R's exact O(m^2) Hommel algorithm *)
                  val pa = Array.array (m, 1.0)
                  val q = Array.array (m, 0.0)
                  val () =
                    let
                      fun initMin (i, mn) =
                        if i >= m then Array.update (pa, 0, mn)
                        else initMin (i + 1, Real.min (mn, fm * RealVector.sub (pSorted, i) / Real.fromInt (i + 1)))
                    in
                      initMin (0, Real.posInf);
                      let fun fill i = if i >= m then () else (Array.update (pa, i, Array.sub (pa, 0)); fill (i + 1))
                      in fill 1 end
                    end
                  fun outer j =
                    if j < 2 then ()
                    else
                      let
                        val fj = Real.fromInt j
                        val start = m - j + 1
                        fun minTail (t, mn) =
                          if t > j then mn
                          else
                            let val pIdx = m - j + t - 1
                                val v = fj * RealVector.sub (pSorted, pIdx) / Real.fromInt t
                            in minTail (t + 1, Real.min (mn, v)) end
                        val q0 = minTail (2, Real.posInf)
                        val () =
                          let fun fillI i =
                            if i >= start then ()
                            else
                              let val v = Real.min (fj * RealVector.sub (pSorted, i), q0)
                              in Array.update (q, i, v); fillI (i + 1) end
                          in fillI 0 end
                        val () =
                          let fun fillTail i =
                            if i >= m then ()
                            else
                              let val prev = Array.sub (q, start - 1)
                              in Array.update (q, i, prev); fillTail (i + 1) end
                          in fillTail start end
                        val () =
                          let fun upd i =
                            if i >= m then ()
                            else (
                              if Array.sub (pa, i) < Array.sub (q, i) then Array.update (pa, i, Array.sub (q, i)) else ();
                              upd (i + 1)
                            )
                          in upd 0 end
                      in
                        outer (j - 1)
                      end
                  val () = outer (m - 1)
                  val () =
                    let fun assign k =
                      if k >= m then ()
                      else (Array.update (out, #2 (Vector.sub (ord, k)),
                              Real.min (1.0, Real.max (Array.sub (pa, k), RealVector.sub (pSorted, k))));
                            assign (k + 1))
                    in assign 0 end
                in
                  Array.vector out
                end
            | BenjaminiHochberg =>
                let
                  val ord = sortedIndices true
                  fun step (k, prevMin) =
                    if k >= m then ()
                    else
                      let
                        val (pk, idx) = Vector.sub (ord, k)
                        val rank = m - k
                        val adj = Real.min (prevMin, (fm / Real.fromInt rank) * pk)
                      in
                        Array.update (out, idx, adj);
                        step (k + 1, adj)
                      end
                in
                  step (0, 1.0);
                  Array.vector out
                end
            | BenjaminiYekutieli =>
                let
                  val cM =
                    let fun harmonic (i, acc) = if i > m then acc else harmonic (i + 1, acc + 1.0 / Real.fromInt i)
                    in harmonic (1, 0.0) end
                  val ord = sortedIndices true
                  fun step (k, prevMin) =
                    if k >= m then ()
                    else
                      let
                        val (pk, idx) = Vector.sub (ord, k)
                        val rank = m - k
                        val adj = Real.min (prevMin, (cM * fm / Real.fromInt rank) * pk)
                      in
                        Array.update (out, idx, adj);
                        step (k + 1, adj)
                      end
                in
                  step (0, 1.0);
                  Array.vector out
                end
            | StoreyQ =>
                let
                  (* Storey-Tibshirani (2003) pi0 estimate over lambda in {0.05, ..., 0.95} via cubic OLS at lambda = 1.0. *)
                  val nLam = 19
                  val lamVec = RealVector.tabulate (nLam, fn j => 0.05 * Real.fromInt (j + 1))
                  val pi0Lam = RealVector.tabulate (nLam, fn j =>
                    let
                      val lam = RealVector.sub (lamVec, j)
                      val cnt = Vector.foldl (fn (p, acc) => if p > lam then acc + 1 else acc) 0 ps
                    in
                      Real.fromInt cnt / (fm * (1.0 - lam))
                    end)
                  val xMat = Tensor.tabulate TensorDtype.f64 ([nLam, 4], fn [i, c] =>
                    let val x = RealVector.sub (lamVec, i)
                    in Math.pow (x, Real.fromInt c) end
                    | _ => 0.0)
                  val yMat = Tensor.fromRealVector ([nLam, 1], pi0Lam)
                  val {solution, ...} = Lapack.lstsq {rcond = NONE} (xMat, yMat)
                  val coefs = Tensor.toRealVector solution
                  val pi0Raw =
                    RealVector.sub (coefs, 0) + RealVector.sub (coefs, 1)
                    + RealVector.sub (coefs, 2) + RealVector.sub (coefs, 3)
                  val pi0 = Real.max (1.0 / fm, Real.min (1.0, pi0Raw))
                  val ord = sortedIndices true
                  fun step (k, prevMin) =
                    if k >= m then ()
                    else
                      let
                        val (pk, idx) = Vector.sub (ord, k)
                        val rank = m - k
                        val adj = Real.min (prevMin, pi0 * (fm / Real.fromInt rank) * pk)
                      in
                        Array.update (out, idx, adj);
                        step (k + 1, adj)
                      end
                in
                  step (0, 1.0);
                  Array.vector out
                end
          end
      end)

  fun dunnTest {adjust} groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("dunnTest", 1, groups)
        val k = Vector.length groups
        val (_, totalN, tieSum, groupSizes, meanRanks) = kruskalWallisStats groups
        val fnTot = Real.fromInt totalN
        val cTie = (fnTot * (fnTot + 1.0) / 12.0) - tieSum / (12.0 * (fnTot - 1.0))
        val pairList = ref []
        fun loopI i =
          if i >= k then ()
          else
            let
              val ni = Real.fromInt (Vector.sub (groupSizes, i))
              val ri = Vector.sub (meanRanks, i)
              fun loopJ j =
                if j >= k then ()
                else
                  let
                    val nj = Real.fromInt (Vector.sub (groupSizes, j))
                    val rj = Vector.sub (meanRanks, j)
                    val diff = ri - rj
                    val se = Math.sqrt (cTie * (1.0 / ni + 1.0 / nj))
                    val z = diff / se
                    val pRaw = normalPValue (TwoSided, z)
                  in
                    pairList := (i, j, diff, se, z, pRaw) :: !pairList;
                    loopJ (j + 1)
                  end
            in
              loopJ (i + 1);
              loopI (i + 1)
            end
        val () = loopI 0
        val pairs = Vector.fromList (List.rev (!pairList))
        val pAdj = pAdjust adjust (Vector.map (fn (_, _, _, _, _, p) => p) pairs)
      in
        Vector.tabulate (Vector.length pairs, fn idx =>
          let val (i, j, diff, se, z, _) = Vector.sub (pairs, idx)
          in
            {
              group1 = i,
              group2 = j,
              diff = diff,
              se = se,
              statistic = z,
              df = NONE,
              ci = NONE,
              pValue = Vector.sub (pAdj, idx)
            }
          end)
      end)

  fun friedmanTest blocks =
    translateBoundary (fn () =>
      let
        val nBlocks = Vector.length blocks
        val () = if nBlocks < 2 then
          StatsError.fail (StatsError.InsufficientData, "friedmanTest requires at least 2 blocks")
        else ()
        val kTreat = Vector.length (Vector.sub (blocks, 0))
        val () = if kTreat < 2 then
          StatsError.fail (StatsError.InsufficientData, "friedmanTest requires at least 2 treatments")
        else ()
        val colRankSums = Array.array (kTreat, 0.0)
        val tieTotal = ref 0.0
        fun procBlock b =
          if b >= nBlocks then ()
          else
            let
              val row = Vector.sub (blocks, b)
              val () = if Vector.length row <> kTreat then
                StatsError.fail (StatsError.ShapeMismatch, "friedmanTest: block lengths must match")
              else ()
              val () = checkFiniteVec ("friedmanTest", row)
              val (ranks, tieSum, _) = rankWithTies row
              fun addJ j =
                if j >= kTreat then ()
                else (Array.update (colRankSums, j, Array.sub (colRankSums, j) + Vector.sub (ranks, j)); addJ (j + 1))
            in
              addJ 0;
              tieTotal := !tieTotal + tieSum;
              procBlock (b + 1)
            end
        val () = procBlock 0
        val fnB = Real.fromInt nBlocks
        val fkT = Real.fromInt kTreat
        val rBar = 0.5 * fnB * (fkT + 1.0)
        val ssTreat =
          let fun s (j, acc) =
            if j >= kTreat then acc
            else let val d = Array.sub (colRankSums, j) - rBar in s (j + 1, acc + d * d) end
          in s (0, 0.0) end
        val denom = fnB * fkT * (fkT + 1.0) / 12.0 - !tieTotal / (12.0 * (fkT - 1.0))
        val () = if denom <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "friedmanTest: all values within every block are tied")
        else ()
        val qStat = ssTreat / denom
        val df = fkT - 1.0
        val pVal = Dist.sf (Dist.ChiSquare {df = df}) qStat
      in
        {
          method = "Friedman rank sum test",
          statistic = qStat,
          df = SOME df,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  fun signTest {mu, confLevel, alternative} xs =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("mu", mu)
        val () = checkConfLevel confLevel
        val () = checkNonEmptyFinite ("signTest", xs)
        val nTot = Vector.length xs
        val (nPos, nNeg) = Vector.foldl (fn (x, (p, ng)) =>
          if x > mu then (p + 1, ng)
          else if x < mu then (p, ng + 1)
          else (p, ng)) (0, 0) xs
        val nEff = nPos + nNeg
        val () = if nEff = 0 then
          StatsError.fail (StatsError.InsufficientData, "signTest: all observations equal mu")
        else ()
        val binRes = binomTestExact {p = 0.5, confLevel = confLevel, alternative = alternative} (nPos, nEff)
        val s = sortReals xs
        val med = medianSorted s
        val alpha = 1.0 - confLevel
        val dHalf = Dist.Binomial {n = nTot, p = 0.5}
        val ci =
          let
            val targetTail = case alternative of TwoSided => 0.5 * alpha | _ => alpha
            fun findFirstExceeding k =
              if k >= nTot then nTot
              else if Dist.discreteCdf dHalf k > targetTail + 1.0e~12 then k
              else findFirstExceeding (k + 1)
            val kCrit = Int.min (nTot - 1, Int.max (0, findFirstExceeding 0 - 1))
            val lo = Vector.sub (s, kCrit)
            val hi = Vector.sub (s, nTot - 1 - kCrit)
          in
            case alternative of
              TwoSided => (lo, hi)
            | Less => (Real.negInf, hi)
            | Greater => (lo, Real.posInf)
          end
      in
        {
          method = "Exact sign test",
          statistic = Real.fromInt nPos,
          df = SOME (Real.fromInt nEff),
          pValue = #pValue binRes,
          ci = SOME ci,
          estimate = SOME med,
          nullValue = mu,
          alternative = alternative
        }
      end)

  fun runsTest {alternative} xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("runsTest", xs)
        val med = medianSorted (sortReals xs)
        val signs = List.mapPartial (fn x =>
          if x > med then SOME true
          else if x < med then SOME false
          else NONE) (List.tabulate (Vector.length xs, fn i => Vector.sub (xs, i)))
        val (n1, n2, runs) =
          case signs of
            [] => (0, 0, 0)
          | first :: rest =>
              let
                fun count ([], prev, c1, c2, r) = (c1, c2, r)
                  | count (b :: bs, prev, c1, c2, r) =
                      let
                        val c1' = if b then c1 + 1 else c1
                        val c2' = if not b then c2 + 1 else c2
                        val r' = if b <> prev then r + 1 else r
                      in
                        count (bs, b, c1', c2', r')
                      end
                val (c1Init, c2Init) = if first then (1, 0) else (0, 1)
              in
                count (rest, first, c1Init, c2Init, 1)
              end
        val () = if n1 < 1 orelse n2 < 1 orelse (n1 + n2) < 2 then
          StatsError.fail (StatsError.InsufficientData, "runsTest: insufficient observations on both sides of median")
        else ()
        val fn1 = Real.fromInt n1
        val fn2 = Real.fromInt n2
        val fnTot = fn1 + fn2
        val muR = 1.0 + (2.0 * fn1 * fn2) / fnTot
        val varR = (2.0 * fn1 * fn2 * (2.0 * fn1 * fn2 - fnTot)) / (fnTot * fnTot * (fnTot - 1.0))
        val () = if varR <= 0.0 then
          StatsError.fail (StatsError.InsufficientData, "runsTest: degenerate runs variance")
        else ()
        val z = (Real.fromInt runs - muR) / Math.sqrt varR
        val pVal = normalPValue (alternative, z)
      in
        {
          method = "Wald-Wolfowitz runs test",
          statistic = z,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = SOME (Real.fromInt runs),
          nullValue = muR,
          alternative = alternative
        }
      end)

  fun moodsMedianTest groups =
    translateBoundary (fn () =>
      let
        val () = validateGroups ("moodsMedianTest", 1, groups)
        val k = Vector.length groups
        val allList = ref []
        val () =
          let
            fun addG i =
              if i >= k then ()
              else
                let
                  val g = Vector.sub (groups, i)
                  fun addJ j = if j >= Vector.length g then () else (allList := Vector.sub (g, j) :: !allList; addJ (j + 1))
                in
                  addJ 0; addG (i + 1)
                end
          in
            addG 0
          end
        val grandMed = medianSorted (sortReals (Vector.fromList (!allList)))
        val tbl = Vector.tabulate (k, fn i =>
          let
            val g = Vector.sub (groups, i)
            val (above, belowEq) = Vector.foldl (fn (x, (a, b)) =>
              if x > grandMed then (a + 1, b) else (a, b + 1)) (0, 0) g
          in
            Vector.fromList [above, belowEq]
          end)
        val res = chiSqCont {correct = false, simulatePValue = false, nSim = 0, seed = 0w0} tbl
      in
        {
          method = "Mood's median test",
          statistic = #statistic res,
          df = #df res,
          pValue = #pValue res,
          ci = NONE,
          estimate = SOME grandMed,
          nullValue = 0.0,
          alternative = Greater
        }
      end)

  (* ---- Grubbs Outlier Test, Exact Imhof Durbin-Watson, Mood/Siegel-Tukey Scale & Cochran's Q ---- *)

  fun grubbsTest {alternative} xs =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("grubbsTest", xs)
        val n = Vector.length xs
        val () =
          if n < 3 then
            StatsError.fail (StatsError.InsufficientData, "grubbsTest: requires at least 3 observations")
          else ()
        val (mu, _, v) = meanAndVar xs
        val () =
          if v <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "grubbsTest: zero sample variance")
          else ()
        val sd = Math.sqrt v
        val (outIdx, outVal, gStat) =
          case alternative of
            TwoSided =>
              let
                fun scan (i, bIdx, bAbs) =
                  if i >= n then (bIdx, Vector.sub (xs, bIdx), bAbs / sd)
                  else
                    let val d = Real.abs (Vector.sub (xs, i) - mu)
                    in if d > bAbs then scan (i + 1, i, d) else scan (i + 1, bIdx, bAbs) end
              in scan (0, 0, ~1.0) end
          | Greater =>
              let
                fun scan (i, bIdx, bVal) =
                  if i >= n then (bIdx, bVal, (bVal - mu) / sd)
                  else
                    let val x = Vector.sub (xs, i)
                    in if x > bVal then scan (i + 1, i, x) else scan (i + 1, bIdx, bVal) end
              in scan (1, 0, Vector.sub (xs, 0)) end
          | Less =>
              let
                fun scan (i, bIdx, bVal) =
                  if i >= n then (bIdx, bVal, (mu - bVal) / sd)
                  else
                    let val x = Vector.sub (xs, i)
                    in if x < bVal then scan (i + 1, i, x) else scan (i + 1, bIdx, bVal) end
              in scan (1, 0, Vector.sub (xs, 0)) end
        val fnr = Real.fromInt n
        val df = fnr - 2.0
        val denom = (fnr - 1.0) * (fnr - 1.0) - fnr * gStat * gStat
        val pVal =
          if gStat <= 0.0 then 1.0
          else if denom <= 1.0e~30 then 0.0
          else
            let
              val tVal = Math.sqrt (fnr * df * gStat * gStat / denom)
              val tail = Dist.sf (Dist.StudentT {df = df}) tVal
              val mult = if alternative = TwoSided then 2.0 * fnr else fnr
            in clampProb (mult * tail) end
      in
        {
          statistic = gStat,
          pValue = pVal,
          outlierIndex = outIdx,
          outlierValue = outVal,
          alternative = alternative
        }
      end)

  (* Imhof (1961) exact CDF P(sum_j lam_j * Z_j^2 <= 0) via characteristic-function quadrature. *)
  fun imhofQuadProb (lams : RealVector.vector) : real =
    let
      val m = RealVector.length lams
      val allPos = RealVector.all (fn l => l >= 0.0) lams
      val allNeg = RealVector.all (fn l => l <= 0.0) lams
    in
      if allPos then 0.0
      else if allNeg then 1.0
      else
        let
          val sumLam = RealVector.foldl (op +) 0.0 lams
          fun integrandU (u : real) : real =
            if u <= 1.0e~12 then 0.5 * sumLam
            else
              let
                fun lp (j, theta, logRho) =
                  if j >= m then (theta, logRho)
                  else
                    let
                      val lj = RealVector.sub (lams, j)
                      val lu = lj * u
                    in
                      lp (j + 1, theta + 0.5 * Math.atan lu, logRho + 0.25 * Special.log1p (lu * lu))
                    end
                val (theta, logRho) = lp (0, 0.0, 0.0)
              in
                if logRho > 700.0 then 0.0
                else Math.sin theta / (u * Math.exp logRho)
              end
          (* Substitute u = t / (1 - t) on t in [0, 1], du = dt / (1 - t)^2. *)
          fun integrandT (t : real) : real =
            if t <= 1.0e~12 then 0.5 * sumLam
            else if t >= 1.0 - 1.0e~10 then 0.0
            else
              let
                val omt = 1.0 - t
                val u = t / omt
              in integrandU u / (omt * omt) end
          val qRes = Integrate.quad {absTol = 1.0e~11, relTol = 1.0e~11, maxSubdivisions = 200}
                       (integrandT, Integrate.Finite 0.0, Integrate.Finite 1.0)
        in
          clampProb (0.5 - #value qRes / Math.pi)
        end
    end

  fun durbinWatsonExact {x : Tensor.f64, residuals : RealVector.vector, alternative : alternative} =
    translateBoundary (fn () =>
      let
        val (n, p) =
          case Tensor.shape x of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "durbinWatsonExact: x must be 2-D matrix")
        val () =
          if n < 3 orelse p < 1 then
            StatsError.fail (StatsError.InsufficientData, "durbinWatsonExact: need n >= 3 and p >= 1")
          else if RealVector.length residuals <> n then
            StatsError.fail (StatsError.ShapeMismatch, "durbinWatsonExact: residuals length <> x rows")
          else if n > 600 then
            StatsError.fail (StatsError.LimitExceeded, "durbinWatsonExact: n > 600 exceeds dense eigen limit")
          else ()
        val xCont = Tensor.contiguous x
        val xRv = Tensor.toRealVector xCont
        val () =
          if RealVector.all Real.isFinite xRv andalso RealVector.all Real.isFinite residuals then ()
          else StatsError.fail (StatsError.NonFiniteInput, "durbinWatsonExact: non-finite input")
        val rss = RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 residuals
        val () =
          if rss <= 1.0e~30 then
            StatsError.fail (StatsError.InvalidInput, "durbinWatsonExact: residual sum of squares is zero")
          else ()
        val diffSq =
          let
            fun lp (i, acc) =
              if i >= n then acc
              else let val d = RealVector.sub (residuals, i) - RealVector.sub (residuals, i - 1)
                   in lp (i + 1, acc + d * d) end
          in lp (1, 0.0) end
        val dw = diffSq / rss
        (* Compute orthonormal basis Q of col(X) via pivoted QR *)
        val {q, r, ...} = Lapack.qrPivoted {mode = Lapack.QrReduced} xCont
        val kMax = Int.min (n, p)
        val rRv = Tensor.toRealVector (Tensor.contiguous r)
        val r00 = if kMax > 0 then Real.abs (RealVector.sub (rRv, 0)) else 0.0
        val tolRank = Real.fromInt (Int.max (n, p)) * 1.0e~12 * Real.max (1.0, r00)
        val rank =
          let
            fun cnt k =
              if k >= kMax then kMax
              else if Real.abs (RealVector.sub (rRv, k * p + k)) <= tolRank then k
              else cnt (k + 1)
          in cnt 0 end
        val m = n - rank
        val () =
          if m < 1 then
            StatsError.fail (StatsError.InsufficientData, "durbinWatsonExact: zero residual degrees of freedom")
          else ()
        val qRed = Tensor.slice (q, [Tensor.All, Tensor.Range {start = SOME 0, stop = SOME rank, step = SOME 1}])
        val eyeN = Tensor.identity TensorDtype.f64 n
        val projM = Tensor.sub (eyeN,
          Blas.gemm {transA = Blas.NoTrans, transB = Blas.Trans, alpha = 1.0, a = qRed, b = qRed, beta = 0.0, c = NONE})
        (* First-difference tridiagonal matrix A *)
        val aMat = Tensor.fromRealVector ([n, n], RealVector.tabulate (n * n, fn idx =>
          let val i = idx div n val j = idx mod n
          in
            if i = j then (if i = 0 orelse i = n - 1 then 1.0 else 2.0)
            else if i - j = 1 orelse j - i = 1 then ~1.0
            else 0.0
          end))
        val ma = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = projM, b = aMat, beta = 0.0, c = NONE}
        val mam = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = ma, b = projM, beta = 0.0, c = NONE}
        val mamSym = Tensor.mul (Tensor.add (mam, Tensor.transpose2d mam), Tensor.scalar TensorDtype.f64 0.5)
        val allEigs = Tensor.toRealVector (Tensor.contiguous (Lapack.eigvalsh {uplo = Lapack.Lower} mamSym))
        (* Discard the smallest `rank` near-zero eigenvalues corresponding to col(X) *)
        val posEigs = RealVector.tabulate (m, fn j => Real.max (0.0, RealVector.sub (allEigs, rank + j)))
        val lamsLower = RealVector.map (fn nu => nu - dw) posEigs
        val pLower = imhofQuadProb lamsLower
        val pUpper = clampProb (1.0 - pLower)
        val pVal =
          case alternative of
            Greater => pLower (* positive autocorrelation => small DW *)
          | Less => pUpper    (* negative autocorrelation => large DW *)
          | TwoSided => clampProb (2.0 * Real.min (pLower, pUpper))
      in
        {
          statistic = dw,
          pValue = pVal,
          pValueLower = pLower,
          pValueUpper = pUpper,
          eigenvalues = posEigs
        }
      end)

  fun moodScaleTest {alternative} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("moodScaleTest.xs", xs)
        val () = checkNonEmptyFinite ("moodScaleTest.ys", ys)
        val m = Vector.length xs
        val n = Vector.length ys
        val tot = m + n
        val () =
          if tot < 3 then
            StatsError.fail (StatsError.InsufficientData, "moodScaleTest: total sample size must be >= 3")
          else ()
        val combined = Vector.tabulate (tot, fn i => if i < m then Vector.sub (xs, i) else Vector.sub (ys, i - m))
        val (ranks, _, _) = rankWithTies combined
        val fTot = Real.fromInt tot
        val fm = Real.fromInt m
        val fnr = Real.fromInt n
        val halfNp1 = 0.5 * (fTot + 1.0)
        (* Exact tie-adjusted variance via population variance of squared centered scores a_i = (R_i - (N+1)/2)^2 *)
        val scores = Vector.tabulate (tot, fn i =>
          let val d = Vector.sub (ranks, i) - halfNp1 in d * d end)
        val statX =
          let fun lp (i, acc) = if i >= m then acc else lp (i + 1, acc + Vector.sub (scores, i))
          in lp (0, 0.0) end
        val meanA = Vector.foldl (op +) 0.0 scores / fTot
        val ssA = Vector.foldl (fn (a, acc) => acc + (a - meanA) * (a - meanA)) 0.0 scores
        val () =
          if ssA <= 1.0e~24 then
            StatsError.fail (StatsError.InvalidInput, "moodScaleTest: zero variance of rank scores")
          else ()
        val expM = fm * meanA
        val varM = (fm * fnr / (fTot * (fTot - 1.0))) * ssA
        val z = (statX - expM) / Math.sqrt varM
        val pVal = normalPValue (alternative, z)
      in
        {
          method = "Mood two-sample test of scale",
          statistic = z,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = SOME statX,
          nullValue = expM,
          alternative = alternative
        }
      end)

  fun mannWhitneyExactPmfs (nx : int, ny : int) : RealVector.vector =
    let
      val () =
        if nx < 1 orelse ny < 1 then
          StatsError.fail (StatsError.InvalidInput, "mannWhitneyExact: n1 and n2 must be >= 1")
        else if IntInf.> (IntInf.* (IntInf.fromInt (ny + 1), IntInf.fromInt (nx * ny + 1)),
                          IntInf.fromInt (#maxExactStates StatsLimits.default)) then
          StatsError.fail (StatsError.LimitExceeded, "mannWhitneyExact: DP table exceeds maxExactStates")
        else ()
      val maxU = nx * ny
      val stride = maxU + 1
      val prev = RealArray.array ((ny + 1) * stride, 0.0)
      val curr = RealArray.array ((ny + 1) * stride, 0.0)
      val () =
        let fun initJ j = if j > ny then () else (RealArray.update (prev, j * stride, 1.0); initJ (j + 1))
        in initJ 0 end
      fun loopI i =
        if i > nx then ()
        else
          let
            val fi = Real.fromInt i
            val () = RealArray.update (curr, 0, 1.0)
            fun clr u = if u > maxU then () else (RealArray.update (curr, u, 0.0); clr (u + 1))
            val () = clr 1
            fun loopJ j =
              if j > ny then ()
              else
                let
                  val fj = Real.fromInt j
                  val ij = fi + fj
                  val pX = fi / ij
                  val pY = fj / ij
                  val rowOff = j * stride
                  val curMax = i * j
                  fun loopU u =
                    if u > maxU then ()
                    else if u > curMax then (RealArray.update (curr, rowOff + u, 0.0); loopU (u + 1))
                    else
                      let
                        val fromX = if u >= j then RealArray.sub (prev, rowOff + (u - j)) else 0.0
                        val fromY = RealArray.sub (curr, (j - 1) * stride + u)
                      in
                        RealArray.update (curr, rowOff + u, pX * fromX + pY * fromY);
                        loopU (u + 1)
                      end
                in loopU 0; loopJ (j + 1) end
            val () = loopJ 1
            val totLen = (ny + 1) * stride
            fun copy idx = if idx >= totLen then () else (RealArray.update (prev, idx, RealArray.sub (curr, idx)); copy (idx + 1))
          in copy 0; loopI (i + 1) end
      val () = loopI 1
      val off = ny * stride
    in
      RealVector.tabulate (stride, fn u => RealArray.sub (prev, off + u))
    end

  fun mannWhitneyExactCdf {n1 : int, n2 : int, u : int} =
    translateBoundary (fn () =>
      let
        val pmfs = mannWhitneyExactPmfs (n1, n2)
        val maxU = n1 * n2
      in
        if u < 0 then {cdf = 0.0, sf = 1.0, pmf = 0.0}
        else if u > maxU then {cdf = 1.0, sf = 0.0, pmf = 0.0}
        else
          let
            fun sumLe (k, acc) = if k > u then acc else sumLe (k + 1, acc + RealVector.sub (pmfs, k))
            fun sumGe (k, acc) = if k > maxU then acc else sumGe (k + 1, acc + RealVector.sub (pmfs, k))
          in
            {
              cdf = clampProb (sumLe (0, 0.0)),
              sf = clampProb (sumGe (u, 0.0)),
              pmf = clampProb (RealVector.sub (pmfs, u))
            }
          end
      end)

  fun wilcoxonSignedRankExactCdf {n : int, w : int} =
    translateBoundary (fn () =>
      let
        val () =
          if n < 1 then
            StatsError.fail (StatsError.InvalidInput, "wilcoxonSignedRankExactCdf: n must be >= 1")
          else if n * (n + 1) div 2 > #maxExactStates StatsLimits.default then
            StatsError.fail (StatsError.LimitExceeded, "wilcoxonSignedRankExactCdf: DP table exceeds maxExactStates")
          else ()
        val maxW = n * (n + 1) div 2
        val dp = RealArray.array (maxW + 1, 0.0)
        val () = RealArray.update (dp, 0, 1.0)
        fun loopK k =
          if k > n then ()
          else
            let
              val kMax = k * (k + 1) div 2
              fun loopW curW =
                if curW < 0 then ()
                else
                  let
                    val a = RealArray.sub (dp, curW)
                    val b = if curW >= k then RealArray.sub (dp, curW - k) else 0.0
                  in RealArray.update (dp, curW, 0.5 * (a + b)); loopW (curW - 1) end
            in loopW kMax; loopK (k + 1) end
        val () = loopK 1
      in
        if w < 0 then {cdf = 0.0, sf = 1.0, pmf = 0.0}
        else if w > maxW then {cdf = 1.0, sf = 0.0, pmf = 0.0}
        else
          let
            fun sumLe (k, acc) = if k > w then acc else sumLe (k + 1, acc + RealArray.sub (dp, k))
            fun sumGe (k, acc) = if k > maxW then acc else sumGe (k + 1, acc + RealArray.sub (dp, k))
          in
            {
              cdf = clampProb (sumLe (0, 0.0)),
              sf = clampProb (sumGe (w, 0.0)),
              pmf = clampProb (RealArray.sub (dp, w))
            }
          end
      end)

  fun siegelTukeyTest {alternative, exact, correct} (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("siegelTukeyTest.xs", xs)
        val () = checkNonEmptyFinite ("siegelTukeyTest.ys", ys)
        val nx = Vector.length xs
        val ny = Vector.length ys
        val tot = nx + ny
        val () =
          if tot < 3 then
            StatsError.fail (StatsError.InsufficientData, "siegelTukeyTest: total sample size must be >= 3")
          else ()
        (* Sort combined values with original indices *)
        val items = Array.tabulate (tot, fn i =>
          (if i < nx then Vector.sub (xs, i) else Vector.sub (ys, i - nx), i))
        val () = ArraySort.sortInPlace (fn ((a, ia), (b, ib)) =>
          case Real.compare (a, b) of EQUAL => Int.compare (ia, ib) | ord => ord) items
        (* Assign Siegel-Tukey interleaved extreme ranks to sorted positions 0..tot-1 *)
        val stPosRank = RealArray.array (tot, 0.0)
        val () =
          let
            fun assign (lo, hi, curR, leftTurn) =
              if lo > hi then ()
              else if lo = hi then RealArray.update (stPosRank, lo, Real.fromInt curR)
              else if leftTurn then (
                RealArray.update (stPosRank, lo, Real.fromInt curR);
                if lo + 1 <= hi then (
                  RealArray.update (stPosRank, hi, Real.fromInt (curR + 1));
                  if lo + 1 <= hi - 1 then
                    assign (lo + 1, hi - 1, curR + 2, false)
                  else ()
                ) else ()
              ) else (
                RealArray.update (stPosRank, hi, Real.fromInt curR);
                if lo <= hi - 1 then (
                  RealArray.update (stPosRank, lo, Real.fromInt (curR + 1));
                  if lo + 1 <= hi - 1 then
                    assign (lo + 1, hi - 1, curR + 2, true)
                  else ()
                ) else ()
              )
          in
            (* Classic Siegel-Tukey pattern: 1 at lo, 2,3 at hi, 4,5 at lo, 6,7 at hi, ... *)
            RealArray.update (stPosRank, 0, 1.0);
            let
              fun stLoop (lo, hi, r, fromHi) =
                if lo > hi then ()
                else if lo = hi then RealArray.update (stPosRank, lo, Real.fromInt r)
                else if fromHi then (
                  RealArray.update (stPosRank, hi, Real.fromInt r);
                  if hi - 1 >= lo then (
                    RealArray.update (stPosRank, hi - 1, Real.fromInt (r + 1));
                    stLoop (lo, hi - 2, r + 2, false)
                  ) else ()
                ) else (
                  RealArray.update (stPosRank, lo, Real.fromInt r);
                  if lo + 1 <= hi then (
                    RealArray.update (stPosRank, lo + 1, Real.fromInt (r + 1));
                    stLoop (lo + 2, hi, r + 2, true)
                  ) else ()
                )
            in
              stLoop (1, tot - 1, 2, true)
            end;
            let val _ = assign in () end
          end
        (* Average Siegel-Tukey ranks across tied value groups *)
        val origRanks = RealArray.array (tot, 0.0)
        val (hasTies, tieSum) =
          let
            fun grp (i, ht, ts) =
              if i >= tot then (ht, ts)
              else
                let
                  val v0 = #1 (Array.sub (items, i))
                  fun scanEnd j =
                    if j < tot andalso Real.== (#1 (Array.sub (items, j)), v0) then scanEnd (j + 1)
                    else j
                  val jEnd = scanEnd (i + 1)
                  val cnt = jEnd - i
                  val avgR =
                    let fun s (k, acc) = if k >= jEnd then acc / Real.fromInt cnt else s (k + 1, acc + RealArray.sub (stPosRank, k))
                    in s (i, 0.0) end
                  fun put k =
                    if k >= jEnd then ()
                    else (RealArray.update (origRanks, #2 (Array.sub (items, k)), avgR); put (k + 1))
                  val () = put i
                  val fc = Real.fromInt cnt
                in
                  grp (jEnd, ht orelse cnt > 1, if cnt > 1 then ts + fc * (fc * fc - 1.0) else ts)
                end
          in grp (0, false, 0.0) end
        val rX =
          let fun lp (i, acc) = if i >= nx then acc else lp (i + 1, acc + RealArray.sub (origRanks, i))
          in lp (0, 0.0) end
        val fnx = Real.fromInt nx
        val fny = Real.fromInt ny
        val fTot = Real.fromInt tot
        val u1 = rX - 0.5 * fnx * (fnx + 1.0)
        val useExact =
          if hasTies then false
          else
            case exact of
              SOME b => b andalso tot <= 60
            | NONE => tot <= 60
        val pVal =
          if useExact then
            let
              val uInt = Real.round u1
              val {cdf, sf, ...} = mannWhitneyExactCdf {n1 = nx, n2 = ny, u = uInt}
            in
              case alternative of
                Less => cdf
              | Greater => sf
              | TwoSided =>
                  if uInt * 2 = nx * ny then 1.0
                  else clampProb (2.0 * Real.min (cdf, sf))
            end
          else
            let
              val muU = 0.5 * fnx * fny
              val varU = (fnx * fny / 12.0) * ((fTot + 1.0) - tieSum / (fTot * (fTot - 1.0)))
              val () =
                if varU <= 1.0e~24 then
                  StatsError.fail (StatsError.InvalidInput, "siegelTukeyTest: all values are identical")
                else ()
              val diff = u1 - muU
              val corr =
                if not correct then 0.0
                else
                  case alternative of
                    TwoSided => if diff > 0.0 then Real.min (0.5, diff) else if diff < 0.0 then Real.max (~0.5, diff) else 0.0
                  | Greater => 0.5
                  | Less => ~0.5
              val z = (diff - corr) / Math.sqrt varU
            in normalPValue (alternative, z) end
      in
        {
          method = "Siegel-Tukey two-sample test of scale",
          statistic = u1,
          df = NONE,
          pValue = pVal,
          ci = NONE,
          estimate = SOME rX,
          nullValue = 0.5 * fnx * fny,
          alternative = alternative
        }
      end)

  fun cochranQTest blocks =
    translateBoundary (fn () =>
      let
        val b = Vector.length blocks
        val () =
          if b < 2 then
            StatsError.fail (StatsError.InsufficientData, "cochranQTest: requires at least 2 blocks")
          else ()
        val k = Vector.length (Vector.sub (blocks, 0))
        val () =
          if k < 2 then
            StatsError.fail (StatsError.InsufficientData, "cochranQTest: requires at least 2 treatments")
          else ()
        val colSums = Array.array (k, 0)
        val rowSums = Array.array (b, 0)
        val () =
          let
            fun rLp i =
              if i >= b then ()
              else
                let
                  val row = Vector.sub (blocks, i)
                  val () =
                    if Vector.length row <> k then
                      StatsError.fail (StatsError.ShapeMismatch, "cochranQTest: ragged block rows")
                    else ()
                  fun cLp (j, rs) =
                    if j >= k then Array.update (rowSums, i, rs)
                    else
                      let val v = Vector.sub (row, j)
                      in
                        if v <> 0 andalso v <> 1 then
                          StatsError.fail (StatsError.InvalidInput, "cochranQTest: entries must be binary 0 or 1")
                        else (
                          Array.update (colSums, j, Array.sub (colSums, j) + v);
                          cLp (j + 1, rs + v)
                        )
                      end
                in cLp (0, 0); rLp (i + 1) end
          in rLp 0 end
        val fk = Real.fromInt k
        val (sumT, sumT2) =
          let
            fun lp (j, s1, s2) =
              if j >= k then (s1, s2)
              else let val t = Real.fromInt (Array.sub (colSums, j)) in lp (j + 1, s1 + t, s2 + t * t) end
          in lp (0, 0.0, 0.0) end
        val (sumL, sumL2) =
          let
            fun lp (i, s1, s2) =
              if i >= b then (s1, s2)
              else let val l = Real.fromInt (Array.sub (rowSums, i)) in lp (i + 1, s1 + l, s2 + l * l) end
          in lp (0, 0.0, 0.0) end
        val denom = fk * sumL - sumL2
        val () =
          if denom <= 0.0 then
            StatsError.fail (StatsError.InsufficientData, "cochranQTest: no discordant blocks (all rows identical)")
          else ()
        val qStat = Real.max (0.0, (fk - 1.0) * (fk * sumT2 - sumT * sumT) / denom)
        val df = fk - 1.0
        val pVal = clampProb (Dist.sf (Dist.ChiSquare {df = df}) qStat)
      in
        {
          method = "Cochran's Q test",
          statistic = qStat,
          df = SOME df,
          pValue = pVal,
          ci = NONE,
          estimate = NONE,
          nullValue = 0.0,
          alternative = Greater
        }
      end)
end
