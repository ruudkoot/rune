(* R-compatible statistical computing: Welford moments, Hyndman-Fan R1..R9
   quantiles, Tukey notched boxplots, histograms, 1D/2D KDE with Silverman,
   Scott, and Sheather-Jones bandwidths, ECDF + DKW band, Q-Q plots, centered
   Chebyshev/Householder QR OLS/polynomial regression, and Cleveland LOESS. *)

(* Implements: STATS_DESC *)
structure Stats :> STATS_DESC =
struct
  datatype quantile_type = R1 | R2 | R3 | R4 | R5 | R6 | R7 | R8 | R9

  datatype bin_rule =
      FreedmanDiaconis
    | Scott
    | Sturges
    | Doane
    | FixedBins of int
    | ExplicitEdges of real vector

  datatype kernel =
      GaussianKernel
    | EpanechnikovKernel
    | TriangularKernel
    | CosineKernel

  datatype bw_rule =
      Silverman
    | SheatherJones
    | ScottBw
    | FixedBw of real

  type summary = {
    n : int,
    mean : real,
    variance : real,
    sd : real,
    skewness : real,
    kurtosis : real,
    min : real,
    q25 : real,
    median : real,
    q75 : real,
    max : real,
    iqr : real,
    mad : real
  }

  type boxplot_stats = {
    n : int,
    loWhisker : real,
    q25 : real,
    median : real,
    q75 : real,
    hiWhisker : real,
    notchLo : real,
    notchHi : real,
    outliers : real vector
  }

  type ols_fit = {
    intercept : real,
    slope : real,
    rSquared : real,
    adjRSquared : real,
    residualSe : real,
    df : int,
    slopeSe : real,
    slopeTStat : real,
    slopePValue : real,
    predict : real -> {
      mean : real,
      ci95Lo : real,
      ci95Hi : real,
      pi95Lo : real,
      pi95Hi : real
    }
  }

  type poly_fit = {
    degree : int,
    coeffs : real vector,
    rSquared : real,
    residualSe : real,
    predict : real -> {mean : real, ci95Lo : real, ci95Hi : real}
  }

  type loess_fit = {
    span : real,
    degree : int,
    robustIters : int,
    eval : real -> {mean : real, se : real}
  }

  val invSqrtTwoPi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val zCrit95 = Dist.quantile stdNormal 0.975

  (* ---- Validation & deterministic O(n log n) merge sort ---- *)

  fun validateFinite (name : string, xs : real vector) : unit =
    let
      val n = Vector.length xs
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (Vector.sub (xs, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite value in input")
        else loop (i + 1)
    in
      loop 0
    end

  fun sortReals (xs : real vector) : real vector =
    let
      val n = Vector.length xs
    in
      if n <= 1 then xs
      else
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (xs, i))
        in
          ArraySort.sortInPlace Real.compare arr;
          Array.vector arr
        end
    end

  fun sortByKey (keys : real vector, vals : 'a vector) : (real * 'a) vector =
    let
      val n = Vector.length keys
      val arr = Array.tabulate (n, fn i => (Vector.sub (keys, i), Vector.sub (vals, i)))
    in
      ArraySort.sort (fn ((a, _), (b, _)) => Real.compare (a, b)) arr;
      Array.vector arr
    end

  (* O(n) in-place 3-way quickselect for the k-th smallest finite real, falling back
     to ArraySort.sortInPlace if recursion depth exceeds 2 * log2(n). *)
  fun selectKthReal (arr : real array, k : int) : real =
    let
      val n = Array.length arr
      fun swap (i, j) =
        let val tmp = Array.sub (arr, i)
        in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, tmp) end
      fun median3 (a, b, c) =
        let
          val va = Array.sub (arr, a)
          val vb = Array.sub (arr, b)
          val vc = Array.sub (arr, c)
        in
          if va < vb then
            if vb < vc then vb else if va < vc then vc else va
          else
            if va < vc then va else if vb < vc then vc else vb
        end
      fun sel (lo, hi, depth) =
        if lo >= hi then Array.sub (arr, lo)
        else if depth <= 0 then
          (ArraySort.sortSliceInPlace Real.compare (arr, lo, hi - lo + 1);
           Array.sub (arr, k))
        else
          let
            val span = hi - lo
            val q4 = span div 4
            val piv = median3 (lo + q4, lo + span div 2, hi - q4)
            fun part (lt, i, gt) =
              if i > gt then (lt, gt)
              else
                let val v = Array.sub (arr, i)
                in
                  if v < piv then (swap (lt, i); part (lt + 1, i + 1, gt))
                  else if v > piv then (swap (i, gt); part (lt, i, gt - 1))
                  else part (lt, i + 1, gt)
                end
            val (lt, gt) = part (lo, lo, hi)
          in
            if k < lt then sel (lo, lt - 1, depth - 1)
            else if k > gt then sel (gt + 1, hi, depth - 1)
            else piv
          end
      fun maxDepth (m, d) = if m <= 1 then d else maxDepth (m div 2, d + 2)
    in
      sel (0, n - 1, maxDepth (n, 8))
    end

  (* ---- Hyndman-Fan R1..R9 quantiles ---- *)

  fun quantileSorted (qt : quantile_type, s : real vector, p : real) : real =
    let
      val () =
        if not (Real.isFinite p) then
          StatsError.fail (StatsError.NonFiniteInput, "quantile: probability p must be finite")
        else if p < 0.0 orelse p > 1.0 then
          StatsError.fail (StatsError.InvalidInput, "quantile: probability p must lie in [0, 1]")
        else ()
      val n = Vector.length s
      val fnr = Real.fromInt n
      fun at1 k =
        let val kc = if k < 1 then 1 else if k > n then n else k
        in Vector.sub (s, kc - 1) end
    in
      case qt of
        R1 =>
          if Real.== (p, 0.0) then at1 1
          else at1 (Real.ceil (fnr * p))
      | R2 =>
          if Real.== (p, 0.0) then at1 1
          else if Real.== (p, 1.0) then at1 n
          else
            let
              val h = fnr * p
              val jf = Real.realFloor h
              val j = Real.floor h
            in
              if Real.== (h, jf) then 0.5 * (at1 j + at1 (j + 1))
              else at1 (j + 1)
            end
      | R3 =>
          (* NumPy closest_observation: 0-based virtual index n*p - 1.5 with ties to even 0-based index. *)
          let
            val vIdx = fnr * p - 1.5
            val idx0 =
              if vIdx < 0.0 then 0
              else
                let
                  val jf = Real.realFloor vIdx
                  val j = Real.floor vIdx
                in
                  if Real.== (vIdx, jf) andalso (j mod 2) = 0 then j
                  else j + 1
                end
            val clamped = if idx0 < 0 then 0 else if idx0 >= n then n - 1 else idx0
          in
            Vector.sub (s, clamped)
          end
      | _ =>
          let
            val m =
              case qt of
                R4 => 0.0
              | R5 => 0.5
              | R6 => p
              | R7 => 1.0 - p
              | R8 => (p + 1.0) / 3.0
              | R9 => 0.25 * p + 0.375
              | _ => 0.0
            val h = fnr * p + m
          in
            if h <= 1.0 then at1 1
            else if h >= fnr then at1 n
            else
              let
                val j = Real.floor h
                val g = h - Real.fromInt j
              in
                (1.0 - g) * at1 j + g * at1 (j + 1)
              end
          end
    end

  fun quantile (qt : quantile_type) (xs : real vector, p : real) : real =
    let
      val () =
        if Vector.length xs = 0 then
          StatsError.fail (StatsError.EmptyData, "quantile: empty sample")
        else ()
      val () = validateFinite ("quantile", xs)
      val s = sortReals xs
    in
      quantileSorted (qt, s, p)
    end

  fun quantiles (qt : quantile_type) (xs : real vector, ps : real vector) : real vector =
    let
      val () =
        if Vector.length xs = 0 then
          StatsError.fail (StatsError.EmptyData, "quantiles: empty sample")
        else ()
      val () = validateFinite ("quantiles", xs)
      val s = sortReals xs
    in
      Vector.tabulate (Vector.length ps, fn i => quantileSorted (qt, s, Vector.sub (ps, i)))
    end

  (* ---- Welford / Pebay descriptive summary ---- *)

  fun welfordMeanVar (xs : real vector) : real * real * real =
    let
      val n = Vector.length xs
      fun loop (i, mean, m2) =
        if i >= n then (mean, m2)
        else
          let
            val x = Vector.sub (xs, i)
            val delta = x - mean
            val mean' = mean + delta / Real.fromInt (i + 1)
            val delta2 = x - mean'
          in
            loop (i + 1, mean', m2 + delta * delta2)
          end
      val (mean, m2) = loop (0, 0.0, 0.0)
      val varSample = if n <= 1 then 0.0 else m2 / Real.fromInt (n - 1)
    in
      (mean, varSample, m2)
    end

  fun summarize (xs : real vector) : summary =
    let
      val n = Vector.length xs
      val () = if n = 0 then StatsError.fail (StatsError.EmptyData, "summarize: empty sample") else ()
      val () = validateFinite ("summarize", xs)
      val s = sortReals xs
      val (mean, variance, m2) = welfordMeanVar xs
      val sd = Math.sqrt variance
      val fnr = Real.fromInt n
      fun momentsLoop (i, s3, s4) =
        if i >= n then (s3, s4)
        else
          let
            val d = Vector.sub (xs, i) - mean
            val d2 = d * d
          in
            momentsLoop (i + 1, s3 + d2 * d, s4 + d2 * d2)
          end
      val (s3, s4) = momentsLoop (0, 0.0, 0.0)
      val m2Pop = m2 / fnr
      val (skewness, kurtosis) =
        if m2Pop <= 0.0 then (0.0, 0.0)
        else
          let
            val sdPop = Math.sqrt m2Pop
            val sk = (s3 / fnr) / (m2Pop * sdPop)
            val ku = (s4 / fnr) / (m2Pop * m2Pop) - 3.0
          in
            (sk, ku)
          end
      val q25 = quantileSorted (R7, s, 0.25)
      val med = quantileSorted (R7, s, 0.5)
      val q75 = quantileSorted (R7, s, 0.75)
      val absDevs = sortReals (Vector.tabulate (n, fn i => Real.abs (Vector.sub (s, i) - med)))
      val mad = quantileSorted (R7, absDevs, 0.5)
    in
      {n = n,
       mean = mean,
       variance = variance,
       sd = sd,
       skewness = skewness,
       kurtosis = kurtosis,
       min = Vector.sub (s, 0),
       q25 = q25,
       median = med,
       q75 = q75,
       max = Vector.sub (s, n - 1),
       iqr = q75 - q25,
       mad = mad}
    end

  (* ---- Tukey notched boxplot ---- *)

  fun boxplot (xs : real vector) : boxplot_stats =
    let
      val n = Vector.length xs
      val () = if n = 0 then StatsError.fail (StatsError.EmptyData, "boxplot: empty sample") else ()
      val () = validateFinite ("boxplot", xs)
      val s = sortReals xs
      val q25 = quantileSorted (R7, s, 0.25)
      val med = quantileSorted (R7, s, 0.5)
      val q75 = quantileSorted (R7, s, 0.75)
      val iqr = q75 - q25
      val loFence = q25 - 1.5 * iqr
      val hiFence = q75 + 1.5 * iqr

      fun findLo i =
        if i >= n then Vector.sub (s, 0)
        else if Vector.sub (s, i) >= loFence then Vector.sub (s, i)
        else findLo (i + 1)
      fun findHi i =
        if i < 0 then Vector.sub (s, n - 1)
        else if Vector.sub (s, i) <= hiFence then Vector.sub (s, i)
        else findHi (i - 1)

      val loWhisker = findLo 0
      val hiWhisker = findHi (n - 1)
      fun collectOut (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val v = Vector.sub (s, i)
          in
            if v < loFence orelse v > hiFence then collectOut (i + 1, v :: acc)
            else collectOut (i + 1, acc)
          end
      val outliers = collectOut (0, [])
      val notchHalf = 1.58 * iqr / Math.sqrt (Real.fromInt n)
    in
      {n = n,
       loWhisker = loWhisker,
       q25 = q25,
       median = med,
       q75 = q75,
       hiWhisker = hiWhisker,
       notchLo = med - notchHalf,
       notchHi = med + notchHalf,
       outliers = outliers}
    end

  (* ---- Histogram ---- *)

  fun histogram (rule : bin_rule) (xs : real vector) =
    let
      val n = Vector.length xs
      val () = if n = 0 then StatsError.fail (StatsError.EmptyData, "histogram: empty sample") else ()
      val () = validateFinite ("histogram", xs)
      val s = sortReals xs
      val xmin = Vector.sub (s, 0)
      val xmax = Vector.sub (s, n - 1)
      val span = xmax - xmin
      val fnr = Real.fromInt n

      fun uniformEdges (k : int) : real vector =
        let
          val (lo, hi) = if span > 0.0 then (xmin, xmax) else (xmin - 0.5, xmax + 0.5)
          val step = (hi - lo) / Real.fromInt k
        in
          Vector.tabulate (k + 1, fn i => if i = k then hi else lo + Real.fromInt i * step)
        end

      val edges =
        case rule of
          ExplicitEdges es =>
            let
              val m = Vector.length es
              val () =
                if m < 2 then
                  StatsError.fail (StatsError.InvalidInput, "histogram: ExplicitEdges needs at least 2 edges")
                else ()
              fun chk i =
                if i >= m then ()
                else
                  let val e = Vector.sub (es, i)
                  in
                    if not (Real.isFinite e) then
                      StatsError.fail (StatsError.NonFiniteInput, "histogram: non-finite edge")
                    else if i > 0 andalso e <= Vector.sub (es, i - 1) then
                      StatsError.fail (StatsError.InvalidInput, "histogram: ExplicitEdges must be strictly increasing")
                    else chk (i + 1)
                  end
              val () = chk 0
            in
              es
            end
        | FixedBins k =>
            if k < 1 then StatsError.fail (StatsError.InvalidInput, "histogram: FixedBins must be >= 1")
            else uniformEdges k
        | Sturges =>
            let
              val k = Int.max (1, Real.ceil (Math.ln fnr / Math.ln 2.0 + 1.0))
            in
              uniformEdges (Int.min (k, 10000))
            end
        | Scott =>
            let
              val (_, varS, _) = welfordMeanVar xs
              val sd = Math.sqrt varS
              val h = 3.49 * sd * Math.pow (fnr, ~1.0 / 3.0)
              val k =
                if span <= 0.0 orelse h <= 0.0 then 1
                else Int.max (1, Int.min (10000, Real.ceil (span / h)))
            in
              uniformEdges k
            end
        | FreedmanDiaconis =>
            let
              val iqr = quantileSorted (R7, s, 0.75) - quantileSorted (R7, s, 0.25)
              val hFd = 2.0 * iqr * Math.pow (fnr, ~1.0 / 3.0)
              val h =
                if hFd > 0.0 then hFd
                else
                  let val (_, varS, _) = welfordMeanVar xs
                  in 3.49 * Math.sqrt varS * Math.pow (fnr, ~1.0 / 3.0) end
              val k =
                if span <= 0.0 orelse h <= 0.0 then 1
                else Int.max (1, Int.min (10000, Real.ceil (span / h)))
            in
              uniformEdges k
            end
        | Doane =>
            let
              val k =
                if n <= 2 then 1
                else
                  let
                    val summ = summarize xs
                    val g1 = #skewness summ
                    val sigG1 = Math.sqrt (6.0 * Real.fromInt (n - 2)
                                           / (Real.fromInt (n + 1) * Real.fromInt (n + 3)))
                    val ln2 = Math.ln 2.0
                    val raw = 1.0 + Math.ln fnr / ln2 + Math.ln (1.0 + Real.abs g1 / sigG1) / ln2
                  in
                    Int.max (1, Int.min (10000, Real.round raw))
                  end
            in
              uniformEdges k
            end

      val numBins = Vector.length edges - 1
      val countsArr = Array.array (numBins, 0)
      val eFirst = Vector.sub (edges, 0)
      val eLast = Vector.sub (edges, numBins)

      fun findBin x =
        if x < eFirst orelse x > eLast then ~1
        else if Real.== (x, eLast) then numBins - 1
        else BinarySearch.partitionPoint (fn j => Vector.sub (edges, j) <= x) (1, numBins) - 1

      fun tally (i, total) =
        if i >= n then total
        else
          let val b = findBin (Vector.sub (xs, i))
          in
            if b >= 0 then
              (Array.update (countsArr, b, Array.sub (countsArr, b) + 1);
               tally (i + 1, total + 1))
            else
              tally (i + 1, total)
          end
      val totalInBins = tally (0, 0)
      val counts = Array.vector countsArr
      val densities = Vector.tabulate (numBins, fn i =>
        if totalInBins = 0 then 0.0
        else
          let val w = Vector.sub (edges, i + 1) - Vector.sub (edges, i)
          in Real.fromInt (Vector.sub (counts, i)) / (Real.fromInt totalInBins * w) end)
    in
      {edges = edges, counts = counts, densities = densities}
    end

  (* ---- 1D and 2D Kernel Density Estimation ---- *)

  fun evalKernel (k : kernel, u : real) : real =
    case k of
      GaussianKernel => invSqrtTwoPi * Math.exp (~0.5 * u * u)
    | EpanechnikovKernel =>
        if Real.abs u <= 1.0 then 0.75 * (1.0 - u * u) else 0.0
    | TriangularKernel =>
        if Real.abs u <= 1.0 then 1.0 - Real.abs u else 0.0
    | CosineKernel =>
        if Real.abs u <= 1.0 then (0.25 * Math.pi) * Math.cos (0.5 * Math.pi * u) else 0.0

  (* Sheather-Jones (1991) solve-the-equation plug-in bandwidth. *)
  fun sheatherJonesBw (sorted : real vector, sd : real, iqr : real) : real =
    let
      val n = Vector.length sorted
      val fnr = Real.fromInt n
      val lam = if iqr > 0.0 then iqr else sd
      val hSilv =
        let val sEff = if iqr > 0.0 then Real.min (sd, iqr / 1.34) else sd
        in 0.9 * sEff * Math.pow (fnr, ~0.2) end
    in
      if lam <= 0.0 orelse hSilv <= 0.0 then 1.0
      else
        let
          (* For n > 400 use linear binning onto 400 grid points for O(n + M^2) speed. *)
          val (pts, wts) =
            if n <= 400 then
              (sorted, Vector.tabulate (n, fn _ => 1.0 / fnr))
            else
              let
                val m = 400
                val lo = Vector.sub (sorted, 0)
                val hi = Vector.sub (sorted, n - 1)
                val dx = (hi - lo) / Real.fromInt (m - 1)
                val wArr = Array.array (m, 0.0)
                fun binAll i =
                  if i >= n then ()
                  else
                    let
                      val x = Vector.sub (sorted, i)
                      val pos = (x - lo) / dx
                      val idx = Int.max (0, Int.min (m - 2, Real.floor pos))
                      val frac = pos - Real.fromInt idx
                    in
                      Array.update (wArr, idx, Array.sub (wArr, idx) + (1.0 - frac) / fnr);
                      Array.update (wArr, idx + 1, Array.sub (wArr, idx + 1) + frac / fnr);
                      binAll (i + 1)
                    end
                val () = binAll 0
                val pVec = Vector.tabulate (m, fn i => lo + Real.fromInt i * dx)
              in
                (pVec, Array.vector wArr)
              end
          val m = Vector.length pts

          fun sdHat alpha =
            let
              val invA = 1.0 / alpha
              fun outer (i, acc) =
                if i >= m then acc
                else
                  let
                    val xi = Vector.sub (pts, i)
                    val wi = Vector.sub (wts, i)
                    fun inner (j, s) =
                      if j >= m then s
                      else
                        let
                          val u = (xi - Vector.sub (pts, j)) * invA
                          val u2 = u * u
                        in
                          if u2 > 64.0 then inner (j + 1, s)
                          else
                            let
                              val phi = invSqrtTwoPi * Math.exp (~0.5 * u2)
                              val phi4 = (u2 * u2 - 6.0 * u2 + 3.0) * phi
                            in
                              inner (j + 1, s + Vector.sub (wts, j) * phi4)
                            end
                        end
                  in
                    outer (i + 1, acc + wi * inner (0, 0.0))
                  end
              val total = outer (0, 0.0)
              val a5 = alpha * alpha * alpha * alpha * alpha
            in
              total / a5
            end

          fun tdHat beta =
            let
              val invB = 1.0 / beta
              fun outer (i, acc) =
                if i >= m then acc
                else
                  let
                    val xi = Vector.sub (pts, i)
                    val wi = Vector.sub (wts, i)
                    fun inner (j, s) =
                      if j >= m then s
                      else
                        let
                          val u = (xi - Vector.sub (pts, j)) * invB
                          val u2 = u * u
                        in
                          if u2 > 64.0 then inner (j + 1, s)
                          else
                            let
                              val phi = invSqrtTwoPi * Math.exp (~0.5 * u2)
                              val phi6 = (u2 * (u2 * (u2 - 15.0) + 45.0) - 15.0) * phi
                            in
                              inner (j + 1, s + Vector.sub (wts, j) * phi6)
                            end
                        end
                  in
                    outer (i + 1, acc + wi * inner (0, 0.0))
                  end
              val total = outer (0, 0.0)
              val b2 = beta * beta
              val b7 = b2 * b2 * b2 * beta
            in
              ~(total / b7)
            end

          val a0 = 0.920 * lam * Math.pow (fnr, ~1.0 / 7.0)
          val b0 = 0.912 * lam * Math.pow (fnr, ~1.0 / 9.0)
          val sVal = sdHat a0
          val tVal = tdHat b0
        in
          if sVal <= 0.0 orelse tVal <= 0.0 orelse not (Real.isFinite sVal) orelse not (Real.isFinite tVal) then
            hSilv
          else
            let
              val cAlpha = 1.357 * Math.pow (sVal / tVal, 1.0 / 7.0)
              val invTwoSqrtPiN = 1.0 / (2.0 * Math.sqrt Math.pi * fnr)
              fun fObj h =
                let
                  val al = cAlpha * Math.pow (h, 5.0 / 7.0)
                  val sh = sdHat al
                in
                  if sh <= 0.0 orelse not (Real.isFinite sh) then ~1.0
                  else Math.pow (invTwoSqrtPiN / sh, 0.2) - h
                end
              val hLo0 = 0.05 * hSilv
              val hHi0 = 4.0 * hSilv
              val fLo0 = fObj hLo0
              val fHi0 = fObj hHi0
              fun bisect (iter, lo, hi, fLo) =
                if iter >= 48 orelse hi - lo <= 1.0e~10 * Real.max (1.0, lo) then
                  0.5 * (lo + hi)
                else
                  let
                    val mid = 0.5 * (lo + hi)
                    val fMid = fObj mid
                  in
                    if fMid * fLo <= 0.0 then bisect (iter + 1, lo, mid, fLo)
                    else bisect (iter + 1, mid, hi, fMid)
                  end
            in
              if fLo0 * fHi0 <= 0.0 then bisect (0, hLo0, hHi0, fLo0)
              else hSilv
            end
        end
    end

  fun kde1d {kernel, bandwidth, gridSize, range} (xs : real vector) =
    let
      val n = Vector.length xs
      val () =
        if gridSize < 2 then StatsError.fail (StatsError.InvalidConfig, "kde1d: gridSize must be >= 2")
        else ()
      val () = if n = 0 then StatsError.fail (StatsError.EmptyData, "kde1d: empty sample") else ()
      val () = validateFinite ("kde1d", xs)
      val s = sortReals xs
      val xmin = Vector.sub (s, 0)
      val xmax = Vector.sub (s, n - 1)
      val fnr = Real.fromInt n
      val bw =
        case bandwidth of
          FixedBw h =>
            if not (Real.isFinite h) then
              StatsError.fail (StatsError.NonFiniteInput, "kde1d: FixedBw must be finite")
            else if h <= 0.0 then
              StatsError.fail (StatsError.InvalidConfig, "kde1d: FixedBw must be > 0")
            else h
        | _ =>
            let
              val () =
                if n < 2 then
                  StatsError.fail (StatsError.InsufficientData, "kde1d: automatic bandwidth requires at least 2 points")
                else ()
              val (_, varS, _) = welfordMeanVar xs
              val sd = Math.sqrt varS
              val iqr = quantileSorted (R7, s, 0.75) - quantileSorted (R7, s, 0.25)
              val fallback = if sd > 0.0 then sd else 1.0
            in
              case bandwidth of
                ScottBw =>
                  let val h = 1.06 * fallback * Math.pow (fnr, ~0.2)
                  in if h > 0.0 then h else 1.0 end
              | Silverman =>
                  let
                    val spread = if iqr > 0.0 andalso sd > 0.0 then Real.min (sd, iqr / 1.34) else fallback
                    val h = 0.9 * spread * Math.pow (fnr, ~0.2)
                  in if h > 0.0 then h else 1.0 end
              | SheatherJones => sheatherJonesBw (s, fallback, iqr)
              | FixedBw h => h
            end
      val (lo, hi) =
        case range of
          SOME (a, b) =>
            if not (Real.isFinite a) orelse not (Real.isFinite b) then
              StatsError.fail (StatsError.NonFiniteInput, "kde1d: range bounds must be finite")
            else if a >= b then
              StatsError.fail (StatsError.InvalidConfig, "kde1d: range must satisfy lo < hi")
            else (a, b)
        | NONE => (xmin - 3.0 * bw, xmax + 3.0 * bw)
      val step = (hi - lo) / Real.fromInt (gridSize - 1)
      val gridXs = Vector.tabulate (gridSize, fn i =>
        if i = gridSize - 1 then hi else lo + Real.fromInt i * step)
      val norm = 1.0 / (fnr * bw)
      val invBw = 1.0 / bw
      val densities = Vector.tabulate (gridSize, fn j =>
        let
          val xj = Vector.sub (gridXs, j)
          fun sumLoop (i, acc) =
            if i >= n then acc
            else sumLoop (i + 1, acc + evalKernel (kernel, (xj - Vector.sub (xs, i)) * invBw))
        in
          norm * sumLoop (0, 0.0)
        end)
    in
      {xs = gridXs, densities = densities, bw = bw}
    end

  fun kde2d {gridX, gridY, xRange, yRange} (xs : real vector, ys : real vector) =
    let
      val n = Vector.length xs
      val () =
        if n <> Vector.length ys then
          StatsError.fail (StatsError.ShapeMismatch, "kde2d: xs and ys must have equal length")
        else if n = 0 then
          StatsError.fail (StatsError.EmptyData, "kde2d: empty sample")
        else if n < 2 then
          StatsError.fail (StatsError.InsufficientData, "kde2d: requires at least 2 points")
        else if gridX < 2 orelse gridY < 2 then
          StatsError.fail (StatsError.InvalidConfig, "kde2d: gridX and gridY must be >= 2")
        else ()
      val () = validateFinite ("kde2d.xs", xs)
      val () = validateFinite ("kde2d.ys", ys)
      val sx = sortReals xs
      val sy = sortReals ys
      val (_, varX, _) = welfordMeanVar xs
      val (_, varY, _) = welfordMeanVar ys
      val sdX = Math.sqrt varX
      val sdY = Math.sqrt varY
      val fnr = Real.fromInt n
      val nPow = Math.pow (fnr, ~1.0 / 6.0)
      val bwX = (if sdX > 0.0 then sdX else 1.0) * nPow
      val bwY = (if sdY > 0.0 then sdY else 1.0) * nPow
      val (xLo, xHi) =
        case xRange of
          SOME (a, b) =>
            if not (Real.isFinite a) orelse not (Real.isFinite b) then
              StatsError.fail (StatsError.NonFiniteInput, "kde2d: non-finite xRange")
            else if a >= b then
              StatsError.fail (StatsError.InvalidConfig, "kde2d: invalid xRange")
            else (a, b)
        | NONE => (Vector.sub (sx, 0) - 3.0 * bwX, Vector.sub (sx, n - 1) + 3.0 * bwX)
      val (yLo, yHi) =
        case yRange of
          SOME (a, b) =>
            if not (Real.isFinite a) orelse not (Real.isFinite b) then
              StatsError.fail (StatsError.NonFiniteInput, "kde2d: non-finite yRange")
            else if a >= b then
              StatsError.fail (StatsError.InvalidConfig, "kde2d: invalid yRange")
            else (a, b)
        | NONE => (Vector.sub (sy, 0) - 3.0 * bwY, Vector.sub (sy, n - 1) + 3.0 * bwY)
      val stepX = (xHi - xLo) / Real.fromInt (gridX - 1)
      val stepY = (yHi - yLo) / Real.fromInt (gridY - 1)
      val gXs = Vector.tabulate (gridX, fn i => if i = gridX - 1 then xHi else xLo + Real.fromInt i * stepX)
      val gYs = Vector.tabulate (gridY, fn i => if i = gridY - 1 then yHi else yLo + Real.fromInt i * stepY)
      val invBx = 1.0 / bwX
      val invBy = 1.0 / bwY
      val norm = 1.0 / (fnr * 2.0 * Math.pi * bwX * bwY)
      val z = Vector.tabulate (gridX * gridY, fn idx =>
        let
          val iy = idx div gridX
          val ix = idx mod gridX
          val gx = Vector.sub (gXs, ix)
          val gy = Vector.sub (gYs, iy)
          fun sumLoop (k, acc) =
            if k >= n then acc
            else
              let
                val ux = (gx - Vector.sub (xs, k)) * invBx
                val uy = (gy - Vector.sub (ys, k)) * invBy
              in
                sumLoop (k + 1, acc + Math.exp (~0.5 * (ux * ux + uy * uy)))
              end
        in
          norm * sumLoop (0, 0.0)
        end)
    in
      {xs = gXs, ys = gYs, z = z, bwX = bwX, bwY = bwY}
    end

  (* ---- ECDF + 95% DKW simultaneous band ---- *)

  fun ecdf (xs : real vector) =
    let
      val n = Vector.length xs
      val () = if n = 0 then StatsError.fail (StatsError.EmptyData, "ecdf: empty sample") else ()
      val () = validateFinite ("ecdf", xs)
      val s = sortReals xs
      val fnr = Real.fromInt n
      fun collect (i, accX, accP) =
        if i >= n then (Vector.fromList (List.rev accX), Vector.fromList (List.rev accP))
        else
          let
            val xi = Vector.sub (s, i)
            fun advance j =
              if j < n andalso Real.== (Vector.sub (s, j), xi) then advance (j + 1)
              else j
            val jNext = advance (i + 1)
          in
            collect (jNext, xi :: accX, (Real.fromInt jNext / fnr) :: accP)
          end
      val (ux, up) = collect (0, [], [])
      val dkw = Math.sqrt (Math.ln (2.0 / 0.05) / (2.0 * fnr))
    in
      {xs = ux, ps = up, dkwBand95 = dkw}
    end

  (* ---- Q-Q plots ---- *)

  fun qqDist (d : Dist.t) (xs : real vector) =
    let
      val n = Vector.length xs
      val () =
        if n = 0 then StatsError.fail (StatsError.EmptyData, "qqDist: empty sample")
        else if n < 2 then StatsError.fail (StatsError.InsufficientData, "qqDist: requires at least 2 points")
        else ()
      val () = validateFinite ("qqDist", xs)
      val s = sortReals xs
      val fnr = Real.fromInt n
      val theoretical = Vector.tabulate (n, fn i =>
        let val p = (Real.fromInt i + 0.625) / (fnr + 0.25)
        in Dist.quantile d p end)
      val z25 = Dist.quantile d 0.25
      val z75 = Dist.quantile d 0.75
      val q25 = quantileSorted (R7, s, 0.25)
      val q75 = quantileSorted (R7, s, 0.75)
      val slope =
        if Real.== (z75, z25) then 0.0
        else (q75 - q25) / (z75 - z25)
      val intercept = q25 - slope * z25
    in
      {theoretical = theoretical, sample = s, intercept = intercept, slope = slope}
    end

  fun qqNormal (xs : real vector) =
    let
      val base = qqDist stdNormal xs
      val n = Vector.length xs
      val fnr = Real.fromInt n
      val theo = #theoretical base
      val slope = #slope base
      val intercept = #intercept base
      val scale = Real.abs slope
      val loArr = Array.array (n, 0.0)
      val hiArr = Array.array (n, 0.0)
      fun fill i =
        if i >= n then ()
        else
          let
            val p = (Real.fromInt i + 0.625) / (fnr + 0.25)
            val zi = Vector.sub (theo, i)
            val phi = Dist.pdf stdNormal zi
            val se =
              if phi > 1.0e~300 then
                (scale / phi) * Math.sqrt (p * (1.0 - p) / fnr)
              else 0.0
            val line = intercept + slope * zi
            val half = zCrit95 * se
          in
            Array.update (loArr, i, line - half);
            Array.update (hiArr, i, line + half);
            fill (i + 1)
          end
      val () = fill 0
    in
      {theoretical = theo,
       sample = #sample base,
       intercept = intercept,
       slope = slope,
       ci95Lo = Array.vector loArr,
       ci95Hi = Array.vector hiArr}
    end

  (* ---- Pure Householder QR on RealArray/RealVector ---- *)

  exception QrSingular of string

  fun solveUpper (rMat : RealVector.vector vector, rhs : real vector) : real vector =
    let
      val p = Vector.length rMat
      val v = Array.array (p, 0.0)
      fun bwd i =
        if i < 0 then ()
        else
          let
            val row = Vector.sub (rMat, i)
            fun dot (j, acc) =
              if j >= p then acc
              else dot (j + 1, acc + RealVector.sub (row, j) * Array.sub (v, j))
            val rii = RealVector.sub (row, i)
            val () =
              if not (Real.isFinite rii) orelse Real.abs rii <= 1.0e~14 then
                raise QrSingular "singular upper triangular factor"
              else ()
          in
            Array.update (v, i, (Vector.sub (rhs, i) - dot (i + 1, 0.0)) / rii);
            bwd (i - 1)
          end
      val () = bwd (p - 1)
    in
      Array.vector v
    end

  fun solveRTranspose (rMat : RealVector.vector vector, v : real vector) : real vector =
    let
      val p = Vector.length rMat
      val w = Array.array (p, 0.0)
      fun fwd i =
        if i >= p then ()
        else
          let
            fun dot (j, acc) =
              if j >= i then acc
              else dot (j + 1, acc + RealVector.sub (Vector.sub (rMat, j), i) * Array.sub (w, j))
            val rii = RealVector.sub (Vector.sub (rMat, i), i)
            val () =
              if not (Real.isFinite rii) orelse Real.abs rii <= 1.0e~14 then
                raise QrSingular "singular upper triangular factor"
              else ()
          in
            Array.update (w, i, (Vector.sub (v, i) - dot (0, 0.0)) / rii);
            fwd (i + 1)
          end
      val () = fwd 0
    in
      Array.vector w
    end

  fun householderQr (m : int, p : int, entry : int * int -> real, rhs : real vector)
      : {coeffs : real vector, rMatrix : RealVector.vector vector, rss : real} =
    if m < p orelse p < 1 orelse Vector.length rhs <> m then
      raise QrSingular "incompatible dimensions for QR least squares"
    else
      let
        val a = RealArray.tabulate (m * p, fn idx => entry (idx div p, idx mod p))
        val b = RealArray.tabulate (m, fn i => Vector.sub (rhs, i))
        fun getA (i, j) = RealArray.sub (a, i * p + j)
        fun setA (i, j, v) = RealArray.update (a, i * p + j, v)
        fun neumaierStep (x : real, s : real, c : real) : real * real =
          let
            val t = s + x
            val c' = if Real.abs s >= Real.abs x then c + ((s - t) + x) else c + ((x - t) + s)
          in
            (t, c')
          end
        fun colNormFrom (k, i, mx) =
          if i >= m then
            if Real.== (mx, 0.0) then 0.0
            else
              let
                fun sumSq (r, s, c) =
                  if r >= m then mx * Math.sqrt (Real.max (0.0, s + c))
                  else
                    let
                      val u = getA (r, k) / mx
                      val (s', c') = neumaierStep (u * u, s, c)
                    in
                      sumSq (r + 1, s', c')
                    end
              in
                sumSq (k, 0.0, 0.0)
              end
          else colNormFrom (k, i + 1, Real.max (mx, Real.abs (getA (i, k))))
        fun elim k =
          if k >= p then ()
          else
            let
              val normX = colNormFrom (k, k, 0.0)
              val () =
                if not (Real.isFinite normX) orelse normX <= 1.0e~12 then
                  raise QrSingular "rank-deficient design matrix"
                else ()
              val x0 = getA (k, k)
              val beta = if x0 >= 0.0 then ~normX else normX
              val tau = (beta - x0) / beta
              val scale = x0 - beta
              fun normV i =
                if i >= m then ()
                else (setA (i, k, getA (i, k) / scale); normV (i + 1))
              val () = normV (k + 1)
              fun applyCol j =
                if j >= p then ()
                else
                  let
                    fun dot (i, s, c) =
                      if i >= m then s + c
                      else
                        let val (s', c') = neumaierStep (getA (i, k) * getA (i, j), s, c)
                        in dot (i + 1, s', c') end
                    val d = tau * dot (k + 1, getA (k, j), 0.0)
                    fun upd i =
                      if i >= m then ()
                      else (setA (i, j, getA (i, j) - d * getA (i, k)); upd (i + 1))
                  in
                    setA (k, j, getA (k, j) - d);
                    upd (k + 1);
                    applyCol (j + 1)
                  end
              fun dotB (i, s, c) =
                if i >= m then s + c
                else
                  let val (s', c') = neumaierStep (getA (i, k) * RealArray.sub (b, i), s, c)
                  in dotB (i + 1, s', c') end
              val dB = tau * dotB (k + 1, RealArray.sub (b, k), 0.0)
              fun updB i =
                if i >= m then ()
                else (RealArray.update (b, i, RealArray.sub (b, i) - dB * getA (i, k)); updB (i + 1))
            in
              applyCol (k + 1);
              RealArray.update (b, k, RealArray.sub (b, k) - dB);
              updB (k + 1);
              setA (k, k, beta);
              elim (k + 1)
            end
        val () = elim 0
        val rMat = Vector.tabulate (p, fn i =>
          RealVector.tabulate (p, fn j => if j < i then 0.0 else getA (i, j)))
        val qty = Vector.tabulate (p, fn i => RealArray.sub (b, i))
        val coeffs = solveUpper (rMat, qty)
        fun sumRss (i, s, c) =
          if i >= m then Real.max (0.0, s + c)
          else
            let
              val ri = RealArray.sub (b, i)
              val (s', c') = neumaierStep (ri * ri, s, c)
            in
              sumRss (i + 1, s', c')
            end
      in
        {coeffs = coeffs, rMatrix = rMat, rss = sumRss (p, 0.0, 0.0)}
      end

  (* ---- Centered/scaled Householder QR OLS ---- *)

  fun ols (xs : real vector, ys : real vector) : ols_fit =
    let
      val n = Vector.length xs
      val () =
        if n <> Vector.length ys then
          StatsError.fail (StatsError.ShapeMismatch, "ols: xs and ys must have equal length")
        else if n = 0 then
          StatsError.fail (StatsError.EmptyData, "ols: empty sample")
        else if n < 3 then
          StatsError.fail (StatsError.InsufficientData, "ols: requires at least 3 observations")
        else ()
      val () = validateFinite ("ols.xs", xs)
      val () = validateFinite ("ols.ys", ys)
      val fnr = Real.fromInt n
      val (xbar, _, sxx) = welfordMeanVar xs
      val (ybar, _, tss) = welfordMeanVar ys
      val () =
        if sxx <= 0.0 then
          StatsError.fail (StatsError.RankDeficient, "ols: predictor xs has zero variance")
        else ()
      val sx = Math.sqrt (sxx / fnr)
      val yCent = Vector.tabulate (n, fn i => Vector.sub (ys, i) - ybar)
      val qr =
        householderQr (n, 2, fn (i, j) =>
          if j = 0 then 1.0 else (Vector.sub (xs, i) - xbar) / sx,
          yCent)
        handle QrSingular msg => StatsError.fail (StatsError.RankDeficient, "ols: " ^ msg)
      val b0 = Vector.sub (#coeffs qr, 0)
      val b1 = Vector.sub (#coeffs qr, 1)
      val slope = b1 / sx
      val intercept = (ybar + b0) - slope * xbar
      val rss = #rss qr
      val df = n - 2
      val residualSe = Math.sqrt (rss / Real.fromInt df)
      val rSquared =
        if tss <= 0.0 then 1.0
        else
          let val r2 = 1.0 - rss / tss
          in if r2 < 0.0 then 0.0 else if r2 > 1.0 then 1.0 else r2 end
      val adjRSquared = 1.0 - (1.0 - rSquared) * Real.fromInt (n - 1) / Real.fromInt df
      val slopeSe = residualSe / Math.sqrt sxx
      val slopeTStat =
        if Real.== (slopeSe, 0.0) then
          if Real.== (slope, 0.0) then 0.0 else Real.copySign (Real.posInf, slope)
        else
          slope / slopeSe
      val tDist = Dist.StudentT {df = Real.fromInt df}
      val slopePValue =
        if not (Real.isFinite slopeTStat) then 0.0
        else 2.0 * Dist.sf tDist (Real.abs slopeTStat)
      val tCrit = Dist.quantile tDist 0.975
      fun predict x0 =
        let
          val dx = x0 - xbar
          val meanHat = (ybar + b0) + slope * dx
          val h0 = 1.0 / fnr + (dx * dx) / sxx
          val ciHalf = tCrit * residualSe * Math.sqrt h0
          val piHalf = tCrit * residualSe * Math.sqrt (1.0 + h0)
        in
          {mean = meanHat,
           ci95Lo = meanHat - ciHalf,
           ci95Hi = meanHat + ciHalf,
           pi95Lo = meanHat - piHalf,
           pi95Hi = meanHat + piHalf}
        end
    in
      {intercept = intercept,
       slope = slope,
       rSquared = rSquared,
       adjRSquared = adjRSquared,
       residualSe = residualSe,
       df = df,
       slopeSe = slopeSe,
       slopeTStat = slopeTStat,
       slopePValue = slopePValue,
       predict = predict}
    end

  (* ---- Centered Chebyshev-basis Householder QR polynomial regression ---- *)

  fun evalChebBasis (deg : int, u : real) : real vector =
    let
      val arr = Array.array (deg + 1, 0.0)
      val () = Array.update (arr, 0, 1.0)
      val () = if deg >= 1 then Array.update (arr, 1, u) else ()
      fun fill k =
        if k > deg then ()
        else
          (Array.update (arr, k, 2.0 * u * Array.sub (arr, k - 1) - Array.sub (arr, k - 2));
           fill (k + 1))
      val () = fill 2
    in
      Array.vector arr
    end

  (* Convert Chebyshev coefficients alpha[0..deg] on u = (x - mu)/s to monomial coeffs in x. *)
  fun chebToMonomial (alpha : real vector, mu : real, scale : real) : real vector =
    let
      val p = Vector.length alpha
      val deg = p - 1
      (* Build T_k(u) monomial polynomials *)
      val tPolys = Array.tabulate (p, fn _ => Array.array (p, 0.0))
      val () = Array.update (Array.sub (tPolys, 0), 0, 1.0)
      val () = if deg >= 1 then Array.update (Array.sub (tPolys, 1), 1, 1.0) else ()
      fun buildT k =
        if k > deg then ()
        else
          let
            val cur = Array.sub (tPolys, k)
            val prev1 = Array.sub (tPolys, k - 1)
            val prev2 = Array.sub (tPolys, k - 2)
            fun loop j =
              if j > deg then ()
              else
                let
                  val shift = if j > 0 then 2.0 * Array.sub (prev1, j - 1) else 0.0
                in
                  Array.update (cur, j, shift - Array.sub (prev2, j));
                  loop (j + 1)
                end
          in
            loop 0;
            buildT (k + 1)
          end
      val () = buildT 2
      (* Sum c_u = sum_k alpha[k] * T_k(u) *)
      val cU = Array.array (p, 0.0)
      fun sumCU k =
        if k > deg then ()
        else
          let
            val ak = Vector.sub (alpha, k)
            val tk = Array.sub (tPolys, k)
            fun loop j =
              if j > deg then ()
              else (Array.update (cU, j, Array.sub (cU, j) + ak * Array.sub (tk, j)); loop (j + 1))
          in
            loop 0;
            sumCU (k + 1)
          end
      val () = sumCU 0
      (* Substitute u = a0 + a1 * x where a0 = -mu/scale, a1 = 1/scale *)
      val a0 = ~mu / scale
      val a1 = 1.0 / scale
      val cX = Array.array (p, 0.0)
      val uPow = Array.array (p, 0.0)
      val () = Array.update (uPow, 0, 1.0)
      fun subst k =
        if k > deg then ()
        else
          let
            val ck = Array.sub (cU, k)
            fun addTerm j =
              if j > k then ()
              else (Array.update (cX, j, Array.sub (cX, j) + ck * Array.sub (uPow, j)); addTerm (j + 1))
            val () = addTerm 0
          in
            if k < deg then
              let
                (* Multiply uPow by (a0 + a1*x) in reverse to update in place *)
                fun mulStep j =
                  if j < 0 then ()
                  else
                    let
                      val prev = if j > 0 then a1 * Array.sub (uPow, j - 1) else 0.0
                    in
                      Array.update (uPow, j, a0 * Array.sub (uPow, j) + prev);
                      mulStep (j - 1)
                    end
              in
                mulStep (k + 1);
                subst (k + 1)
              end
            else ()
          end
      val () = subst 0
    in
      Array.vector cX
    end

  fun polyFit (deg : int) (xs : real vector, ys : real vector) : poly_fit =
    let
      val n = Vector.length xs
      val () =
        if deg < 0 then
          StatsError.fail (StatsError.InvalidConfig, "polyFit: degree must be >= 0")
        else if n <> Vector.length ys then
          StatsError.fail (StatsError.ShapeMismatch, "polyFit: xs and ys must have equal length")
        else if n = 0 then
          StatsError.fail (StatsError.EmptyData, "polyFit: empty sample")
        else if n < deg + 1 then
          StatsError.fail (StatsError.InsufficientData, "polyFit: requires at least degree + 1 points")
        else ()
      val () = validateFinite ("polyFit.xs", xs)
      val () = validateFinite ("polyFit.ys", ys)
      val (_, _, tss) = welfordMeanVar ys
    in
      if deg = 0 then
        let
          val (ybar, varY, _) = welfordMeanVar ys
          val rse = Math.sqrt varY
          val df = n - 1
          val tCrit = if df >= 1 then Dist.quantile (Dist.StudentT {df = Real.fromInt df}) 0.975 else 0.0
          val half = if df >= 1 then tCrit * rse / Math.sqrt (Real.fromInt n) else 0.0
        in
          {degree = 0,
           coeffs = Vector.fromList [ybar],
           rSquared = 0.0,
           residualSe = rse,
           predict = fn _ => {mean = ybar, ci95Lo = ybar - half, ci95Hi = ybar + half}}
        end
      else
        let
          val sx = sortReals xs
          val xmin = Vector.sub (sx, 0)
          val xmax = Vector.sub (sx, n - 1)
          val halfSpan = 0.5 * (xmax - xmin)
          val () =
            if halfSpan <= 0.0 then
              StatsError.fail (StatsError.RankDeficient, "polyFit: predictor xs is constant")
            else ()
          val mu = 0.5 * (xmin + xmax)
          val p = deg + 1
          val basisRows = Vector.tabulate (n, fn i =>
            evalChebBasis (deg, (Vector.sub (xs, i) - mu) / halfSpan))
          val qr =
            householderQr (n, p, fn (i, j) => Vector.sub (Vector.sub (basisRows, i), j), ys)
            handle QrSingular msg => StatsError.fail (StatsError.RankDeficient, "polyFit: " ^ msg)
          val alpha = #coeffs qr
          val rMat = #rMatrix qr
          val rss = #rss qr
          val df = n - p
          val residualSe = if df >= 1 then Math.sqrt (rss / Real.fromInt df) else 0.0
          val rSquared =
            if tss <= 0.0 then 1.0
            else
              let val r2 = 1.0 - rss / tss
              in if r2 < 0.0 then 0.0 else if r2 > 1.0 then 1.0 else r2 end
          val tCrit =
            if df >= 1 then Dist.quantile (Dist.StudentT {df = Real.fromInt df}) 0.975
            else 0.0
          val monoCoeffs = chebToMonomial (alpha, mu, halfSpan)
          fun predict x0 =
            let
              val phi = evalChebBasis (deg, (x0 - mu) / halfSpan)
              fun dot (k, acc) =
                if k >= p then acc
                else dot (k + 1, acc + Vector.sub (alpha, k) * Vector.sub (phi, k))
              val meanHat = dot (0, 0.0)
              val half =
                if df >= 1 then
                  let
                    val w = solveRTranspose (rMat, phi)
                    val lev = Vector.foldl (fn (wi, acc) => acc + wi * wi) 0.0 w
                  in
                    tCrit * residualSe * Math.sqrt lev
                  end
                else 0.0
            in
              {mean = meanHat, ci95Lo = meanHat - half, ci95Hi = meanHat + half}
            end
        in
          {degree = deg,
           coeffs = monoCoeffs,
           rSquared = rSquared,
           residualSe = residualSe,
           predict = predict}
        end
    end

  (* ---- Cleveland (1979) LOESS ---- *)

  fun loess {span, degree, robustIters} (xs : real vector, ys : real vector) : loess_fit =
    let
      val n = Vector.length xs
      val () =
        if n <> Vector.length ys then
          StatsError.fail (StatsError.ShapeMismatch, "loess: xs and ys must have equal length")
        else if degree < 0 orelse degree > 2 then
          StatsError.fail (StatsError.InvalidConfig, "loess: degree must be 0, 1, or 2")
        else if not (Real.isFinite span) orelse span <= 0.0 orelse span > 1.0 then
          StatsError.fail (StatsError.InvalidConfig, "loess: span must lie in (0, 1]")
        else if robustIters < 0 then
          StatsError.fail (StatsError.InvalidConfig, "loess: robustIters must be >= 0")
        else if n = 0 then
          StatsError.fail (StatsError.EmptyData, "loess: empty sample")
        else if n < degree + 2 then
          StatsError.fail (StatsError.InsufficientData, "loess: too few points for requested degree")
        else ()
      val () = validateFinite ("loess.xs", xs)
      val () = validateFinite ("loess.ys", ys)

      val q = Int.min (n, Int.max (degree + 2, Real.floor (span * Real.fromInt n)))

      (* Compute local fit at x0 returning (mean, hatDiagAtIdx_opt, sumHatSq) *)
      fun localFit (rw : real vector, x0 : real, selfIdx : int option) : real * real * real =
        let
          val dists = Vector.tabulate (n, fn i => Real.abs (Vector.sub (xs, i) - x0))
          val distArr = Array.tabulate (n, fn i => Vector.sub (dists, i))
          val hRaw = selectKthReal (distArr, q - 1)
          val h =
            if hRaw <= 0.0 then
              let
                val maxD = Vector.foldl Real.max 0.0 dists
              in
                if maxD > 0.0 then maxD else 1.0
              end
            else if q = n orelse q <= degree + 2 then
              hRaw * (1.0 + 1.0e~6)
            else
              hRaw

          fun collectActive useRobust =
            let
              fun loop (i, acc) =
                if i >= n then List.rev acc
                else
                  let
                    val u = Vector.sub (dists, i) / h
                  in
                    if u < 1.0 then
                      let
                        val t = 1.0 - u * u * u
                        val tri = t * t * t
                        val w = if useRobust then tri * Vector.sub (rw, i) else tri
                      in
                        if w > 0.0 then loop (i + 1, (i, w) :: acc)
                        else loop (i + 1, acc)
                      end
                    else loop (i + 1, acc)
                  end
            in
              loop (0, [])
            end

          val active0 = collectActive true
          val active =
            if List.length active0 >= degree + 1 then active0
            else collectActive false
          val actVec = Vector.fromList active
          val m = Vector.length actVec

          fun fitWithDeg d =
            if d = 0 orelse m <= d then
              let
                fun sumLoop (k, sw, swy, sw2) =
                  if k >= m then (sw, swy, sw2)
                  else
                    let
                      val (idx, w) = Vector.sub (actVec, k)
                    in
                      sumLoop (k + 1, sw + w, swy + w * Vector.sub (ys, idx), sw2 + w * w)
                    end
                val (sw, swy, sw2) = sumLoop (0, 0.0, 0.0, 0.0)
                val mean = if sw > 0.0 then swy / sw else Vector.sub (ys, 0)
                val hatSq = if sw > 0.0 then sw2 / (sw * sw) else 0.0
                val selfHat =
                  case selfIdx of
                    NONE => 0.0
                  | SOME si =>
                      let
                        fun findW k =
                          if k >= m then 0.0
                          else
                            let val (idx, w) = Vector.sub (actVec, k)
                            in if idx = si then (if sw > 0.0 then w / sw else 0.0) else findW (k + 1) end
                      in
                        findW 0
                      end
              in
                (mean, selfHat, hatSq)
              end
            else
              let
                val p = d + 1
                val yVec = Vector.tabulate (m, fn k =>
                  let val (idx, w) = Vector.sub (actVec, k)
                  in Math.sqrt w * Vector.sub (ys, idx) end)
                val qr = householderQr (m, p, fn (k, j) =>
                  let
                    val (idx, w) = Vector.sub (actVec, k)
                    val sw = Math.sqrt w
                    val dx = (Vector.sub (xs, idx) - x0) / h
                  in
                    if j = 0 then sw
                    else if j = 1 then sw * dx
                    else sw * dx * dx
                  end, yVec)
                val b0 = Vector.sub (#coeffs qr, 0)
                val e1 = Vector.tabulate (p, fn j => if j = 0 then 1.0 else 0.0)
                val uVec = solveRTranspose (#rMatrix qr, e1)
                val vVec = solveUpper (#rMatrix qr, uVec)
                fun hatAt (idx, w) =
                  let
                    val dx = (Vector.sub (xs, idx) - x0) / h
                    val poly =
                      if p = 2 then Vector.sub (vVec, 0) + Vector.sub (vVec, 1) * dx
                      else Vector.sub (vVec, 0) + Vector.sub (vVec, 1) * dx + Vector.sub (vVec, 2) * dx * dx
                  in
                    w * poly
                  end
                fun accumHats (k, sumSq, selfH) =
                  if k >= m then (sumSq, selfH)
                  else
                    let
                      val (idx, w) = Vector.sub (actVec, k)
                      val li = hatAt (idx, w)
                      val selfH' =
                        case selfIdx of
                          SOME si => if si = idx then li else selfH
                        | NONE => selfH
                    in
                      accumHats (k + 1, sumSq + li * li, selfH')
                    end
                val (hatSq, selfHat) = accumHats (0, 0.0, 0.0)
              in
                (b0, selfHat, hatSq)
              end
              handle QrSingular _ => fitWithDeg (d - 1)
        in
          fitWithDeg degree
        end

      fun runRobust (iter, rw) =
        if iter >= robustIters then rw
        else
          let
            val resids = Vector.tabulate (n, fn i =>
              let val (yhat, _, _) = localFit (rw, Vector.sub (xs, i), NONE)
              in Real.abs (Vector.sub (ys, i) - yhat) end)
            val s = quantileSorted (R7, sortReals resids, 0.5)
          in
            if s <= 1.0e~15 then rw
            else
              let
                val s6 = 6.0 * s
                val rwNext = Vector.tabulate (n, fn i =>
                  let val u = Vector.sub (resids, i) / s6
                  in
                    if u < 1.0 then
                      let val t = 1.0 - u * u
                      in t * t end
                    else 0.0
                  end)
              in
                runRobust (iter + 1, rwNext)
              end
          end

      val initRw = Vector.tabulate (n, fn _ => 1.0)
      val finalRw = runRobust (0, initRw)

      (* Estimate global residual scale sigma from final weighted residuals and trace(L) *)
      fun computeSigma (i, rssAcc, trL) =
        if i >= n then (rssAcc, trL)
        else
          let
            val (yhat, lii, _) = localFit (finalRw, Vector.sub (xs, i), SOME i)
            val r = Vector.sub (ys, i) - yhat
            val w = Vector.sub (finalRw, i)
          in
            computeSigma (i + 1, rssAcc + w * r * r, trL + lii)
          end
      val (rssFinal, trL) = computeSigma (0, 0.0, 0.0)
      val effDf = Real.max (1.0, Real.fromInt n - trL)
      val sigmaHat = Math.sqrt (rssFinal / effDf)

      fun eval x0 =
        let
          val (mean, _, hatSq) = localFit (finalRw, x0, NONE)
        in
          {mean = mean, se = sigmaHat * Math.sqrt (Real.max (0.0, hatSq))}
        end
    in
      {span = span, degree = degree, robustIters = robustIters, eval = eval}
    end

  (* ---- Correlations and covariance matrix ---- *)

  fun corPearson (xs : real vector, ys : real vector) : real =
    let
      val n = Vector.length xs
      val () =
        if n <> Vector.length ys then
          StatsError.fail (StatsError.ShapeMismatch, "corPearson: xs and ys must have equal length")
        else if n = 0 then
          StatsError.fail (StatsError.EmptyData, "corPearson: empty sample")
        else if n < 2 then
          StatsError.fail (StatsError.InsufficientData, "corPearson: requires at least 2 observations")
        else ()
      val () = validateFinite ("corPearson.xs", xs)
      val () = validateFinite ("corPearson.ys", ys)
      val (mx, _, sxx) = welfordMeanVar xs
      val (my, _, syy) = welfordMeanVar ys
      val () =
        if sxx <= 0.0 orelse syy <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "corPearson: zero variance in input")
        else ()
      fun sumCross (i, acc) =
        if i >= n then acc
        else sumCross (i + 1, acc + (Vector.sub (xs, i) - mx) * (Vector.sub (ys, i) - my))
      val r = sumCross (0, 0.0) / Math.sqrt (sxx * syy)
    in
      if r < ~1.0 then ~1.0 else if r > 1.0 then 1.0 else r
    end

  fun averageRanks (xs : real vector) : real vector =
    let
      val n = Vector.length xs
      val idxs = Vector.tabulate (n, fn i => i)
      val sorted = sortByKey (xs, idxs)
      val ranks = Array.array (n, 0.0)
      fun assign i =
        if i >= n then ()
        else
          let
            val xi = #1 (Vector.sub (sorted, i))
            fun findEnd j =
              if j < n andalso Real.== (#1 (Vector.sub (sorted, j)), xi) then findEnd (j + 1)
              else j
            val jEnd = findEnd (i + 1)
            val avgRank = 0.5 * (Real.fromInt (i + 1) + Real.fromInt jEnd)
            fun fill k =
              if k >= jEnd then ()
              else (Array.update (ranks, #2 (Vector.sub (sorted, k)), avgRank); fill (k + 1))
          in
            fill i;
            assign jEnd
          end
      val () = assign 0
    in
      Array.vector ranks
    end

  fun corSpearman (xs : real vector, ys : real vector) : real =
    let
      val n = Vector.length xs
      val () =
        if n <> Vector.length ys then
          StatsError.fail (StatsError.ShapeMismatch, "corSpearman: xs and ys must have equal length")
        else if n = 0 then
          StatsError.fail (StatsError.EmptyData, "corSpearman: empty sample")
        else if n < 2 then
          StatsError.fail (StatsError.InsufficientData, "corSpearman: requires at least 2 observations")
        else ()
      val () = validateFinite ("corSpearman.xs", xs)
      val () = validateFinite ("corSpearman.ys", ys)
    in
      corPearson (averageRanks xs, averageRanks ys)
    end

  fun validateSeries (opName : string, series : real vector vector) : int * int =
    let
      val p = Vector.length series
      val () =
        if p = 0 then
          StatsError.fail (StatsError.EmptyData, opName ^ ": empty variable list")
        else ()
      val n = Vector.length (Vector.sub (series, 0))
      val () =
        if n = 0 then
          StatsError.fail (StatsError.EmptyData, opName ^ ": empty observation vector")
        else if n < 2 then
          StatsError.fail (StatsError.InsufficientData, opName ^ ": requires at least 2 observations per variable")
        else ()
      fun checkAll j =
        if j >= p then ()
        else
          let val col = Vector.sub (series, j)
          in
            if Vector.length col <> n then
              StatsError.fail (StatsError.ShapeMismatch, opName ^ ": all variable vectors must have equal length")
            else (validateFinite (opName, col); checkAll (j + 1))
          end
      val () = checkAll 0
    in
      (p, n)
    end

  fun covMatrix (series : real vector vector) : RealVector.vector vector =
    let
      val (p, n) = validateSeries ("covMatrix", series)
      val stats = Vector.tabulate (p, fn j => welfordMeanVar (Vector.sub (series, j)))
      val denom = Real.fromInt (n - 1)
      val rows = Array.tabulate (p, fn _ => RealArray.array (p, 0.0))
      fun fillA a =
        if a >= p then ()
        else
          let
            val va = Vector.sub (series, a)
            val (ma, varA, _) = Vector.sub (stats, a)
            val rowA = Array.sub (rows, a)
            val () = RealArray.update (rowA, a, varA)
            fun fillB b =
              if b >= p then ()
              else
                let
                  val vb = Vector.sub (series, b)
                  val (mb, _, _) = Vector.sub (stats, b)
                  fun sumLoop (i, acc) =
                    if i >= n then acc
                    else sumLoop (i + 1, acc + (Vector.sub (va, i) - ma) * (Vector.sub (vb, i) - mb))
                  val c = sumLoop (0, 0.0) / denom
                in
                  RealArray.update (rowA, b, c);
                  RealArray.update (Array.sub (rows, b), a, c);
                  fillB (b + 1)
                end
          in
            fillB (a + 1);
            fillA (a + 1)
          end
      val () = fillA 0
    in
      Vector.tabulate (p, fn a => RealArray.vector (Array.sub (rows, a)))
    end

  fun corMatrix (series : real vector vector) : RealVector.vector vector =
    let
      val (p, n) = validateSeries ("corMatrix", series)
      val stats = Vector.tabulate (p, fn j => welfordMeanVar (Vector.sub (series, j)))
      val () =
        Vector.appi (fn (j, (_, _, m2)) =>
          if not (Real.isFinite m2) orelse m2 <= 0.0 then
            StatsError.fail (StatsError.InvalidInput,
              "corMatrix: zero variance in variable " ^ Int.toString j)
          else ()) stats
      val rows = Array.tabulate (p, fn _ => RealArray.array (p, 0.0))
      fun fillA a =
        if a >= p then ()
        else
          let
            val va = Vector.sub (series, a)
            val (ma, _, sxx) = Vector.sub (stats, a)
            val rowA = Array.sub (rows, a)
            val () = RealArray.update (rowA, a, 1.0)
            fun fillB b =
              if b >= p then ()
              else
                let
                  val vb = Vector.sub (series, b)
                  val (mb, _, syy) = Vector.sub (stats, b)
                  fun sumLoop (i, acc) =
                    if i >= n then acc
                    else sumLoop (i + 1, acc + (Vector.sub (va, i) - ma) * (Vector.sub (vb, i) - mb))
                  val rRaw = sumLoop (0, 0.0) / Math.sqrt (sxx * syy)
                  val r = if rRaw < ~1.0 then ~1.0 else if rRaw > 1.0 then 1.0 else rRaw
                in
                  RealArray.update (rowA, b, r);
                  RealArray.update (Array.sub (rows, b), a, r);
                  fillB (b + 1)
                end
          in
            fillB (a + 1);
            fillA (a + 1)
          end
      val () = fillA 0
    in
      Vector.tabulate (p, fn a => RealArray.vector (Array.sub (rows, a)))
    end
end
