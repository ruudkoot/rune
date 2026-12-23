(* Non-parametric, block, and parametric bootstrap resampling, percentile/basic/
   normal/studentized/BCa confidence intervals, jackknife estimation, and exact
   or Monte Carlo permutation tests.

   Implements: RESAMPLE *)
structure Resample :> RESAMPLE =
struct
  datatype boot_ci_kind =
      CiPercentile
    | CiBasic
    | CiNormal
    | CiStudentized
    | CiBca

  type boot_result = {
    estimate : real,
    replicates : RealVector.vector,
    bias : real,
    se : real
  }

  type jackknife_result = {
    estimate : real,
    leaveOneOut : RealVector.vector,
    bias : real,
    se : real,
    pseudoValues : RealVector.vector
  }

  val lim = StatsError.defaultLimits
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | Dist.DomainError msg => StatsError.fail (StatsError.InvalidDistribution, msg)
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  fun checkFiniteReal (name : string, x : real) : unit =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")
    else ()

  fun checkNonEmptyFinite (name : string, xs : RealVector.vector) : unit =
    let val n = RealVector.length xs
    in
      if n = 0 then StatsError.fail (StatsError.EmptyData, name ^ " must not be empty")
      else
        let
          fun loop i =
            if i >= n then ()
            else if not (Real.isFinite (RealVector.sub (xs, i))) then
              StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite value")
            else loop (i + 1)
        in
          loop 0
        end
    end

  fun checkResamples (cap : int, nResamples : int) : unit =
    if nResamples <= 0 then
      StatsError.fail (StatsError.InvalidConfig, "nResamples must be > 0")
    else if nResamples > cap then
      StatsError.fail (StatsError.LimitExceeded, "nResamples exceeds limit")
    else ()

  fun meanAndSd (xs : RealVector.vector) : real * real =
    let
      val n = RealVector.length xs
      fun loop (i, m, m2) =
        if i >= n then (m, m2)
        else
          let
            val x = RealVector.sub (xs, i)
            val d1 = x - m
            val m' = m + d1 / Real.fromInt (i + 1)
            val d2 = x - m'
          in
            loop (i + 1, m', m2 + d1 * d2)
          end
      val (m, m2) = loop (0, 0.0, 0.0)
      val sd = if n > 1 then Math.sqrt (m2 / Real.fromInt (n - 1)) else 0.0
    in
      (m, sd)
    end

  fun sortRealVec (xs : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length xs
      val arr = Array.tabulate (n, fn i => RealVector.sub (xs, i))
    in
      ArraySort.sortInPlace Real.compare arr;
      RealVector.tabulate (n, fn i => Array.sub (arr, i))
    end

  (* Normal-quantile interpolation matching R boot:::norm.inter. *)
  fun normInter (sorted : RealVector.vector, alpha : real) : real =
    let
      val r = RealVector.length sorted
      val fr = Real.fromInt r
      val rk = (fr + 1.0) * alpha
    in
      if rk <= 1.0 then RealVector.sub (sorted, 0)
      else if rk >= fr then RealVector.sub (sorted, r - 1)
      else
        let
          val k = Real.floor rk
        in
          if Real.== (rk, Real.fromInt k) then RealVector.sub (sorted, k - 1)
          else
            let
              val zAlpha = Dist.quantile stdNormal alpha
              val zK = Dist.quantile stdNormal (Real.fromInt k / (fr + 1.0))
              val zK1 = Dist.quantile stdNormal (Real.fromInt (k + 1) / (fr + 1.0))
              val tk = RealVector.sub (sorted, k - 1)
              val tk1 = RealVector.sub (sorted, k)
            in
              tk + ((zAlpha - zK) / (zK1 - zK)) * (tk1 - tk)
            end
        end
    end

  fun jackknife (stat : RealVector.vector -> real) (data : RealVector.vector) : jackknife_result =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("jackknife.data", data)
        val n = RealVector.length data
        val () = if n < 2 then
          StatsError.fail (StatsError.InsufficientData, "jackknife requires at least 2 observations")
        else ()
        val est = stat data
        val () = checkFiniteReal ("jackknife.estimate", est)
        val buf = RealArray.array (n - 1, 0.0)
        val loo = RealVector.tabulate (n, fn skip =>
          let
            fun fill (i, j) =
              if i >= n then ()
              else if i = skip then fill (i + 1, j)
              else (RealArray.update (buf, j, RealVector.sub (data, i)); fill (i + 1, j + 1))
            val () = fill (0, 0)
            val v = stat (RealArray.vector buf)
            val () = checkFiniteReal ("jackknife.leaveOneOut", v)
          in
            v
          end)
        val (looMean, _) = meanAndSd loo
        val fnr = Real.fromInt n
        val bias = (fnr - 1.0) * (looMean - est)
        val ss = RealVector.foldl (fn (v, acc) =>
          let val d = v - looMean in acc + d * d end) 0.0 loo
        val se = Math.sqrt (((fnr - 1.0) / fnr) * ss)
        val pseudoValues = RealVector.tabulate (n, fn i =>
          fnr * est - (fnr - 1.0) * RealVector.sub (loo, i))
      in
        {
          estimate = est,
          leaveOneOut = loo,
          bias = bias,
          se = se,
          pseudoValues = pseudoValues
        }
      end)

  fun bootstrap {nResamples, seed} (stat : RealVector.vector -> real) (data : RealVector.vector) : boot_result =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("bootstrap.data", data)
        val () = checkResamples (#maxDraws lim, nResamples)
        val n = RealVector.length data
        val wN = Word64.fromInt n
        val est = stat data
        val () = checkFiniteReal ("bootstrap.estimate", est)
        val buf = RealArray.array (n, 0.0)
        val reps = RealArray.array (nResamples, 0.0)
        val genRef = ref (Random.fromSeed seed)
        fun runRep b =
          if b >= nResamples then ()
          else
            let
              fun fillSample i =
                if i >= n then ()
                else
                  let
                    val (idxW, g') = Random.below wN (!genRef)
                    val idx = Word64.toInt idxW
                  in
                    genRef := g';
                    RealArray.update (buf, i, RealVector.sub (data, idx));
                    fillSample (i + 1)
                  end
              val () = fillSample 0
              val v = stat (RealArray.vector buf)
              val () = checkFiniteReal ("bootstrap.replicate", v)
            in
              RealArray.update (reps, b, v);
              runRep (b + 1)
            end
        val () = runRep 0
        val repVec = RealArray.vector reps
        val (repMean, repSd) = meanAndSd repVec
      in
        {
          estimate = est,
          replicates = repVec,
          bias = repMean - est,
          se = repSd
        }
      end)

  fun blockBootstrap {blockLen, circular, nResamples, seed} (stat : RealVector.vector -> real) (data : RealVector.vector) : boot_result =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("blockBootstrap.data", data)
        val () = checkResamples (#maxDraws lim, nResamples)
        val n = RealVector.length data
        val () =
          if blockLen < 1 orelse blockLen > n then
            StatsError.fail (StatsError.InvalidConfig, "blockBootstrap: blockLen must lie in [1, n]")
          else ()
        val est = stat data
        val () = checkFiniteReal ("blockBootstrap.estimate", est)
        val maxStart = if circular then n else n - blockLen + 1
        val wMaxStart = Word64.fromInt maxStart
        val buf = RealArray.array (n, 0.0)
        val reps = RealArray.array (nResamples, 0.0)
        val genRef = ref (Random.fromSeed seed)
        fun runRep b =
          if b >= nResamples then ()
          else
            let
              fun fillBlocks pos =
                if pos >= n then ()
                else
                  let
                    val (sW, g') = Random.below wMaxStart (!genRef)
                    val start = Word64.toInt sW
                    val () = genRef := g'
                    fun copyBlock j =
                      if j >= blockLen orelse pos + j >= n then ()
                      else
                        let val srcIdx = (start + j) mod n
                        in
                          RealArray.update (buf, pos + j, RealVector.sub (data, srcIdx));
                          copyBlock (j + 1)
                        end
                  in
                    copyBlock 0;
                    fillBlocks (pos + blockLen)
                  end
              val () = fillBlocks 0
              val v = stat (RealArray.vector buf)
              val () = checkFiniteReal ("blockBootstrap.replicate", v)
            in
              RealArray.update (reps, b, v);
              runRep (b + 1)
            end
        val () = runRep 0
        val repVec = RealArray.vector reps
        val (repMean, repSd) = meanAndSd repVec
      in
        {
          estimate = est,
          replicates = repVec,
          bias = repMean - est,
          se = repSd
        }
      end)

  fun parametricBootstrap {nResamples, seed} sampler (stat : RealVector.vector -> real) (data : RealVector.vector) : boot_result =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("parametricBootstrap.data", data)
        val () = checkResamples (#maxDraws lim, nResamples)
        val est = stat data
        val () = checkFiniteReal ("parametricBootstrap.estimate", est)
        val reps = RealArray.array (nResamples, 0.0)
        val genRef = ref (Random.fromSeed seed)
        fun runRep b =
          if b >= nResamples then ()
          else
            let
              val (sampleVec, g') = sampler (!genRef)
              val () = genRef := g'
              val () = checkNonEmptyFinite ("parametricBootstrap.sample", sampleVec)
              val v = stat sampleVec
              val () = checkFiniteReal ("parametricBootstrap.replicate", v)
            in
              RealArray.update (reps, b, v);
              runRep (b + 1)
            end
        val () = runRep 0
        val repVec = RealArray.vector reps
        val (repMean, repSd) = meanAndSd repVec
      in
        {
          estimate = est,
          replicates = repVec,
          bias = repMean - est,
          se = repSd
        }
      end)

  fun bootstrapCi {kind, confLevel} (stat : RealVector.vector -> real) (data : RealVector.vector) (boot : boot_result) : real * real =
    translateBoundary (fn () =>
      let
        val () =
          if not (Real.isFinite confLevel) orelse confLevel <= 0.0 orelse confLevel >= 1.0 then
            StatsError.fail (StatsError.InvalidConfig, "bootstrapCi: confLevel must lie in (0, 1)")
          else ()
        val () = checkNonEmptyFinite ("bootstrapCi.data", data)
        val reps = #replicates boot
        val r = RealVector.length reps
        val () =
          if r < 2 then
            StatsError.fail (StatsError.InsufficientData, "bootstrapCi requires at least 2 bootstrap replicates")
          else ()
        val () = checkNonEmptyFinite ("bootstrapCi.replicates", reps)
        val t0 = #estimate boot
        val () = checkFiniteReal ("bootstrapCi.estimate", t0)
        val alpha = 1.0 - confLevel
        val aLo = 0.5 * alpha
        val aHi = 1.0 - 0.5 * alpha
        val sorted = sortRealVec reps
      in
        case kind of
          CiPercentile => (normInter (sorted, aLo), normInter (sorted, aHi))
        | CiBasic =>
            let
              val qLo = normInter (sorted, aLo)
              val qHi = normInter (sorted, aHi)
            in
              (2.0 * t0 - qHi, 2.0 * t0 - qLo)
            end
        | CiNormal =>
            let
              val z = Dist.quantile stdNormal aHi
              val center = t0 - #bias boot
              val half = z * #se boot
            in
              (center - half, center + half)
            end
        | CiStudentized =>
            let
              val n = RealVector.length data
              val () = if n < 2 then
                StatsError.fail (StatsError.InsufficientData, "bootstrapCi CiStudentized requires n >= 2")
              else ()
              val se0 = #se (jackknife stat data)
              val () = if se0 <= 0.0 then
                StatsError.fail (StatsError.InvalidInput, "bootstrapCi CiStudentized: zero jackknife standard error")
              else ()
              (* Studentize via jackknife-based pivot distribution (t* = (rep - t0) / se_boot). *)
              val seBoot = #se boot
              val pivots =
                if seBoot > 0.0 then RealVector.map (fn tStar => (tStar - t0) / seBoot) sorted
                else RealVector.tabulate (r, fn _ => 0.0)
              val tLo = normInter (pivots, aLo)
              val tHi = normInter (pivots, aHi)
            in
              (t0 - tHi * se0, t0 - tLo * se0)
            end
        | CiBca =>
            let
              val n = RealVector.length data
              val () = if n < 2 then
                StatsError.fail (StatsError.InsufficientData, "bootstrapCi CiBca requires n >= 2")
              else ()
              val (nLt, nEq) = RealVector.foldl (fn (t, (lt, eq)) =>
                if t < t0 then (lt + 1, eq)
                else if Real.== (t, t0) then (lt, eq + 1)
                else (lt, eq)) (0, 0) reps
              val {leaveOneOut, ...} = jackknife stat data
              val (looMean, _) = meanAndSd leaveOneOut
              val (sum3, sum2) = RealVector.foldl (fn (ti, (s3, s2)) =>
                let val d = looMean - ti
                in (s3 + d * d * d, s2 + d * d) end) (0.0, 0.0) leaveOneOut
              val acc =
                if sum2 <= 0.0 then 0.0
                else sum3 / (6.0 * Math.pow (sum2, 1.5))
            in
              if nEq = r then (t0, t0)
              else
                let
                  val fr = Real.fromInt r
                  val p0 =
                    if nLt > 0 andalso nLt < r then Real.fromInt nLt / fr
                    else if nLt = 0 then Real.max (0.5 / fr, (0.5 * Real.fromInt nEq) / fr)
                    else (fr - 0.5) / fr
                  val z0 = Dist.quantile stdNormal p0
                  val zLo = Dist.quantile stdNormal aLo
                  val zHi = Dist.quantile stdNormal aHi
                  fun adjAlpha z =
                    let
                      val num = z0 + z
                      val den = 1.0 - acc * num
                    in
                      if Real.abs den < 1.0e~12 then
                        if num * (if den >= 0.0 then 1.0 else ~1.0) >= 0.0 then 1.0 else 0.0
                      else
                        Dist.cdf stdNormal (z0 + num / den)
                    end
                  val alpha1 = adjAlpha zLo
                  val alpha2 = adjAlpha zHi
                in
                  (normInter (sorted, Real.min (alpha1, alpha2)),
                   normInter (sorted, Real.max (alpha1, alpha2)))
                end
            end
      end)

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

  fun permutationTestWithLimits (lim : StatsError.limits) {exactOnly, nResamples, alternative, seed} stat (xs, ys) =
    translateBoundary (fn () =>
      let
        val () = checkNonEmptyFinite ("permutationTest.xs", xs)
        val () = checkNonEmptyFinite ("permutationTest.ys", ys)
        val nx = RealVector.length xs
        val ny = RealVector.length ys
        val tot = nx + ny
        val maxStates = #maxExactStates lim
        val () =
          if maxStates <= 0 then
            StatsError.fail (StatsError.LimitExceeded, "permutationTest: maxExactStates must be > 0")
          else ()
        val nExact = intInfBinom (tot, nx)
        val maxStatesInf = IntInf.fromInt maxStates
        val () =
          if exactOnly andalso nExact > maxStatesInf then
            StatsError.fail (StatsError.LimitExceeded,
              "permutationTest: exact permutation count (" ^ IntInf.toString nExact
              ^ ") exceeds maxExactStates (" ^ Int.toString maxStates ^ ")")
          else ()
        val () =
          if not exactOnly then checkResamples (#maxDraws lim, nResamples)
          else ()
        val tObs = stat (xs, ys)
        val () = checkFiniteReal ("permutationTest.observed", tObs)
        val combined = RealVector.tabulate (tot, fn i =>
          if i < nx then RealVector.sub (xs, i) else RealVector.sub (ys, i - nx))
        fun isExtreme t =
          case alternative of
            HypothesisTest.Greater => t >= tObs - 1.0e~12 * Real.max (1.0, Real.abs tObs)
          | HypothesisTest.Less => t <= tObs + 1.0e~12 * Real.max (1.0, Real.abs tObs)
          | HypothesisTest.TwoSided => Real.abs t >= Real.abs tObs - 1.0e~12 * Real.max (1.0, Real.abs tObs)
        val useExact = exactOnly orelse (nExact <= maxStatesInf andalso nExact <= IntInf.fromInt nResamples)
      in
        if useExact then
          let
            val inX = Array.array (tot, false)
            val xBuf = RealArray.array (nx, 0.0)
            val yBuf = RealArray.array (ny, 0.0)
            val extCount = ref 0
            fun evalCurrent () =
              let
                fun fill (i, ix, iy) =
                  if i >= tot then ()
                  else if Array.sub (inX, i) then
                    (RealArray.update (xBuf, ix, RealVector.sub (combined, i)); fill (i + 1, ix + 1, iy))
                  else
                    (RealArray.update (yBuf, iy, RealVector.sub (combined, i)); fill (i + 1, ix, iy + 1))
                val () = fill (0, 0, 0)
                val t = stat (RealArray.vector xBuf, RealArray.vector yBuf)
                val () = checkFiniteReal ("permutationTest.stat", t)
              in
                if isExtreme t then extCount := !extCount + 1 else ()
              end
            fun choose (startIdx, picked) =
              if picked = nx then evalCurrent ()
              else if tot - startIdx < nx - picked then ()
              else (
                Array.update (inX, startIdx, true);
                choose (startIdx + 1, picked + 1);
                Array.update (inX, startIdx, false);
                choose (startIdx + 1, picked)
              )
            val () = choose (0, 0)
            val pVal = Real.fromInt (!extCount) / Real.fromInt (IntInf.toInt nExact)
          in
            {
              method = "Exact two-sample permutation test",
              statistic = tObs,
              df = NONE,
              pValue = Real.max (0.0, Real.min (1.0, pVal)),
              ci = NONE,
              estimate = SOME tObs,
              nullValue = 0.0,
              alternative = alternative
            }
          end
        else
          let
            val idxArr = Array.tabulate (tot, fn i => i)
            val xBuf = RealArray.array (nx, 0.0)
            val yBuf = RealArray.array (ny, 0.0)
            val genRef = ref (Random.fromSeed seed)
            fun shufflePrefix () =
              let
                fun step i =
                  if i >= nx then ()
                  else
                    let
                      val rem = Word64.fromInt (tot - i)
                      val (offW, g') = Random.below rem (!genRef)
                      val j = i + Word64.toInt offW
                      val tmp = Array.sub (idxArr, i)
                    in
                      genRef := g';
                      Array.update (idxArr, i, Array.sub (idxArr, j));
                      Array.update (idxArr, j, tmp);
                      step (i + 1)
                    end
              in
                step 0
              end
            fun simLoop (b, ext) =
              if b >= nResamples then ext
              else
                let
                  val () = shufflePrefix ()
                  fun fillX i =
                    if i >= nx then ()
                    else (RealArray.update (xBuf, i, RealVector.sub (combined, Array.sub (idxArr, i))); fillX (i + 1))
                  fun fillY i =
                    if i >= ny then ()
                    else (RealArray.update (yBuf, i, RealVector.sub (combined, Array.sub (idxArr, nx + i))); fillY (i + 1))
                  val () = (fillX 0; fillY 0)
                  val t = stat (RealArray.vector xBuf, RealArray.vector yBuf)
                  val () = checkFiniteReal ("permutationTest.stat", t)
                in
                  simLoop (b + 1, if isExtreme t then ext + 1 else ext)
                end
            val extCount = simLoop (0, 0)
            val pVal = Real.fromInt (extCount + 1) / Real.fromInt (nResamples + 1)
          in
            {
              method = "Monte Carlo two-sample permutation test",
              statistic = tObs,
              df = NONE,
              pValue = pVal,
              ci = NONE,
              estimate = SOME tObs,
              nullValue = 0.0,
              alternative = alternative
            }
          end
      end)

  fun permutationTest opts stat pair =
    permutationTestWithLimits lim {
      exactOnly = false,
      nResamples = #nResamples opts,
      alternative = #alternative opts,
      seed = #seed opts
    } stat pair
end
