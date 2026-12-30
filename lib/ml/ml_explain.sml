(* Model explainability: permutation feature importance, 1-D and 2-D partial
   dependence with individual conditional expectation (ICE), exact
   polynomial-time TreeSHAP and TreeSHAP pairwise interactions, analytical
   LinearSHAP, and model-agnostic KernelSHAP.

   Implements: ML_EXPLAIN *)
structure MlExplain :> ML_EXPLAIN =
struct
  datatype shap_perturbation =
      TreePathDependent
    | Interventional of Tensor.f64

  type shap_explanation = {
    baseValues : Tensor.f64,
    values : Tensor.f64
  }

  (* ---- Small Utilities & Sorting ---- *)

  fun sortRealArray (arr : RealArray.array, n : int) : unit =
    if n <= 1 then ()
    else
      let
        val tmp = RealArray.array (n, 0.0)
        fun ins (lo, hi) =
          let
            fun lp i =
              if i > hi then ()
              else
                let
                  val key = RealArray.sub (arr, i)
                  fun shift j =
                    if j <= lo then RealArray.update (arr, lo, key)
                    else
                      let val v = RealArray.sub (arr, j - 1)
                      in
                        if v > key then (RealArray.update (arr, j, v); shift (j - 1))
                        else RealArray.update (arr, j, key)
                      end
                in
                  shift i; lp (i + 1)
                end
          in
            lp (lo + 1)
          end
        fun merge (lo, mid, hi) =
          let
            fun copy i =
              if i > hi then ()
              else (RealArray.update (tmp, i, RealArray.sub (arr, i)); copy (i + 1))
            val () = copy lo
            fun lp (i, j, k) =
              if k > hi then ()
              else if i > mid then
                (RealArray.update (arr, k, RealArray.sub (tmp, j)); lp (i, j + 1, k + 1))
              else if j > hi then
                (RealArray.update (arr, k, RealArray.sub (tmp, i)); lp (i + 1, j, k + 1))
              else
                let
                  val vi = RealArray.sub (tmp, i)
                  val vj = RealArray.sub (tmp, j)
                in
                  if vi <= vj then
                    (RealArray.update (arr, k, vi); lp (i + 1, j, k + 1))
                  else
                    (RealArray.update (arr, k, vj); lp (i, j + 1, k + 1))
                end
          in
            lp (lo, mid + 1, lo)
          end
        fun msort (lo, hi) =
          if hi - lo <= 16 then ins (lo, hi)
          else
            let val mid = lo + (hi - lo) div 2
            in
              msort (lo, mid);
              msort (mid + 1, hi);
              if RealArray.sub (arr, mid) <= RealArray.sub (arr, mid + 1) then ()
              else merge (lo, mid, hi)
            end
      in
        msort (0, n - 1)
      end

  fun checkFiniteVec (rv : RealVector.vector) : unit =
    let
      val n = RealVector.length rv
      fun lp i =
        if i >= n then ()
        else
          let val v = RealVector.sub (rv, i)
          in
            if Real.isFinite v then lp (i + 1)
            else if Real.isNan v then
              MlError.fail (MlError.NonFiniteInput, "prediction contains NaN")
            else
              MlError.fail (MlError.NonFiniteInput, "prediction contains Inf")
          end
    in
      lp 0
    end

  fun validatePredictOutput (expectedRows : int, out : Tensor.f64) : int * RealVector.vector =
    let
      val rv = Tensor.toRealVector (Tensor.contiguous out)
      val () = checkFiniteVec rv
    in
      case Tensor.shape out of
        [m] =>
          if m <> expectedRows then
            MlError.fail (MlError.ShapeMismatch,
              "predictFn returned " ^ Int.toString m ^ " rows, expected " ^ Int.toString expectedRows)
          else (1, rv)
      | [m, k] =>
          if m <> expectedRows orelse k < 1 then
            MlError.fail (MlError.ShapeMismatch,
              "predictFn returned invalid shape [" ^ Int.toString m ^ ", " ^ Int.toString k ^ "]")
          else (k, rv)
      | s =>
          MlError.fail (MlError.ShapeMismatch,
            "predictFn must return rank-1 or rank-2 tensor, got rank " ^ Int.toString (List.length s))
    end

  fun pascalTable (maxN : int) : RealArray.array * int =
    let
      val stride = maxN + 1
      val tab = RealArray.array (stride * stride, 0.0)
      fun fillN n =
        if n > maxN then ()
        else
          let
            val row = n * stride
            val () = RealArray.update (tab, row, 1.0)
            fun fillK k =
              if k > n then ()
              else
                let
                  val v =
                    if k = n then 1.0
                    else RealArray.sub (tab, (n - 1) * stride + k - 1)
                         + RealArray.sub (tab, (n - 1) * stride + k)
                in
                  RealArray.update (tab, row + k, v);
                  fillK (k + 1)
                end
          in
            fillK 1;
            fillN (n + 1)
          end
      val () = fillN 0
    in
      (tab, stride)
    end

  fun binom (tab : RealArray.array, stride : int, n : int, k : int) : real =
    if k < 0 orelse k > n then 0.0
    else if n < stride then RealArray.sub (tab, n * stride + k)
    else
      let
        val kk = if k > n - k then n - k else k
        fun lp (i, acc) =
          if i >= kk then acc
          else lp (i + 1, acc * Real.fromInt (n - i) / Real.fromInt (i + 1))
      in
        lp (0, 1.0)
      end

  (* ---- Permutation Importance ---- *)

  fun permutationImportance {predictScore, x, nRepeats, seed} =
    let
      val lim = MlError.defaultLimits
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () =
        if nRepeats < 1 then
          MlError.fail (MlError.InvalidConfig, "nRepeats must be >= 1")
        else if nRepeats > #maxIter lim then
          MlError.fail (MlError.LimitExceeded, "nRepeats exceeds maxIter")
        else ()
      val baseline = predictScore x
      val () =
        if not (Real.isFinite baseline) then
          MlError.fail (MlError.NonFiniteInput, "baseline predictScore returned non-finite value")
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val imps = RealArray.array (p * nRepeats, 0.0)
      val means = RealArray.array (p, 0.0)
      val stds = RealArray.array (p, 0.0)
      val perm = Array.tabulate (n, fn i => i)
      val work = RealArray.array (n * p, 0.0)

      fun copyBase () =
        let
          fun lp idx =
            if idx >= n * p then ()
            else (RealArray.update (work, idx, RealVector.sub (xv, idx)); lp (idx + 1))
        in lp 0 end
      val () = copyBase ()

      fun shufflePerm (g0 : Random.gen) : Random.gen =
        let
          fun lp (i, g) =
            if i <= 0 then g
            else
              let
                val (w, g') = Random.below (Word64.fromInt (i + 1)) g
                val j = Word64.toInt w
                val tmp = Array.sub (perm, i)
              in
                Array.update (perm, i, Array.sub (perm, j));
                Array.update (perm, j, tmp);
                lp (i - 1, g')
              end
        in
          lp (n - 1, g0)
        end

      fun restoreCol (f : int) : unit =
        let
          fun lp i =
            if i >= n then ()
            else (RealArray.update (work, i * p + f, RealVector.sub (xv, i * p + f)); lp (i + 1))
        in lp 0 end

      fun evalFeat (f : int, g0 : Random.gen) : Random.gen =
        if f >= p then g0
        else
          let
            fun rep (r, g, sumImp) =
              if r >= nRepeats then (g, sumImp)
              else
                let
                  val g' = shufflePerm g
                  fun applyCol i =
                    if i >= n then ()
                    else
                      let val srcRow = Array.sub (perm, i)
                      in
                        RealArray.update (work, i * p + f, RealVector.sub (xv, srcRow * p + f));
                        applyCol (i + 1)
                      end
                  val () = applyCol 0
                  val xPerm = Tensor.fromRealVector ([n, p], RealArray.vector work)
                  val s = predictScore xPerm
                  val () =
                    if not (Real.isFinite s) then
                      MlError.fail (MlError.NonFiniteInput, "predictScore returned non-finite value on permuted data")
                    else ()
                  val imp = baseline - s
                in
                  RealArray.update (imps, f * nRepeats + r, imp);
                  rep (r + 1, g', sumImp + imp)
                end
            val (gNext, sumImp) = rep (0, g0, 0.0)
            val () = restoreCol f
            val meanImp = sumImp / Real.fromInt nRepeats
            val () = RealArray.update (means, f, meanImp)
            fun sumSq (r, acc) =
              if r >= nRepeats then acc
              else
                let val d = RealArray.sub (imps, f * nRepeats + r) - meanImp
                in sumSq (r + 1, acc + d * d) end
            val varImp = sumSq (0, 0.0) / Real.fromInt nRepeats
            val () = RealArray.update (stds, f, Math.sqrt (Real.max (0.0, varImp)))
          in
            evalFeat (f + 1, gNext)
          end

      val _ = evalFeat (0, Random.fromSeed seed)
    in
      {
        importancesMean = Tensor.fromRealVector ([p], RealArray.vector means),
        importancesStd = Tensor.fromRealVector ([p], RealArray.vector stds),
        importances = Tensor.fromRealVector ([p, nRepeats], RealArray.vector imps)
      }
    end

  (* ---- Partial Dependence (1-D & 2-D) ---- *)

  fun validatePercentiles (pLo : real, pHi : real) : unit =
    if not (Real.isFinite pLo) orelse not (Real.isFinite pHi)
       orelse pLo < 0.0 orelse pHi > 1.0 orelse pLo >= pHi then
      MlError.fail (MlError.InvalidConfig, "percentiles must be finite with 0.0 <= lo < hi <= 1.0")
    else ()

  fun linearQuantileSorted (arr : RealArray.array, m : int, q : real) : real =
    if m = 1 then RealArray.sub (arr, 0)
    else if q <= 0.0 then RealArray.sub (arr, 0)
    else if q >= 1.0 then RealArray.sub (arr, m - 1)
    else
      let
        val pos = q * Real.fromInt (m - 1)
        val lo = Int.min (m - 1, Real.floor pos)
        val hi = Int.min (m - 1, lo + 1)
        val frac = pos - Real.fromInt lo
      in
        (1.0 - frac) * RealArray.sub (arr, lo) + frac * RealArray.sub (arr, hi)
      end

  fun checkAllocSize (what : string, a : int, b : int) : int =
    let
      val maxReals = IntInf.div (#maxBytes MlError.defaultLimits, IntInf.fromInt 8)
      val maxI =
        case Int.maxInt of
          SOME m => IntInf.min (maxReals, IntInf.fromInt m)
        | NONE => maxReals
      val prod = IntInf.* (IntInf.fromInt a, IntInf.fromInt b)
    in
      if IntInf.> (prod, maxI) then
        MlError.fail (MlError.LimitExceeded, what ^ " exceeds memory/allocation limit")
      else
        a * b
    end

  fun buildFeatureGrid (xv : RealVector.vector, n : int, p : int, feat : int,
                        res : int, pLo : real, pHi : real) : RealVector.vector =
    let
      val buf = RealArray.array (n, 0.0)
      fun collect (i, cnt) =
        if i >= n then cnt
        else
          let val v = RealVector.sub (xv, i * p + feat)
          in
            if Real.isNan v then collect (i + 1, cnt)
            else (RealArray.update (buf, cnt, v); collect (i + 1, cnt + 1))
          end
      val m = collect (0, 0)
      val () =
        if m = 0 then
          MlError.fail (MlError.EmptyData, "feature column contains only NaN values")
        else ()
      val () = sortRealArray (buf, m)
      val qLo = linearQuantileSorted (buf, m, pLo)
      val qHi = linearQuantileSorted (buf, m, pHi)
    in
      RealVector.tabulate (res, fn g =>
        if res = 1 then qLo
        else
          let val t = Real.fromInt g / Real.fromInt (res - 1)
          in (1.0 - t) * qLo + t * qHi end)
    end

  fun partialDependence1d {predictFn, x, feature, gridResolution, percentiles = (pLo, pHi)} =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () =
        if feature < 0 orelse feature >= p then
          MlError.fail (MlError.InvalidInput, "feature index out of bounds")
        else if gridResolution < 2 then
          MlError.fail (MlError.InvalidConfig, "gridResolution must be >= 2")
        else if gridResolution > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "gridResolution exceeds limits")
        else validatePercentiles (pLo, pHi)
      val totalRows = checkAllocSize ("partialDependence1d batch rows", n, gridResolution)
      val totalElems = checkAllocSize ("partialDependence1d batch elements", totalRows, p)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val grid = buildFeatureGrid (xv, n, p, feature, gridResolution, pLo, pHi)

      (* Build batched [n * gridResolution, p] tensor *)
      val batchArr = RealArray.array (totalElems, 0.0)
      fun fillG g =
        if g >= gridResolution then ()
        else
          let
            val gv = RealVector.sub (grid, g)
            val rowOff = g * n
            fun fillI i =
              if i >= n then ()
              else
                let
                  val srcBase = i * p
                  val dstBase = (rowOff + i) * p
                  fun cp j =
                    if j >= p then ()
                    else
                      (RealArray.update (batchArr, dstBase + j,
                         if j = feature then gv else RealVector.sub (xv, srcBase + j));
                       cp (j + 1))
                in
                  cp 0;
                  fillI (i + 1)
                end
          in
            fillI 0;
            fillG (g + 1)
          end
      val () = fillG 0
      val batchX = Tensor.fromRealVector ([totalRows, p], RealArray.vector batchArr)
      val (nOut, predRv) = validatePredictOutput (totalRows, predictFn batchX)
      val invN = 1.0 / Real.fromInt n
    in
      if nOut = 1 then
        let
          val indiv = RealArray.array (n * gridResolution, 0.0)
          val avg = RealArray.array (gridResolution, 0.0)
          fun accG g =
            if g >= gridResolution then ()
            else
              let
                val srcOff = g * n
                fun accI (i, s) =
                  if i >= n then s
                  else
                    let val v = RealVector.sub (predRv, srcOff + i)
                    in
                      RealArray.update (indiv, i * gridResolution + g, v);
                      accI (i + 1, s + v)
                    end
                val s = accI (0, 0.0)
              in
                RealArray.update (avg, g, s * invN);
                accG (g + 1)
              end
          val () = accG 0
        in
          {
            grid = Tensor.fromRealVector ([gridResolution], grid),
            average = Tensor.fromRealVector ([gridResolution], RealArray.vector avg),
            individual = Tensor.fromRealVector ([n, gridResolution], RealArray.vector indiv)
          }
        end
      else
        let
          val indiv = RealArray.array (n * gridResolution * nOut, 0.0)
          val avg = RealArray.array (gridResolution * nOut, 0.0)
          fun accG g =
            if g >= gridResolution then ()
            else
              let
                val srcOff = g * n
                fun accI i =
                  if i >= n then ()
                  else
                    let
                      val sBase = (srcOff + i) * nOut
                      val dBase = (i * gridResolution + g) * nOut
                      val aBase = g * nOut
                      fun accC c =
                        if c >= nOut then ()
                        else
                          let val v = RealVector.sub (predRv, sBase + c)
                          in
                            RealArray.update (indiv, dBase + c, v);
                            RealArray.update (avg, aBase + c, RealArray.sub (avg, aBase + c) + v);
                            accC (c + 1)
                          end
                    in
                      accC 0;
                      accI (i + 1)
                    end
                val () = accI 0
                fun normC c =
                  if c >= nOut then ()
                  else
                    (RealArray.update (avg, g * nOut + c, RealArray.sub (avg, g * nOut + c) * invN);
                     normC (c + 1))
              in
                normC 0;
                accG (g + 1)
              end
          val () = accG 0
        in
          {
            grid = Tensor.fromRealVector ([gridResolution], grid),
            average = Tensor.fromRealVector ([gridResolution, nOut], RealArray.vector avg),
            individual = Tensor.fromRealVector ([n, gridResolution, nOut], RealArray.vector indiv)
          }
        end
    end

  fun partialDependence2d {predictFn, x, features = (fX, fY), gridResolution = (gx, gy), percentiles = (pLo, pHi)} =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = true} x
      val () =
        if fX < 0 orelse fX >= p orelse fY < 0 orelse fY >= p orelse fX = fY then
          MlError.fail (MlError.InvalidInput, "features must be distinct indices in [0, nFeatures)")
        else if gx < 2 orelse gy < 2 then
          MlError.fail (MlError.InvalidConfig, "gridResolution entries must be >= 2")
        else if gx > #maxSamples MlError.defaultLimits orelse gy > #maxSamples MlError.defaultLimits then
          MlError.fail (MlError.LimitExceeded, "gridResolution exceeds limits")
        else validatePercentiles (pLo, pHi)
      val nGrid = checkAllocSize ("partialDependence2d grid cells", gx, gy)
      val totalRows = checkAllocSize ("partialDependence2d batch rows", n, nGrid)
      val totalElems = checkAllocSize ("partialDependence2d batch elements", totalRows, p)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val gridX = buildFeatureGrid (xv, n, p, fX, gx, pLo, pHi)
      val gridY = buildFeatureGrid (xv, n, p, fY, gy, pLo, pHi)
      val batchArr = RealArray.array (totalElems, 0.0)
      fun fillGrid ix =
        if ix >= gx then ()
        else
          let
            val vx = RealVector.sub (gridX, ix)
            fun fillY iy =
              if iy >= gy then ()
              else
                let
                  val vy = RealVector.sub (gridY, iy)
                  val cell = ix * gy + iy
                  val rowOff = cell * n
                  fun fillI i =
                    if i >= n then ()
                    else
                      let
                        val srcBase = i * p
                        val dstBase = (rowOff + i) * p
                        fun cp j =
                          if j >= p then ()
                          else
                            (RealArray.update (batchArr, dstBase + j,
                               if j = fX then vx
                               else if j = fY then vy
                               else RealVector.sub (xv, srcBase + j));
                             cp (j + 1))
                      in
                        cp 0;
                        fillI (i + 1)
                      end
                in
                  fillI 0;
                  fillY (iy + 1)
                end
          in
            fillY 0;
            fillGrid (ix + 1)
          end
      val () = fillGrid 0
      val batchX = Tensor.fromRealVector ([totalRows, p], RealArray.vector batchArr)
      val (nOut, predRv) = validatePredictOutput (totalRows, predictFn batchX)
      val invN = 1.0 / Real.fromInt n
    in
      if nOut = 1 then
        let
          val avg = RealArray.array (nGrid, 0.0)
          fun accCell cell =
            if cell >= nGrid then ()
            else
              let
                val off = cell * n
                fun accI (i, s) =
                  if i >= n then s
                  else accI (i + 1, s + RealVector.sub (predRv, off + i))
              in
                RealArray.update (avg, cell, accI (0, 0.0) * invN);
                accCell (cell + 1)
              end
          val () = accCell 0
        in
          {
            gridX = Tensor.fromRealVector ([gx], gridX),
            gridY = Tensor.fromRealVector ([gy], gridY),
            average = Tensor.fromRealVector ([gx, gy], RealArray.vector avg)
          }
        end
      else
        let
          val avg = RealArray.array (nGrid * nOut, 0.0)
          fun accCell cell =
            if cell >= nGrid then ()
            else
              let
                val off = cell * n
                val aBase = cell * nOut
                fun accI i =
                  if i >= n then ()
                  else
                    let
                      val sBase = (off + i) * nOut
                      fun accC c =
                        if c >= nOut then ()
                        else
                          (RealArray.update (avg, aBase + c,
                             RealArray.sub (avg, aBase + c) + RealVector.sub (predRv, sBase + c));
                           accC (c + 1))
                    in
                      accC 0;
                      accI (i + 1)
                    end
                val () = accI 0
                fun normC c =
                  if c >= nOut then ()
                  else
                    (RealArray.update (avg, aBase + c, RealArray.sub (avg, aBase + c) * invN);
                     normC (c + 1))
              in
                normC 0;
                accCell (cell + 1)
              end
          val () = accCell 0
        in
          {
            gridX = Tensor.fromRealVector ([gx], gridX),
            gridY = Tensor.fromRealVector ([gy], gridY),
            average = Tensor.fromRealVector ([gx, gy, nOut], RealArray.vector avg)
          }
        end
    end

  (* ---- Unified Internal Tree Representation for TreeSHAP ---- *)

  type explain_node = {
    feature : int,
    threshold : real,
    catLeft : int list option,
    defaultLeft : bool,
    leftChild : int,
    rightChild : int,
    rLeft : real,
    rRight : real,
    leafIdx : int
  }

  type explain_tree = {
    nodes : explain_node vector,
    leafVals : RealVector.vector,
    nOut : int,
    targetOut : int option,  (* SOME c -> add to single output slot c; NONE -> add all nOut slots *)
    maxDepth : int
  }

  fun gbdtToExplainTree (scale : real, targetOut : int option, t : MlGbdt.gbdt_tree) : explain_tree =
    let
      val srcNodes = #nodes t
      val nNodes = Vector.length srcNodes
      val leafCount = ref 0
      val leafMap = Array.array (nNodes, ~1)
      val () =
        let
          fun lp u =
            if u >= nNodes then ()
            else
              (if #feature (Vector.sub (srcNodes, u)) = ~1 then
                 (Array.update (leafMap, u, !leafCount); leafCount := !leafCount + 1)
               else ();
               lp (u + 1))
        in lp 0 end
      val leafVals = RealArray.array (!leafCount, 0.0)
      val nodes = Vector.tabulate (nNodes, fn u =>
        let
          val nd = Vector.sub (srcNodes, u)
          val f = #feature nd
        in
          if f = ~1 then
            let val lIdx = Array.sub (leafMap, u)
            in
              RealArray.update (leafVals, lIdx, scale * #value nd);
              {
                feature = ~1,
                threshold = 0.0,
                catLeft = NONE,
                defaultLeft = false,
                leftChild = ~1,
                rightChild = ~1,
                rLeft = 0.0,
                rRight = 0.0,
                leafIdx = lIdx
              }
            end
          else
            let
              val lc = #leftChild nd
              val rc = #rightChild nd
              val cL = Real.max (0.0, #cover (Vector.sub (srcNodes, lc)))
              val cR = Real.max (0.0, #cover (Vector.sub (srcNodes, rc)))
              val cSum = cL + cR
              val (rL, rR) =
                if cSum > 0.0 then (cL / cSum, cR / cSum)
                else (0.5, 0.5)
            in
              {
                feature = f,
                threshold = #threshold nd,
                catLeft = #catLeft nd,
                defaultLeft = #defaultLeft nd,
                leftChild = lc,
                rightChild = rc,
                rLeft = rL,
                rRight = rR,
                leafIdx = ~1
              }
            end
        end)
      fun depthOf u =
        let val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then 0
          else 1 + Int.max (depthOf (#leftChild nd), depthOf (#rightChild nd))
        end
    in
      {
        nodes = nodes,
        leafVals = RealArray.vector leafVals,
        nOut = 1,
        targetOut = targetOut,
        maxDepth = depthOf 0
      }
    end

  fun cartToExplainTree (scale : real, nOut : int, t : MlTree.cart_tree) : explain_tree =
    let
      val featV = #feature t
      val thrV = #threshold t
      val leftV = #leftChild t
      val rightV = #rightChild t
      val wsV = #weightedSamples t
      val valRv = Tensor.toRealVector (Tensor.contiguous (#value t))
      val nNodes = Vector.length featV
      val leafCount = ref 0
      val leafMap = Array.array (nNodes, ~1)
      val () =
        let
          fun lp u =
            if u >= nNodes then ()
            else
              (if Vector.sub (leftV, u) = ~1 then
                 (Array.update (leafMap, u, !leafCount); leafCount := !leafCount + 1)
               else ();
               lp (u + 1))
        in lp 0 end
      val leafVals = RealArray.array (!leafCount * nOut, 0.0)
      val invK = 1.0 / Real.fromInt nOut
      val nodes = Vector.tabulate (nNodes, fn u =>
        let val lc = Vector.sub (leftV, u)
        in
          if lc = ~1 then
            let
              val lIdx = Array.sub (leafMap, u)
              val vBase = u * nOut
              val lBase = lIdx * nOut
              val () =
                if nOut = 1 then
                  RealArray.update (leafVals, lBase, scale * RealVector.sub (valRv, vBase))
                else
                  let
                    fun sumC (c, s) =
                      if c >= nOut then s
                      else sumC (c + 1, s + Real.max (0.0, RealVector.sub (valRv, vBase + c)))
                    val s = sumC (0, 0.0)
                    fun setC c =
                      if c >= nOut then ()
                      else
                        let
                          val pC =
                            if s <= 0.0 then invK
                            else Real.max (0.0, RealVector.sub (valRv, vBase + c)) / s
                        in
                          RealArray.update (leafVals, lBase + c, scale * pC);
                          setC (c + 1)
                        end
                  in
                    setC 0
                  end
            in
              {
                feature = ~1,
                threshold = 0.0,
                catLeft = NONE,
                defaultLeft = false,
                leftChild = ~1,
                rightChild = ~1,
                rLeft = 0.0,
                rRight = 0.0,
                leafIdx = lIdx
              }
            end
          else
            let
              val rc = Vector.sub (rightV, u)
              val cL = Real.max (0.0, RealVector.sub (wsV, lc))
              val cR = Real.max (0.0, RealVector.sub (wsV, rc))
              val cSum = cL + cR
              val (rL, rR) =
                if cSum > 0.0 then (cL / cSum, cR / cSum)
                else (0.5, 0.5)
            in
              {
                feature = Vector.sub (featV, u),
                threshold = RealVector.sub (thrV, u),
                catLeft = NONE,
                defaultLeft = false,
                leftChild = lc,
                rightChild = rc,
                rLeft = rL,
                rRight = rR,
                leafIdx = ~1
              }
            end
        end)
      fun depthOf u =
        let val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then 0
          else 1 + Int.max (depthOf (#leftChild nd), depthOf (#rightChild nd))
        end
    in
      {
        nodes = nodes,
        leafVals = RealArray.vector leafVals,
        nOut = nOut,
        targetOut = NONE,
        maxDepth = depthOf 0
      }
    end

  fun goesLeftNode (nd : explain_node, xv : RealVector.vector, rowOff : int) : bool =
    let
      val v = RealVector.sub (xv, rowOff + #feature nd)
    in
      if Real.isNan v then #defaultLeft nd
      else
        case #catLeft nd of
          NONE => v <= #threshold nd
        | SOME cats =>
            let
              fun matchCat xs =
                case xs of
                  [] => false
                | c :: cs => Real.abs (v - Real.fromInt c) <= 1.0e~6 orelse matchCat cs
            in
              matchCat cats
            end
    end

  fun treePathBaseValue (et : explain_tree, accBase : RealArray.array) : unit =
    let
      val nodes = #nodes et
      val leafVals = #leafVals et
      val nOut = #nOut et
      val targetOut = #targetOut et
      fun dfs (u : int, w : real) : unit =
        let val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then
            let val lBase = #leafIdx nd * nOut
            in
              case targetOut of
                SOME c =>
                  RealArray.update (accBase, c, RealArray.sub (accBase, c) + w * RealVector.sub (leafVals, lBase))
              | NONE =>
                  let
                    fun addC c =
                      if c >= nOut then ()
                      else
                        (RealArray.update (accBase, c,
                           RealArray.sub (accBase, c) + w * RealVector.sub (leafVals, lBase + c));
                         addC (c + 1))
                  in addC 0 end
            end
          else
            (if #rLeft nd > 0.0 then dfs (#leftChild nd, w * #rLeft nd) else ();
             if #rRight nd > 0.0 then dfs (#rightChild nd, w * #rRight nd) else ())
        end
    in
      dfs (0, 1.0)
    end

  fun evalExplainTreeRow (et : explain_tree, xv : RealVector.vector, rowOff : int,
                          accOut : RealArray.array) : unit =
    let
      val nodes = #nodes et
      val leafVals = #leafVals et
      val nOut = #nOut et
      val targetOut = #targetOut et
      fun go u =
        let val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then
            let val lBase = #leafIdx nd * nOut
            in
              case targetOut of
                SOME c =>
                  RealArray.update (accOut, c, RealArray.sub (accOut, c) + RealVector.sub (leafVals, lBase))
              | NONE =>
                  let
                    fun addC c =
                      if c >= nOut then ()
                      else
                        (RealArray.update (accOut, c,
                           RealArray.sub (accOut, c) + RealVector.sub (leafVals, lBase + c));
                         addC (c + 1))
                  in addC 0 end
            end
          else
            go (if goesLeftNode (nd, xv, rowOff) then #leftChild nd else #rightChild nd)
        end
    in
      go 0
    end

  (* ---- Lundberg et al. 2020 Algorithm 2: Path-Dependent TreeSHAP ---- *)

  type path_frame = {
    feat : int array,
    pz : RealArray.array,
    po : RealArray.array,
    w : RealArray.array
  }

  type path_pool = {
    frames : path_frame vector,
    unwFrames : path_frame vector
  }

  fun makePathPool (maxDepth : int) : path_pool =
    let
      val cap = Int.max (1, maxDepth + 1)
      fun mkFrame () : path_frame = {
        feat = Array.array (cap, ~1),
        pz = RealArray.array (cap, 0.0),
        po = RealArray.array (cap, 0.0),
        w = RealArray.array (cap + 1, 0.0)
      }
    in
      {
        frames = Vector.tabulate (cap + 1, fn _ => mkFrame ()),
        unwFrames = Vector.tabulate (cap, fn _ => mkFrame ())
      }
    end

  fun copyFrame (src : path_frame, dst : path_frame, d : int) : unit =
    let
      val sf = #feat src
      val df = #feat dst
      val spz = #pz src
      val dpz = #pz dst
      val spo = #po src
      val dpo = #po dst
      val sw = #w src
      val dw = #w dst
      fun cpF i =
        if i >= d then ()
        else
          (Array.update (df, i, Array.sub (sf, i));
           RealArray.update (dpz, i, RealArray.sub (spz, i));
           RealArray.update (dpo, i, RealArray.sub (spo, i));
           cpF (i + 1))
      fun cpW i =
        if i > d then ()
        else (RealArray.update (dw, i, RealArray.sub (sw, i)); cpW (i + 1))
    in
      cpF 0;
      cpW 0
    end

  fun findFeatInFrame (fr : path_frame, d : int, f : int) : int =
    let
      val feat = #feat fr
      fun lp i =
        if i >= d then ~1
        else if Array.sub (feat, i) = f then i
        else lp (i + 1)
    in
      lp 0
    end

  fun extendFrameInPlace (fr : path_frame, d : int, pzn : real, pon : real, f : int) : unit =
    let
      val l = d + 1
      val w = #w fr
      val () = Array.update (#feat fr, d, f)
      val () = RealArray.update (#pz fr, d, pzn)
      val () = RealArray.update (#po fr, d, pon)
      val () = RealArray.update (w, l, 0.0)
      val denom = Real.fromInt (l + 1)
      fun lp i =
        if i < 0 then ()
        else
          let
            val wi = RealArray.sub (w, i)
            val wNext = RealArray.sub (w, i + 1) + pon * wi * Real.fromInt (i + 1) / denom
            val wCur = pzn * wi * Real.fromInt (l - i) / denom
          in
            RealArray.update (w, i + 1, wNext);
            RealArray.update (w, i, wCur);
            lp (i - 1)
          end
    in
      lp d
    end

  (* Numerically stable meet-in-the-middle contractive polynomial unwinding
     (forward on 0..split-1, backward on l-1..split) avoiding exponential error
     amplification on deep trees (depth up to 64). *)
  fun unwindFrameInPlace (fr : path_frame, l : int, idx : int) : unit =
    let
      val feat = #feat fr
      val pz = #pz fr
      val po = #po fr
      val w = #w fr
      val pzi = RealArray.sub (pz, idx)
      val poi = RealArray.sub (po, idx)
      val num = Real.fromInt (l + 1)
      val () =
        if Real.== (poi, 0.0) andalso Real.== (pzi, 0.0) then
          let
            fun clr i =
              if i >= l then ()
              else (RealArray.update (w, i, 0.0); clr (i + 1))
          in clr 0 end
        else if Real.== (poi, 0.0) then
          let
            fun lp i =
              if i >= l then ()
              else
                (RealArray.update (w, i, RealArray.sub (w, i) * num / (pzi * Real.fromInt (l - i)));
                 lp (i + 1))
          in lp 0 end
        else if Real.== (pzi, 0.0) then
          let
            fun lp i =
              if i >= l then ()
              else
                (RealArray.update (w, i, RealArray.sub (w, i + 1) * num / (poi * Real.fromInt (i + 1)));
                 lp (i + 1))
          in lp 0 end
        else
          let
            val split = Int.max (0, Int.min (l, Real.floor (Real.fromInt l * pzi / (pzi + poi))))
            fun fwd (i, prev) =
              if i >= split then ()
              else
                let
                  val v = (RealArray.sub (w, i) * num - Real.fromInt i * poi * prev)
                          / (Real.fromInt (l - i) * pzi)
                in
                  RealArray.update (w, i, v);
                  fwd (i + 1, v)
                end
            fun bwd (i, nxt, wNextOrig) =
              if i < split then ()
              else
                let
                  val origWi = RealArray.sub (w, i)
                  val v = (wNextOrig * num - Real.fromInt (l - 1 - i) * pzi * nxt)
                          / (Real.fromInt (i + 1) * poi)
                in
                  RealArray.update (w, i, v);
                  bwd (i - 1, v, origWi)
                end
          in
            fwd (0, 0.0);
            bwd (l - 1, 0.0, RealArray.sub (w, l))
          end
      fun shift k =
        if k >= l - 1 then ()
        else
          (Array.update (feat, k, Array.sub (feat, k + 1));
           RealArray.update (pz, k, RealArray.sub (pz, k + 1));
           RealArray.update (po, k, RealArray.sub (po, k + 1));
           shift (k + 1))
    in
      shift idx
    end

  fun unwoundWeightSum (fr : path_frame, l : int, idx : int) : real =
    let
      val pzi = RealArray.sub (#pz fr, idx)
      val poi = RealArray.sub (#po fr, idx)
      val w = #w fr
      val num = Real.fromInt (l + 1)
    in
      if Real.== (poi, 0.0) andalso Real.== (pzi, 0.0) then 0.0
      else if Real.== (poi, 0.0) then
        let
          fun lp (i, sAcc) =
            if i >= l then sAcc
            else lp (i + 1, sAcc + RealArray.sub (w, i) * num / (pzi * Real.fromInt (l - i)))
        in
          lp (0, 0.0)
        end
      else if Real.== (pzi, 0.0) then
        let
          fun lp (i, sAcc) =
            if i >= l then sAcc
            else lp (i + 1, sAcc + RealArray.sub (w, i + 1) * num / (poi * Real.fromInt (i + 1)))
        in
          lp (0, 0.0)
        end
      else
        let
          val split = Int.max (0, Int.min (l, Real.floor (Real.fromInt l * pzi / (pzi + poi))))
          fun fwd (i, prev, sAcc) =
            if i >= split then sAcc
            else
              let
                val v = (RealArray.sub (w, i) * num - Real.fromInt i * poi * prev)
                        / (Real.fromInt (l - i) * pzi)
              in
                fwd (i + 1, v, sAcc + v)
              end
          fun bwd (i, nxt, sAcc) =
            if i < split then sAcc
            else
              let
                val v = (RealArray.sub (w, i + 1) * num - Real.fromInt (l - 1 - i) * pzi * nxt)
                        / (Real.fromInt (i + 1) * poi)
              in
                bwd (i - 1, v, sAcc + v)
              end
        in
          fwd (0, 0.0, 0.0) + bwd (l - 1, 0.0, 0.0)
        end
    end

  fun treeShapPathDependentRow (
    et : explain_tree,
    pool : path_pool,
    xv : RealVector.vector,
    rowOff : int,
    condFeat : int,
    condMode : int,   (* 1 = fixed to x, ~1 = marginalized *)
    totalOut : int,
    phiOut : RealArray.array,
    phiOff : int
  ) : unit =
    let
      val nodes = #nodes et
      val leafVals = #leafVals et
      val nOut = #nOut et
      val targetOut = #targetOut et
      val frames = #frames pool
      val unwFrames = #unwFrames pool

      fun recurse (u : int, lvl : int, d : int, condWeight : real) : unit =
        let
          val nd = Vector.sub (nodes, u)
          val st = Vector.sub (frames, lvl)
        in
          if #feature nd = ~1 then
            let
              val lBase = #leafIdx nd * nOut
              fun loopIdx i =
                if i >= d then ()
                else
                  let
                    val f = Array.sub (#feat st, i)
                    val poi = RealArray.sub (#po st, i)
                    val pzi = RealArray.sub (#pz st, i)
                    val mult = condWeight * unwoundWeightSum (st, d, i) * (poi - pzi)
                  in
                    case targetOut of
                      SOME c =>
                        let val idx = phiOff + f * totalOut + c
                        in
                          RealArray.update (phiOut, idx,
                            RealArray.sub (phiOut, idx) + mult * RealVector.sub (leafVals, lBase))
                        end
                    | NONE =>
                        let
                          fun addC c =
                            if c >= nOut then ()
                            else
                              let val idx = phiOff + f * totalOut + c
                              in
                                RealArray.update (phiOut, idx,
                                  RealArray.sub (phiOut, idx) + mult * RealVector.sub (leafVals, lBase + c));
                                addC (c + 1)
                              end
                        in addC 0 end;
                    loopIdx (i + 1)
                  end
            in
              loopIdx 0
            end
          else
            let
              val f = #feature nd
              val goL = goesLeftNode (nd, xv, rowOff)
            in
              if f = condFeat then
                if condMode = 1 then
                  recurse (if goL then #leftChild nd else #rightChild nd, lvl, d, condWeight)
                else
                  (if #rLeft nd > 0.0 then
                     recurse (#leftChild nd, lvl, d, condWeight * #rLeft nd)
                   else ();
                   if #rRight nd > 0.0 then
                     recurse (#rightChild nd, lvl, d, condWeight * #rRight nd)
                   else ())
              else
                let
                  val (hot, rHot, cold, rCold) =
                    if goL then (#leftChild nd, #rLeft nd, #rightChild nd, #rRight nd)
                    else (#rightChild nd, #rRight nd, #leftChild nd, #rLeft nd)
                  val existing = findFeatInFrame (st, d, f)
                  val (baseFr, dBase, pzBase, poBase) =
                    if existing >= 0 then
                      let
                        val pzb = RealArray.sub (#pz st, existing)
                        val pob = RealArray.sub (#po st, existing)
                        val uFr = Vector.sub (unwFrames, lvl)
                        val () = copyFrame (st, uFr, d)
                        val () = unwindFrameInPlace (uFr, d, existing)
                      in
                        (uFr, d - 1, pzb, pob)
                      end
                    else
                      (st, d, 1.0, 1.0)
                  val pzHot = pzBase * rHot
                  val poHot = poBase
                  val pzCold = pzBase * rCold
                  val poCold = 0.0
                  val childFr = Vector.sub (frames, lvl + 1)
                in
                  if Real.!= (pzHot, 0.0) orelse Real.!= (poHot, 0.0) then
                    (copyFrame (baseFr, childFr, dBase);
                     extendFrameInPlace (childFr, dBase, pzHot, poHot, f);
                     recurse (hot, lvl + 1, dBase + 1, condWeight))
                  else ();
                  if Real.!= (pzCold, 0.0) orelse Real.!= (poCold, 0.0) then
                    (copyFrame (baseFr, childFr, dBase);
                     extendFrameInPlace (childFr, dBase, pzCold, poCold, f);
                     recurse (cold, lvl + 1, dBase + 1, condWeight))
                  else ()
                end
            end
        end

      val rootW = #w (Vector.sub (frames, 0))
      val () = RealArray.update (rootW, 0, 1.0)
    in
      recurse (0, 0, 0, 1.0)
    end

  (* ---- Exact Polynomial-Time Interventional TreeSHAP ---- *)

  fun treeShapInterventionalPair (
    et : explain_tree,
    xv : RealVector.vector, xOff : int,
    zv : RealVector.vector, zOff : int,
    featState : int array,
    activeFeats : int array,
    pTab : RealArray.array, pStride : int,
    bgScale : real,
    totalOut : int,
    phiOut : RealArray.array, phiOff : int
  ) : unit =
    let
      val nodes = #nodes et
      val leafVals = #leafVals et
      val nOut = #nOut et
      val targetOut = #targetOut et

      fun dfs (u : int, nActive : int, kx : int, kz : int) : unit =
        let val nd = Vector.sub (nodes, u)
        in
          if #feature nd = ~1 then
            if nActive = 0 then ()
            else
              let
                val lBase = #leafIdx nd * nOut
                val wIn =
                  if kx > 0 then
                    bgScale / (Real.fromInt nActive * binom (pTab, pStride, nActive - 1, kx - 1))
                  else 0.0
                val wOut =
                  if kz > 0 then
                    ~(bgScale / (Real.fromInt nActive * binom (pTab, pStride, nActive - 1, kx)))
                  else 0.0
                fun updF idx =
                  if idx >= nActive then ()
                  else
                    let
                      val f = Array.sub (activeFeats, idx)
                      val wF = if Array.sub (featState, f) = 1 then wIn else wOut
                    in
                      case targetOut of
                        SOME c =>
                          let val outIdx = phiOff + f * totalOut + c
                          in
                            RealArray.update (phiOut, outIdx,
                              RealArray.sub (phiOut, outIdx) + wF * RealVector.sub (leafVals, lBase))
                          end
                      | NONE =>
                          let
                            fun addC c =
                              if c >= nOut then ()
                              else
                                let val outIdx = phiOff + f * totalOut + c
                                in
                                  RealArray.update (phiOut, outIdx,
                                    RealArray.sub (phiOut, outIdx) + wF * RealVector.sub (leafVals, lBase + c));
                                  addC (c + 1)
                                end
                          in addC 0 end;
                      updF (idx + 1)
                    end
              in
                updF 0
              end
          else
            let
              val f = #feature nd
              val xL = goesLeftNode (nd, xv, xOff)
              val zL = goesLeftNode (nd, zv, zOff)
              val st = Array.sub (featState, f)
            in
              if st = 1 then
                dfs (if xL then #leftChild nd else #rightChild nd, nActive, kx, kz)
              else if st = ~1 then
                dfs (if zL then #leftChild nd else #rightChild nd, nActive, kx, kz)
              else if xL = zL then
                dfs (if xL then #leftChild nd else #rightChild nd, nActive, kx, kz)
              else
                let
                  val xChild = if xL then #leftChild nd else #rightChild nd
                  val zChild = if zL then #leftChild nd else #rightChild nd
                in
                  Array.update (activeFeats, nActive, f);
                  Array.update (featState, f, 1);
                  dfs (xChild, nActive + 1, kx + 1, kz);
                  Array.update (featState, f, ~1);
                  dfs (zChild, nActive + 1, kx, kz + 1);
                  Array.update (featState, f, 0)
                end
            end
        end
    in
      dfs (0, 0, 0, 0)
    end

  (* ---- Shared Driver for All Tree Ensembles ---- *)

  fun explainTreeEnsemble (
    perturb : shap_perturbation,
    allowNaN : bool,
    nFeatures : int,
    baseOffsets : RealVector.vector,
    trees : explain_tree vector,
    totalOut : int,
    scalarOut : bool,
    x : Tensor.f64
  ) : shap_explanation =
    let
      val (n, p) = MlMatrix.validateDense2d {allowNaN = allowNaN} x
      val () =
        if p <> nFeatures then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString nFeatures ^ " features, got " ^ Int.toString p)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val nTrees = Vector.length trees
      val phiOut = RealArray.array (n * p * totalOut, 0.0)
      val baseOut = RealArray.array (totalOut, 0.0)
      val () =
        let
          fun initB c =
            if c >= totalOut then ()
            else (RealArray.update (baseOut, c, RealVector.sub (baseOffsets, c)); initB (c + 1))
        in initB 0 end
    in
      case perturb of
        TreePathDependent =>
          let
            fun procTree tIdx =
              if tIdx >= nTrees then ()
              else
                let
                  val et = Vector.sub (trees, tIdx)
                  val pool = makePathPool (#maxDepth et)
                  val () = treePathBaseValue (et, baseOut)
                  fun procRow i =
                    if i >= n then ()
                    else
                      (treeShapPathDependentRow (et, pool, xv, i * p, ~1, 0, totalOut, phiOut, i * p * totalOut);
                       procRow (i + 1))
                in
                  procRow 0;
                  procTree (tIdx + 1)
                end
            val () = procTree 0
            val baseT =
              if scalarOut then Tensor.scalar TensorDtype.f64 (RealArray.sub (baseOut, 0))
              else Tensor.fromRealVector ([totalOut], RealArray.vector baseOut)
            val valShape = if scalarOut then [n, p] else [n, p, totalOut]
          in
            {baseValues = baseT, values = Tensor.fromRealVector (valShape, RealArray.vector phiOut)}
          end
      | Interventional bg =>
          let
            val (nBg, pBg) = MlMatrix.validateDense2d {allowNaN = allowNaN} bg
            val () =
              if pBg <> nFeatures then
                MlError.fail (MlError.ShapeMismatch,
                  "background feature count " ^ Int.toString pBg ^ " does not match " ^ Int.toString nFeatures)
              else ()
            val zv = Tensor.toRealVector (Tensor.contiguous bg)
            val bgScale = 1.0 / Real.fromInt nBg
            val maxD = Vector.foldl (fn (et, mx) => Int.max (mx, #maxDepth et)) 1 trees
            val (pTab, pStride) = pascalTable (Int.max (2, maxD + 1))
            val featState = Array.array (p, 0)
            val activeFeats = Array.array (Int.max (p, maxD + 2), 0)

            (* Base values = average model output over background *)
            val bgAcc = RealArray.array (totalOut, 0.0)
            fun evalBgRow b =
              if b >= nBg then ()
              else
                let
                  fun clearC c = if c >= totalOut then () else (RealArray.update (bgAcc, c, 0.0); clearC (c + 1))
                  val () = clearC 0
                  fun evalT tIdx =
                    if tIdx >= nTrees then ()
                    else
                      (evalExplainTreeRow (Vector.sub (trees, tIdx), zv, b * p, bgAcc);
                       evalT (tIdx + 1))
                  val () = evalT 0
                  fun addC c =
                    if c >= totalOut then ()
                    else
                      (RealArray.update (baseOut, c,
                         RealArray.sub (baseOut, c) + bgScale * RealArray.sub (bgAcc, c));
                       addC (c + 1))
                in
                  addC 0;
                  evalBgRow (b + 1)
                end
            val () = evalBgRow 0

            fun procTree tIdx =
              if tIdx >= nTrees then ()
              else
                let
                  val et = Vector.sub (trees, tIdx)
                  fun procRow i =
                    if i >= n then ()
                    else
                      let
                        val xOff = i * p
                        val phiOff = i * p * totalOut
                        fun procBg b =
                          if b >= nBg then ()
                          else
                            (treeShapInterventionalPair (
                               et, xv, xOff, zv, b * p, featState, activeFeats,
                               pTab, pStride, bgScale, totalOut, phiOut, phiOff);
                             procBg (b + 1))
                      in
                        procBg 0;
                        procRow (i + 1)
                      end
                in
                  procRow 0;
                  procTree (tIdx + 1)
                end
            val () = procTree 0
            val baseT =
              if scalarOut then Tensor.scalar TensorDtype.f64 (RealArray.sub (baseOut, 0))
              else Tensor.fromRealVector ([totalOut], RealArray.vector baseOut)
            val valShape = if scalarOut then [n, p] else [n, p, totalOut]
          in
            {baseValues = baseT, values = Tensor.fromRealVector (valShape, RealArray.vector phiOut)}
          end
    end

  (* ---- Public TreeSHAP Entry Points ---- *)

  fun treeShapGbdtRegressor (perturb : shap_perturbation) (model : MlGbdt.regressor_model)
                            (x : Tensor.f64) : shap_explanation =
    let
      val info = MlGbdt.regressorTrees model
      val lr = #learningRate info
      val eTrees = Vector.map (fn t => gbdtToExplainTree (lr, NONE, t)) (#trees info)
      val baseOffsets = RealVector.fromList [#baseScore info]
    in
      explainTreeEnsemble (perturb, true, #nFeatures info, baseOffsets, eTrees, 1, true, x)
    end

  fun treeShapGbdtClassifier (perturb : shap_perturbation) (model : MlGbdt.classifier_model)
                             (x : Tensor.f64) : shap_explanation =
    let
      val info = MlGbdt.classifierTrees model
      val lr = #learningRate info
      val baseScores = #baseScores info
      val isBinary = (Vector.length baseScores = 1)
      val nClasses = Tensor.size (#classes info)
      val totalOut = if isBinary then 1 else nClasses
      val baseOffsets = RealVector.tabulate (totalOut, fn c => Vector.sub (baseScores, c))
      val rawTrees = #trees info
      val eTrees = Vector.tabulate (Vector.length rawTrees, fn tIdx =>
        let val targetOpt = if isBinary then NONE else SOME (tIdx mod nClasses)
        in gbdtToExplainTree (lr, targetOpt, Vector.sub (rawTrees, tIdx)) end)
    in
      explainTreeEnsemble (perturb, true, #nFeatures info, baseOffsets, eTrees, totalOut, isBinary, x)
    end

  fun treeShapForestRegressor (perturb : shap_perturbation) (model : MlTree.rf_regressor)
                              (x : Tensor.f64) : shap_explanation =
    let
      val info = MlTree.rfRegressorTrees model
      val rawTrees = #trees info
      val invT = 1.0 / Real.fromInt (Vector.length rawTrees)
      val eTrees = Vector.map (fn t => cartToExplainTree (invT, 1, t)) rawTrees
      val baseOffsets = RealVector.fromList [0.0]
    in
      explainTreeEnsemble (perturb, false, #nFeatures info, baseOffsets, eTrees, 1, true, x)
    end

  fun treeShapForestClassifier (perturb : shap_perturbation) (model : MlTree.rf_classifier)
                               (x : Tensor.f64) : shap_explanation =
    let
      val info = MlTree.rfClassifierTrees model
      val nClasses = Tensor.size (#classes info)
      val rawTrees = #trees info
      val invT = 1.0 / Real.fromInt (Vector.length rawTrees)
      val eTrees = Vector.map (fn t => cartToExplainTree (invT, nClasses, t)) rawTrees
      val baseOffsets = RealVector.tabulate (nClasses, fn _ => 0.0)
    in
      explainTreeEnsemble (perturb, false, #nFeatures info, baseOffsets, eTrees, nClasses, false, x)
    end

  fun treeShapTreeRegressor (perturb : shap_perturbation) (model : MlTree.dt_regressor)
                            (x : Tensor.f64) : shap_explanation =
    let
      val info = MlTree.dtRegressorTree model
      val eTree = cartToExplainTree (1.0, 1, #tree info)
      val baseOffsets = RealVector.fromList [0.0]
    in
      explainTreeEnsemble (perturb, false, #nFeatures info, baseOffsets, Vector.fromList [eTree], 1, true, x)
    end

  (* ---- TreeSHAP Pairwise Interactions (Lundberg et al. 2020) ---- *)

  fun treeShapInteractionsGbdt (model : MlGbdt.regressor_model) (x : Tensor.f64)
      : {baseValue : real, interactions : Tensor.f64} =
    let
      val info = MlGbdt.regressorTrees model
      val p = #nFeatures info
      val (n, px) = MlMatrix.validateDense2d {allowNaN = true} x
      val () =
        if px <> p then
          MlError.fail (MlError.ShapeMismatch,
            "expected " ^ Int.toString p ^ " features, got " ^ Int.toString px)
        else ()
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val lr = #learningRate info
      val eTrees = Vector.map (fn t => gbdtToExplainTree (lr, NONE, t)) (#trees info)
      val nTrees = Vector.length eTrees

      (* Compute baseValue and exact main SHAP values phi[i, j] *)
      val baseArr = RealArray.array (1, #baseScore info)
      val phiArr = RealArray.array (n * p, 0.0)
      val interArr = RealArray.array (n * p * p, 0.0)

      val phiCond1 = RealArray.array (p, 0.0)
      val phiCond0 = RealArray.array (p, 0.0)
      val featSeen = Array.array (p, false)

      fun procTree tIdx =
        if tIdx >= nTrees then ()
        else
          let
            val et = Vector.sub (eTrees, tIdx)
            val pool = makePathPool (#maxDepth et)
            val () = treePathBaseValue (et, baseArr)
            val nodes = #nodes et
            val () = Array.modify (fn _ => false) featSeen
            val uniqueFeatsRev = ref ([] : int list)
            val () =
              Vector.app (fn nd =>
                let val f = #feature nd
                in
                  if f >= 0 andalso not (Array.sub (featSeen, f)) then
                    (Array.update (featSeen, f, true);
                     uniqueFeatsRev := f :: !uniqueFeatsRev)
                  else ()
                end) nodes
            val uniqueFeats = List.rev (!uniqueFeatsRev)

            fun procRow i =
              if i >= n then ()
              else
                let
                  val xOff = i * p
                  val () = treeShapPathDependentRow (et, pool, xv, xOff, ~1, 0, 1, phiArr, i * p)
                  val rowInterOff = i * p * p
                  fun loopJ [] = ()
                    | loopJ (j :: js) =
                        let
                          fun clr k =
                            if k >= p then ()
                            else
                              (RealArray.update (phiCond1, k, 0.0);
                               RealArray.update (phiCond0, k, 0.0);
                               clr (k + 1))
                          val () = clr 0
                          val () = treeShapPathDependentRow (et, pool, xv, xOff, j, 1, 1, phiCond1, 0)
                          val () = treeShapPathDependentRow (et, pool, xv, xOff, j, ~1, 1, phiCond0, 0)
                          fun updK k =
                            if k >= p then ()
                            else
                              (if k <> j then
                                 let
                                   val v = 0.5 * (RealArray.sub (phiCond1, k) - RealArray.sub (phiCond0, k))
                                   val idx = rowInterOff + j * p + k
                                 in
                                   RealArray.update (interArr, idx, RealArray.sub (interArr, idx) + v)
                                 end
                               else ();
                               updK (k + 1))
                        in
                          updK 0;
                          loopJ js
                        end
                in
                  loopJ uniqueFeats;
                  procRow (i + 1)
                end
          in
            procRow 0;
            procTree (tIdx + 1)
          end
      val () = procTree 0

      (* Set diagonal entries so row sum matches exact TreeSHAP values *)
      fun setDiagRow i =
        if i >= n then ()
        else
          let
            val pOff = i * p
            val iOff = i * p * p
            fun loopJ j =
              if j >= p then ()
              else
                let
                  fun sumOff (k, s) =
                    if k >= p then s
                    else if k = j then sumOff (k + 1, s)
                    else sumOff (k + 1, s + RealArray.sub (interArr, iOff + j * p + k))
                  val offDiagSum = sumOff (0, 0.0)
                  val diagVal = RealArray.sub (phiArr, pOff + j) - offDiagSum
                in
                  RealArray.update (interArr, iOff + j * p + j, diagVal);
                  loopJ (j + 1)
                end
          in
            loopJ 0;
            setDiagRow (i + 1)
          end
      val () = setDiagRow 0
    in
      {
        baseValue = RealArray.sub (baseArr, 0),
        interactions = Tensor.fromRealVector ([n, p, p], RealArray.vector interArr)
      }
    end

  (* ---- Analytical LinearSHAP ---- *)

  fun solveSmallSpd (a : RealArray.array, b : RealArray.array, s : int) : unit =
    let
      (* In-place Cholesky L * L^T = a, then solve L y = b, L^T x = y *)
      fun cholI i =
        if i >= s then ()
        else
          let
            fun cholJ j =
              if j > i then ()
              else
                let
                  fun dot (k, acc) =
                    if k >= j then acc
                    else dot (k + 1, acc + RealArray.sub (a, i * s + k) * RealArray.sub (a, j * s + k))
                  val sum = RealArray.sub (a, i * s + j) - dot (0, 0.0)
                  val v =
                    if i = j then Math.sqrt (Real.max (1.0e~300, sum))
                    else sum / RealArray.sub (a, j * s + j)
                in
                  RealArray.update (a, i * s + j, v);
                  cholJ (j + 1)
                end
          in
            cholJ 0;
            cholI (i + 1)
          end
      val () = cholI 0
      fun fwd i =
        if i >= s then ()
        else
          let
            fun dot (k, acc) =
              if k >= i then acc
              else dot (k + 1, acc + RealArray.sub (a, i * s + k) * RealArray.sub (b, k))
          in
            RealArray.update (b, i, (RealArray.sub (b, i) - dot (0, 0.0)) / RealArray.sub (a, i * s + i));
            fwd (i + 1)
          end
      val () = fwd 0
      fun bwd i =
        if i < 0 then ()
        else
          let
            fun dot (k, acc) =
              if k >= s then acc
              else dot (k + 1, acc + RealArray.sub (a, k * s + i) * RealArray.sub (b, k))
          in
            RealArray.update (b, i, (RealArray.sub (b, i) - dot (i + 1, 0.0)) / RealArray.sub (a, i * s + i));
            bwd (i - 1)
          end
    in
      bwd (s - 1)
    end

  fun linearShap {coef, intercept, background, correlated} (x : Tensor.f64) : shap_explanation =
    let
      val p =
        case Tensor.shape coef of
          [m] =>
            if m < 1 then MlError.fail (MlError.EmptyData, "coef must be non-empty")
            else m
        | s =>
            MlError.fail (MlError.ShapeMismatch,
              "coef must be 1-D, got rank " ^ Int.toString (List.length s))
      val () =
        if not (Real.isFinite intercept) then
          MlError.fail (MlError.NonFiniteInput, "intercept must be finite")
        else ()
      val wv = Tensor.toRealVector (Tensor.contiguous coef)
      val () = checkFiniteVec wv
      val (nBg, pBg) = MlMatrix.validateDense2d {allowNaN = false} background
      val () =
        if pBg <> p then
          MlError.fail (MlError.ShapeMismatch,
            "background feature count " ^ Int.toString pBg ^ " does not match coef length " ^ Int.toString p)
        else ()
      val (nX, pX) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if pX <> p then
          MlError.fail (MlError.ShapeMismatch,
            "x feature count " ^ Int.toString pX ^ " does not match coef length " ^ Int.toString p)
        else ()
      val bv = Tensor.toRealVector (Tensor.contiguous background)
      val xv = Tensor.toRealVector (Tensor.contiguous x)

      (* Compute background mean mu[0..p-1] *)
      val mu = RealArray.array (p, 0.0)
      val invNBg = 1.0 / Real.fromInt nBg
      val () =
        let
          fun lpB b =
            if b >= nBg then ()
            else
              let
                val off = b * p
                fun lpJ j =
                  if j >= p then ()
                  else (RealArray.update (mu, j, RealArray.sub (mu, j) + RealVector.sub (bv, off + j)); lpJ (j + 1))
              in lpJ 0; lpB (b + 1) end
          val () = lpB 0
          fun normJ j =
            if j >= p then ()
            else (RealArray.update (mu, j, RealArray.sub (mu, j) * invNBg); normJ (j + 1))
        in normJ 0 end

      val baseVal =
        let
          fun lp (j, s) =
            if j >= p then s
            else lp (j + 1, s + RealVector.sub (wv, j) * RealArray.sub (mu, j))
        in
          lp (0, intercept)
        end

      val valuesArr = RealArray.array (nX * p, 0.0)
    in
      if not correlated orelse nBg <= 1 then
        let
          fun fillRow i =
            if i >= nX then ()
            else
              let
                val off = i * p
                fun fillJ j =
                  if j >= p then ()
                  else
                    let
                      val d = RealVector.sub (xv, off + j) - RealArray.sub (mu, j)
                    in
                      RealArray.update (valuesArr, off + j, RealVector.sub (wv, j) * d);
                      fillJ (j + 1)
                    end
              in
                fillJ 0;
                fillRow (i + 1)
              end
          val () = fillRow 0
        in
          {
            baseValues = Tensor.scalar TensorDtype.f64 baseVal,
            values = Tensor.fromRealVector ([nX, p], RealArray.vector valuesArr)
          }
        end
      else
        let
          (* Sample covariance matrix Sigma = (B - mu)^T (B - mu) / (nBg - 1) *)
          val sigma = RealArray.array (p * p, 0.0)
          val invDm1 = 1.0 / Real.fromInt (nBg - 1)
          val () =
            let
              fun lpB b =
                if b >= nBg then ()
                else
                  let
                    val off = b * p
                    fun lpJ j =
                      if j >= p then ()
                      else
                        let
                          val dj = RealVector.sub (bv, off + j) - RealArray.sub (mu, j)
                          fun lpK k =
                            if k > j then ()
                            else
                              let
                                val dk = RealVector.sub (bv, off + k) - RealArray.sub (mu, k)
                                val idx = j * p + k
                              in
                                RealArray.update (sigma, idx, RealArray.sub (sigma, idx) + dj * dk);
                                lpK (k + 1)
                              end
                        in
                          lpK 0;
                          lpJ (j + 1)
                        end
                  in
                    lpJ 0;
                    lpB (b + 1)
                  end
              val () = lpB 0
              fun sym j =
                if j >= p then ()
                else
                  let
                    fun lpK k =
                      if k > j then ()
                      else
                        let val v = RealArray.sub (sigma, j * p + k) * invDm1
                        in
                          RealArray.update (sigma, j * p + k, v);
                          RealArray.update (sigma, k * p + j, v);
                          lpK (k + 1)
                        end
                  in lpK 0; sym (j + 1) end
            in sym 0 end

          (* Small SPD regularization: q = Sigma_reg * w guarantees exact efficiency *)
          val trAvg =
            let
              fun lp (j, s) = if j >= p then s / Real.fromInt p else lp (j + 1, s + RealArray.sub (sigma, j * p + j))
            in lp (0, 0.0) end
          val reg = if trAvg > 0.0 then 1.0e~11 * trAvg else 1.0e~11
          val () =
            let
              fun addR j =
                if j >= p then ()
                else (RealArray.update (sigma, j * p + j, RealArray.sub (sigma, j * p + j) + reg); addR (j + 1))
            in addR 0 end

          val qVec = RealArray.array (p, 0.0)
          val () =
            let
              fun lpJ j =
                if j >= p then ()
                else
                  let
                    fun dot (k, s) =
                      if k >= p then s
                      else dot (k + 1, s + RealArray.sub (sigma, j * p + k) * RealVector.sub (wv, k))
                  in
                    RealArray.update (qVec, j, dot (0, 0.0));
                    lpJ (j + 1)
                  end
            in lpJ 0 end

          (* Build p x p Shapley coefficient matrix M *)
          val matM = RealArray.array (p * p, 0.0)
          val subA = RealArray.array (p * p, 0.0)
          val subB = RealArray.array (p, 0.0)
          val subsetIdx = Array.array (p, 0)

          val () =
            if p <= 12 then
              let
                val (pTab, pStride) = pascalTable p
                val wPlus = RealArray.array (p + 1, 0.0)
                val wMinus = RealArray.array (p + 1, 0.0)
                val () =
                  let
                    fun lp s =
                      if s > p then ()
                      else
                        (if s >= 1 then
                           RealArray.update (wPlus, s,
                             1.0 / (Real.fromInt p * binom (pTab, pStride, p - 1, s - 1)))
                         else ();
                         if s <= p - 1 then
                           RealArray.update (wMinus, s,
                             1.0 / (Real.fromInt p * binom (pTab, pStride, p - 1, s)))
                         else ();
                         lp (s + 1))
                  in lp 0 end
                val totalMasks = Word.toInt (Word.<< (0w1, Word.fromInt p))
                val inMask = Array.array (p, false)
                fun lpMask mask =
                  if mask >= totalMasks then ()
                  else
                    let
                      val mw = Word.fromInt mask
                      fun collect (j, s) =
                        if j >= p then s
                        else if Word.andb (mw, Word.<< (0w1, Word.fromInt j)) <> 0w0 then
                          (Array.update (subsetIdx, s, j);
                           Array.update (inMask, j, true);
                           collect (j + 1, s + 1))
                        else
                          (Array.update (inMask, j, false);
                           collect (j + 1, s))
                      val s = collect (0, 0)
                    in
                      if s > 0 then
                        let
                          fun fillSub r =
                            if r >= s then ()
                            else
                              let
                                val jr = Array.sub (subsetIdx, r)
                                fun fillC c =
                                  if c >= s then ()
                                  else
                                    let val jc = Array.sub (subsetIdx, c)
                                    in
                                      RealArray.update (subA, r * s + c, RealArray.sub (sigma, jr * p + jc));
                                      fillC (c + 1)
                                    end
                              in
                                RealArray.update (subB, r, RealArray.sub (qVec, jr));
                                fillC 0;
                                fillSub (r + 1)
                              end
                          val () = fillSub 0
                          val () = solveSmallSpd (subA, subB, s)
                          val wp = RealArray.sub (wPlus, s)
                          val wm = RealArray.sub (wMinus, s)
                          fun updM j =
                            if j >= p then ()
                            else
                              let
                                val mult = if Array.sub (inMask, j) then wp else ~wm
                                fun addK c =
                                  if c >= s then ()
                                  else
                                    let
                                      val kc = Array.sub (subsetIdx, c)
                                      val idx = j * p + kc
                                    in
                                      RealArray.update (matM, idx,
                                        RealArray.sub (matM, idx) + mult * RealArray.sub (subB, c));
                                      addK (c + 1)
                                    end
                              in
                                addK 0;
                                updM (j + 1)
                              end
                        in
                          updM 0
                        end
                      else ();
                      lpMask (mask + 1)
                    end
              in
                lpMask 1
              end
            else
              let
                (* Exact telescoping permutation sampling for p > 12 *)
                val nPerm = 128
                val invPerm = 1.0 / Real.fromInt nPerm
                val perm = Array.tabulate (p, fn j => j)
                val prevC = RealArray.array (p, 0.0)
                val curC = RealArray.array (p, 0.0)
                fun runPerm (iter, g0) =
                  if iter >= nPerm then ()
                  else
                    let
                      fun shuf (i, g) =
                        if i <= 0 then g
                        else
                          let
                            val (w, g') = Random.below (Word64.fromInt (i + 1)) g
                            val j = Word64.toInt w
                            val tmp = Array.sub (perm, i)
                          in
                            Array.update (perm, i, Array.sub (perm, j));
                            Array.update (perm, j, tmp);
                            shuf (i - 1, g')
                          end
                      val g1 = shuf (p - 1, g0)
                      fun rst k = if k >= p then () else (RealArray.update (prevC, k, 0.0); rst (k + 1))
                      val () = rst 0
                      fun step t =
                        if t > p then ()
                        else
                          let
                            fun fillSub r =
                              if r >= t then ()
                              else
                                let
                                  val jr = Array.sub (perm, r)
                                  fun fillC c =
                                    if c >= t then ()
                                    else
                                      let val jc = Array.sub (perm, c)
                                      in
                                        RealArray.update (subA, r * t + c, RealArray.sub (sigma, jr * p + jc));
                                        fillC (c + 1)
                                      end
                                in
                                  RealArray.update (subB, r, RealArray.sub (qVec, jr));
                                  fillC 0;
                                  fillSub (r + 1)
                                end
                            val () = fillSub 0
                            val () = solveSmallSpd (subA, subB, t)
                            fun clearCur k = if k >= p then () else (RealArray.update (curC, k, 0.0); clearCur (k + 1))
                            val () = clearCur 0
                            fun setCur r =
                              if r >= t then ()
                              else (RealArray.update (curC, Array.sub (perm, r), RealArray.sub (subB, r)); setCur (r + 1))
                            val () = setCur 0
                            val jPlayer = Array.sub (perm, t - 1)
                            fun updRow k =
                              if k >= p then ()
                              else
                                let
                                  val delta = RealArray.sub (curC, k) - RealArray.sub (prevC, k)
                                  val idx = jPlayer * p + k
                                in
                                  RealArray.update (matM, idx, RealArray.sub (matM, idx) + invPerm * delta);
                                  RealArray.update (prevC, k, RealArray.sub (curC, k));
                                  updRow (k + 1)
                                end
                          in
                            updRow 0;
                            step (t + 1)
                          end
                    in
                      step 1;
                      runPerm (iter + 1, g1)
                    end
              in
                runPerm (0, Random.fromSeed 0w42)
              end

          val diffX = RealArray.array (p, 0.0)
          fun applyX i =
            if i >= nX then ()
            else
              let
                val off = i * p
                fun setD k =
                  if k >= p then ()
                  else (RealArray.update (diffX, k, RealVector.sub (xv, off + k) - RealArray.sub (mu, k)); setD (k + 1))
                val () = setD 0
                fun fillJ j =
                  if j >= p then ()
                  else
                    let
                      val rowOff = j * p
                      fun dot (k, s) =
                        if k >= p then s
                        else dot (k + 1, s + RealArray.sub (matM, rowOff + k) * RealArray.sub (diffX, k))
                    in
                      RealArray.update (valuesArr, off + j, dot (0, 0.0));
                      fillJ (j + 1)
                    end
              in
                fillJ 0;
                applyX (i + 1)
              end
          val () = applyX 0
        in
          {
            baseValues = Tensor.scalar TensorDtype.f64 baseVal,
            values = Tensor.fromRealVector ([nX, p], RealArray.vector valuesArr)
          }
        end
    end

  (* ---- Model-Agnostic KernelSHAP ---- *)

  fun kernelShap {predictFn, background, nSamples, seed} (x : Tensor.f64) : shap_explanation =
    let
      val lim = MlError.defaultLimits
      val () =
        if nSamples < 1 then
          MlError.fail (MlError.InvalidConfig, "nSamples must be >= 1")
        else if nSamples > #maxSamples lim then
          MlError.fail (MlError.LimitExceeded, "nSamples exceeds maxSamples")
        else ()
      val (nBg, pBg) = MlMatrix.validateDense2d {allowNaN = false} background
      val (nX, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val () =
        if pBg <> p then
          MlError.fail (MlError.ShapeMismatch,
            "background feature count " ^ Int.toString pBg ^ " does not match x feature count " ^ Int.toString p)
        else ()
      val bv = Tensor.toRealVector (Tensor.contiguous background)
      val xv = Tensor.toRealVector (Tensor.contiguous x)

      val bgPred = predictFn background
      val (nOut, bgPredRv) = validatePredictOutput (nBg, bgPred)
      val (nOutX, xPredRv) = validatePredictOutput (nX, predictFn x)
      val () =
        if nOut <> nOutX then
          MlError.fail (MlError.ShapeMismatch, "predictFn output dimension mismatch between background and x")
        else ()
      val scalarOut = (case Tensor.shape bgPred of [_] => true | _ => false)

      val invNBg = 1.0 / Real.fromInt nBg
      val baseVec = RealArray.array (nOut, 0.0)
      val () =
        let
          fun lpB b =
            if b >= nBg then ()
            else
              let
                val off = b * nOut
                fun lpC c =
                  if c >= nOut then ()
                  else (RealArray.update (baseVec, c, RealArray.sub (baseVec, c) + RealVector.sub (bgPredRv, off + c)); lpC (c + 1))
              in lpC 0; lpB (b + 1) end
          val () = lpB 0
          fun normC c =
            if c >= nOut then ()
            else (RealArray.update (baseVec, c, RealArray.sub (baseVec, c) * invNBg); normC (c + 1))
        in normC 0 end

      val (pTab, pStride) = pascalTable (Int.max (4, Int.min (64, p + 1)))
      val phiOut = RealArray.array (nX * p * nOut, 0.0)

      fun solveSample (i : int, g0 : Random.gen) : Random.gen =
        if i >= nX then g0
        else
          let
            val xOff = i * p
            val phiOff = i * p * nOut
            val fOff = i * nOut

            (* Varying features V *)
            val varyRev = ref ([] : int list)
            val () =
              let
                fun chkJ j =
                  if j >= p then ()
                  else
                    let
                      val xj = RealVector.sub (xv, xOff + j)
                      fun differs b =
                        if b >= nBg then false
                        else if Real.abs (RealVector.sub (bv, b * p + j) - xj) > 1.0e~15 then true
                        else differs (b + 1)
                    in
                      if differs 0 then varyRev := j :: !varyRev else ();
                      chkJ (j + 1)
                    end
              in chkJ 0 end
            val vary = Vector.fromList (List.rev (!varyRev))
            val m = Vector.length vary
          in
            if m = 0 then
              solveSample (i + 1, g0)
            else if m = 1 then
              let
                val j0 = Vector.sub (vary, 0)
                fun setC c =
                  if c >= nOut then ()
                  else
                    let val delta = RealVector.sub (xPredRv, fOff + c) - RealArray.sub (baseVec, c)
                    in RealArray.update (phiOut, phiOff + j0 * nOut + c, delta); setC (c + 1) end
              in
                setC 0;
                solveSample (i + 1, g0)
              end
            else
              let
                (* Generate coalition masks over M varying features *)
                val canEnum = m <= 12 andalso (Word.toInt (Word.<< (0w1, Word.fromInt m)) - 2 <= nSamples)
                val (masksList, weightsList, g1) =
                  if canEnum then
                    let
                      val total = Word.toInt (Word.<< (0w1, Word.fromInt m)) - 1
                      fun lp (mask, mRev, wRev) =
                        if mask >= total then (List.rev mRev, List.rev wRev, g0)
                        else
                          let
                            val mw = Word.fromInt mask
                            val arr = Array.tabulate (m, fn u =>
                              Word.andb (mw, Word.<< (0w1, Word.fromInt u)) <> 0w0)
                            val s = Array.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 arr
                            val w = Real.fromInt (m - 1)
                                    / (binom (pTab, pStride, m, s) * Real.fromInt (s * (m - s)))
                          in
                            lp (mask + 1, Array.vector arr :: mRev, w :: wRev)
                          end
                    in
                      lp (1, [], [])
                    end
                  else
                    let
                      val halfM = m div 2
                      val sizeWeights = RealVector.tabulate (halfM, fn idx =>
                        let
                          val s = idx + 1
                          val baseW = Real.fromInt (m - 1) / Real.fromInt (s * (m - s))
                        in
                          if s * 2 = m then 0.5 * baseW else baseW
                        end)
                      val totSW = RealVector.foldl (op +) 0.0 sizeWeights
                      val nPairs = Int.max (1, nSamples div 2)
                      val perm = Array.tabulate (m, fn u => u)

                      fun drawSize (g : Random.gen) : int * Random.gen =
                        let
                          val (u, g') = Random.real g
                          val target = u * totSW
                          fun scan (idx, acc) =
                            if idx >= halfM - 1 then idx + 1
                            else
                              let val acc' = acc + RealVector.sub (sizeWeights, idx)
                              in if acc' >= target then idx + 1 else scan (idx + 1, acc') end
                        in
                          (scan (0, 0.0), g')
                        end

                      fun lp (pairIdx, g, mRev, wRev) =
                        if pairIdx >= nPairs then (List.rev mRev, List.rev wRev, g)
                        else
                          let
                            val (s, gA) = drawSize g
                            fun partialShuf (k, gk) =
                              if k >= s then gk
                              else
                                let
                                  val (w, gk') = Random.below (Word64.fromInt (m - k)) gk
                                  val j = k + Word64.toInt w
                                  val tmp = Array.sub (perm, k)
                                in
                                  Array.update (perm, k, Array.sub (perm, j));
                                  Array.update (perm, j, tmp);
                                  partialShuf (k + 1, gk')
                                end
                            val gB = partialShuf (0, gA)
                            val maskA = Array.array (m, false)
                            val maskB = Array.array (m, true)
                            val () =
                              let
                                fun mark k =
                                  if k >= s then ()
                                  else
                                    let val u = Array.sub (perm, k)
                                    in
                                      Array.update (maskA, u, true);
                                      Array.update (maskB, u, false);
                                      mark (k + 1)
                                    end
                              in mark 0 end
                          in
                            (* Coalition sizes s are already importance-sampled from the exact
                               Shapley kernel distribution P(s) proportional to (m-1)/(s*(m-s)),
                               so each paired sample receives uniform WLS weight 1.0. *)
                            lp (pairIdx + 1, gB,
                              Array.vector maskB :: Array.vector maskA :: mRev,
                              1.0 :: 1.0 :: wRev)
                          end
                    in
                      lp (0, g0, [], [])
                    end

                val masks = Vector.fromList masksList
                val weights = RealVector.fromList weightsList
                val nMasks = Vector.length masks

                (* Evaluate all perturbed rows in batch *)
                val synthRows = checkAllocSize ("kernelShap perturbed rows", nMasks, nBg)
                val synthElems = checkAllocSize ("kernelShap perturbed elements", synthRows, p)
                val synthArr = RealArray.array (synthElems, 0.0)
                val () =
                  let
                    fun fillM r =
                      if r >= nMasks then ()
                      else
                        let
                          val msk = Vector.sub (masks, r)
                          fun fillB b =
                            if b >= nBg then ()
                            else
                              let
                                val bOff = b * p
                                val dOff = (r * nBg + b) * p
                                (* First copy background row *)
                                fun cpBg j =
                                  if j >= p then ()
                                  else (RealArray.update (synthArr, dOff + j, RealVector.sub (bv, bOff + j)); cpBg (j + 1))
                                val () = cpBg 0
                                (* Overwrite varying features active in mask *)
                                fun setV u =
                                  if u >= m then ()
                                  else
                                    (if Vector.sub (msk, u) then
                                       let val j = Vector.sub (vary, u)
                                       in RealArray.update (synthArr, dOff + j, RealVector.sub (xv, xOff + j)) end
                                     else ();
                                     setV (u + 1))
                              in
                                setV 0;
                                fillB (b + 1)
                              end
                        in
                          fillB 0;
                          fillM (r + 1)
                        end
                  in fillM 0 end

                val synthX = Tensor.fromRealVector ([synthRows, p], RealArray.vector synthArr)
                val (nOutS, synthPredRv) = validatePredictOutput (synthRows, predictFn synthX)
                val () =
                  if nOutS <> nOut then
                    MlError.fail (MlError.ShapeMismatch, "predictFn output dimension mismatch on perturbed samples")
                  else ()

                (* Build weighted least squares system eliminating last varying feature m - 1 *)
                val colsWls = m - 1
                val wlsA = RealArray.array (nMasks * colsWls, 0.0)
                val wlsB = RealArray.array (nMasks * nOut, 0.0)
                val delta = RealVector.tabulate (nOut, fn c =>
                  RealVector.sub (xPredRv, fOff + c) - RealArray.sub (baseVec, c))

                val () =
                  let
                    fun fillR r =
                      if r >= nMasks then ()
                      else
                        let
                          val msk = Vector.sub (masks, r)
                          val sw = Math.sqrt (Real.max (0.0, RealVector.sub (weights, r)))
                          val zLast = if Vector.sub (msk, m - 1) then 1.0 else 0.0
                          val aOff = r * colsWls
                          fun fillU u =
                            if u >= colsWls then ()
                            else
                              let val zu = if Vector.sub (msk, u) then 1.0 else 0.0
                              in
                                RealArray.update (wlsA, aOff + u, sw * (zu - zLast));
                                fillU (u + 1)
                              end
                          val () = fillU 0
                          val bOff = r * nOut
                          val sRowBase = r * nBg
                          fun fillC c =
                            if c >= nOut then ()
                            else
                              let
                                fun avgB (b, s) =
                                  if b >= nBg then s * invNBg
                                  else avgB (b + 1, s + RealVector.sub (synthPredRv, (sRowBase + b) * nOut + c))
                                val yMean = avgB (0, 0.0) - RealArray.sub (baseVec, c)
                                val yAdj = yMean - zLast * RealVector.sub (delta, c)
                              in
                                RealArray.update (wlsB, bOff + c, sw * yAdj);
                                fillC (c + 1)
                              end
                        in
                          fillC 0;
                          fillR (r + 1)
                        end
                  in fillR 0 end

                val aT = Tensor.fromRealVector ([nMasks, colsWls], RealArray.vector wlsA)
                val bT = Tensor.fromRealVector ([nMasks, nOut], RealArray.vector wlsB)
                val sol =
                  #solution (Lapack.lstsq {rcond = SOME 1.0e~12} (aT, bT))
                  handle MathError.Error _ =>
                           MlError.fail (MlError.ConvergenceFailure, "kernelShap WLS solve failed")
                       | TensorError.TensorError _ =>
                           MlError.fail (MlError.ConvergenceFailure, "kernelShap WLS solve failed")
                val solRv = Tensor.toRealVector (Tensor.contiguous sol)

                val () =
                  let
                    fun writeC c =
                      if c >= nOut then ()
                      else
                        let
                          fun sumFirst (u, s) =
                            if u >= colsWls then s
                            else
                              let
                                val phiU = RealVector.sub (solRv, u * nOut + c)
                                val j = Vector.sub (vary, u)
                              in
                                RealArray.update (phiOut, phiOff + j * nOut + c, phiU);
                                sumFirst (u + 1, s + phiU)
                              end
                          val s0 = sumFirst (0, 0.0)
                          val jLast = Vector.sub (vary, m - 1)
                        in
                          RealArray.update (phiOut, phiOff + jLast * nOut + c,
                            RealVector.sub (delta, c) - s0);
                          writeC (c + 1)
                        end
                  in writeC 0 end
              in
                solveSample (i + 1, g1)
              end
          end

      val _ = solveSample (0, Random.fromSeed seed)
      val baseT =
        if scalarOut then Tensor.scalar TensorDtype.f64 (RealArray.sub (baseVec, 0))
        else Tensor.fromRealVector ([nOut], RealArray.vector baseVec)
      val valShape = if scalarOut then [nX, p] else [nX, p, nOut]
    in
      {
        baseValues = baseT,
        values = Tensor.fromRealVector (valShape, RealArray.vector phiOut)
      }
    end
end
