(* Univariate statistical feature scoring (ANOVA F, chi-squared, and
   Kraskov/Ross KdTree mutual information), variance thresholding, k-best and
   percentile filters, model-based selection, and RFE/RFECV wrappers.

   Implements: ML_FEATURE *)
structure MlFeature :> ML_FEATURE =
struct
  (* ---- Opaque Selector Types ---- *)

  type variance_threshold = {
    support : Tensor.mask,
    selectedCols : int vector,
    variances : Tensor.f64,
    nFeatures : int
  }

  type select_k_best = {
    support : Tensor.mask,
    selectedCols : int vector,
    scores : Tensor.f64,
    pvalues : Tensor.f64,
    nFeatures : int
  }

  type select_percentile = {
    support : Tensor.mask,
    selectedCols : int vector,
    scores : Tensor.f64,
    pvalues : Tensor.f64,
    nFeatures : int
  }

  type select_from_model = {
    support : Tensor.mask,
    selectedCols : int vector,
    importances : Tensor.f64,
    nFeatures : int
  }

  type rfe_model = {
    support : Tensor.mask,
    selectedCols : int vector,
    ranking : Tensor.i64,
    nFeatures : int
  }

  type rfecv_model = {
    support : Tensor.mask,
    selectedCols : int vector,
    ranking : Tensor.i64,
    nFeaturesGrid : Tensor.i64,
    meanScores : Tensor.f64,
    nFeatures : int
  }

  (* ---- Internal Helpers ---- *)

  fun mkSupportMask (p : int, selectedCols : int vector) : Tensor.mask =
    let
      val arr = Array.array (p, false)
      val m = Vector.length selectedCols
      fun lp i = if i >= m then () else (Array.update (arr, Vector.sub (selectedCols, i), true); lp (i + 1))
      val () = lp 0
    in
      Tensor.fromVector TensorDtype.bool ([p], Array.vector arr)
    end

  fun sliceCols (x : Tensor.f64, expectedFeatures : int, cols : int vector) : Tensor.f64 =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if p <> expectedFeatures then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString expectedFeatures ^ " features, got " ^ Int.toString p)
        else ()
      val k = Vector.length cols
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val out = RealArray.array (n * k, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val srcBase = r * p
            val dstBase = r * k
            fun colLp j =
              if j >= k then ()
              else
                (RealArray.update (out, dstBase + j,
                   RealVector.sub (xv, srcBase + Vector.sub (cols, j)));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, k], RealArray.vector out)
    end

  fun expandCols (x : Tensor.f64, nFeatures : int, cols : int vector) : Tensor.f64 =
    let
      val (n, k) = MlMatrix.validateDense2d {allowNaN = false} x
      val expectedK = Vector.length cols
      val () =
        if k <> expectedK then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString expectedK ^ " selected features, got " ^ Int.toString k)
        else if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt nFeatures), IntInf.fromInt 8),
                          #maxBytes MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded, "inverseTransform output exceeds maxBytes")
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val out = RealArray.array (n * nFeatures, 0.0)
      fun rowLp r =
        if r >= n then ()
        else
          let
            val srcBase = r * k
            val dstBase = r * nFeatures
            fun colLp j =
              if j >= k then ()
              else
                (RealArray.update (out, dstBase + Vector.sub (cols, j),
                   RealVector.sub (xv, srcBase + j));
                 colLp (j + 1))
          in
            colLp 0;
            rowLp (r + 1)
          end
      val () = rowLp 0
    in
      Tensor.fromRealVector ([n, nFeatures], RealArray.vector out)
    end

  fun compareScoreDesc ((s1 : real, i1 : int), (s2 : real, i2 : int)) : order =
    if Real.isNan s1 andalso Real.isNan s2 then Int.compare (i1, i2)
    else if Real.isNan s1 then GREATER
    else if Real.isNan s2 then LESS
    else if Real.== (s1, s2) then Int.compare (i1, i2)
    else if s1 > s2 then LESS
    else GREATER

  fun validateScores1d (name : string, p : int, scores : Tensor.f64) : RealVector.vector =
    case Tensor.shape scores of
      [k] =>
        if k <> p then
          MlError.fail (MlError.ShapeMismatch,
            name ^ " length " ^ Int.toString k ^ " does not match nFeatures " ^ Int.toString p)
        else Tensor.toRealVector (Tensor.contiguous scores)
    | s =>
        MlError.fail (MlError.ShapeMismatch,
          name ^ " must be 1-D, got rank " ^ Int.toString (List.length s))

  fun validateFiniteScores1d (name : string, p : int, scores : Tensor.f64) : RealVector.vector =
    let
      val rv = validateScores1d (name, p, scores)
      fun check i =
        if i >= p then ()
        else if not (Real.isFinite (RealVector.sub (rv, i))) then
          MlError.fail (MlError.NonFiniteInput, name ^ " contains non-finite value")
        else check (i + 1)
      val () = check 0
    in
      rv
    end

  fun topKIndices (scores : RealVector.vector, p : int, k : int) : int vector =
    let
      val arr = Array.tabulate (p, fn i => (RealVector.sub (scores, i), i))
      val () = ArraySort.sort compareScoreDesc arr
      val chosen = Array.tabulate (k, fn j => #2 (Array.sub (arr, j)))
      val () = ArraySort.sort Int.compare chosen
    in
      Array.vector chosen
    end

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
        let val mid = lo + (hi - lo) div 2
        in
          case Int64.compare (x, Vector.sub (v, mid)) of
            EQUAL => mid
          | LESS => go (lo, mid - 1)
          | GREATER => go (mid + 1, hi)
        end
    in
      go (0, Vector.length v - 1)
    end

  (* ---- VarianceThreshold ---- *)

  fun fitVarianceThreshold ({threshold} : {threshold : real}) (x : Tensor.f64) : variance_threshold =
    let
      val () =
        if not (Real.isFinite threshold) orelse threshold < 0.0 then
          MlError.fail (MlError.InvalidConfig, "VarianceThreshold threshold must be finite and >= 0.0")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val rn = Real.fromInt n
      val varArr = RealArray.array (p, 0.0)
      val selRev = ref ([] : int list)
      fun colLp j =
        if j >= p then ()
        else
          let
            val v0 = RealVector.sub (xv, j)
            fun bounds (r, lo, hi) =
              if r >= n then (lo, hi)
              else
                let val v = RealVector.sub (xv, r * p + j)
                in bounds (r + 1, Real.min (lo, v), Real.max (hi, v)) end
            val (lo, hi) = bounds (1, v0, v0)
            val vr =
              if Real.== (lo, hi) then 0.0
              else if Real.isFinite (hi - lo) then
                let
                  fun sumDiff (r, acc) =
                    if r >= n then acc else sumDiff (r + 1, acc + (RealVector.sub (xv, r * p + j) - lo))
                  val mu = lo + sumDiff (0, 0.0) / rn
                  val maxDev = Real.max (Real.abs (hi - mu), Real.abs (lo - mu))
                in
                  if maxDev <= 0.0 then 0.0
                  else
                    let
                      fun ssLp (r, acc) =
                        if r >= n then acc
                        else let val u = (RealVector.sub (xv, r * p + j) - mu) / maxDev in ssLp (r + 1, acc + u * u) end
                      val sd = maxDev * Math.sqrt (ssLp (0, 0.0) / rn)
                    in
                      sd * sd
                    end
                end
              else
                let
                  val s = Real.max (Real.abs lo, Real.abs hi)
                  fun sumS (r, acc) =
                    if r >= n then acc else sumS (r + 1, acc + RealVector.sub (xv, r * p + j) / s)
                  val muS = sumS (0, 0.0) / rn
                  fun ssS (r, acc) =
                    if r >= n then acc
                    else let val d = RealVector.sub (xv, r * p + j) / s - muS in ssS (r + 1, acc + d * d) end
                  val sd = s * Math.sqrt (ssS (0, 0.0) / rn)
                in
                  sd * sd
                end
          in
            RealArray.update (varArr, j, vr);
            if vr > threshold then selRev := j :: !selRev else ();
            colLp (j + 1)
          end
      val () = colLp 0
      val selectedCols = Vector.fromList (List.rev (!selRev))
      val () =
        if Vector.length selectedCols = 0 then
          MlError.fail (MlError.InvalidInput,
            "VarianceThreshold removed all features (none has variance > threshold)")
        else ()
    in
      {
        support = mkSupportMask (p, selectedCols),
        selectedCols = selectedCols,
        variances = Tensor.fromRealVector ([p], RealArray.vector varArr),
        nFeatures = p
      }
    end

  fun transformVarianceThreshold (m : variance_threshold) (x : Tensor.f64) : Tensor.f64 =
    sliceCols (x, #nFeatures m, #selectedCols m)

  fun inverseTransformVarianceThreshold (m : variance_threshold) (x : Tensor.f64) : Tensor.f64 =
    expandCols (x, #nFeatures m, #selectedCols m)

  fun getSupport (m : variance_threshold) : Tensor.mask = #support m

  fun variances (m : variance_threshold) : Tensor.f64 = #variances m

  (* ---- Univariate Statistical Scoring ---- *)

  fun fClassif (x : Tensor.f64, y : Tensor.i64) : {scores : Tensor.f64, pvalues : Tensor.f64} =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, counts} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then
          MlError.fail (MlError.InvalidLabel, "fClassif requires at least 2 classes")
        else if n <= k then
          MlError.fail (MlError.InvalidInput,
            "fClassif requires nSamples > nClasses for positive denominator df")
        else ()
      val cv = Tensor.toVector classes
      val cntV = Tensor.toVector counts
      val yv = Tensor.toVector y
      val clsIdx = Vector.tabulate (n, fn i => bsearchI64 (cv, Vector.sub (yv, i)))
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val df1 = Real.fromInt (k - 1)
      val df2 = Real.fromInt (n - k)
      val fDist = Dist.FisherF {df1 = df1, df2 = df2}
      val scArr = RealArray.array (p, 0.0)
      val pvArr = RealArray.array (p, 1.0)
      val clsSums = Array.array (k, 0.0)
      fun colLp j =
        if j >= p then ()
        else
          let
            val v0 = RealVector.sub (xv, j)
            fun bounds (r, lo, hi) =
              if r >= n then (lo, hi)
              else
                let val v = RealVector.sub (xv, r * p + j)
                in bounds (r + 1, Real.min (lo, v), Real.max (hi, v)) end
            val (lo, hi) = bounds (1, v0, v0)
            val (fVal, pVal) =
              if Real.== (lo, hi) then (0.0, 1.0)
              else
                let
                  val span = hi - lo
                  val useShift = Real.isFinite span
                  val scale = if useShift then span else Real.max (Real.abs lo, Real.abs hi)
                  fun normVal r =
                    let val v = RealVector.sub (xv, r * p + j)
                    in if useShift then (v - lo) / scale else v / scale end
                  fun clr c = if c >= k then () else (Array.update (clsSums, c, 0.0); clr (c + 1))
                  val () = clr 0
                  fun sumLp (r, tot) =
                    if r >= n then tot
                    else
                      let
                        val v = normVal r
                        val c = Vector.sub (clsIdx, r)
                      in
                        Array.update (clsSums, c, Array.sub (clsSums, c) + v);
                        sumLp (r + 1, tot + v)
                      end
                  val totalSum = sumLp (0, 0.0)
                  val grandMean = totalSum / Real.fromInt n
                  fun ssBetweenLp (c, acc) =
                    if c >= k then acc
                    else
                      let
                        val nc = Real.fromLargeInt (Int64.toLarge (Vector.sub (cntV, c)))
                        val mc = Array.sub (clsSums, c) / nc
                        val d = mc - grandMean
                      in
                        ssBetweenLp (c + 1, acc + nc * d * d)
                      end
                  val ssBetween = ssBetweenLp (0, 0.0)
                  fun ssWithinLp (r, acc) =
                    if r >= n then acc
                    else
                      let
                        val v = normVal r
                        val c = Vector.sub (clsIdx, r)
                        val nc = Real.fromLargeInt (Int64.toLarge (Vector.sub (cntV, c)))
                        val mc = Array.sub (clsSums, c) / nc
                        val d = v - mc
                      in
                        ssWithinLp (r + 1, acc + d * d)
                      end
                  val ssWithin = ssWithinLp (0, 0.0)
                  val msBetween = ssBetween / df1
                  val msWithin = ssWithin / df2
                in
                  if msWithin <= 0.0 then
                    if msBetween <= 0.0 then (0.0, 1.0)
                    else (Real.posInf, 0.0)
                  else
                    let val f = msBetween / msWithin
                    in (f, Dist.sf fDist f) end
                end
          in
            RealArray.update (scArr, j, fVal);
            RealArray.update (pvArr, j, pVal);
            colLp (j + 1)
          end
      val () = colLp 0
    in
      {
        scores = Tensor.fromRealVector ([p], RealArray.vector scArr),
        pvalues = Tensor.fromRealVector ([p], RealArray.vector pvArr)
      }
    end

  fun fRegression (x : Tensor.f64, y : Tensor.f64) : {scores : Tensor.f64, pvalues : Tensor.f64} =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if n < 3 then
          MlError.fail (MlError.InvalidInput, "fRegression requires at least 3 samples")
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val yv = Tensor.toRealVector (Tensor.contiguous y)
      val rn = Real.fromInt n
      val df2 = Real.fromInt (n - 2)
      val fDist = Dist.FisherF {df1 = 1.0, df2 = df2}
      fun normalizeCentered (getV : int -> real) : RealVector.vector * real * bool =
        let
          val v0 = getV 0
          fun bounds (r, lo, hi) =
            if r >= n then (lo, hi)
            else
              let val v = getV r
              in bounds (r + 1, Real.min (lo, v), Real.max (hi, v)) end
          val (lo, hi) = bounds (1, v0, v0)
        in
          if Real.== (lo, hi) then
            (RealVector.fromList [], 0.0, true)
          else
            let
              val span = hi - lo
              val useShift = Real.isFinite span
              val scale = if useShift then span else Real.max (Real.abs lo, Real.abs hi)
              fun normAt r =
                let val v = getV r
                in if useShift then (v - lo) / scale else v / scale end
              fun sumLp (r, acc) = if r >= n then acc / rn else sumLp (r + 1, acc + normAt r)
              val mu = sumLp (0, 0.0)
              val cent = RealVector.tabulate (n, fn r => normAt r - mu)
              fun ssLp (r, acc) =
                if r >= n then acc
                else let val d = RealVector.sub (cent, r) in ssLp (r + 1, acc + d * d) end
              val ss = ssLp (0, 0.0)
            in
              (cent, ss, ss <= 0.0)
            end
        end
      val (yCent, ySs, yConst) = normalizeCentered (fn r => RealVector.sub (yv, r))
      val scArr = RealArray.array (p, 0.0)
      val pvArr = RealArray.array (p, 1.0)
      fun colLp j =
        if j >= p then ()
        else
          let
            val (fVal, pVal) =
              if yConst then (0.0, 1.0)
              else
                let
                  val (xCent, xSs, xConst) = normalizeCentered (fn r => RealVector.sub (xv, r * p + j))
                in
                  if xConst then (0.0, 1.0)
                  else
                    let
                      fun dotLp (r, xy) =
                        if r >= n then xy
                        else dotLp (r + 1, xy + RealVector.sub (xCent, r) * RealVector.sub (yCent, r))
                      val xy = dotLp (0, 0.0)
                      val r2 = Real.min (1.0, (xy * xy) / (xSs * ySs))
                      val denom = 1.0 - r2
                    in
                      if denom <= 0.0 then (Real.posInf, 0.0)
                      else
                        let val f = (r2 / denom) * df2
                        in (f, Dist.sf fDist f) end
                    end
                end
          in
            RealArray.update (scArr, j, fVal);
            RealArray.update (pvArr, j, pVal);
            colLp (j + 1)
          end
      val () = colLp 0
    in
      {
        scores = Tensor.fromRealVector ([p], RealArray.vector scArr),
        pvalues = Tensor.fromRealVector ([p], RealArray.vector pvArr)
      }
    end

  fun chi2 (x : Tensor.f64, y : Tensor.i64) : {scores : Tensor.f64, pvalues : Tensor.f64} =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val tot = n * p
      fun checkNonNeg i =
        if i >= tot then ()
        else if RealVector.sub (xv, i) < 0.0 then
          MlError.fail (MlError.InvalidInput, "chi2 requires non-negative feature values")
        else checkNonNeg (i + 1)
      val () = checkNonNeg 0
      val {classes, counts} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val () =
        if k < 2 then
          MlError.fail (MlError.InvalidLabel, "chi2 requires at least 2 classes")
        else ()
      val cv = Tensor.toVector classes
      val cntV = Tensor.toVector counts
      val yv = Tensor.toVector y
      val clsIdx = Vector.tabulate (n, fn i => bsearchI64 (cv, Vector.sub (yv, i)))
      val rn = Real.fromInt n
      val classProb = Vector.tabulate (k, fn c =>
        Real.fromLargeInt (Int64.toLarge (Vector.sub (cntV, c))) / rn)
      val chiDist = Dist.ChiSquare {df = Real.fromInt (k - 1)}
      val scArr = RealArray.array (p, 0.0)
      val pvArr = RealArray.array (p, 1.0)
      val obs = Array.array (k, 0.0)
      fun colLp j =
        if j >= p then ()
        else
          let
            fun clr c = if c >= k then () else (Array.update (obs, c, 0.0); clr (c + 1))
            val () = clr 0
            fun accLp (r, featSum) =
              if r >= n then featSum
              else
                let
                  val v = RealVector.sub (xv, r * p + j)
                  val c = Vector.sub (clsIdx, r)
                in
                  Array.update (obs, c, Array.sub (obs, c) + v);
                  accLp (r + 1, featSum + v)
                end
            val featTotal = accLp (0, 0.0)
            val (stat, pVal) =
              if featTotal <= 0.0 then (0.0, 1.0)
              else
                let
                  fun sumChi (c, acc) =
                    if c >= k then acc
                    else
                      let
                        val expC = Vector.sub (classProb, c) * featTotal
                      in
                        if expC <= 0.0 then sumChi (c + 1, acc)
                        else
                          let val d = Array.sub (obs, c) - expC
                          in sumChi (c + 1, acc + d * (d / expC)) end
                      end
                  val s = sumChi (0, 0.0)
                in
                  (s, Dist.sf chiDist s)
                end
          in
            RealArray.update (scArr, j, stat);
            RealArray.update (pvArr, j, pVal);
            colLp (j + 1)
          end
      val () = colLp 0
    in
      {
        scores = Tensor.fromRealVector ([p], RealArray.vector scArr),
        pvalues = Tensor.fromRealVector ([p], RealArray.vector pvArr)
      }
    end

  (* ---- Ross (2014) Discrete-Continuous & KSG I Mutual Information ---- *)

  fun lowerBoundReal (arr : real array, x : real) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then lo
        else
          let val mid = lo + (hi - lo) div 2
          in if Array.sub (arr, mid) < x then go (mid + 1, hi) else go (lo, mid) end
    in
      go (0, Array.length arr)
    end

  fun upperBoundReal (arr : real array, x : real) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then lo
        else
          let val mid = lo + (hi - lo) div 2
          in if Array.sub (arr, mid) <= x then go (mid + 1, hi) else go (lo, mid) end
    in
      go (0, Array.length arr)
    end

  fun kthDist1d (sorted : real array, nc : int, i : int, kc : int) : real =
    let
      val xi = Array.sub (sorted, i)
      fun step (l, r, rem, lastD) =
        if rem <= 0 then lastD
        else if l < 0 then
          step (l, r + 1, rem - 1, Array.sub (sorted, r) - xi)
        else if r >= nc then
          step (l - 1, r, rem - 1, xi - Array.sub (sorted, l))
        else
          let
            val dl = xi - Array.sub (sorted, l)
            val dr = Array.sub (sorted, r) - xi
          in
            if dl <= dr then step (l - 1, r, rem - 1, dl)
            else step (l, r + 1, rem - 1, dr)
          end
    in
      step (i - 1, i + 1, kc, 0.0)
    end

  fun jitterAndNormalize1d (vals : real array, g0 : Random.gen) : real array * bool * Random.gen =
    let
      val n = Array.length vals
      val rn = Real.fromInt n
      val v0 = Array.sub (vals, 0)
      fun bounds (i, lo, hi) =
        if i >= n then (lo, hi)
        else
          let val v = Array.sub (vals, i)
          in bounds (i + 1, Real.min (lo, v), Real.max (hi, v)) end
      val (lo, hi) = bounds (1, v0, v0)
    in
      if Real.== (lo, hi) orelse n <= 1 then (vals, true, g0)
      else
        let
          val span = hi - lo
          val useShift = Real.isFinite span
          val scale = if useShift then span else Real.max (Real.abs lo, Real.abs hi)
          val scaled = Array.tabulate (n, fn i =>
            let val v = Array.sub (vals, i)
            in if useShift then (v - lo) / scale else v / scale end)
          fun sumLp (i, acc) = if i >= n then acc / rn else sumLp (i + 1, acc + Array.sub (scaled, i))
          val mu = sumLp (0, 0.0)
          fun ssLp (i, acc) =
            if i >= n then acc
            else let val d = Array.sub (scaled, i) - mu in ssLp (i + 1, acc + d * d) end
          val sd = Math.sqrt (ssLp (0, 0.0) / rn)
          val invSd = if not (Real.isFinite sd) orelse sd <= 0.0 then 1.0 else 1.0 / sd
          val out = Array.array (n, 0.0)
          fun fill (i, g) =
            if i >= n then g
            else
              let
                val (u, g') = Random.real g
                val jit = 1.0e~10 * (u - 0.5)
              in
                Array.update (out, i, (Array.sub (scaled, i) - mu) * invSd + jit);
                fill (i + 1, g')
              end
          val gEnd = fill (0, g0)
        in
          (out, false, gEnd)
        end
    end

  fun mutualInfoClassif ({nNeighbors, seed} : {nNeighbors : int, seed : Word64.word})
                        (x : Tensor.f64, y : Tensor.i64) : Tensor.f64 =
    let
      val () =
        if nNeighbors < 1 then
          MlError.fail (MlError.InvalidConfig, "mutualInfoClassif nNeighbors must be >= 1")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, counts} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val cv = Tensor.toVector classes
      val cntV = Tensor.toVector counts
      val yv = Tensor.toVector y
    in
      if k < 2 orelse n < 2 then
        Tensor.zeros TensorDtype.f64 [p]
      else
        let
          val clsBuckets = Array.array (k, [] : int list)
          val () =
            let
              fun lp i =
                if i >= n then ()
                else
                  let val c = bsearchI64 (cv, Vector.sub (yv, i))
                  in Array.update (clsBuckets, c, i :: Array.sub (clsBuckets, c)); lp (i + 1) end
            in lp 0 end
          val clsMembers = Vector.tabulate (k, fn c => Vector.fromList (List.rev (Array.sub (clsBuckets, c))))
          val miArr = RealArray.array (p, 0.0)
          val digN = Special.digamma (Real.fromInt n)
          val gBase = Random.fromSeed seed
          fun colLp (j, g) =
            if j >= p then ()
            else
              let
                val rawCol = Array.tabulate (n, fn r => RealVector.sub (xv, r * p + j))
                val (normCol, isConst, g') = jitterAndNormalize1d (rawCol, g)
              in
                if isConst then
                  (RealArray.update (miArr, j, 0.0); colLp (j + 1, g'))
                else
                  let
                    val allSorted = Array.tabulate (n, fn i => Array.sub (normCol, i))
                    val () = ArraySort.sort Real.compare allSorted
                    val sumMi = ref 0.0
                    val nValid = ref 0
                    fun classLp c =
                      if c >= k then ()
                      else
                        let
                          val nc = Int64.toInt (Vector.sub (cntV, c))
                        in
                          if nc <= 1 then classLp (c + 1)
                          else
                            let
                              val kc = Int.min (nNeighbors, nc - 1)
                              val mems = Vector.sub (clsMembers, c)
                              val clsSorted = Array.tabulate (nc, fn i => Array.sub (normCol, Vector.sub (mems, i)))
                              val () = ArraySort.sort Real.compare clsSorted
                              val digNc = Special.digamma (Real.fromInt nc)
                              val digKc = Special.digamma (Real.fromInt kc)
                              fun ptLp i =
                                if i >= nc then ()
                                else
                                  let
                                    val xi = Array.sub (clsSorted, i)
                                    val di = kthDist1d (clsSorted, nc, i, kc)
                                    val rad = Real.max (0.0, di + 1.0e~15 * (1.0 + di))
                                    val cntAll = upperBoundReal (allSorted, xi + rad) - lowerBoundReal (allSorted, xi - rad)
                                    val miCount = Int.max (1, cntAll - 1)
                                    val term = digN - digNc + digKc - Special.digamma (Real.fromInt miCount)
                                  in
                                    sumMi := !sumMi + term;
                                    nValid := !nValid + 1;
                                    ptLp (i + 1)
                                  end
                            in
                              ptLp 0;
                              classLp (c + 1)
                            end
                        end
                    val () = classLp 0
                    val mi =
                      if !nValid <= 0 then 0.0
                      else Real.max (0.0, !sumMi / Real.fromInt (!nValid))
                  in
                    RealArray.update (miArr, j, mi);
                    colLp (j + 1, g')
                  end
              end
          val () = colLp (0, gBase)
        in
          Tensor.fromRealVector ([p], RealArray.vector miArr)
        end
    end

  fun mutualInfoRegression ({nNeighbors, seed} : {nNeighbors : int, seed : Word64.word})
                           (x : Tensor.f64, y : Tensor.f64) : Tensor.f64 =
    let
      val () =
        if nNeighbors < 1 then
          MlError.fail (MlError.InvalidConfig, "mutualInfoRegression nNeighbors must be >= 1")
        else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if n < 2 then
          MlError.fail (MlError.InvalidInput, "mutualInfoRegression requires at least 2 samples")
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val yv = Tensor.toRealVector (Tensor.contiguous y)
      val yRaw = Array.tabulate (n, fn i => RealVector.sub (yv, i))
      val (yNorm, yConst, g0) = jitterAndNormalize1d (yRaw, Random.fromSeed seed)
    in
      if yConst then
        Tensor.zeros TensorDtype.f64 [p]
      else
        let
          val kEff = Int.min (nNeighbors, n - 1)
          val ySorted = Array.tabulate (n, fn i => Array.sub (yNorm, i))
          val () = ArraySort.sort Real.compare ySorted
          val digK = Special.digamma (Real.fromInt kEff)
          val digN = Special.digamma (Real.fromInt n)
          val miArr = RealArray.array (p, 0.0)
          fun colLp (j, g) =
            if j >= p then ()
            else
              let
                val xRaw = Array.tabulate (n, fn r => RealVector.sub (xv, r * p + j))
                val (xNorm, xConst, g') = jitterAndNormalize1d (xRaw, g)
              in
                if xConst then
                  (RealArray.update (miArr, j, 0.0); colLp (j + 1, g'))
                else
                  let
                    val xSorted = Array.tabulate (n, fn i => Array.sub (xNorm, i))
                    val () = ArraySort.sort Real.compare xSorted
                    val xyT = Tensor.fromRealVector ([n, 2],
                      RealVector.tabulate (2 * n, fn idx =>
                        let val r = idx div 2
                        in if idx mod 2 = 0 then Array.sub (xNorm, r) else Array.sub (yNorm, r) end))
                    val xyTree = MlNeighbors.fitIndex {
                      algo = MlNeighbors.KdTree,
                      metric = MlNeighbors.MetricChebyshev,
                      leafSize = 16
                    } (MlMatrix.Dense xyT)
                    val {distances, ...} = MlNeighbors.kneighbors xyTree {
                      x = MlMatrix.Dense xyT,
                      nNeighbors = kEff + 1
                    }
                    val dv = Tensor.toRealVector distances
                    fun ptLp (i, acc) =
                      if i >= n then acc
                      else
                        let
                          val eps = RealVector.sub (dv, i * (kEff + 1) + kEff)
                          val (nx, ny) =
                            if eps <= 0.0 then (0, 0)
                            else
                              let
                                val xi = Array.sub (xNorm, i)
                                val yi = Array.sub (yNorm, i)
                                val cx = lowerBoundReal (xSorted, xi + eps) - upperBoundReal (xSorted, xi - eps)
                                val cy = lowerBoundReal (ySorted, yi + eps) - upperBoundReal (ySorted, yi - eps)
                              in
                                (Int.max (0, cx - 1), Int.max (0, cy - 1))
                              end
                          val term = Special.digamma (Real.fromInt (nx + 1)) +
                                     Special.digamma (Real.fromInt (ny + 1))
                        in
                          ptLp (i + 1, acc + term)
                        end
                    val avgPsi = ptLp (0, 0.0) / Real.fromInt n
                    val mi = Real.max (0.0, digK + digN - avgPsi)
                  in
                    RealArray.update (miArr, j, mi);
                    colLp (j + 1, g')
                  end
              end
          val () = colLp (0, g0)
        in
          Tensor.fromRealVector ([p], RealArray.vector miArr)
        end
    end

  fun miClassScoreFunc cfg (x, y) =
    let
      val sc = mutualInfoClassif cfg (x, y)
      val p = Tensor.size sc
    in
      {scores = sc, pvalues = Tensor.zeros TensorDtype.f64 [p]}
    end

  fun miRegScoreFunc cfg (x, y) =
    let
      val sc = mutualInfoRegression cfg (x, y)
      val p = Tensor.size sc
    in
      {scores = sc, pvalues = Tensor.zeros TensorDtype.f64 [p]}
    end

  (* ---- SelectKBest & SelectPercentile ---- *)

  fun fitSelectKBestClass ({scoreFunc, k} : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int})
                          (x : Tensor.f64, y : Tensor.i64) : select_k_best =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val _ = MlMatrix.validateLabels (n, y)
      val () =
        if k < 1 orelse k > p then
          MlError.fail (MlError.InvalidConfig,
            "SelectKBest k (" ^ Int.toString k ^ ") must be in [1, " ^ Int.toString p ^ "]")
        else ()
      val {scores, pvalues} = scoreFunc (x, y)
      val scV = validateScores1d ("SelectKBest scores", p, scores)
      val _ = validateScores1d ("SelectKBest pvalues", p, pvalues)
      val selected = topKIndices (scV, p, k)
    in
      {
        support = mkSupportMask (p, selected),
        selectedCols = selected,
        scores = Tensor.contiguous scores,
        pvalues = Tensor.contiguous pvalues,
        nFeatures = p
      }
    end

  fun fitSelectKBestReg ({scoreFunc, k} : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int})
                        (x : Tensor.f64, y : Tensor.f64) : select_k_best =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if k < 1 orelse k > p then
          MlError.fail (MlError.InvalidConfig,
            "SelectKBest k (" ^ Int.toString k ^ ") must be in [1, " ^ Int.toString p ^ "]")
        else ()
      val {scores, pvalues} = scoreFunc (x, y)
      val scV = validateScores1d ("SelectKBest scores", p, scores)
      val _ = validateScores1d ("SelectKBest pvalues", p, pvalues)
      val selected = topKIndices (scV, p, k)
    in
      {
        support = mkSupportMask (p, selected),
        selectedCols = selected,
        scores = Tensor.contiguous scores,
        pvalues = Tensor.contiguous pvalues,
        nFeatures = p
      }
    end

  fun transformSelectKBest (m : select_k_best) (x : Tensor.f64) : Tensor.f64 =
    sliceCols (x, #nFeatures m, #selectedCols m)

  fun inverseTransformSelectKBest (m : select_k_best) (x : Tensor.f64) : Tensor.f64 =
    expandCols (x, #nFeatures m, #selectedCols m)

  fun kBestSupport (m : select_k_best) : Tensor.mask = #support m

  fun kBestScores (m : select_k_best) = {scores = #scores m, pvalues = #pvalues m}

  fun fitSelectPercentileClass ({scoreFunc, percentile} : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real})
                               (x : Tensor.f64, y : Tensor.i64) : select_percentile =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val _ = MlMatrix.validateLabels (n, y)
      val () =
        if not (Real.isFinite percentile) orelse percentile <= 0.0 orelse percentile > 100.0 then
          MlError.fail (MlError.InvalidConfig, "SelectPercentile percentile must be in (0, 100]")
        else ()
      val k = Int.max (1, Int.min (p, Real.round (percentile / 100.0 * Real.fromInt p)))
      val {scores, pvalues} = scoreFunc (x, y)
      val scV = validateScores1d ("SelectPercentile scores", p, scores)
      val _ = validateScores1d ("SelectPercentile pvalues", p, pvalues)
      val selected = topKIndices (scV, p, k)
    in
      {
        support = mkSupportMask (p, selected),
        selectedCols = selected,
        scores = Tensor.contiguous scores,
        pvalues = Tensor.contiguous pvalues,
        nFeatures = p
      }
    end

  fun fitSelectPercentileReg ({scoreFunc, percentile} : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real})
                             (x : Tensor.f64, y : Tensor.f64) : select_percentile =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if not (Real.isFinite percentile) orelse percentile <= 0.0 orelse percentile > 100.0 then
          MlError.fail (MlError.InvalidConfig, "SelectPercentile percentile must be in (0, 100]")
        else ()
      val k = Int.max (1, Int.min (p, Real.round (percentile / 100.0 * Real.fromInt p)))
      val {scores, pvalues} = scoreFunc (x, y)
      val scV = validateScores1d ("SelectPercentile scores", p, scores)
      val _ = validateScores1d ("SelectPercentile pvalues", p, pvalues)
      val selected = topKIndices (scV, p, k)
    in
      {
        support = mkSupportMask (p, selected),
        selectedCols = selected,
        scores = Tensor.contiguous scores,
        pvalues = Tensor.contiguous pvalues,
        nFeatures = p
      }
    end

  fun transformSelectPercentile (m : select_percentile) (x : Tensor.f64) : Tensor.f64 =
    sliceCols (x, #nFeatures m, #selectedCols m)

  fun inverseTransformSelectPercentile (m : select_percentile) (x : Tensor.f64) : Tensor.f64 =
    expandCols (x, #nFeatures m, #selectedCols m)

  fun percentileSupport (m : select_percentile) : Tensor.mask = #support m

  fun percentileScores (m : select_percentile) = {scores = #scores m, pvalues = #pvalues m}

  (* ---- Built-in Importance Extractors & SelectFromModel ---- *)

  fun collapseCoefImportance (coef : Tensor.f64) : Tensor.f64 =
    let
      val cc = Tensor.contiguous coef
      val rv = Tensor.toRealVector cc
    in
      case Tensor.shape cc of
        [p] => Tensor.fromRealVector ([p], RealVector.tabulate (p, fn j => Real.abs (RealVector.sub (rv, j))))
      | [k, p] =>
          Tensor.fromRealVector ([p], RealVector.tabulate (p, fn j =>
            let
              fun sumRows (r, acc) =
                if r >= k then acc
                else sumRows (r + 1, acc + Real.abs (RealVector.sub (rv, r * p + j)))
            in sumRows (0, 0.0) end))
      | s => MlError.fail (MlError.ShapeMismatch,
               "unexpected coef rank " ^ Int.toString (List.length s))
    end

  fun ridgeImportance ({alpha} : {alpha : real}) (x : Tensor.f64, y : Tensor.f64) : Tensor.f64 =
    let
      val m = MlLinear.fitRidge {alpha = alpha, fitIntercept = true, tol = 1.0e~6, maxIter = 1000}
                (MlMatrix.Dense x, y)
    in
      collapseCoefImportance (#coef (MlLinear.ridgeParams m))
    end

  fun lassoImportance ({alpha} : {alpha : real}) (x : Tensor.f64, y : Tensor.f64) : Tensor.f64 =
    let
      val m = MlLinear.fitLasso {alpha = alpha, fitIntercept = true, tol = 1.0e~5, maxIter = 2000, positive = false}
                (x, y)
    in
      collapseCoefImportance (#coef (MlLinear.lassoParams m))
    end

  fun logisticImportance ({c} : {c : real}) (x : Tensor.f64, y : Tensor.i64) : Tensor.f64 =
    let
      val m = MlLinear.fitLogistic {
        penalty = MlLinear.PenaltyL2,
        c = c,
        fitIntercept = true,
        tol = 1.0e~5,
        maxIter = 500
      } (MlMatrix.Dense x, y)
    in
      collapseCoefImportance (#coef (MlLinear.logisticParams m))
    end

  fun selectFromModelCore (p : int, imps : Tensor.f64, thresholdOpt : real option, maxFeaturesOpt : int option)
      : select_from_model =
    let
      val () =
        case maxFeaturesOpt of
          NONE => ()
        | SOME mf =>
            if mf < 1 then
              MlError.fail (MlError.InvalidConfig, "SelectFromModel maxFeatures must be >= 1")
            else ()
      val () =
        case thresholdOpt of
          NONE => ()
        | SOME th =>
            if not (Real.isFinite th) then
              MlError.fail (MlError.InvalidConfig, "SelectFromModel threshold must be finite")
            else ()
      val impV = validateFiniteScores1d ("SelectFromModel importances", p, imps)
      val thresh =
        case thresholdOpt of
          SOME th => th
        | NONE =>
            let
              val v0 = RealVector.sub (impV, 0)
              fun bounds (j, lo, hi) =
                if j >= p then (lo, hi)
                else
                  let val w = RealVector.sub (impV, j)
                  in bounds (j + 1, Real.min (lo, w), Real.max (hi, w)) end
              val (lo, hi) = bounds (1, v0, v0)
              val rawMean =
                if Real.== (lo, hi) then lo
                else if Real.isFinite (hi - lo) then
                  let
                    fun sumLp (j, acc) =
                      if j >= p then lo + acc / Real.fromInt p
                      else sumLp (j + 1, acc + (RealVector.sub (impV, j) - lo))
                  in sumLp (0, 0.0) end
                else
                  let
                    val s = Real.max (Real.abs lo, Real.abs hi)
                    fun sumLp (j, acc) =
                      if j >= p then s * (acc / Real.fromInt p)
                      else sumLp (j + 1, acc + RealVector.sub (impV, j) / s)
                  in sumLp (0, 0.0) end
            in
              Real.min (hi, rawMean)
            end
      val candList =
        let
          fun lp (j, acc) =
            if j >= p then List.rev acc
            else
              let val w = RealVector.sub (impV, j)
              in if w >= thresh then lp (j + 1, (w, j) :: acc) else lp (j + 1, acc) end
        in lp (0, []) end
      val () =
        if List.null candList then
          MlError.fail (MlError.InvalidInput,
            "SelectFromModel selected zero features above threshold")
        else ()
      val selectedCols =
        case maxFeaturesOpt of
          NONE => Vector.fromList (List.map #2 candList)
        | SOME mf =>
            if List.length candList <= mf then Vector.fromList (List.map #2 candList)
            else
              let
                val arr = Array.fromList candList
                val () = ArraySort.sort compareScoreDesc arr
                val picked = Array.tabulate (mf, fn i => #2 (Array.sub (arr, i)))
                val () = ArraySort.sort Int.compare picked
              in
                Array.vector picked
              end
    in
      {
        support = mkSupportMask (p, selectedCols),
        selectedCols = selectedCols,
        importances = Tensor.fromRealVector ([p], impV),
        nFeatures = p
      }
    end

  fun fitSelectFromModelClass ({fitImportance, threshold, maxFeatures}
                               : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, threshold : real option, maxFeatures : int option})
                              (x : Tensor.f64, y : Tensor.i64) : select_from_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val _ = MlMatrix.validateLabels (n, y)
      val imps = fitImportance (x, y)
    in
      selectFromModelCore (p, imps, threshold, maxFeatures)
    end

  fun fitSelectFromModelReg ({fitImportance, threshold, maxFeatures}
                             : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, threshold : real option, maxFeatures : int option})
                            (x : Tensor.f64, y : Tensor.f64) : select_from_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val imps = fitImportance (x, y)
    in
      selectFromModelCore (p, imps, threshold, maxFeatures)
    end

  fun transformSelectFromModel (m : select_from_model) (x : Tensor.f64) : Tensor.f64 =
    sliceCols (x, #nFeatures m, #selectedCols m)

  fun inverseTransformSelectFromModel (m : select_from_model) (x : Tensor.f64) : Tensor.f64 =
    expandCols (x, #nFeatures m, #selectedCols m)

  fun fromModelSupport (m : select_from_model) : Tensor.mask = #support m

  fun fromModelImportances (m : select_from_model) : Tensor.f64 = #importances m

  (* ---- RFE & RFECV ---- *)

  fun rfeRunSteps (p : int, x : Tensor.f64, fitImpOnSub : Tensor.f64 -> Tensor.f64,
                   minFeatures : int, step : int) : int array * (int * int vector) list =
    (* Returns (rankingArray, list of (nActive, activeCols) from p down to minFeatures) *)
    let
      val ranking = Array.array (p, 1)
      val active = ref (Vector.tabulate (p, fn i => i))
      val historyRev = ref ([] : (int * int vector) list)
      fun elimStep (curRank : int) =
        let
          val act = !active
          val nAct = Vector.length act
          val () = historyRev := (nAct, act) :: !historyRev
        in
          if nAct <= minFeatures then ()
          else
            let
              val xSub = sliceCols (x, p, act)
              val imps = validateFiniteScores1d ("RFE importance", nAct, fitImpOnSub xSub)
              val nDrop = Int.min (step, nAct - minFeatures)
              val scored = Array.tabulate (nAct, fn i => (RealVector.sub (imps, i), i))
              (* Sort ascending by importance to drop the smallest *)
              val () = ArraySort.sort (fn ((s1, i1), (s2, i2)) =>
                case Real.compare (s1, s2) of EQUAL => Int.compare (i1, i2) | ord => ord) scored
              val dropMask = Array.array (nAct, false)
              fun markDrop d =
                if d >= nDrop then ()
                else
                  let
                    val localIdx = #2 (Array.sub (scored, d))
                    val origFeat = Vector.sub (act, localIdx)
                  in
                    Array.update (dropMask, localIdx, true);
                    Array.update (ranking, origFeat, curRank);
                    markDrop (d + 1)
                  end
              val () = markDrop 0
              val nextAct =
                let
                  fun collect (i, accRev) =
                    if i >= nAct then Vector.fromList (List.rev accRev)
                    else if Array.sub (dropMask, i) then collect (i + 1, accRev)
                    else collect (i + 1, Vector.sub (act, i) :: accRev)
                in collect (0, []) end
            in
              active := nextAct;
              elimStep (curRank + 1)
            end
        end
      val () = elimStep 2
      (* Renumber non-1 ranks so lowest-ranked (dropped first) has highest rank, selected = 1 *)
      val maxRank =
        let
          fun lp (j, mx) = if j >= p then mx else lp (j + 1, Int.max (mx, Array.sub (ranking, j)))
        in lp (0, 1) end
      val () =
        if maxRank > 1 then
          let
            fun remap j =
              if j >= p then ()
              else
                let val r = Array.sub (ranking, j)
                in
                  if r > 1 then Array.update (ranking, j, (maxRank + 2) - r) else ();
                  remap (j + 1)
                end
          in remap 0 end
        else ()
    in
      (ranking, List.rev (!historyRev))
    end

  fun fitRfeClass ({fitImportance, nFeaturesToSelect, step}
                   : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, nFeaturesToSelect : int, step : int})
                  (x : Tensor.f64, y : Tensor.i64) : rfe_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val _ = MlMatrix.validateLabels (n, y)
      val () =
        if nFeaturesToSelect < 1 orelse nFeaturesToSelect > p then
          MlError.fail (MlError.InvalidConfig, "RFE nFeaturesToSelect must be in [1, nFeatures]")
        else if step < 1 then
          MlError.fail (MlError.InvalidConfig, "RFE step must be >= 1")
        else ()
      val (rankArr, history) = rfeRunSteps (p, x, fn xSub => fitImportance (xSub, y), nFeaturesToSelect, step)
      val (_, selectedCols) = List.last history
      val rankVec = Vector.tabulate (p, fn j => Int64.fromInt (Array.sub (rankArr, j)))
    in
      {
        support = mkSupportMask (p, selectedCols),
        selectedCols = selectedCols,
        ranking = Tensor.fromVector TensorDtype.i64 ([p], rankVec),
        nFeatures = p
      }
    end

  fun fitRfeReg ({fitImportance, nFeaturesToSelect, step}
                 : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, nFeaturesToSelect : int, step : int})
                (x : Tensor.f64, y : Tensor.f64) : rfe_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if nFeaturesToSelect < 1 orelse nFeaturesToSelect > p then
          MlError.fail (MlError.InvalidConfig, "RFE nFeaturesToSelect must be in [1, nFeatures]")
        else if step < 1 then
          MlError.fail (MlError.InvalidConfig, "RFE step must be >= 1")
        else ()
      val (rankArr, history) = rfeRunSteps (p, x, fn xSub => fitImportance (xSub, y), nFeaturesToSelect, step)
      val (_, selectedCols) = List.last history
      val rankVec = Vector.tabulate (p, fn j => Int64.fromInt (Array.sub (rankArr, j)))
    in
      {
        support = mkSupportMask (p, selectedCols),
        selectedCols = selectedCols,
        ranking = Tensor.fromVector TensorDtype.i64 ([p], rankVec),
        nFeatures = p
      }
    end

  fun transformRfe (m : rfe_model) (x : Tensor.f64) : Tensor.f64 =
    sliceCols (x, #nFeatures m, #selectedCols m)

  fun inverseTransformRfe (m : rfe_model) (x : Tensor.f64) : Tensor.f64 =
    expandCols (x, #nFeatures m, #selectedCols m)

  fun rfeSupport (m : rfe_model) : Tensor.mask = #support m

  fun rfeRanking (m : rfe_model) : Tensor.i64 = #ranking m

  fun rfeGridSizes (p : int, minFeatures : int, step : int) : int vector =
    let
      fun lp (cur, acc) =
        if cur <= minFeatures then Vector.fromList (cur :: acc)
        else lp (cur - Int.min (step, cur - minFeatures), cur :: acc)
    in
      lp (p, [])
    end

  fun fitRfecvClass ({estimator, fitImportance, minFeaturesToSelect, step, cv, seed}
                     : {estimator : MlPipe.classifier_spec, fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64,
                        minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word})
                    (x : Tensor.f64, y : Tensor.i64) : rfecv_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val _ = MlMatrix.validateLabels (n, y)
      val () =
        if minFeaturesToSelect < 1 orelse minFeaturesToSelect > p then
          MlError.fail (MlError.InvalidConfig, "RFECV minFeaturesToSelect must be in [1, nFeatures]")
        else if step < 1 then
          MlError.fail (MlError.InvalidConfig, "RFECV step must be >= 1")
        else if cv < 2 then
          MlError.fail (MlError.InvalidConfig, "RFECV cv must be >= 2")
        else ()
      val folds = MlSplit.stratifiedKFold {y = y, nSplits = cv, shuffle = true, seed = seed}
      (* Determine the canonical grid sizes [minFeaturesToSelect .. p] produced by step *)
      val ascSizes = rfeGridSizes (p, minFeaturesToSelect, step)
      val nGrid = Vector.length ascSizes
      val sumScores = Array.array (nGrid, 0.0)
      fun foldLp f =
        if f >= cv then ()
        else
          let
            val {train, test} = Vector.sub (folds, f)
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeLabels (y, train)
            val xTe = MlMatrix.takeRows (x, test)
            val yTe = MlMatrix.takeLabels (y, test)
            val (_, foldHist) = rfeRunSteps (p, xTr, fn xSub => fitImportance (xSub, yTr), minFeaturesToSelect, step)
            val ascHist = List.rev foldHist
            fun evalSteps (i, []) = ignore i
              | evalSteps (i, (_, cols) :: rest) =
                  let
                    val xTrSub = sliceCols (xTr, p, cols)
                    val xTeSub = sliceCols (xTe, p, cols)
                    val fitted = #fit estimator (xTrSub, yTr, NONE)
                    val preds = #predict fitted xTeSub
                    val acc = MlMetrics.accuracy {yTrue = yTe, yPred = preds, sampleWeight = NONE}
                  in
                    Array.update (sumScores, i, Array.sub (sumScores, i) + acc);
                    evalSteps (i + 1, rest)
                  end
          in
            evalSteps (0, ascHist);
            foldLp (f + 1)
          end
      val () = foldLp 0
      val meanScores = RealVector.tabulate (nGrid, fn i => Array.sub (sumScores, i) / Real.fromInt cv)
      val bestIdx =
        let
          fun lp (i, bIdx, bScore) =
            if i >= nGrid then bIdx
            else
              let val sc = RealVector.sub (meanScores, i)
              in if sc > bScore then lp (i + 1, i, sc) else lp (i + 1, bIdx, bScore) end
        in lp (1, 0, RealVector.sub (meanScores, 0)) end
      val bestK = Vector.sub (ascSizes, bestIdx)
      val fullRfe = fitRfeClass {
        fitImportance = fitImportance,
        nFeaturesToSelect = bestK,
        step = step
      } (x, y)
    in
      {
        support = rfeSupport fullRfe,
        selectedCols = #selectedCols fullRfe,
        ranking = rfeRanking fullRfe,
        nFeaturesGrid = Tensor.fromVector TensorDtype.i64 ([nGrid], Vector.map Int64.fromInt ascSizes),
        meanScores = Tensor.fromRealVector ([nGrid], meanScores),
        nFeatures = p
      }
    end

  fun fitRfecvReg ({estimator, fitImportance, minFeaturesToSelect, step, cv, seed}
                   : {estimator : MlPipe.regressor_spec, fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64,
                      minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word})
                  (x : Tensor.f64, y : Tensor.f64) : rfecv_model =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if minFeaturesToSelect < 1 orelse minFeaturesToSelect > p then
          MlError.fail (MlError.InvalidConfig, "RFECV minFeaturesToSelect must be in [1, nFeatures]")
        else if step < 1 then
          MlError.fail (MlError.InvalidConfig, "RFECV step must be >= 1")
        else if cv < 2 then
          MlError.fail (MlError.InvalidConfig, "RFECV cv must be >= 2")
        else ()
      val folds = MlSplit.kFold {nSamples = n, nSplits = cv, shuffle = true, seed = seed}
      val ascSizes = rfeGridSizes (p, minFeaturesToSelect, step)
      val nGrid = Vector.length ascSizes
      val sumScores = Array.array (nGrid, 0.0)
      fun foldLp f =
        if f >= cv then ()
        else
          let
            val {train, test} = Vector.sub (folds, f)
            val xTr = MlMatrix.takeRows (x, train)
            val yTr = MlMatrix.takeTargets (y, train)
            val xTe = MlMatrix.takeRows (x, test)
            val yTe = MlMatrix.takeTargets (y, test)
            val (_, foldHist) = rfeRunSteps (p, xTr, fn xSub => fitImportance (xSub, yTr), minFeaturesToSelect, step)
            val ascHist = List.rev foldHist
            fun evalSteps (i, []) = ignore i
              | evalSteps (i, (_, cols) :: rest) =
                  let
                    val xTrSub = sliceCols (xTr, p, cols)
                    val xTeSub = sliceCols (xTe, p, cols)
                    val fitted = #fit estimator (xTrSub, yTr, NONE)
                    val preds = #predict fitted xTeSub
                    val sc = MlMetrics.r2 {yTrue = yTe, yPred = preds, sampleWeight = NONE}
                  in
                    Array.update (sumScores, i, Array.sub (sumScores, i) + sc);
                    evalSteps (i + 1, rest)
                  end
          in
            evalSteps (0, ascHist);
            foldLp (f + 1)
          end
      val () = foldLp 0
      val meanScores = RealVector.tabulate (nGrid, fn i => Array.sub (sumScores, i) / Real.fromInt cv)
      val bestIdx =
        let
          fun lp (i, bIdx, bScore) =
            if i >= nGrid then bIdx
            else
              let val sc = RealVector.sub (meanScores, i)
              in if sc > bScore then lp (i + 1, i, sc) else lp (i + 1, bIdx, bScore) end
        in lp (1, 0, RealVector.sub (meanScores, 0)) end
      val bestK = Vector.sub (ascSizes, bestIdx)
      val fullRfe = fitRfeReg {
        fitImportance = fitImportance,
        nFeaturesToSelect = bestK,
        step = step
      } (x, y)
    in
      {
        support = rfeSupport fullRfe,
        selectedCols = #selectedCols fullRfe,
        ranking = rfeRanking fullRfe,
        nFeaturesGrid = Tensor.fromVector TensorDtype.i64 ([nGrid], Vector.map Int64.fromInt ascSizes),
        meanScores = Tensor.fromRealVector ([nGrid], meanScores),
        nFeatures = p
      }
    end

  fun transformRfecv (m : rfecv_model) (x : Tensor.f64) : Tensor.f64 =
    sliceCols (x, #nFeatures m, #selectedCols m)

  fun inverseTransformRfecv (m : rfecv_model) (x : Tensor.f64) : Tensor.f64 =
    expandCols (x, #nFeatures m, #selectedCols m)

  fun rfecvSupport (m : rfecv_model) : Tensor.mask = #support m

  fun rfecvRanking (m : rfecv_model) : Tensor.i64 = #ranking m

  fun rfecvGridScores (m : rfecv_model) =
    {nFeatures = #nFeaturesGrid m, meanScores = #meanScores m}

  (* ---- MlPipe Adapters ---- *)

  fun asVarianceThreshold cfg : MlPipe.transformer_spec =
    {
      name = "VarianceThreshold",
      fit = fn (x, _, _) =>
        let val m = fitVarianceThreshold cfg x
        in {
          name = "VarianceThreshold",
          transform = transformVarianceThreshold m,
          inverseTransform = SOME (inverseTransformVarianceThreshold m)
        } end
    }

  fun asSelectKBestClass cfg : MlPipe.transformer_spec =
    {
      name = "SelectKBest",
      fit = fn (x, yOpt, _) =>
        case yOpt of
          NONE => MlError.fail (MlError.InvalidInput, "SelectKBestClass requires classification labels")
        | SOME y =>
            let val m = fitSelectKBestClass cfg (x, y)
            in {
              name = "SelectKBest",
              transform = transformSelectKBest m,
              inverseTransform = SOME (inverseTransformSelectKBest m)
            } end
    }

  fun asSelectKBestReg cfg : MlPipe.transformer_spec =
    {
      name = "SelectKBestReg",
      fit = fn (x, _, yRegOpt) =>
        case yRegOpt of
          NONE => MlError.fail (MlError.InvalidInput, "SelectKBestReg requires regression targets")
        | SOME y =>
            let val m = fitSelectKBestReg cfg (x, y)
            in {
              name = "SelectKBestReg",
              transform = transformSelectKBest m,
              inverseTransform = SOME (inverseTransformSelectKBest m)
            } end
    }

  fun asSelectPercentileClass cfg : MlPipe.transformer_spec =
    {
      name = "SelectPercentile",
      fit = fn (x, yOpt, _) =>
        case yOpt of
          NONE => MlError.fail (MlError.InvalidInput, "SelectPercentileClass requires classification labels")
        | SOME y =>
            let val m = fitSelectPercentileClass cfg (x, y)
            in {
              name = "SelectPercentile",
              transform = transformSelectPercentile m,
              inverseTransform = SOME (inverseTransformSelectPercentile m)
            } end
    }

  fun asSelectPercentileReg cfg : MlPipe.transformer_spec =
    {
      name = "SelectPercentileReg",
      fit = fn (x, _, yRegOpt) =>
        case yRegOpt of
          NONE => MlError.fail (MlError.InvalidInput, "SelectPercentileReg requires regression targets")
        | SOME y =>
            let val m = fitSelectPercentileReg cfg (x, y)
            in {
              name = "SelectPercentileReg",
              transform = transformSelectPercentile m,
              inverseTransform = SOME (inverseTransformSelectPercentile m)
            } end
    }

  fun asSelectFromModelClass cfg : MlPipe.transformer_spec =
    {
      name = "SelectFromModel",
      fit = fn (x, yOpt, _) =>
        case yOpt of
          NONE => MlError.fail (MlError.InvalidInput, "SelectFromModelClass requires classification labels")
        | SOME y =>
            let val m = fitSelectFromModelClass cfg (x, y)
            in {
              name = "SelectFromModel",
              transform = transformSelectFromModel m,
              inverseTransform = SOME (inverseTransformSelectFromModel m)
            } end
    }

  fun asSelectFromModelReg cfg : MlPipe.transformer_spec =
    {
      name = "SelectFromModelReg",
      fit = fn (x, _, yRegOpt) =>
        case yRegOpt of
          NONE => MlError.fail (MlError.InvalidInput, "SelectFromModelReg requires regression targets")
        | SOME y =>
            let val m = fitSelectFromModelReg cfg (x, y)
            in {
              name = "SelectFromModelReg",
              transform = transformSelectFromModel m,
              inverseTransform = SOME (inverseTransformSelectFromModel m)
            } end
    }

  fun asRfeClass cfg : MlPipe.transformer_spec =
    {
      name = "RFE",
      fit = fn (x, yOpt, _) =>
        case yOpt of
          NONE => MlError.fail (MlError.InvalidInput, "RfeClass requires classification labels")
        | SOME y =>
            let val m = fitRfeClass cfg (x, y)
            in {
              name = "RFE",
              transform = transformRfe m,
              inverseTransform = SOME (inverseTransformRfe m)
            } end
    }

  fun asRfeReg cfg : MlPipe.transformer_spec =
    {
      name = "RFEReg",
      fit = fn (x, _, yRegOpt) =>
        case yRegOpt of
          NONE => MlError.fail (MlError.InvalidInput, "RfeReg requires regression targets")
        | SOME y =>
            let val m = fitRfeReg cfg (x, y)
            in {
              name = "RFEReg",
              transform = transformRfe m,
              inverseTransform = SOME (inverseTransformRfe m)
            } end
    }

  fun asRfecvClass cfg : MlPipe.transformer_spec =
    {
      name = "RFECV",
      fit = fn (x, yOpt, _) =>
        case yOpt of
          NONE => MlError.fail (MlError.InvalidInput, "RfecvClass requires classification labels")
        | SOME y =>
            let val m = fitRfecvClass cfg (x, y)
            in {
              name = "RFECV",
              transform = transformRfecv m,
              inverseTransform = SOME (inverseTransformRfecv m)
            } end
    }

  fun asRfecvReg cfg : MlPipe.transformer_spec =
    {
      name = "RFECVReg",
      fit = fn (x, _, yRegOpt) =>
        case yRegOpt of
          NONE => MlError.fail (MlError.InvalidInput, "RfecvReg requires regression targets")
        | SOME y =>
            let val m = fitRfecvReg cfg (x, y)
            in {
              name = "RFECVReg",
              transform = transformRfecv m,
              inverseTransform = SOME (inverseTransformRfecv m)
            } end
    }
end
