(* Spatial neighbor search indexes (`Brute`, `KdTree`, `BallTree`) across dense
   and sparse designs, k-NN and radius classifiers/regressors, and Nearest
   Centroid with optional shrinkage.

   Implements: ML_NEIGHBORS *)
structure MlNeighbors :> ML_NEIGHBORS =
struct
  datatype neighbor_algo = AutoAlgo | Brute | KdTree | BallTree

  datatype distance_metric =
      MetricEuclidean
    | MetricSqEuclidean
    | MetricManhattan
    | MetricChebyshev
    | MetricMinkowski of real
    | MetricCosine
    | MetricMahalanobis of Tensor.f64
    | MetricHaversine
    | MetricCustom of (Tensor.f64 * Tensor.f64 -> real)

  datatype weight_mode = UniformWeights | DistanceWeights

  type index_config = {
    algo : neighbor_algo,
    metric : distance_metric,
    leafSize : int
  }

  type knn_config = {
    nNeighbors : int,
    weights : weight_mode,
    algo : neighbor_algo,
    metric : distance_metric,
    leafSize : int
  }

  type radius_config = {
    radius : real,
    weights : weight_mode,
    algo : neighbor_algo,
    metric : distance_metric,
    leafSize : int,
    outlierLabel : Int64.int option
  }

  val defaultIndexConfig : index_config = {
    algo = AutoAlgo,
    metric = MetricEuclidean,
    leafSize = 30
  }

  val defaultKnnConfig : knn_config = {
    nNeighbors = 5,
    weights = UniformWeights,
    algo = AutoAlgo,
    metric = MetricEuclidean,
    leafSize = 30
  }

  val defaultRadiusConfig : radius_config = {
    radius = 1.0,
    weights = UniformWeights,
    algo = AutoAlgo,
    metric = MetricEuclidean,
    leafSize = 30,
    outlierLabel = NONE
  }

  (* ---- Internal Spatial Tree & Metric Types ---- *)

  datatype kd_node =
      KdLeaf of {
        start : int,
        stop : int,
        minBounds : RealVector.vector,
        maxBounds : RealVector.vector
      }
    | KdSplit of {
        splitDim : int,
        splitVal : real,
        minBounds : RealVector.vector,
        maxBounds : RealVector.vector,
        left : kd_node,
        right : kd_node
      }

  datatype ball_node =
      BallLeaf of {
        start : int,
        stop : int,
        center : RealVector.vector,
        radius : real
      }
    | BallSplit of {
        center : RealVector.vector,
        radius : real,
        left : ball_node,
        right : ball_node
      }

  datatype prepared_metric =
      PrepEuclidean
    | PrepSqEuclidean
    | PrepManhattan
    | PrepChebyshev
    | PrepMinkowski of real
    | PrepCosine
    | PrepMahalanobis of Tensor.f64 * Tensor.f64 (* vi, upperCholesky^T *)
    | PrepHaversine
    | PrepCustom of (Tensor.f64 * Tensor.f64 -> real)

  datatype backend_index =
      IdxDenseBrute of {
        rawX : Tensor.f64,
        effX : Tensor.f64,
        n : int,
        d : int
      }
    | IdxDenseKd of {
        rawX : Tensor.f64,
        rawVec : RealVector.vector,
        n : int,
        d : int,
        perm : int vector,
        root : kd_node
      }
    | IdxDenseBall of {
        rawX : Tensor.f64,
        treeVec : RealVector.vector,
        treeOrig : int vector,
        zeroOrig : int vector,
        n : int,
        d : int,
        root : ball_node option
      }
    | IdxSparseBrute of {
        mat : SparseMat.f64,
        rowNormsSq : RealVector.vector,
        n : int,
        d : int
      }

  type index = {
    metric : prepared_metric,
    origMetric : distance_metric,
    nSamples : int,
    nFeatures : int,
    backend : backend_index
  }

  (* ---- Metric Validation & Low-Level Distance Primitives ---- *)

  fun validateLeafSize (leafSize : int) : unit =
    if leafSize < 1 then
      MlError.fail (MlError.InvalidConfig, "leafSize must be >= 1")
    else
      ()

  fun prepareMetric (metric : distance_metric, d : int) : prepared_metric =
    case metric of
      MetricEuclidean => PrepEuclidean
    | MetricSqEuclidean => PrepSqEuclidean
    | MetricManhattan => PrepManhattan
    | MetricChebyshev => PrepChebyshev
    | MetricMinkowski p =>
        if not (Real.isFinite p) orelse p <= 0.0 then
          MlError.fail (MlError.InvalidConfig, "Minkowski p must be finite and > 0")
        else if Real.== (p, 1.0) then PrepManhattan
        else if Real.== (p, 2.0) then PrepEuclidean
        else PrepMinkowski p
    | MetricCosine => PrepCosine
    | MetricMahalanobis vi =>
        let
          val (r, c) =
            case Tensor.shape vi of
              [a, b] => (a, b)
            | s =>
                MlError.fail (MlError.ShapeMismatch,
                  "Mahalanobis inverse covariance must be rank-2, got rank " ^
                  Int.toString (List.length s))
          val () =
            if r <> d orelse c <> d then
              MlError.fail (MlError.ShapeMismatch,
                "Mahalanobis VI shape [" ^ Int.toString r ^ ", " ^ Int.toString c ^
                "] does not match feature count " ^ Int.toString d)
            else ()
          val viC = Tensor.contiguous vi
          val rv = Tensor.toRealVector viC
          val len = RealVector.length rv
          fun chkFin i =
            if i >= len then ()
            else if Real.isFinite (RealVector.sub (rv, i)) then chkFin (i + 1)
            else MlError.fail (MlError.NonFiniteInput, "Mahalanobis VI contains non-finite value")
          val () = chkFin 0
          (* Check symmetry and construct exact symmetric matrix for Cholesky *)
          val symArr = RealArray.array (d * d, 0.0)
          fun chkSymI i =
            if i >= d then ()
            else
              let
                fun chkSymJ j =
                  if j >= d then ()
                  else
                    let
                      val aij = RealVector.sub (rv, i * d + j)
                      val aji = RealVector.sub (rv, j * d + i)
                      val tol = 1.0e~8 * (1.0 + Real.max (Real.abs aij, Real.abs aji))
                    in
                      if Real.abs (aij - aji) > tol then
                        MlError.fail (MlError.SingularCovariance,
                          "Mahalanobis VI matrix is not symmetric")
                      else
                        let val avg = 0.5 * (aij + aji)
                        in
                          RealArray.update (symArr, i * d + j, avg);
                          RealArray.update (symArr, j * d + i, avg);
                          chkSymJ (j + 1)
                        end
                    end
              in
                chkSymJ i;
                chkSymI (i + 1)
              end
          val () = chkSymI 0
          val viSym = Tensor.fromRealVector ([d, d], RealArray.vector symArr)
          val u = Lapack.cholesky {uplo = Lapack.Upper} viSym
            handle TensorError.TensorError {message, ...} =>
              MlError.fail (MlError.SingularCovariance,
                "Mahalanobis VI matrix is not positive definite: " ^ message)
          val uT = Tensor.contiguous (Tensor.transpose2d u)
        in
          PrepMahalanobis (viSym, uT)
        end
    | MetricHaversine =>
        if d <> 2 then
          MlError.fail (MlError.ShapeMismatch,
            "MetricHaversine requires exactly 2 features [lat, lon], got " ^ Int.toString d)
        else
          PrepHaversine
    | MetricCustom f => PrepCustom f

  fun toTensorMetric (m : prepared_metric) : Tensor.dist_metric option =
    case m of
      PrepEuclidean => SOME Tensor.DistEuclidean
    | PrepSqEuclidean => SOME Tensor.DistSqEuclidean
    | PrepManhattan => SOME Tensor.DistManhattan
    | PrepChebyshev => SOME Tensor.DistChebyshev
    | PrepMinkowski p => SOME (Tensor.DistMinkowski p)
    | PrepCosine => SOME Tensor.DistCosine
    | PrepMahalanobis _ => SOME Tensor.DistEuclidean
    | PrepHaversine => NONE
    | PrepCustom _ => NONE

  fun isMinkowskiGe1 (m : prepared_metric) : bool =
    case m of
      PrepEuclidean => true
    | PrepSqEuclidean => true
    | PrepManhattan => true
    | PrepChebyshev => true
    | PrepMinkowski p => p >= 1.0
    | _ => false

  fun supportsBallTree (m : prepared_metric) : bool =
    case m of
      PrepMinkowski p => p >= 1.0
    | _ => true

  fun sliceRowTensor (rv : RealVector.vector, off : int, d : int) : Tensor.f64 =
    Tensor.fromRealVector ([d], RealVector.tabulate (d, fn k => RealVector.sub (rv, off + k)))

  fun haversinePair (lat1 : real, lon1 : real, lat2 : real, lon2 : real) : real =
    let
      val dLat = lat2 - lat1
      val dLon = lon2 - lon1
      val s1 = Math.sin (0.5 * dLat)
      val s2 = Math.sin (0.5 * dLon)
      val a = s1 * s1 + Math.cos lat1 * Math.cos lat2 * s2 * s2
      val clamped = if a < 0.0 then 0.0 else if a > 1.0 then 1.0 else a
    in
      2.0 * Math.asin (Math.sqrt clamped)
    end

  fun rowDistDense (m : prepared_metric, xv : RealVector.vector, xOff : int,
                    yv : RealVector.vector, yOff : int, d : int) : real =
    case m of
      PrepSqEuclidean =>
        let
          fun lp (k, acc) =
            if k >= d then acc
            else
              let val diff = RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k)
              in lp (k + 1, acc + diff * diff) end
        in
          lp (0, 0.0)
        end
    | PrepEuclidean =>
        let
          fun lp (k, acc) =
            if k >= d then acc
            else
              let val diff = RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k)
              in lp (k + 1, acc + diff * diff) end
          val sq = lp (0, 0.0)
        in
          if Real.isFinite sq andalso sq > 1.0e~280 then Math.sqrt sq
          else
            let
              fun maxAbs (k, mx) =
                if k >= d then mx
                else maxAbs (k + 1, Real.max (mx, Real.abs (RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k))))
              val mx = maxAbs (0, 0.0)
            in
              if Real.== (mx, 0.0) then 0.0
              else if not (Real.isFinite mx) then Real.posInf
              else
                let
                  fun scaled (k, acc) =
                    if k >= d then mx * Math.sqrt acc
                    else
                      let val r = (RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k)) / mx
                      in scaled (k + 1, acc + r * r) end
                in
                  scaled (0, 0.0)
                end
            end
        end
    | PrepManhattan =>
        let
          fun lp (k, acc) =
            if k >= d then acc
            else lp (k + 1, acc + Real.abs (RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k)))
        in
          lp (0, 0.0)
        end
    | PrepChebyshev =>
        let
          fun lp (k, mx) =
            if k >= d then mx
            else lp (k + 1, Real.max (mx, Real.abs (RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k))))
        in
          lp (0, 0.0)
        end
    | PrepMinkowski p =>
        let
          fun maxAbs (k, mx) =
            if k >= d then mx
            else maxAbs (k + 1, Real.max (mx, Real.abs (RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k))))
          val mx = maxAbs (0, 0.0)
        in
          if Real.== (mx, 0.0) then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              fun sumPow (k, acc) =
                if k >= d then acc
                else
                  let val ad = Real.abs (RealVector.sub (xv, xOff + k) - RealVector.sub (yv, yOff + k))
                  in
                    if Real.== (ad, 0.0) then sumPow (k + 1, acc)
                    else sumPow (k + 1, acc + Math.pow (ad / mx, p))
                  end
            in
              mx * Math.pow (sumPow (0, 0.0), 1.0 / p)
            end
        end
    | PrepCosine =>
        let
          fun maxRow (v, off, k, mx) =
            if k >= d then mx
            else maxRow (v, off, k + 1, Real.max (mx, Real.abs (RealVector.sub (v, off + k))))
          val mxA = maxRow (xv, xOff, 0, 0.0)
          val mxB = maxRow (yv, yOff, 0, 0.0)
        in
          if Real.== (mxA, 0.0) orelse Real.== (mxB, 0.0)
             orelse not (Real.isFinite mxA) orelse not (Real.isFinite mxB) then 1.0
          else
            let
              fun lp (k, dot, nx, ny) =
                if k >= d then (dot, nx, ny)
                else
                  let
                    val a = RealVector.sub (xv, xOff + k) / mxA
                    val b = RealVector.sub (yv, yOff + k) / mxB
                  in
                    lp (k + 1, dot + a * b, nx + a * a, ny + b * b)
                  end
              val (dot, nx, ny) = lp (0, 0.0, 0.0, 0.0)
              val denom = Math.sqrt nx * Math.sqrt ny
            in
              if denom <= 0.0 orelse not (Real.isFinite denom) then 1.0
              else
                let val dist = 1.0 - dot / denom
                in
                  if not (Real.isFinite dist) then 1.0
                  else if dist < 0.0 then 0.0
                  else if dist > 2.0 then 2.0
                  else dist
                end
            end
        end
    | PrepMahalanobis (viSym, _) =>
        let
          val viv = Tensor.toRealVector viSym
          fun outer (i, acc) =
            if i >= d then acc
            else
              let
                val di = RealVector.sub (xv, xOff + i) - RealVector.sub (yv, yOff + i)
              in
                if Real.== (di, 0.0) then outer (i + 1, acc)
                else
                  let
                    val vOff = i * d
                    fun inner (j, s) =
                      if j >= d then s
                      else
                        let val dj = RealVector.sub (xv, xOff + j) - RealVector.sub (yv, yOff + j)
                        in inner (j + 1, s + RealVector.sub (viv, vOff + j) * dj) end
                  in
                    outer (i + 1, acc + di * inner (0, 0.0))
                  end
              end
          val qf = outer (0, 0.0)
        in
          if qf <= 0.0 then 0.0 else Math.sqrt qf
        end
    | PrepHaversine =>
        haversinePair (
          RealVector.sub (xv, xOff), RealVector.sub (xv, xOff + 1),
          RealVector.sub (yv, yOff), RealVector.sub (yv, yOff + 1))
    | PrepCustom f =>
        let
          val tx = sliceRowTensor (xv, xOff, d)
          val ty = sliceRowTensor (yv, yOff, d)
          val dist = f (tx, ty)
        in
          if not (Real.isFinite dist) then
            MlError.fail (MlError.NonFiniteInput, "MetricCustom returned non-finite distance")
          else if dist < 0.0 then
            MlError.fail (MlError.InvalidInput, "MetricCustom returned negative distance")
          else
            dist
        end

  fun rowDistEuclidean (xv : RealVector.vector, xOff : int,
                        yv : RealVector.vector, yOff : int, d : int) : real =
    rowDistDense (PrepEuclidean, xv, xOff, yv, yOff, d)

  (* ---- Bounded Max-Heap for Top-k Neighbor Selection ---- *)

  fun makeTopKHeap (k : int) =
    let
      val heapDist = RealArray.array (k, 0.0)
      val heapIdx = Array.array (k, 0)
      val size = ref 0

      fun isWorse (d1 : real, i1 : int, d2 : real, i2 : int) : bool =
        d1 > d2 orelse (Real.== (d1, d2) andalso i1 > i2)

      fun swap (a : int, b : int) : unit =
        let
          val td = RealArray.sub (heapDist, a)
          val ti = Array.sub (heapIdx, a)
        in
          RealArray.update (heapDist, a, RealArray.sub (heapDist, b));
          Array.update (heapIdx, a, Array.sub (heapIdx, b));
          RealArray.update (heapDist, b, td);
          Array.update (heapIdx, b, ti)
        end

      fun siftUp pos =
        if pos <= 0 then ()
        else
          let
            val par = (pos - 1) div 2
          in
            if isWorse (RealArray.sub (heapDist, pos), Array.sub (heapIdx, pos),
                        RealArray.sub (heapDist, par), Array.sub (heapIdx, par)) then
              (swap (pos, par); siftUp par)
            else
              ()
          end

      fun siftDown (pos : int, nCur : int) : unit =
        let
          val l = 2 * pos + 1
          val r = l + 1
        in
          if l >= nCur then ()
          else
            let
              val bestChild =
                if r < nCur andalso
                   isWorse (RealArray.sub (heapDist, r), Array.sub (heapIdx, r),
                            RealArray.sub (heapDist, l), Array.sub (heapIdx, l)) then
                  r
                else
                  l
            in
              if isWorse (RealArray.sub (heapDist, bestChild), Array.sub (heapIdx, bestChild),
                          RealArray.sub (heapDist, pos), Array.sub (heapIdx, pos)) then
                (swap (pos, bestChild); siftDown (bestChild, nCur))
              else
                ()
            end
        end

      fun push (d : real, idx : int) : unit =
        let
          val nCur = !size
        in
          if nCur < k then
            (RealArray.update (heapDist, nCur, d);
             Array.update (heapIdx, nCur, idx);
             size := nCur + 1;
             siftUp nCur)
          else if isWorse (RealArray.sub (heapDist, 0), Array.sub (heapIdx, 0), d, idx) then
            (RealArray.update (heapDist, 0, d);
             Array.update (heapIdx, 0, idx);
             siftDown (0, k))
          else
            ()
        end

      fun worstDist () : real =
        if !size < k then Real.posInf else RealArray.sub (heapDist, 0)

      fun extractAsc (outDist : RealArray.array, outIdx : Int64.int array, outOff : int) : unit =
        let
          val nCur = !size
          fun pop i =
            if i < 0 then ()
            else
              let
                val d = RealArray.sub (heapDist, 0)
                val idx = Array.sub (heapIdx, 0)
              in
                RealArray.update (outDist, outOff + i, d);
                Array.update (outIdx, outOff + i, Int64.fromInt idx);
                if i > 0 then
                  (RealArray.update (heapDist, 0, RealArray.sub (heapDist, i));
                   Array.update (heapIdx, 0, Array.sub (heapIdx, i));
                   siftDown (0, i))
                else
                  ();
                pop (i - 1)
              end
        in
          pop (nCur - 1)
        end
    in
      {push = push, worstDist = worstDist, extractAsc = extractAsc}
    end

  fun sortArray (cmp : 'a * 'a -> order) (arr : 'a array) : unit =
    let
      val n = Array.length arr
      fun swap (i, j) =
        let val t = Array.sub (arr, i)
        in Array.update (arr, i, Array.sub (arr, j)); Array.update (arr, j, t) end
      fun siftDown (root, len) =
        let
          val l = 2 * root + 1
          val r = l + 1
        in
          if l >= len then ()
          else
            let
              val child =
                if r < len andalso cmp (Array.sub (arr, r), Array.sub (arr, l)) = GREATER then r
                else l
            in
              if cmp (Array.sub (arr, child), Array.sub (arr, root)) = GREATER then
                (swap (root, child); siftDown (child, len))
              else ()
            end
        end
      fun heapify i =
        if i < 0 then ()
        else (siftDown (i, n); heapify (i - 1))
      fun pop i =
        if i <= 0 then ()
        else (swap (0, i); siftDown (0, i); pop (i - 1))
    in
      if n <= 1 then ()
      else (heapify (n div 2 - 1); pop (n - 1))
    end

  fun sortRadiusHits (hits : (real * int) list) : Tensor.f64 * Tensor.i64 =
    let
      val arr = Array.fromList hits
      val m = Array.length arr
      fun cmp ((d1, i1), (d2, i2)) =
        case Real.compare (d1, d2) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord
      val () = sortArray cmp arr
      val dVec = RealVector.tabulate (m, fn i => #1 (Array.sub (arr, i)))
      val iVec = Vector.tabulate (m, fn i => Int64.fromInt (#2 (Array.sub (arr, i))))
    in
      (Tensor.fromRealVector ([m], dVec), Tensor.fromVector TensorDtype.i64 ([m], iVec))
    end

  (* ---- Quickselect (`nthElement`) on `int array` ---- *)

  fun swapIntArr (a : int array, i : int, j : int) : unit =
    if i = j then ()
    else
      let val t = Array.sub (a, i)
      in Array.update (a, i, Array.sub (a, j)); Array.update (a, j, t) end

  fun nthElement (perm : int array, keyFn : int -> real,
                  start : int, stop : int, target : int) : unit =
    let
      fun go (lo : int, hi : int) : unit =
        if lo >= hi then ()
        else
          let
            val mid = lo + (hi - lo) div 2
            val klo = keyFn (Array.sub (perm, lo))
            val kmid = keyFn (Array.sub (perm, mid))
            val khi = keyFn (Array.sub (perm, hi))
            (* Median-of-three pivot index *)
            val pivIdx =
              if (klo <= kmid andalso kmid <= khi) orelse (khi <= kmid andalso kmid <= klo) then mid
              else if (kmid <= klo andalso klo <= khi) orelse (khi <= klo andalso klo <= kmid) then lo
              else hi
            val pivVal = keyFn (Array.sub (perm, pivIdx))
            val () = swapIntArr (perm, pivIdx, hi)
            fun partition (i, store) =
              if i >= hi then store
              else if keyFn (Array.sub (perm, i)) < pivVal then
                (swapIntArr (perm, i, store); partition (i + 1, store + 1))
              else
                partition (i + 1, store)
            val store = partition (lo, lo)
            val () = swapIntArr (perm, store, hi)
            (* Group duplicates equal to pivVal starting at store *)
            fun groupEq (i, eqEnd) =
              if i >= hi then eqEnd
              else if Real.== (keyFn (Array.sub (perm, i)), pivVal) then
                (swapIntArr (perm, i, eqEnd); groupEq (i + 1, eqEnd + 1))
              else
                groupEq (i + 1, eqEnd)
            val eqEnd = groupEq (store + 1, store + 1)
          in
            if target < store then go (lo, store - 1)
            else if target >= eqEnd then go (eqEnd, hi)
            else ()
          end
    in
      go (start, stop - 1)
    end

  (* ---- KdTree Construction & Queries ---- *)

  fun computeBounds (xv : RealVector.vector, d : int, perm : int array,
                     start : int, stop : int) : RealVector.vector * RealVector.vector =
    let
      val mins = RealArray.array (d, Real.posInf)
      val maxs = RealArray.array (d, Real.negInf)
      fun scanI i =
        if i >= stop then ()
        else
          let
            val rowOff = Array.sub (perm, i) * d
            fun scanJ j =
              if j >= d then ()
              else
                let val v = RealVector.sub (xv, rowOff + j)
                in
                  if v < RealArray.sub (mins, j) then RealArray.update (mins, j, v) else ();
                  if v > RealArray.sub (maxs, j) then RealArray.update (maxs, j, v) else ();
                  scanJ (j + 1)
                end
          in
            scanJ 0;
            scanI (i + 1)
          end
      val () = scanI start
    in
      (RealArray.vector mins, RealArray.vector maxs)
    end

  fun buildKdTree (xv : RealVector.vector, n : int, d : int, leafSize : int) : int vector * kd_node =
    let
      val perm = Array.tabulate (n, fn i => i)
      fun build (start : int, stop : int) : kd_node =
        let
          val (minB, maxB) = computeBounds (xv, d, perm, start, stop)
          val count = stop - start
        in
          if count <= leafSize then
            KdLeaf {start = start, stop = stop, minBounds = minB, maxBounds = maxB}
          else
            let
              fun bestDim (j, bDim, bSpread) =
                if j >= d then (bDim, bSpread)
                else
                  let val sp = RealVector.sub (maxB, j) - RealVector.sub (minB, j)
                  in if sp > bSpread then bestDim (j + 1, j, sp) else bestDim (j + 1, bDim, bSpread) end
              val (splitDim, maxSpread) = bestDim (0, 0, ~1.0)
            in
              if maxSpread <= 0.0 then
                KdLeaf {start = start, stop = stop, minBounds = minB, maxBounds = maxB}
              else
                let
                  val mid = start + count div 2
                  fun keyFn idx = RealVector.sub (xv, idx * d + splitDim)
                  val () = nthElement (perm, keyFn, start, stop, mid)
                  val splitVal = keyFn (Array.sub (perm, mid))
                  val left = build (start, mid)
                  val right = build (mid, stop)
                in
                  KdSplit {
                    splitDim = splitDim,
                    splitVal = splitVal,
                    minBounds = minB,
                    maxBounds = maxB,
                    left = left,
                    right = right
                  }
                end
            end
        end
      val root = build (0, n)
    in
      (Array.vector perm, root)
    end

  fun kdBounds (node : kd_node) : RealVector.vector * RealVector.vector =
    case node of
      KdLeaf {minBounds, maxBounds, ...} => (minBounds, maxBounds)
    | KdSplit {minBounds, maxBounds, ...} => (minBounds, maxBounds)

  fun kdBoxDist (m : prepared_metric, qv : RealVector.vector, qOff : int,
                 minB : RealVector.vector, maxB : RealVector.vector, d : int) : real =
    case m of
      PrepSqEuclidean =>
        let
          fun lp (j, acc) =
            if j >= d then acc
            else
              let
                val q = RealVector.sub (qv, qOff + j)
                val lo = RealVector.sub (minB, j)
                val hi = RealVector.sub (maxB, j)
                val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
              in
                lp (j + 1, acc + delta * delta)
              end
        in
          lp (0, 0.0)
        end
    | PrepEuclidean =>
        let
          fun lp (j, acc) =
            if j >= d then acc
            else
              let
                val q = RealVector.sub (qv, qOff + j)
                val lo = RealVector.sub (minB, j)
                val hi = RealVector.sub (maxB, j)
                val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
              in
                lp (j + 1, acc + delta * delta)
              end
          val sq = lp (0, 0.0)
        in
          if Real.isFinite sq andalso sq > 1.0e~280 then Math.sqrt sq
          else
            let
              fun maxD (j, mx) =
                if j >= d then mx
                else
                  let
                    val q = RealVector.sub (qv, qOff + j)
                    val lo = RealVector.sub (minB, j)
                    val hi = RealVector.sub (maxB, j)
                    val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
                  in
                    maxD (j + 1, Real.max (mx, delta))
                  end
              val mx = maxD (0, 0.0)
            in
              if Real.== (mx, 0.0) then 0.0
              else if not (Real.isFinite mx) then Real.posInf
              else
                let
                  fun sumS (j, acc) =
                    if j >= d then mx * Math.sqrt acc
                    else
                      let
                        val q = RealVector.sub (qv, qOff + j)
                        val lo = RealVector.sub (minB, j)
                        val hi = RealVector.sub (maxB, j)
                        val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
                        val r = delta / mx
                      in
                        sumS (j + 1, acc + r * r)
                      end
                in
                  sumS (0, 0.0)
                end
            end
        end
    | PrepManhattan =>
        let
          fun lp (j, acc) =
            if j >= d then acc
            else
              let
                val q = RealVector.sub (qv, qOff + j)
                val lo = RealVector.sub (minB, j)
                val hi = RealVector.sub (maxB, j)
                val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
              in
                lp (j + 1, acc + delta)
              end
        in
          lp (0, 0.0)
        end
    | PrepChebyshev =>
        let
          fun lp (j, mx) =
            if j >= d then mx
            else
              let
                val q = RealVector.sub (qv, qOff + j)
                val lo = RealVector.sub (minB, j)
                val hi = RealVector.sub (maxB, j)
                val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
              in
                lp (j + 1, Real.max (mx, delta))
              end
        in
          lp (0, 0.0)
        end
    | PrepMinkowski p =>
        let
          fun maxD (j, mx) =
            if j >= d then mx
            else
              let
                val q = RealVector.sub (qv, qOff + j)
                val lo = RealVector.sub (minB, j)
                val hi = RealVector.sub (maxB, j)
                val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
              in
                maxD (j + 1, Real.max (mx, delta))
              end
          val mx = maxD (0, 0.0)
        in
          if Real.== (mx, 0.0) then 0.0
          else if not (Real.isFinite mx) then Real.posInf
          else
            let
              fun sumP (j, acc) =
                if j >= d then acc
                else
                  let
                    val q = RealVector.sub (qv, qOff + j)
                    val lo = RealVector.sub (minB, j)
                    val hi = RealVector.sub (maxB, j)
                    val delta = if q < lo then lo - q else if q > hi then q - hi else 0.0
                  in
                    if Real.== (delta, 0.0) then sumP (j + 1, acc)
                    else sumP (j + 1, acc + Math.pow (delta / mx, p))
                  end
            in
              mx * Math.pow (sumP (0, 0.0), 1.0 / p)
            end
        end
    | _ => 0.0

  fun queryKdKnn (m : prepared_metric, xv : RealVector.vector, perm : int vector, root : kd_node,
                  qv : RealVector.vector, qOff : int, d : int, k : int,
                  outDist : RealArray.array, outIdx : Int64.int array, outOff : int) : unit =
    let
      val {push, worstDist, extractAsc} = makeTopKHeap k
      fun visit node =
        case node of
          KdLeaf {start, stop, ...} =>
            let
              fun lp i =
                if i >= stop then ()
                else
                  let
                    val orig = Vector.sub (perm, i)
                    val dist = rowDistDense (m, qv, qOff, xv, orig * d, d)
                  in
                    push (dist, orig);
                    lp (i + 1)
                  end
            in
              lp start
            end
        | KdSplit {splitDim, splitVal, left, right, ...} =>
            let
              fun withinBound (lb : real, w : real) : bool =
                if Real.isFinite w then lb <= w * (1.0 + 1.0e~12) + 1.0e~15
                else true
              val qvDim = RealVector.sub (qv, qOff + splitDim)
              val (nearChild, farChild) =
                if qvDim <= splitVal then (left, right) else (right, left)
              val (nMin, nMax) = kdBounds nearChild
              val () =
                if withinBound (kdBoxDist (m, qv, qOff, nMin, nMax, d), worstDist ()) then
                  visit nearChild
                else
                  ()
              val (fMin, fMax) = kdBounds farChild
              val () =
                if withinBound (kdBoxDist (m, qv, qOff, fMin, fMax, d), worstDist ()) then
                  visit farChild
                else
                  ()
            in
              ()
            end
    in
      visit root;
      extractAsc (outDist, outIdx, outOff)
    end

  fun queryKdRadius (m : prepared_metric, xv : RealVector.vector, perm : int vector, root : kd_node,
                     qv : RealVector.vector, qOff : int, d : int, radius : real) : Tensor.f64 * Tensor.i64 =
    let
      val hits = ref ([] : (real * int) list)
      val radSlack = radius * (1.0 + 1.0e~12) + 1.0e~15
      fun visit node =
        let
          val (minB, maxB) = kdBounds node
        in
          if kdBoxDist (m, qv, qOff, minB, maxB, d) > radSlack then ()
          else
            case node of
              KdLeaf {start, stop, ...} =>
                let
                  fun lp i =
                    if i >= stop then ()
                    else
                      let
                        val orig = Vector.sub (perm, i)
                        val dist = rowDistDense (m, qv, qOff, xv, orig * d, d)
                      in
                        if dist <= radius then hits := (dist, orig) :: !hits else ();
                        lp (i + 1)
                      end
                in
                  lp start
                end
            | KdSplit {left, right, ...} =>
                (visit left; visit right)
        end
    in
      visit root;
      sortRadiusHits (!hits)
    end

  (* ---- BallTree Construction & Queries ---- *)

  fun buildBallTree (treeMetric : prepared_metric, xv : RealVector.vector,
                     nPts : int, d : int, leafSize : int) : int vector * ball_node =
    let
      val perm = Array.tabulate (nPts, fn i => i)
      val keys = RealArray.array (nPts, 0.0)

      fun computeCenter (start : int, stop : int) : RealVector.vector =
        let
          val cnt = Real.fromInt (stop - start)
          val acc = RealArray.array (d, 0.0)
          fun sumI i =
            if i >= stop then ()
            else
              let
                val off = Array.sub (perm, i) * d
                fun sumJ j =
                  if j >= d then ()
                  else
                    (RealArray.update (acc, j, RealArray.sub (acc, j) + RealVector.sub (xv, off + j));
                     sumJ (j + 1))
              in
                sumJ 0;
                sumI (i + 1)
              end
          val () = sumI start
          fun divJ j =
            if j >= d then ()
            else
              let
                val s = RealArray.sub (acc, j)
                val meanJ =
                  if Real.isFinite s then s / cnt
                  else
                    let
                      fun safeSum (i, a) =
                        if i >= stop then a
                        else safeSum (i + 1, a + RealVector.sub (xv, Array.sub (perm, i) * d + j) / cnt)
                    in
                      safeSum (start, 0.0)
                    end
              in
                RealArray.update (acc, j, meanJ);
                divJ (j + 1)
              end
          val () = divJ 0
        in
          case treeMetric of
            PrepCustom _ =>
              (* Pick actual sample closest to arithmetic mean so custom domain invariants hold *)
              let
                val meanVec = RealArray.vector acc
                fun bestI (i, bestOff, bestD) =
                  if i >= stop then bestOff
                  else
                    let
                      val off = Array.sub (perm, i) * d
                      val dd = rowDistEuclidean (meanVec, 0, xv, off, d)
                    in
                      if dd < bestD then bestI (i + 1, off, dd) else bestI (i + 1, bestOff, bestD)
                    end
                val bOff = bestI (start, Array.sub (perm, start) * d, Real.posInf)
              in
                RealVector.tabulate (d, fn j => RealVector.sub (xv, bOff + j))
              end
          | _ => RealArray.vector acc
        end

      fun computeRadius (center : RealVector.vector, start : int, stop : int) : real =
        let
          fun lp (i, mx) =
            if i >= stop then mx
            else
              let
                val off = Array.sub (perm, i) * d
                val dist = rowDistDense (treeMetric, center, 0, xv, off, d)
              in
                lp (i + 1, Real.max (mx, dist))
              end
        in
          lp (start, 0.0)
        end

      fun farthestFrom (pIdx : int, start : int, stop : int) : int * real =
        let
          val pOff = pIdx * d
          fun lp (i, bestIdx, bestD) =
            if i >= stop then (bestIdx, bestD)
            else
              let
                val cand = Array.sub (perm, i)
                val dist = rowDistDense (treeMetric, xv, pOff, xv, cand * d, d)
              in
                if dist > bestD then lp (i + 1, cand, dist) else lp (i + 1, bestIdx, bestD)
              end
        in
          lp (start, Array.sub (perm, start), ~1.0)
        end

      fun build (start : int, stop : int) : ball_node =
        let
          val center = computeCenter (start, stop)
          val radius = computeRadius (center, start, stop)
          val count = stop - start
        in
          if count <= leafSize orelse radius <= 0.0 then
            BallLeaf {start = start, stop = stop, center = center, radius = radius}
          else
            let
              val p0 = Array.sub (perm, start)
              val (p1, _) = farthestFrom (p0, start, stop)
              val (p2, p12Dist) = farthestFrom (p1, start, stop)
            in
              if p12Dist <= 0.0 then
                BallLeaf {start = start, stop = stop, center = center, radius = radius}
              else
                let
                  val mid = start + count div 2
                  val p1Off = p1 * d
                  val p2Off = p2 * d
                  (* Precompute projection keys for points in [start, stop) using shared buffer *)
                  fun fillKeys i =
                    if i >= stop then ()
                    else
                      let
                        val idx = Array.sub (perm, i)
                        val off = idx * d
                        val d1 = rowDistDense (treeMetric, xv, off, xv, p1Off, d)
                        val d2 = rowDistDense (treeMetric, xv, off, xv, p2Off, d)
                      in
                        RealArray.update (keys, idx, d1 - d2);
                        fillKeys (i + 1)
                      end
                  val () = fillKeys start
                  val () = nthElement (perm, fn idx => RealArray.sub (keys, idx), start, stop, mid)
                  val left = build (start, mid)
                  val right = build (mid, stop)
                in
                  BallSplit {center = center, radius = radius, left = left, right = right}
                end
            end
        end

      val root = build (0, nPts)
    in
      (Array.vector perm, root)
    end

  fun ballCenterRadius (node : ball_node) : RealVector.vector * real =
    case node of
      BallLeaf {center, radius, ...} => (center, radius)
    | BallSplit {center, radius, ...} => (center, radius)

  fun normalizeRowScaled (xv : RealVector.vector, off : int, d : int) : RealVector.vector option =
    let
      fun maxAbs (j, mx) =
        if j >= d then mx
        else maxAbs (j + 1, Real.max (mx, Real.abs (RealVector.sub (xv, off + j))))
      val mx = maxAbs (0, 0.0)
    in
      if Real.== (mx, 0.0) orelse not (Real.isFinite mx) then NONE
      else
        let
          fun sumSq (j, acc) =
            if j >= d then acc
            else
              let val r = RealVector.sub (xv, off + j) / mx
              in sumSq (j + 1, acc + r * r) end
          val s = Math.sqrt (sumSq (0, 0.0))
        in
          if s <= 0.0 orelse not (Real.isFinite s) then NONE
          else SOME (RealVector.tabulate (d, fn j => (RealVector.sub (xv, off + j) / mx) / s))
        end
    end

  fun normalizeNonZeroRows (xv : RealVector.vector, n : int, d : int)
      : RealVector.vector * int vector * int vector =
    let
      val nzIdxRev = ref ([] : int list)
      val zIdxRev = ref ([] : int list)
      val nzRowsRev = ref ([] : RealVector.vector list)
      fun scan r =
        if r >= n then ()
        else
          (case normalizeRowScaled (xv, r * d, d) of
             NONE => zIdxRev := r :: !zIdxRev
           | SOME unitRow =>
               (nzIdxRev := r :: !nzIdxRev;
                nzRowsRev := unitRow :: !nzRowsRev);
           scan (r + 1))
      val () = scan 0
      val nzIdx = Vector.fromList (List.rev (!nzIdxRev))
      val zIdx = Vector.fromList (List.rev (!zIdxRev))
      val nzRows = List.rev (!nzRowsRev)
      val m = Vector.length nzIdx
      val flat = RealArray.array (m * d, 0.0)
      fun copyRows ([], _) = ()
        | copyRows (row :: rest, r) =
            let
              val base = r * d
              fun cp j =
                if j >= d then ()
                else (RealArray.update (flat, base + j, RealVector.sub (row, j)); cp (j + 1))
            in
              cp 0;
              copyRows (rest, r + 1)
            end
      val () = copyRows (nzRows, 0)
    in
      (RealArray.vector flat, nzIdx, zIdx)
    end

  fun unitDotCosineDist (qv : RealVector.vector, qOff : int,
                         xv : RealVector.vector, xOff : int, d : int) : real =
    let
      fun lp (j, acc) =
        if j >= d then acc
        else lp (j + 1, acc + RealVector.sub (qv, qOff + j) * RealVector.sub (xv, xOff + j))
      val dist = 1.0 - lp (0, 0.0)
    in
      if not (Real.isFinite dist) then 1.0
      else if dist < 0.0 then 0.0
      else if dist > 2.0 then 2.0
      else dist
    end

  fun queryBallKnn (origMetric : prepared_metric, treeVec : RealVector.vector,
                    treeOrig : int vector, zeroOrig : int vector,
                    rootOpt : ball_node option,
                    qv : RealVector.vector, qOff : int, d : int, k : int,
                    outDist : RealArray.array, outIdx : Int64.int array, outOff : int) : unit =
    let
      val {push, worstDist, extractAsc} = makeTopKHeap k
    in
      case origMetric of
        PrepCosine =>
          (case normalizeRowScaled (qv, qOff, d) of
             NONE =>
               let
                 val nNz = Vector.length treeOrig
                 val nZ = Vector.length zeroOrig
                 val nTotal = nNz + nZ
                 fun lp i =
                   if i >= k orelse i >= nTotal then ()
                   else (push (1.0, i); lp (i + 1))
               in
                 lp 0;
                 extractAsc (outDist, outIdx, outOff)
               end
           | SOME qHat =>
               let
                 fun lbCos (node : ball_node) : real =
                   let
                     val (c, rad) = ballCenterRadius node
                     val dc = rowDistEuclidean (qHat, 0, c, 0, d)
                     val slack = 1.0e~12 * (dc + rad) + 1.0e~15
                     val lb2 = Real.max (0.0, dc - rad - slack)
                   in
                     Real.max (0.0, 0.5 * lb2 * lb2 - 1.0e~13)
                   end
                 fun visit (node : ball_node, lb : real) : unit =
                   if lb > worstDist () then ()
                   else
                     case node of
                       BallLeaf {start, stop, ...} =>
                         let
                           fun lp i =
                             if i >= stop then ()
                             else
                               let
                                 val orig = Vector.sub (treeOrig, i)
                                 val dist = unitDotCosineDist (qHat, 0, treeVec, i * d, d)
                               in
                                 push (dist, orig);
                                 lp (i + 1)
                               end
                         in
                           lp start
                         end
                     | BallSplit {left, right, ...} =>
                         let
                           val lbL = lbCos left
                           val lbR = lbCos right
                         in
                           if lbL <= lbR then
                             (visit (left, lbL); visit (right, lbR))
                           else
                             (visit (right, lbR); visit (left, lbL))
                         end
                 val () =
                   case rootOpt of
                     NONE => ()
                   | SOME root => visit (root, lbCos root)
                 val () =
                   if Vector.length zeroOrig > 0 andalso 1.0 <= worstDist () then
                     let
                       val nZ = Vector.length zeroOrig
                       fun lpZ i =
                         if i >= nZ then ()
                         else (push (1.0, Vector.sub (zeroOrig, i)); lpZ (i + 1))
                     in
                       lpZ 0
                     end
                   else
                     ()
               in
                 extractAsc (outDist, outIdx, outOff)
               end)
      | PrepSqEuclidean =>
          let
            fun lbEuc (node : ball_node) : real =
              let
                val (c, rad) = ballCenterRadius node
                val dc = rowDistEuclidean (qv, qOff, c, 0, d)
                val slack = 1.0e~12 * (dc + rad) + 1.0e~15
                val lb = Real.max (0.0, dc - rad - slack)
              in
                lb * lb
              end
            fun visit (node : ball_node, lb : real) : unit =
              if lb > worstDist () then ()
              else
                case node of
                  BallLeaf {start, stop, ...} =>
                    let
                      fun lp i =
                        if i >= stop then ()
                        else
                          let
                            val orig = Vector.sub (treeOrig, i)
                            val dist = rowDistDense (PrepSqEuclidean, qv, qOff, treeVec, i * d, d)
                          in
                            push (dist, orig);
                            lp (i + 1)
                          end
                    in
                      lp start
                    end
                | BallSplit {left, right, ...} =>
                    let
                      val lbL = lbEuc left
                      val lbR = lbEuc right
                    in
                      if lbL <= lbR then
                        (visit (left, lbL); visit (right, lbR))
                      else
                        (visit (right, lbR); visit (left, lbL))
                    end
          in
            (case rootOpt of NONE => () | SOME root => visit (root, lbEuc root));
            extractAsc (outDist, outIdx, outOff)
          end
      | _ =>
          let
            val treeMetric =
              case origMetric of
                PrepMahalanobis _ => PrepEuclidean
              | _ => origMetric
            fun lbNode (node : ball_node) : real =
              let
                val (c, rad) = ballCenterRadius node
                val dc = rowDistDense (treeMetric, qv, qOff, c, 0, d)
                val slack = 1.0e~12 * (dc + rad) + 1.0e~15
              in
                Real.max (0.0, dc - rad - slack)
              end
            fun visit (node : ball_node, lb : real) : unit =
              if lb > worstDist () then ()
              else
                case node of
                  BallLeaf {start, stop, ...} =>
                    let
                      fun lp i =
                        if i >= stop then ()
                        else
                          let
                            val orig = Vector.sub (treeOrig, i)
                            val dist = rowDistDense (treeMetric, qv, qOff, treeVec, i * d, d)
                          in
                            push (dist, orig);
                            lp (i + 1)
                          end
                    in
                      lp start
                    end
                | BallSplit {left, right, ...} =>
                    let
                      val lbL = lbNode left
                      val lbR = lbNode right
                    in
                      if lbL <= lbR then
                        (visit (left, lbL); visit (right, lbR))
                      else
                        (visit (right, lbR); visit (left, lbL))
                    end
          in
            (case rootOpt of NONE => () | SOME root => visit (root, lbNode root));
            extractAsc (outDist, outIdx, outOff)
          end
    end

  fun queryBallRadius (origMetric : prepared_metric, treeVec : RealVector.vector,
                       treeOrig : int vector, zeroOrig : int vector,
                       rootOpt : ball_node option,
                       qv : RealVector.vector, qOff : int, d : int, radius : real)
      : Tensor.f64 * Tensor.i64 =
    let
      val hits = ref ([] : (real * int) list)
    in
      case origMetric of
        PrepCosine =>
          (case normalizeRowScaled (qv, qOff, d) of
             NONE =>
               if radius < 1.0 then
                 (Tensor.zeros TensorDtype.f64 [0], Tensor.zeros TensorDtype.i64 [0])
               else
                 let
                   val nTotal = Vector.length treeOrig + Vector.length zeroOrig
                   fun lp (i, acc) =
                     if i >= nTotal then acc
                     else lp (i + 1, (1.0, i) :: acc)
                 in
                   sortRadiusHits (lp (0, []))
                 end
           | SOME qHat =>
               let
                 fun visit node =
                   let
                     val (c, rad) = ballCenterRadius node
                     val dc = rowDistEuclidean (qHat, 0, c, 0, d)
                     val slack = 1.0e~12 * (dc + rad) + 1.0e~15
                     val lb2 = Real.max (0.0, dc - rad - slack)
                     val lbCos = 0.5 * lb2 * lb2 - 1.0e~13
                   in
                     if lbCos > radius then ()
                     else
                       case node of
                         BallLeaf {start, stop, ...} =>
                           let
                             fun lp i =
                               if i >= stop then ()
                               else
                                 let
                                   val orig = Vector.sub (treeOrig, i)
                                   val dist = unitDotCosineDist (qHat, 0, treeVec, i * d, d)
                                 in
                                   if dist <= radius then hits := (dist, orig) :: !hits else ();
                                   lp (i + 1)
                                 end
                           in
                             lp start
                           end
                       | BallSplit {left, right, ...} => (visit left; visit right)
                   end
                 val () =
                   case rootOpt of NONE => () | SOME root => visit root
                 val () =
                   if radius >= 1.0 then
                     let
                       val nZ = Vector.length zeroOrig
                       fun lpZ i =
                         if i >= nZ then ()
                         else (hits := (1.0, Vector.sub (zeroOrig, i)) :: !hits; lpZ (i + 1))
                     in
                       lpZ 0
                     end
                   else ()
               in
                 sortRadiusHits (!hits)
               end)
      | PrepSqEuclidean =>
          let
            fun visit node =
              let
                val (c, rad) = ballCenterRadius node
                val dc = rowDistEuclidean (qv, qOff, c, 0, d)
                val slack = 1.0e~12 * (dc + rad) + 1.0e~15
                val lb = Real.max (0.0, dc - rad - slack)
              in
                if lb * lb > radius then ()
                else
                  case node of
                    BallLeaf {start, stop, ...} =>
                      let
                        fun lp i =
                          if i >= stop then ()
                          else
                            let
                              val orig = Vector.sub (treeOrig, i)
                              val dist = rowDistDense (PrepSqEuclidean, qv, qOff, treeVec, i * d, d)
                            in
                              if dist <= radius then hits := (dist, orig) :: !hits else ();
                              lp (i + 1)
                            end
                      in
                        lp start
                      end
                  | BallSplit {left, right, ...} => (visit left; visit right)
              end
          in
            (case rootOpt of NONE => () | SOME root => visit root);
            sortRadiusHits (!hits)
          end
      | _ =>
          let
            val treeMetric =
              case origMetric of
                PrepMahalanobis _ => PrepEuclidean
              | _ => origMetric
            fun visit node =
              let
                val (c, rad) = ballCenterRadius node
                val dc = rowDistDense (treeMetric, qv, qOff, c, 0, d)
                val slack = 1.0e~12 * (dc + rad) + 1.0e~15
              in
                if dc - rad - slack > radius then ()
                else
                  case node of
                    BallLeaf {start, stop, ...} =>
                      let
                        fun lp i =
                          if i >= stop then ()
                          else
                            let
                              val orig = Vector.sub (treeOrig, i)
                              val dist = rowDistDense (treeMetric, qv, qOff, treeVec, i * d, d)
                            in
                              if dist <= radius then hits := (dist, orig) :: !hits else ();
                              lp (i + 1)
                            end
                      in
                        lp start
                      end
                  | BallSplit {left, right, ...} => (visit left; visit right)
              end
          in
            (case rootOpt of NONE => () | SOME root => visit root);
            sortRadiusHits (!hits)
          end
    end

  (* ---- Sparse Row Distance Helpers ---- *)

  fun sparseRowNormsSq (a : SparseMat.f64) : RealVector.vector =
    let
      val nr = SparseMat.rows a
      val rp = SparseMat.rowPtr a
      val vs = SparseMat.valuesReal a
    in
      RealVector.tabulate (nr, fn r =>
        let
          val s = Vector.sub (rp, r)
          val e = Vector.sub (rp, r + 1)
          fun lp (k, acc) =
            if k >= e then acc
            else
              let val v = RealVector.sub (vs, k)
              in lp (k + 1, acc + v * v) end
        in
          lp (s, 0.0)
        end)
    end

  fun sparseToDenseRow (a : SparseMat.f64, r : int, d : int) : RealVector.vector =
    let
      val rp = SparseMat.rowPtr a
      val ci = SparseMat.colIdx a
      val vs = SparseMat.valuesReal a
      val arr = RealArray.array (d, 0.0)
      val s = Vector.sub (rp, r)
      val e = Vector.sub (rp, r + 1)
      fun lp k =
        if k >= e then ()
        else
          (RealArray.update (arr, Vector.sub (ci, k), RealVector.sub (vs, k));
           lp (k + 1))
    in
      lp s;
      RealArray.vector arr
    end

  fun rowDistSparseSparse (m : prepared_metric,
                           a : SparseMat.f64, rA : int, normSqA : real,
                           b : SparseMat.f64, rB : int, normSqB : real,
                           d : int) : real =
    let
      val rpA = SparseMat.rowPtr a
      val ciA = SparseMat.colIdx a
      val vsA = SparseMat.valuesReal a
      val sA = Vector.sub (rpA, rA)
      val eA = Vector.sub (rpA, rA + 1)

      val rpB = SparseMat.rowPtr b
      val ciB = SparseMat.colIdx b
      val vsB = SparseMat.valuesReal b
      val sB = Vector.sub (rpB, rB)
      val eB = Vector.sub (rpB, rB + 1)
    in
      case m of
        PrepSqEuclidean =>
          let
            fun mergeDot (p, q, acc) =
              if p >= eA orelse q >= eB then acc
              else
                let
                  val ca = Vector.sub (ciA, p)
                  val cb = Vector.sub (ciB, q)
                in
                  if ca = cb then
                    mergeDot (p + 1, q + 1, acc + RealVector.sub (vsA, p) * RealVector.sub (vsB, q))
                  else if ca < cb then mergeDot (p + 1, q, acc)
                  else mergeDot (p, q + 1, acc)
                end
            val dot = mergeDot (sA, sB, 0.0)
            val raw = normSqA + normSqB - 2.0 * dot
          in
            if not (Real.isFinite raw) orelse raw < 1.0e~8 * (normSqA + normSqB) then
              let
                fun mergeSq (p, q, acc) =
                  if p >= eA andalso q >= eB then acc
                  else if p >= eA then
                    let val v = RealVector.sub (vsB, q)
                    in mergeSq (p, q + 1, acc + v * v) end
                  else if q >= eB then
                    let val v = RealVector.sub (vsA, p)
                    in mergeSq (p + 1, q, acc + v * v) end
                  else
                    let
                      val ca = Vector.sub (ciA, p)
                      val cb = Vector.sub (ciB, q)
                    in
                      if ca = cb then
                        let val diff = RealVector.sub (vsA, p) - RealVector.sub (vsB, q)
                        in mergeSq (p + 1, q + 1, acc + diff * diff) end
                      else if ca < cb then
                        let val v = RealVector.sub (vsA, p)
                        in mergeSq (p + 1, q, acc + v * v) end
                      else
                        let val v = RealVector.sub (vsB, q)
                        in mergeSq (p, q + 1, acc + v * v) end
                    end
              in
                mergeSq (sA, sB, 0.0)
              end
            else if raw < 0.0 then 0.0
            else raw
          end
      | PrepEuclidean =>
          let
            val d2 = rowDistSparseSparse (PrepSqEuclidean, a, rA, normSqA, b, rB, normSqB, d)
          in
            if Real.isFinite d2 andalso d2 > 1.0e~280 then Math.sqrt d2
            else
              let
                val mx = rowDistSparseSparse (PrepChebyshev, a, rA, normSqA, b, rB, normSqB, d)
              in
                if Real.== (mx, 0.0) then 0.0
                else if not (Real.isFinite mx) then Real.posInf
                else
                  let
                    fun mergeScaled (p, q, acc) =
                      if p >= eA andalso q >= eB then acc
                      else if p >= eA then
                        let val r = RealVector.sub (vsB, q) / mx
                        in mergeScaled (p, q + 1, acc + r * r) end
                      else if q >= eB then
                        let val r = RealVector.sub (vsA, p) / mx
                        in mergeScaled (p + 1, q, acc + r * r) end
                      else
                        let
                          val ca = Vector.sub (ciA, p)
                          val cb = Vector.sub (ciB, q)
                        in
                          if ca = cb then
                            let val r = (RealVector.sub (vsA, p) - RealVector.sub (vsB, q)) / mx
                            in mergeScaled (p + 1, q + 1, acc + r * r) end
                          else if ca < cb then
                            let val r = RealVector.sub (vsA, p) / mx
                            in mergeScaled (p + 1, q, acc + r * r) end
                          else
                            let val r = RealVector.sub (vsB, q) / mx
                            in mergeScaled (p, q + 1, acc + r * r) end
                        end
                  in
                    mx * Math.sqrt (mergeScaled (sA, sB, 0.0))
                  end
              end
          end
      | PrepManhattan =>
          let
            fun merge (p, q, acc) =
              if p >= eA andalso q >= eB then acc
              else if p >= eA then
                merge (p, q + 1, acc + Real.abs (RealVector.sub (vsB, q)))
              else if q >= eB then
                merge (p + 1, q, acc + Real.abs (RealVector.sub (vsA, p)))
              else
                let
                  val ca = Vector.sub (ciA, p)
                  val cb = Vector.sub (ciB, q)
                in
                  if ca = cb then
                    merge (p + 1, q + 1, acc + Real.abs (RealVector.sub (vsA, p) - RealVector.sub (vsB, q)))
                  else if ca < cb then
                    merge (p + 1, q, acc + Real.abs (RealVector.sub (vsA, p)))
                  else
                    merge (p, q + 1, acc + Real.abs (RealVector.sub (vsB, q)))
                end
          in
            merge (sA, sB, 0.0)
          end
      | PrepChebyshev =>
          let
            fun merge (p, q, mx) =
              if p >= eA andalso q >= eB then mx
              else if p >= eA then
                merge (p, q + 1, Real.max (mx, Real.abs (RealVector.sub (vsB, q))))
              else if q >= eB then
                merge (p + 1, q, Real.max (mx, Real.abs (RealVector.sub (vsA, p))))
              else
                let
                  val ca = Vector.sub (ciA, p)
                  val cb = Vector.sub (ciB, q)
                in
                  if ca = cb then
                    merge (p + 1, q + 1, Real.max (mx, Real.abs (RealVector.sub (vsA, p) - RealVector.sub (vsB, q))))
                  else if ca < cb then
                    merge (p + 1, q, Real.max (mx, Real.abs (RealVector.sub (vsA, p))))
                  else
                    merge (p, q + 1, Real.max (mx, Real.abs (RealVector.sub (vsB, q))))
                end
          in
            merge (sA, sB, 0.0)
          end
      | PrepMinkowski pw =>
          let
            val mx = rowDistSparseSparse (PrepChebyshev, a, rA, normSqA, b, rB, normSqB, d)
          in
            if Real.== (mx, 0.0) then 0.0
            else if not (Real.isFinite mx) then Real.posInf
            else
              let
                fun merge (p, q, acc) =
                  if p >= eA andalso q >= eB then acc
                  else if p >= eA then
                    let val ad = Real.abs (RealVector.sub (vsB, q))
                    in merge (p, q + 1, if Real.== (ad, 0.0) then acc else acc + Math.pow (ad / mx, pw)) end
                  else if q >= eB then
                    let val ad = Real.abs (RealVector.sub (vsA, p))
                    in merge (p + 1, q, if Real.== (ad, 0.0) then acc else acc + Math.pow (ad / mx, pw)) end
                  else
                    let
                      val ca = Vector.sub (ciA, p)
                      val cb = Vector.sub (ciB, q)
                    in
                      if ca = cb then
                        let val ad = Real.abs (RealVector.sub (vsA, p) - RealVector.sub (vsB, q))
                        in merge (p + 1, q + 1, if Real.== (ad, 0.0) then acc else acc + Math.pow (ad / mx, pw)) end
                      else if ca < cb then
                        let val ad = Real.abs (RealVector.sub (vsA, p))
                        in merge (p + 1, q, if Real.== (ad, 0.0) then acc else acc + Math.pow (ad / mx, pw)) end
                      else
                        let val ad = Real.abs (RealVector.sub (vsB, q))
                        in merge (p, q + 1, if Real.== (ad, 0.0) then acc else acc + Math.pow (ad / mx, pw)) end
                    end
              in
                mx * Math.pow (merge (sA, sB, 0.0), 1.0 / pw)
              end
          end
      | PrepCosine =>
          if Real.isFinite normSqA andalso Real.isFinite normSqB
             andalso normSqA > 1.0e~280 andalso normSqB > 1.0e~280 then
            let
              fun mergeDot (p, q, acc) =
                if p >= eA orelse q >= eB then acc
                else
                  let
                    val ca = Vector.sub (ciA, p)
                    val cb = Vector.sub (ciB, q)
                  in
                    if ca = cb then
                      mergeDot (p + 1, q + 1, acc + RealVector.sub (vsA, p) * RealVector.sub (vsB, q))
                    else if ca < cb then mergeDot (p + 1, q, acc)
                    else mergeDot (p, q + 1, acc)
                  end
              val dot = mergeDot (sA, sB, 0.0)
              val denom = Math.sqrt normSqA * Math.sqrt normSqB
            in
              if denom <= 0.0 orelse not (Real.isFinite denom) then 1.0
              else
                let val dist = 1.0 - dot / denom
                in
                  if not (Real.isFinite dist) then 1.0
                  else if dist < 0.0 then 0.0
                  else if dist > 2.0 then 2.0
                  else dist
                end
            end
          else
            let
              fun maxSp (vs, s0, e0, mx) =
                if s0 >= e0 then mx
                else maxSp (vs, s0 + 1, e0, Real.max (mx, Real.abs (RealVector.sub (vs, s0))))
              val mxA = maxSp (vsA, sA, eA, 0.0)
              val mxB = maxSp (vsB, sB, eB, 0.0)
            in
              if Real.== (mxA, 0.0) orelse Real.== (mxB, 0.0)
                 orelse not (Real.isFinite mxA) orelse not (Real.isFinite mxB) then 1.0
              else
                let
                  fun normScaled (vs, s0, e0, mx, acc) =
                    if s0 >= e0 then Math.sqrt acc
                    else let val r = RealVector.sub (vs, s0) / mx in normScaled (vs, s0 + 1, e0, mx, acc + r * r) end
                  val nA = normScaled (vsA, sA, eA, mxA, 0.0)
                  val nB = normScaled (vsB, sB, eB, mxB, 0.0)
                  fun mergeDot (p, q, acc) =
                    if p >= eA orelse q >= eB then acc
                    else
                      let
                        val ca = Vector.sub (ciA, p)
                        val cb = Vector.sub (ciB, q)
                      in
                        if ca = cb then
                          mergeDot (p + 1, q + 1, acc + (RealVector.sub (vsA, p) / mxA) * (RealVector.sub (vsB, q) / mxB))
                        else if ca < cb then mergeDot (p + 1, q, acc)
                        else mergeDot (p, q + 1, acc)
                      end
                  val denom = nA * nB
                in
                  if denom <= 0.0 orelse not (Real.isFinite denom) then 1.0
                  else
                    let val dist = 1.0 - mergeDot (sA, sB, 0.0) / denom
                    in
                      if not (Real.isFinite dist) then 1.0
                      else if dist < 0.0 then 0.0
                      else if dist > 2.0 then 2.0
                      else dist
                    end
                end
            end
      | _ =>
          let
            val da = sparseToDenseRow (a, rA, d)
            val db = sparseToDenseRow (b, rB, d)
          in
            rowDistDense (m, da, 0, db, 0, d)
          end
    end

  fun rowDistSparseDense (m : prepared_metric,
                          a : SparseMat.f64, rA : int, normSqA : real,
                          denseVec : RealVector.vector, dOff : int, normSqD : real,
                          d : int) : real =
    let
      val rp = SparseMat.rowPtr a
      val ci = SparseMat.colIdx a
      val vs = SparseMat.valuesReal a
      val s = Vector.sub (rp, rA)
      val e = Vector.sub (rp, rA + 1)
    in
      case m of
        PrepSqEuclidean =>
          let
            fun dotLoop (p, acc) =
              if p >= e then acc
              else
                dotLoop (p + 1, acc + RealVector.sub (vs, p) * RealVector.sub (denseVec, dOff + Vector.sub (ci, p)))
            val dot = dotLoop (s, 0.0)
            val raw = normSqA + normSqD - 2.0 * dot
          in
            if not (Real.isFinite raw) orelse raw < 1.0e~8 * (normSqA + normSqD) then
              let
                fun scan (j, p, acc) =
                  if j >= d then acc
                  else
                    let
                      val dv = RealVector.sub (denseVec, dOff + j)
                    in
                      if p < e andalso Vector.sub (ci, p) = j then
                        let val diff = RealVector.sub (vs, p) - dv
                        in scan (j + 1, p + 1, acc + diff * diff) end
                      else
                        scan (j + 1, p, acc + dv * dv)
                    end
              in
                scan (0, s, 0.0)
              end
            else if raw < 0.0 then 0.0
            else raw
          end
      | PrepEuclidean =>
          let
            val d2 = rowDistSparseDense (PrepSqEuclidean, a, rA, normSqA, denseVec, dOff, normSqD, d)
          in
            if Real.isFinite d2 andalso d2 > 1.0e~280 then Math.sqrt d2
            else
              let
                val mx = rowDistSparseDense (PrepChebyshev, a, rA, normSqA, denseVec, dOff, normSqD, d)
              in
                if Real.== (mx, 0.0) then 0.0
                else if not (Real.isFinite mx) then Real.posInf
                else
                  let
                    fun scanScaled (j, p, acc) =
                      if j >= d then acc
                      else
                        let val dv = RealVector.sub (denseVec, dOff + j)
                        in
                          if p < e andalso Vector.sub (ci, p) = j then
                            let val r = (RealVector.sub (vs, p) - dv) / mx
                            in scanScaled (j + 1, p + 1, acc + r * r) end
                          else
                            let val r = dv / mx
                            in scanScaled (j + 1, p, acc + r * r) end
                        end
                  in
                    mx * Math.sqrt (scanScaled (0, s, 0.0))
                  end
              end
          end
      | PrepCosine =>
          if Real.isFinite normSqA andalso Real.isFinite normSqD
             andalso normSqA > 1.0e~280 andalso normSqD > 1.0e~280 then
            let
              fun dotLoop (p, acc) =
                if p >= e then acc
                else
                  dotLoop (p + 1, acc + RealVector.sub (vs, p) * RealVector.sub (denseVec, dOff + Vector.sub (ci, p)))
              val dot = dotLoop (s, 0.0)
              val denom = Math.sqrt normSqA * Math.sqrt normSqD
            in
              if denom <= 0.0 orelse not (Real.isFinite denom) then 1.0
              else
                let val dist = 1.0 - dot / denom
                in
                  if not (Real.isFinite dist) then 1.0
                  else if dist < 0.0 then 0.0
                  else if dist > 2.0 then 2.0
                  else dist
                end
            end
          else
            let
              fun maxSp (p, mx) =
                if p >= e then mx
                else maxSp (p + 1, Real.max (mx, Real.abs (RealVector.sub (vs, p))))
              fun maxDen (j, mx) =
                if j >= d then mx
                else maxDen (j + 1, Real.max (mx, Real.abs (RealVector.sub (denseVec, dOff + j))))
              val mxA = maxSp (s, 0.0)
              val mxD = maxDen (0, 0.0)
            in
              if Real.== (mxA, 0.0) orelse Real.== (mxD, 0.0)
                 orelse not (Real.isFinite mxA) orelse not (Real.isFinite mxD) then 1.0
              else
                let
                  fun normSp (p, acc) =
                    if p >= e then Math.sqrt acc
                    else let val r = RealVector.sub (vs, p) / mxA in normSp (p + 1, acc + r * r) end
                  fun normDen (j, acc) =
                    if j >= d then Math.sqrt acc
                    else let val r = RealVector.sub (denseVec, dOff + j) / mxD in normDen (j + 1, acc + r * r) end
                  fun dotLoop (p, acc) =
                    if p >= e then acc
                    else
                      dotLoop (p + 1, acc + (RealVector.sub (vs, p) / mxA) * (RealVector.sub (denseVec, dOff + Vector.sub (ci, p)) / mxD))
                  val denom = normSp (s, 0.0) * normDen (0, 0.0)
                in
                  if denom <= 0.0 orelse not (Real.isFinite denom) then 1.0
                  else
                    let val dist = 1.0 - dotLoop (s, 0.0) / denom
                    in
                      if not (Real.isFinite dist) then 1.0
                      else if dist < 0.0 then 0.0
                      else if dist > 2.0 then 2.0
                      else dist
                    end
                end
            end
      | PrepManhattan =>
          let
            fun scan (j, p, acc) =
              if j >= d then acc
              else
                let val dv = RealVector.sub (denseVec, dOff + j)
                in
                  if p < e andalso Vector.sub (ci, p) = j then
                    scan (j + 1, p + 1, acc + Real.abs (RealVector.sub (vs, p) - dv))
                  else
                    scan (j + 1, p, acc + Real.abs dv)
                end
          in
            scan (0, s, 0.0)
          end
      | PrepChebyshev =>
          let
            fun scan (j, p, mx) =
              if j >= d then mx
              else
                let val dv = RealVector.sub (denseVec, dOff + j)
                in
                  if p < e andalso Vector.sub (ci, p) = j then
                    scan (j + 1, p + 1, Real.max (mx, Real.abs (RealVector.sub (vs, p) - dv)))
                  else
                    scan (j + 1, p, Real.max (mx, Real.abs dv))
                end
          in
            scan (0, s, 0.0)
          end
      | PrepMinkowski pw =>
          let
            val mx = rowDistSparseDense (PrepChebyshev, a, rA, normSqA, denseVec, dOff, normSqD, d)
          in
            if Real.== (mx, 0.0) then 0.0
            else if not (Real.isFinite mx) then Real.posInf
            else
              let
                fun scan (j, p, acc) =
                  if j >= d then acc
                  else
                    let
                      val dv = RealVector.sub (denseVec, dOff + j)
                      val (ad, pNext) =
                        if p < e andalso Vector.sub (ci, p) = j then
                          (Real.abs (RealVector.sub (vs, p) - dv), p + 1)
                        else
                          (Real.abs dv, p)
                    in
                      scan (j + 1, pNext, if Real.== (ad, 0.0) then acc else acc + Math.pow (ad / mx, pw))
                    end
              in
                mx * Math.pow (scan (0, s, 0.0), 1.0 / pw)
              end
          end
      | _ =>
          let val da = sparseToDenseRow (a, rA, d)
          in rowDistDense (m, da, 0, denseVec, dOff, d) end
    end

  fun denseRowNormsSq (rv : RealVector.vector, m : int, d : int) : RealVector.vector =
    RealVector.tabulate (m, fn i =>
      let
        val off = i * d
        fun lp (j, acc) =
          if j >= d then acc
          else
            let val v = RealVector.sub (rv, off + j)
            in lp (j + 1, acc + v * v) end
      in
        lp (0, 0.0)
      end)

  (* ---- Index Fitting & Querying ---- *)

  fun fitIndex ({algo, metric, leafSize} : index_config) (design : MlMatrix.design) : index =
    let
      val () = validateLeafSize leafSize
    in
      case design of
        MlMatrix.Sparse a =>
          let
            val (n, d) = MlMatrix.validateSparse a
            val prep = prepareMetric (metric, d)
            val () =
              case algo of
                AutoAlgo => ()
              | Brute => ()
              | KdTree =>
                  MlError.fail (MlError.UnsupportedOperation,
                    "KdTree does not support sparse CSR matrices; use Brute or AutoAlgo")
              | BallTree =>
                  MlError.fail (MlError.UnsupportedOperation,
                    "BallTree does not support sparse CSR matrices; use Brute or AutoAlgo")
            val csr = SparseMat.toCsr a
          in
            {
              metric = prep,
              origMetric = metric,
              nSamples = n,
              nFeatures = d,
              backend = IdxSparseBrute {
                mat = csr,
                rowNormsSq = sparseRowNormsSq csr,
                n = n,
                d = d
              }
            }
          end
      | MlMatrix.Dense x =>
          let
            val (n, d) = MlMatrix.validateDense2d {allowNaN = false} x
            val xc = Tensor.contiguous x
            val prep = prepareMetric (metric, d)
            val chosen =
              case algo of
                Brute => Brute
              | KdTree =>
                  if isMinkowskiGe1 prep then KdTree
                  else
                    MlError.fail (MlError.InvalidConfig,
                      "KdTree only supports Euclidean, SqEuclidean, Manhattan, Chebyshev, or Minkowski (p >= 1.0)")
              | BallTree =>
                  if supportsBallTree prep then BallTree
                  else
                    MlError.fail (MlError.InvalidConfig,
                      "BallTree requires Minkowski p >= 1.0")
              | AutoAlgo =>
                  if (case prep of PrepCustom _ => true | PrepMinkowski p => p < 1.0 | _ => false) then
                    Brute
                  else if n <= leafSize orelse d > 15 then
                    Brute
                  else if isMinkowskiGe1 prep then
                    KdTree
                  else
                    BallTree
            val backend =
              case chosen of
                Brute =>
                  let
                    val effX =
                      case prep of
                        PrepMahalanobis (_, uT) => Tensor.contiguous (Blas.matmul (xc, uT))
                      | _ => xc
                  in
                    IdxDenseBrute {rawX = xc, effX = effX, n = n, d = d}
                  end
              | KdTree =>
                  let
                    val rv = Tensor.toRealVector xc
                    val (perm, root) = buildKdTree (rv, n, d, leafSize)
                  in
                    IdxDenseKd {rawX = xc, rawVec = rv, n = n, d = d, perm = perm, root = root}
                  end
              | BallTree =>
                  let
                    val rv = Tensor.toRealVector xc
                  in
                    case prep of
                      PrepCosine =>
                        let
                          val (nzVec, nzOrig, zOrig) = normalizeNonZeroRows (rv, n, d)
                          val nNz = Vector.length nzOrig
                        in
                          if nNz = 0 then
                            IdxDenseBall {
                              rawX = xc,
                              treeVec = nzVec,
                              treeOrig = nzOrig,
                              zeroOrig = zOrig,
                              n = n,
                              d = d,
                              root = NONE
                            }
                          else
                            let
                              val (perm, root) = buildBallTree (PrepEuclidean, nzVec, nNz, d, leafSize)
                              val reordered = RealArray.array (nNz * d, 0.0)
                              val origMapped = Vector.tabulate (nNz, fn i => Vector.sub (nzOrig, Vector.sub (perm, i)))
                              fun cpRow i =
                                if i >= nNz then ()
                                else
                                  let
                                    val src = Vector.sub (perm, i) * d
                                    val dst = i * d
                                    fun cpJ j =
                                      if j >= d then ()
                                      else
                                        (RealArray.update (reordered, dst + j, RealVector.sub (nzVec, src + j));
                                         cpJ (j + 1))
                                  in
                                    cpJ 0;
                                    cpRow (i + 1)
                                  end
                              val () = cpRow 0
                            in
                              IdxDenseBall {
                                rawX = xc,
                                treeVec = RealArray.vector reordered,
                                treeOrig = origMapped,
                                zeroOrig = zOrig,
                                n = n,
                                d = d,
                                root = SOME root
                              }
                            end
                        end
                    | PrepMahalanobis (_, uT) =>
                        let
                          val eff = Tensor.contiguous (Blas.matmul (xc, uT))
                          val ev = Tensor.toRealVector eff
                          val (perm, root) = buildBallTree (PrepEuclidean, ev, n, d, leafSize)
                          val reordered = RealArray.array (n * d, 0.0)
                          fun cpRow i =
                            if i >= n then ()
                            else
                              let
                                val src = Vector.sub (perm, i) * d
                                val dst = i * d
                                fun cpJ j =
                                  if j >= d then ()
                                  else
                                    (RealArray.update (reordered, dst + j, RealVector.sub (ev, src + j));
                                     cpJ (j + 1))
                              in
                                cpJ 0;
                                cpRow (i + 1)
                              end
                          val () = cpRow 0
                        in
                          IdxDenseBall {
                            rawX = xc,
                            treeVec = RealArray.vector reordered,
                            treeOrig = perm,
                            zeroOrig = Vector.fromList [],
                            n = n,
                            d = d,
                            root = SOME root
                          }
                        end
                    | _ =>
                        let
                          val treeMetric =
                            case prep of
                              PrepSqEuclidean => PrepEuclidean
                            | _ => prep
                          val (perm, root) = buildBallTree (treeMetric, rv, n, d, leafSize)
                          val reordered = RealArray.array (n * d, 0.0)
                          fun cpRow i =
                            if i >= n then ()
                            else
                              let
                                val src = Vector.sub (perm, i) * d
                                val dst = i * d
                                fun cpJ j =
                                  if j >= d then ()
                                  else
                                    (RealArray.update (reordered, dst + j, RealVector.sub (rv, src + j));
                                     cpJ (j + 1))
                              in
                                cpJ 0;
                                cpRow (i + 1)
                              end
                          val () = cpRow 0
                        in
                          IdxDenseBall {
                            rawX = xc,
                            treeVec = RealArray.vector reordered,
                            treeOrig = perm,
                            zeroOrig = Vector.fromList [],
                            n = n,
                            d = d,
                            root = SOME root
                          }
                        end
                  end
              | AutoAlgo =>
                  MlError.fail (MlError.InvalidConfig, "unexpected AutoAlgo")
          in
            {
              metric = prep,
              origMetric = metric,
              nSamples = n,
              nFeatures = d,
              backend = backend
            }
          end
    end

  fun validateQueryDesign (idx : index, design : MlMatrix.design) : int =
    let
      val d = #nFeatures idx
    in
      case design of
        MlMatrix.Dense x =>
          let val (m, dx) = MlMatrix.validateDense2d {allowNaN = false} x
          in
            if dx <> d then
              MlError.fail (MlError.ShapeMismatch,
                "query feature count " ^ Int.toString dx ^
                " does not match fitted feature count " ^ Int.toString d)
            else m
          end
      | MlMatrix.Sparse a =>
          let val (m, dx) = MlMatrix.validateSparse a
          in
            if dx <> d then
              MlError.fail (MlError.ShapeMismatch,
                "query feature count " ^ Int.toString dx ^
                " does not match fitted feature count " ^ Int.toString d)
            else m
          end
    end

  fun transformDenseQuery (metric : prepared_metric, q : Tensor.f64) : RealVector.vector =
    case metric of
      PrepMahalanobis (_, uT) => Tensor.toRealVector (Tensor.contiguous (Blas.matmul (q, uT)))
    | _ => Tensor.toRealVector (Tensor.contiguous q)

  fun bruteBatchDenseKnn (metric : prepared_metric, q : Tensor.f64, effTrain : Tensor.f64,
                          nTrain : int, d : int, k : int,
                          outDist : RealArray.array, outIdx : Int64.int array) : unit =
    let
      val qC = Tensor.contiguous q
      val m = Tensor.dim (qC, 0)
      val qEff =
        case metric of
          PrepMahalanobis (_, uT) => Tensor.contiguous (Blas.matmul (qC, uT))
        | _ => qC
    in
      case toTensorMetric metric of
        SOME tMetric =>
          let
            val batchRows = Int.max (1, 262144 div Int.max (1, nTrain))
            fun runBatch startRow =
              if startRow >= m then ()
              else
                let
                  val stopRow = Int.min (m, startRow + batchRows)
                  val qSlice = Tensor.slice (qEff, [
                    Tensor.Range {start = SOME startRow, stop = SOME stopRow, step = NONE},
                    Tensor.All
                  ])
                  val distMat = Tensor.cdist tMetric (qSlice, effTrain)
                  val dv = Tensor.toRealVector distMat
                  val bLen = stopRow - startRow
                  fun doRow r =
                    if r >= bLen then ()
                    else
                      let
                        val {push, extractAsc, ...} = makeTopKHeap k
                        val rowBase = r * nTrain
                        fun scanJ j =
                          if j >= nTrain then ()
                          else (push (RealVector.sub (dv, rowBase + j), j); scanJ (j + 1))
                      in
                        scanJ 0;
                        extractAsc (outDist, outIdx, (startRow + r) * k);
                        doRow (r + 1)
                      end
                in
                  doRow 0;
                  runBatch stopRow
                end
          in
            runBatch 0
          end
      | NONE =>
          let
            val qv = Tensor.toRealVector qEff
            val tv = Tensor.toRealVector effTrain
            fun doRow r =
              if r >= m then ()
              else
                let
                  val {push, extractAsc, ...} = makeTopKHeap k
                  val qOff = r * d
                  fun scanJ j =
                    if j >= nTrain then ()
                    else
                      (push (rowDistDense (metric, qv, qOff, tv, j * d, d), j);
                       scanJ (j + 1))
                in
                  scanJ 0;
                  extractAsc (outDist, outIdx, r * k);
                  doRow (r + 1)
                end
          in
            doRow 0
          end
    end

  fun kneighbors (idx : index) ({x, nNeighbors} : {x : MlMatrix.design, nNeighbors : int})
      : {distances : Tensor.f64, indices : Tensor.i64} =
    let
      val m = validateQueryDesign (idx, x)
      val nTrain = #nSamples idx
      val d = #nFeatures idx
      val () =
        if nNeighbors < 1 then
          MlError.fail (MlError.InvalidConfig, "nNeighbors must be >= 1")
        else if nNeighbors > nTrain then
          MlError.fail (MlError.InvalidInput,
            "nNeighbors (" ^ Int.toString nNeighbors ^
            ") exceeds training sample count (" ^ Int.toString nTrain ^ ")")
        else if IntInf.> (IntInf.* (IntInf.* (IntInf.fromInt m, IntInf.fromInt nNeighbors), IntInf.fromInt 16),
                          #maxBytes MlError.defaultLimits) then
          MlError.fail (MlError.LimitExceeded,
            "kneighbors output size [" ^ Int.toString m ^ ", " ^ Int.toString nNeighbors ^ "] exceeds maxBytes")
        else ()
      val outDist = RealArray.array (m * nNeighbors, 0.0)
      val outIdx = Array.array (m * nNeighbors, Int64.fromInt 0)
      val metric = #metric idx
      val () =
        case (#backend idx, x) of
          (IdxDenseBrute {effX, ...}, MlMatrix.Dense q) =>
            bruteBatchDenseKnn (metric, q, effX, nTrain, d, nNeighbors, outDist, outIdx)
        | (IdxDenseBrute {rawX, ...}, MlMatrix.Sparse qSp0) =>
            let
              val qSp = SparseMat.toCsr qSp0
              val tv = Tensor.toRealVector rawX
              val qNorms = sparseRowNormsSq qSp
              val tNorms = denseRowNormsSq (tv, nTrain, d)
              fun doRow r =
                if r >= m then ()
                else
                  let
                    val {push, extractAsc, ...} = makeTopKHeap nNeighbors
                    val qN = RealVector.sub (qNorms, r)
                    fun scanJ j =
                      if j >= nTrain then ()
                      else
                        let
                          val dist = rowDistSparseDense (metric, qSp, r, qN, tv, j * d,
                                       RealVector.sub (tNorms, j), d)
                        in
                          push (dist, j);
                          scanJ (j + 1)
                        end
                  in
                    scanJ 0;
                    extractAsc (outDist, outIdx, r * nNeighbors);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
        | (IdxDenseKd {rawVec, perm, root, ...}, _) =>
            let
              val qDense = MlMatrix.toDense x
              val qv = Tensor.toRealVector qDense
              fun doRow r =
                if r >= m then ()
                else
                  (queryKdKnn (metric, rawVec, perm, root, qv, r * d, d, nNeighbors,
                     outDist, outIdx, r * nNeighbors);
                   doRow (r + 1))
            in
              doRow 0
            end
        | (IdxDenseBall {treeVec, treeOrig, zeroOrig, root, ...}, _) =>
            let
              val qDense = MlMatrix.toDense x
              val qv = transformDenseQuery (metric, qDense)
              fun doRow r =
                if r >= m then ()
                else
                  (queryBallKnn (metric, treeVec, treeOrig, zeroOrig, root, qv, r * d, d,
                     nNeighbors, outDist, outIdx, r * nNeighbors);
                   doRow (r + 1))
            in
              doRow 0
            end
        | (IdxSparseBrute {mat, rowNormsSq, ...}, MlMatrix.Sparse qSp0) =>
            let
              val qSp = SparseMat.toCsr qSp0
              val qNorms = sparseRowNormsSq qSp
              fun doRow r =
                if r >= m then ()
                else
                  let
                    val {push, extractAsc, ...} = makeTopKHeap nNeighbors
                    val qN = RealVector.sub (qNorms, r)
                    fun scanJ j =
                      if j >= nTrain then ()
                      else
                        let
                          val dist = rowDistSparseSparse (metric, qSp, r, qN, mat, j,
                                       RealVector.sub (rowNormsSq, j), d)
                        in
                          push (dist, j);
                          scanJ (j + 1)
                        end
                  in
                    scanJ 0;
                    extractAsc (outDist, outIdx, r * nNeighbors);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
        | (IdxSparseBrute {mat, rowNormsSq, ...}, MlMatrix.Dense q) =>
            let
              val qv = Tensor.toRealVector (Tensor.contiguous q)
              val qNorms = denseRowNormsSq (qv, m, d)
              fun doRow r =
                if r >= m then ()
                else
                  let
                    val {push, extractAsc, ...} = makeTopKHeap nNeighbors
                    val qOff = r * d
                    val qN = RealVector.sub (qNorms, r)
                    fun scanJ j =
                      if j >= nTrain then ()
                      else
                        let
                          val dist = rowDistSparseDense (metric, mat, j,
                                       RealVector.sub (rowNormsSq, j), qv, qOff, qN, d)
                        in
                          push (dist, j);
                          scanJ (j + 1)
                        end
                  in
                    scanJ 0;
                    extractAsc (outDist, outIdx, r * nNeighbors);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
    in
      {
        distances = Tensor.fromRealVector ([m, nNeighbors], RealArray.vector outDist),
        indices = Tensor.fromVector TensorDtype.i64 ([m, nNeighbors], Array.vector outIdx)
      }
    end

  fun radiusNeighbors (idx : index) ({x, radius} : {x : MlMatrix.design, radius : real})
      : {distances : Tensor.f64 vector, indices : Tensor.i64 vector} =
    let
      val () =
        if not (Real.isFinite radius) orelse radius < 0.0 then
          MlError.fail (MlError.InvalidConfig, "radius must be finite and >= 0")
        else ()
      val m = validateQueryDesign (idx, x)
      val nTrain = #nSamples idx
      val d = #nFeatures idx
      val metric = #metric idx
      val distArr = Array.array (m, Tensor.zeros TensorDtype.f64 [0])
      val idxArr = Array.array (m, Tensor.zeros TensorDtype.i64 [0])
      val () =
        case (#backend idx, x) of
          (IdxDenseBrute {effX, ...}, MlMatrix.Dense q) =>
            let
              val qC = Tensor.contiguous q
              val qEff =
                case metric of
                  PrepMahalanobis (_, uT) => Tensor.contiguous (Blas.matmul (qC, uT))
                | _ => qC
            in
              case toTensorMetric metric of
                SOME tMetric =>
                  let
                    val batchRows = Int.max (1, 262144 div Int.max (1, nTrain))
                    fun runBatch startRow =
                      if startRow >= m then ()
                      else
                        let
                          val stopRow = Int.min (m, startRow + batchRows)
                          val qSlice = Tensor.slice (qEff, [
                            Tensor.Range {start = SOME startRow, stop = SOME stopRow, step = NONE},
                            Tensor.All
                          ])
                          val distMat = Tensor.cdist tMetric (qSlice, effX)
                          val dv = Tensor.toRealVector distMat
                          val bLen = stopRow - startRow
                          fun doRow r =
                            if r >= bLen then ()
                            else
                              let
                                val rowBase = r * nTrain
                                fun scan (j, acc) =
                                  if j >= nTrain then acc
                                  else
                                    let val dist = RealVector.sub (dv, rowBase + j)
                                    in scan (j + 1, if dist <= radius then (dist, j) :: acc else acc) end
                                val (dt, it) = sortRadiusHits (scan (0, []))
                              in
                                Array.update (distArr, startRow + r, dt);
                                Array.update (idxArr, startRow + r, it);
                                doRow (r + 1)
                              end
                        in
                          doRow 0;
                          runBatch stopRow
                        end
                  in
                    runBatch 0
                  end
              | NONE =>
                  let
                    val qv = Tensor.toRealVector qEff
                    val tv = Tensor.toRealVector effX
                    fun doRow r =
                      if r >= m then ()
                      else
                        let
                          val qOff = r * d
                          fun scan (j, acc) =
                            if j >= nTrain then acc
                            else
                              let val dist = rowDistDense (metric, qv, qOff, tv, j * d, d)
                              in scan (j + 1, if dist <= radius then (dist, j) :: acc else acc) end
                          val (dt, it) = sortRadiusHits (scan (0, []))
                        in
                          Array.update (distArr, r, dt);
                          Array.update (idxArr, r, it);
                          doRow (r + 1)
                        end
                  in
                    doRow 0
                  end
            end
        | (IdxDenseBrute {rawX, ...}, MlMatrix.Sparse qSp0) =>
            let
              val qSp = SparseMat.toCsr qSp0
              val tv = Tensor.toRealVector rawX
              val qNorms = sparseRowNormsSq qSp
              val tNorms = denseRowNormsSq (tv, nTrain, d)
              fun doRow r =
                if r >= m then ()
                else
                  let
                    val qN = RealVector.sub (qNorms, r)
                    fun scan (j, acc) =
                      if j >= nTrain then acc
                      else
                        let
                          val dist = rowDistSparseDense (metric, qSp, r, qN, tv, j * d,
                                       RealVector.sub (tNorms, j), d)
                        in
                          scan (j + 1, if dist <= radius then (dist, j) :: acc else acc)
                        end
                    val (dt, it) = sortRadiusHits (scan (0, []))
                  in
                    Array.update (distArr, r, dt);
                    Array.update (idxArr, r, it);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
        | (IdxDenseKd {rawVec, perm, root, ...}, _) =>
            let
              val qDense = MlMatrix.toDense x
              val qv = Tensor.toRealVector qDense
              fun doRow r =
                if r >= m then ()
                else
                  let val (dt, it) = queryKdRadius (metric, rawVec, perm, root, qv, r * d, d, radius)
                  in
                    Array.update (distArr, r, dt);
                    Array.update (idxArr, r, it);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
        | (IdxDenseBall {treeVec, treeOrig, zeroOrig, root, ...}, _) =>
            let
              val qDense = MlMatrix.toDense x
              val qv = transformDenseQuery (metric, qDense)
              fun doRow r =
                if r >= m then ()
                else
                  let
                    val (dt, it) = queryBallRadius (metric, treeVec, treeOrig, zeroOrig, root,
                                     qv, r * d, d, radius)
                  in
                    Array.update (distArr, r, dt);
                    Array.update (idxArr, r, it);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
        | (IdxSparseBrute {mat, rowNormsSq, ...}, MlMatrix.Sparse qSp0) =>
            let
              val qSp = SparseMat.toCsr qSp0
              val qNorms = sparseRowNormsSq qSp
              fun doRow r =
                if r >= m then ()
                else
                  let
                    val qN = RealVector.sub (qNorms, r)
                    fun scan (j, acc) =
                      if j >= nTrain then acc
                      else
                        let
                          val dist = rowDistSparseSparse (metric, qSp, r, qN, mat, j,
                                       RealVector.sub (rowNormsSq, j), d)
                        in
                          scan (j + 1, if dist <= radius then (dist, j) :: acc else acc)
                        end
                    val (dt, it) = sortRadiusHits (scan (0, []))
                  in
                    Array.update (distArr, r, dt);
                    Array.update (idxArr, r, it);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
        | (IdxSparseBrute {mat, rowNormsSq, ...}, MlMatrix.Dense q) =>
            let
              val qv = Tensor.toRealVector (Tensor.contiguous q)
              val qNorms = denseRowNormsSq (qv, m, d)
              fun doRow r =
                if r >= m then ()
                else
                  let
                    val qOff = r * d
                    val qN = RealVector.sub (qNorms, r)
                    fun scan (j, acc) =
                      if j >= nTrain then acc
                      else
                        let
                          val dist = rowDistSparseDense (metric, mat, j,
                                       RealVector.sub (rowNormsSq, j), qv, qOff, qN, d)
                        in
                          scan (j + 1, if dist <= radius then (dist, j) :: acc else acc)
                        end
                    val (dt, it) = sortRadiusHits (scan (0, []))
                  in
                    Array.update (distArr, r, dt);
                    Array.update (idxArr, r, it);
                    doRow (r + 1)
                  end
            in
              doRow 0
            end
    in
      {distances = Array.vector distArr, indices = Array.vector idxArr}
    end

  fun kneighborsGraph (idx : index) ({x, nNeighbors, mode} : {x : MlMatrix.design, nNeighbors : int, mode : string})
      : SparseMat.f64 =
    let
      val isConn =
        if mode = "connectivity" then true
        else if mode = "distance" then false
        else MlError.fail (MlError.InvalidConfig,
               "kneighborsGraph mode must be \"connectivity\" or \"distance\", got \"" ^ mode ^ "\"")
      val {distances, indices} = kneighbors idx {x = x, nNeighbors = nNeighbors}
      val m = Tensor.dim (indices, 0)
      val nTrain = #nSamples idx
      val k = nNeighbors
      val dv = Tensor.toRealVector distances
      val iv = Tensor.toVector indices
      val rp = Vector.tabulate (m + 1, fn r => r * k)
      val colArr = Array.array (m * k, 0)
      val valArr = RealArray.array (m * k, if isConn then 1.0 else 0.0)
      val rowBuf = Array.array (k, (0, 0.0))
      fun cmpCol ((c1, _), (c2, _)) = Int.compare (c1, c2)
      fun fillRow r =
        if r >= m then ()
        else
          let
            val base = r * k
            fun load j =
              if j >= k then ()
              else
                (Array.update (rowBuf, j,
                   (Int64.toInt (Vector.sub (iv, base + j)),
                    if isConn then 1.0 else RealVector.sub (dv, base + j)));
                 load (j + 1))
            val () = load 0
            val () = sortArray cmpCol rowBuf
            fun store j =
              if j >= k then ()
              else
                let val (c, v) = Array.sub (rowBuf, j)
                in
                  Array.update (colArr, base + j, c);
                  if not isConn then RealArray.update (valArr, base + j, v) else ();
                  store (j + 1)
                end
          in
            store 0;
            fillRow (r + 1)
          end
      val () = fillRow 0
    in
      SparseMat.fromCsrReal {
        rows = m,
        cols = nTrain,
        rowPtr = rp,
        colIdx = Array.vector colArr,
        values = RealArray.vector valArr
      }
    end

  (* ---- Class / Weight Aggregation Helpers ---- *)

  fun bsearchI64 (v : Int64.int vector, x : Int64.int) : int =
    let
      fun go (lo, hi) =
        let
          val mid = lo + (hi - lo) div 2
        in
          case Int64.compare (x, Vector.sub (v, mid)) of
            EQUAL => mid
          | LESS => go (lo, mid - 1)
          | GREATER => go (mid + 1, hi)
        end
    in
      go (0, Vector.length v - 1)
    end

  fun mapLabelsToClassIdx (classes : Tensor.i64, y : Tensor.i64) : int vector =
    let
      val cv = Tensor.toVector classes
      val yv = Tensor.toVector y
    in
      Vector.map (fn lbl => bsearchI64 (cv, lbl)) yv
    end

  fun minNeighborDist (dists : int -> real, count : int) : real =
    let
      fun lp (j, mn) =
        if j >= count then mn
        else lp (j + 1, Real.min (mn, dists j))
    in
      lp (0, Real.posInf)
    end

  fun scaledNeighborWeight (weights : weight_mode, minD : real, d : real) : real =
    case weights of
      UniformWeights => 1.0
    | DistanceWeights =>
        if minD <= 0.0 then
          (if d <= 0.0 then 1.0 else 0.0)
        else if not (Real.isFinite minD) then
          1.0
        else if not (Real.isFinite d) then
          0.0
        else
          minD / d

  fun voteClassProbas (weights : weight_mode, nClasses : int, yClassIdx : int vector,
                       idxs : int -> int, dists : int -> real, count : int,
                       outArr : RealArray.array, outOff : int) : unit =
    let
      val classScores = RealArray.array (nClasses, 0.0)
      val minD =
        case weights of
          UniformWeights => 1.0
        | DistanceWeights => minNeighborDist (dists, count)
      fun accum (j, totW) =
        if j >= count then totW
        else
          let
            val w = scaledNeighborWeight (weights, minD, dists j)
            val c = Vector.sub (yClassIdx, idxs j)
          in
            RealArray.update (classScores, c, RealArray.sub (classScores, c) + w);
            accum (j + 1, totW + w)
          end
      val totW = accum (0, 0.0)
      fun writeC c =
        if c >= nClasses then ()
        else
          (RealArray.update (outArr, outOff + c,
             if totW <= 0.0 then 1.0 / Real.fromInt nClasses
             else RealArray.sub (classScores, c) / totW);
           writeC (c + 1))
    in
      writeC 0
    end

  fun voteClassLabel (weights : weight_mode, classesVec : Int64.int vector,
                      yClassIdx : int vector,
                      idxs : int -> int, dists : int -> real, count : int) : Int64.int =
    let
      val nClasses = Vector.length classesVec
      val classScores = RealArray.array (nClasses, 0.0)
      val minD =
        case weights of
          UniformWeights => 1.0
        | DistanceWeights => minNeighborDist (dists, count)
      fun accum j =
        if j >= count then ()
        else
          let
            val w = scaledNeighborWeight (weights, minD, dists j)
            val c = Vector.sub (yClassIdx, idxs j)
          in
            RealArray.update (classScores, c, RealArray.sub (classScores, c) + w);
            accum (j + 1)
          end
      val () = accum 0
      fun best (c, bc, bv) =
        if c >= nClasses then Vector.sub (classesVec, bc)
        else
          let val v = RealArray.sub (classScores, c)
          in if v > bv then best (c + 1, c, v) else best (c + 1, bc, bv) end
    in
      best (1, 0, RealArray.sub (classScores, 0))
    end

  fun weightedTargetMean (weights : weight_mode, yVec : RealVector.vector,
                          idxs : int -> int, dists : int -> real, count : int) : real =
    let
      val minD =
        case weights of
          UniformWeights => 1.0
        | DistanceWeights => minNeighborDist (dists, count)
      fun accum (j, sumWY, sumW) =
        if j >= count then sumWY / sumW
        else
          let
            val w = scaledNeighborWeight (weights, minD, dists j)
            val yVal = RealVector.sub (yVec, idxs j)
          in
            accum (j + 1, sumWY + w * yVal, sumW + w)
          end
    in
      accum (0, 0.0, 0.0)
    end

  (* ---- k-NN Classifier & Regressor ---- *)

  type knn_classifier = {
    idx : index,
    nNeighbors : int,
    weights : weight_mode,
    classes : Tensor.i64,
    classesVec : Int64.int vector,
    yClassIdx : int vector
  }

  type knn_regressor = {
    idx : index,
    nNeighbors : int,
    weights : weight_mode,
    yVec : RealVector.vector
  }

  fun fitKnnClassifier (cfg : knn_config) (x : Tensor.f64, y : Tensor.i64) : knn_classifier =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val () =
        if #nNeighbors cfg < 1 then
          MlError.fail (MlError.InvalidConfig, "nNeighbors must be >= 1")
        else if #nNeighbors cfg > n then
          MlError.fail (MlError.InvalidInput,
            "nNeighbors (" ^ Int.toString (#nNeighbors cfg) ^
            ") exceeds sample count (" ^ Int.toString n ^ ")")
        else ()
      val idx = fitIndex {algo = #algo cfg, metric = #metric cfg, leafSize = #leafSize cfg} (MlMatrix.Dense x)
    in
      {
        idx = idx,
        nNeighbors = #nNeighbors cfg,
        weights = #weights cfg,
        classes = classes,
        classesVec = Tensor.toVector classes,
        yClassIdx = mapLabelsToClassIdx (classes, y)
      }
    end

  fun predictProbaKnn (model : knn_classifier) (x : Tensor.f64) : Tensor.f64 =
    let
      val {distances, indices} =
        kneighbors (#idx model) {x = MlMatrix.Dense x, nNeighbors = #nNeighbors model}
      val m = Tensor.dim (indices, 0)
      val k = #nNeighbors model
      val nClasses = Vector.length (#classesVec model)
      val dv = Tensor.toRealVector distances
      val iv = Tensor.toVector indices
      val out = RealArray.array (m * nClasses, 0.0)
      fun doRow r =
        if r >= m then ()
        else
          let
            val base = r * k
          in
            voteClassProbas (#weights model, nClasses, #yClassIdx model,
              fn j => Int64.toInt (Vector.sub (iv, base + j)),
              fn j => RealVector.sub (dv, base + j),
              k, out, r * nClasses);
            doRow (r + 1)
          end
      val () = doRow 0
    in
      Tensor.fromRealVector ([m, nClasses], RealArray.vector out)
    end

  fun predictKnnClassifier (model : knn_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val {distances, indices} =
        kneighbors (#idx model) {x = MlMatrix.Dense x, nNeighbors = #nNeighbors model}
      val m = Tensor.dim (indices, 0)
      val k = #nNeighbors model
      val dv = Tensor.toRealVector distances
      val iv = Tensor.toVector indices
      val preds = Vector.tabulate (m, fn r =>
        let val base = r * k
        in
          voteClassLabel (#weights model, #classesVec model, #yClassIdx model,
            fn j => Int64.toInt (Vector.sub (iv, base + j)),
            fn j => RealVector.sub (dv, base + j),
            k)
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([m], preds)
    end

  fun fitKnnRegressor (cfg : knn_config) (x : Tensor.f64, y : Tensor.f64) : knn_regressor =
    let
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val () =
        if #nNeighbors cfg < 1 then
          MlError.fail (MlError.InvalidConfig, "nNeighbors must be >= 1")
        else if #nNeighbors cfg > n then
          MlError.fail (MlError.InvalidInput,
            "nNeighbors (" ^ Int.toString (#nNeighbors cfg) ^
            ") exceeds sample count (" ^ Int.toString n ^ ")")
        else ()
      val idx = fitIndex {algo = #algo cfg, metric = #metric cfg, leafSize = #leafSize cfg} (MlMatrix.Dense x)
    in
      {
        idx = idx,
        nNeighbors = #nNeighbors cfg,
        weights = #weights cfg,
        yVec = Tensor.toRealVector (Tensor.contiguous y)
      }
    end

  fun predictKnnRegressor (model : knn_regressor) (x : Tensor.f64) : Tensor.f64 =
    let
      val {distances, indices} =
        kneighbors (#idx model) {x = MlMatrix.Dense x, nNeighbors = #nNeighbors model}
      val m = Tensor.dim (indices, 0)
      val k = #nNeighbors model
      val dv = Tensor.toRealVector distances
      val iv = Tensor.toVector indices
      val preds = RealVector.tabulate (m, fn r =>
        let val base = r * k
        in
          weightedTargetMean (#weights model, #yVec model,
            fn j => Int64.toInt (Vector.sub (iv, base + j)),
            fn j => RealVector.sub (dv, base + j),
            k)
        end)
    in
      Tensor.fromRealVector ([m], preds)
    end

  (* ---- Radius Neighbors Classifier & Regressor ---- *)

  type radius_classifier = {
    idx : index,
    radius : real,
    weights : weight_mode,
    outlierLabel : Int64.int option,
    classes : Tensor.i64,
    classesVec : Int64.int vector,
    yClassIdx : int vector
  }

  type radius_regressor = {
    idx : index,
    radius : real,
    weights : weight_mode,
    yVec : RealVector.vector
  }

  fun fitRadiusClassifier (cfg : radius_config) (x : Tensor.f64, y : Tensor.i64) : radius_classifier =
    let
      val () =
        if not (Real.isFinite (#radius cfg)) orelse #radius cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig, "radius must be finite and >= 0")
        else ()
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, ...} = MlMatrix.validateLabels (n, y)
      val idx = fitIndex {algo = #algo cfg, metric = #metric cfg, leafSize = #leafSize cfg} (MlMatrix.Dense x)
    in
      {
        idx = idx,
        radius = #radius cfg,
        weights = #weights cfg,
        outlierLabel = #outlierLabel cfg,
        classes = classes,
        classesVec = Tensor.toVector classes,
        yClassIdx = mapLabelsToClassIdx (classes, y)
      }
    end

  fun predictRadiusClassifier (model : radius_classifier) (x : Tensor.f64) : Tensor.i64 =
    let
      val {distances, indices} =
        radiusNeighbors (#idx model) {x = MlMatrix.Dense x, radius = #radius model}
      val m = Vector.length indices
      val preds = Vector.tabulate (m, fn r =>
        let
          val iv = Tensor.toVector (Vector.sub (indices, r))
          val dv = Tensor.toRealVector (Vector.sub (distances, r))
          val cnt = Vector.length iv
        in
          if cnt = 0 then
            case #outlierLabel model of
              SOME lbl => lbl
            | NONE =>
                MlError.fail (MlError.InvalidInput,
                  "no neighbors found within radius and outlierLabel is NONE")
          else
            voteClassLabel (#weights model, #classesVec model, #yClassIdx model,
              fn j => Int64.toInt (Vector.sub (iv, j)),
              fn j => RealVector.sub (dv, j),
              cnt)
        end)
    in
      Tensor.fromVector TensorDtype.i64 ([m], preds)
    end

  fun fitRadiusRegressor (cfg : radius_config) (x : Tensor.f64, y : Tensor.f64) : radius_regressor =
    let
      val () =
        if not (Real.isFinite (#radius cfg)) orelse #radius cfg < 0.0 then
          MlError.fail (MlError.InvalidConfig, "radius must be finite and >= 0")
        else ()
      val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
      val () = MlMatrix.validateTarget1d (n, y)
      val idx = fitIndex {algo = #algo cfg, metric = #metric cfg, leafSize = #leafSize cfg} (MlMatrix.Dense x)
    in
      {
        idx = idx,
        radius = #radius cfg,
        weights = #weights cfg,
        yVec = Tensor.toRealVector (Tensor.contiguous y)
      }
    end

  fun predictRadiusRegressor (model : radius_regressor) (x : Tensor.f64) : Tensor.f64 =
    let
      val {distances, indices} =
        radiusNeighbors (#idx model) {x = MlMatrix.Dense x, radius = #radius model}
      val m = Vector.length indices
      val preds = RealVector.tabulate (m, fn r =>
        let
          val iv = Tensor.toVector (Vector.sub (indices, r))
          val dv = Tensor.toRealVector (Vector.sub (distances, r))
          val cnt = Vector.length iv
        in
          if cnt = 0 then
            MlError.fail (MlError.InvalidInput,
              "no neighbors found within radius for query sample " ^ Int.toString r)
          else
            weightedTargetMean (#weights model, #yVec model,
              fn j => Int64.toInt (Vector.sub (iv, j)),
              fn j => RealVector.sub (dv, j),
              cnt)
        end)
    in
      Tensor.fromRealVector ([m], preds)
    end

  (* ---- Nearest Centroid Classifier ---- *)

  type nearest_centroid = {
    classes : Tensor.i64,
    classesVec : Int64.int vector,
    centroidsMat : Tensor.f64,
    centroidIdx : index
  }

  fun medianArray (arr : real array, len : int) : real =
    let
      val () = sortArray Real.compare arr
    in
      if len mod 2 = 1 then Array.sub (arr, len div 2)
      else 0.5 * (Array.sub (arr, len div 2 - 1) + Array.sub (arr, len div 2))
    end

  fun fitNearestCentroid ({metric, shrinkThreshold} : {metric : distance_metric, shrinkThreshold : real option})
      (x : Tensor.f64, y : Tensor.i64) : nearest_centroid =
    let
      val () =
        case shrinkThreshold of
          NONE => ()
        | SOME t =>
            if not (Real.isFinite t) orelse t < 0.0 then
              MlError.fail (MlError.InvalidConfig, "shrinkThreshold must be finite and >= 0")
            else ()
      val (n, p) = MlMatrix.validateDense2d {allowNaN = false} x
      val {classes, counts} = MlMatrix.validateLabels (n, y)
      val k = Tensor.size classes
      val classesVec = Tensor.toVector classes
      val countsVec = Tensor.toVector counts
      val yClassIdx = mapLabelsToClassIdx (classes, y)
      val xv = Tensor.toRealVector (Tensor.contiguous x)
      val useMedian =
        case (metric, shrinkThreshold) of
          (MetricManhattan, NONE) => true
        | (MetricManhattan, SOME t) => Real.== (t, 0.0)
        | _ => false
      val centArr = RealArray.array (k * p, 0.0)
      val () =
        if useMedian then
          let
            (* Group sample indices per class and take per-feature median *)
            val classLists = Array.array (k, [] : int list)
            fun group i =
              if i >= n then ()
              else
                let val c = Vector.sub (yClassIdx, i)
                in
                  Array.update (classLists, c, i :: Array.sub (classLists, c));
                  group (i + 1)
                end
            val () = group 0
            fun doClass c =
              if c >= k then ()
              else
                let
                  val rows = Vector.fromList (Array.sub (classLists, c))
                  val cnt = Vector.length rows
                  val buf = Array.array (cnt, 0.0)
                  fun doFeat j =
                    if j >= p then ()
                    else
                      let
                        fun fill r =
                          if r >= cnt then ()
                          else
                            (Array.update (buf, r, RealVector.sub (xv, Vector.sub (rows, r) * p + j));
                             fill (r + 1))
                      in
                        fill 0;
                        RealArray.update (centArr, c * p + j, medianArray (buf, cnt));
                        doFeat (j + 1)
                      end
                in
                  doFeat 0;
                  doClass (c + 1)
                end
          in
            doClass 0
          end
        else
          let
            fun sumSamples i =
              if i >= n then ()
              else
                let
                  val c = Vector.sub (yClassIdx, i)
                  val xOff = i * p
                  val cOff = c * p
                  fun addJ j =
                    if j >= p then ()
                    else
                      (RealArray.update (centArr, cOff + j,
                         RealArray.sub (centArr, cOff + j) + RealVector.sub (xv, xOff + j));
                       addJ (j + 1))
                in
                  addJ 0;
                  sumSamples (i + 1)
                end
            val () = sumSamples 0
            fun divClass c =
              if c >= k then ()
              else
                let
                  val cnt = Real.fromInt (Int64.toInt (Vector.sub (countsVec, c)))
                  val cOff = c * p
                  fun divJ j =
                    if j >= p then ()
                    else
                      (RealArray.update (centArr, cOff + j, RealArray.sub (centArr, cOff + j) / cnt);
                       divJ (j + 1))
                in
                  divJ 0;
                  divClass (c + 1)
                end
            val () = divClass 0
          in
            case shrinkThreshold of
              NONE => ()
            | SOME delta =>
                if k > 1 andalso n > k andalso delta > 0.0 then
                  let
                    val overallMean = RealArray.array (p, 0.0)
                    fun addRow i =
                      if i >= n then ()
                      else
                        let
                          val xOff = i * p
                          fun addJ j =
                            if j >= p then ()
                            else
                              (RealArray.update (overallMean, j,
                                 RealArray.sub (overallMean, j) + RealVector.sub (xv, xOff + j));
                               addJ (j + 1))
                        in
                          addJ 0;
                          addRow (i + 1)
                        end
                    val () = addRow 0
                    val fnR = Real.fromInt n
                    fun divOverall j =
                      if j >= p then ()
                      else
                        (RealArray.update (overallMean, j, RealArray.sub (overallMean, j) / fnR);
                         divOverall (j + 1))
                    val () = divOverall 0
                    val varArr = RealArray.array (p, 0.0)
                    fun accVar i =
                      if i >= n then ()
                      else
                        let
                          val c = Vector.sub (yClassIdx, i)
                          val xOff = i * p
                          val cOff = c * p
                          fun addJ j =
                            if j >= p then ()
                            else
                              let val diff = RealVector.sub (xv, xOff + j) - RealArray.sub (centArr, cOff + j)
                              in
                                RealArray.update (varArr, j, RealArray.sub (varArr, j) + diff * diff);
                                addJ (j + 1)
                              end
                        in
                          addJ 0;
                          accVar (i + 1)
                        end
                    val () = accVar 0
                    val dof = Real.fromInt (n - k)
                    val sRaw = Array.tabulate (p, fn j => Math.sqrt (RealArray.sub (varArr, j) / dof))
                    val sRawCopy = Array.tabulate (p, fn j => Array.sub (sRaw, j))
                    val s0 = medianArray (sRawCopy, p)
                    fun shrinkC c =
                      if c >= k then ()
                      else
                        let
                          val cnt = Real.fromInt (Int64.toInt (Vector.sub (countsVec, c)))
                          val mk = Math.sqrt (Real.max (0.0, 1.0 / cnt - 1.0 / fnR))
                          val cOff = c * p
                          fun shrinkJ j =
                            if j >= p then ()
                            else
                              let
                                val sj = Array.sub (sRaw, j) + s0
                                val scale = mk * sj
                              in
                                if scale > 0.0 then
                                  let
                                    val mu = RealArray.sub (overallMean, j)
                                    val diff = RealArray.sub (centArr, cOff + j) - mu
                                    val d = diff / scale
                                    val absD = Real.abs d
                                    val dShrunk =
                                      if absD <= delta then 0.0
                                      else if d > 0.0 then absD - delta
                                      else ~(absD - delta)
                                  in
                                    RealArray.update (centArr, cOff + j, mu + scale * dShrunk)
                                  end
                                else
                                  ();
                                shrinkJ (j + 1)
                              end
                        in
                          shrinkJ 0;
                          shrinkC (c + 1)
                        end
                  in
                    shrinkC 0
                  end
                else
                  ()
          end
      val centroidsMat = Tensor.fromRealVector ([k, p], RealArray.vector centArr)
      val centroidIdx = fitIndex {algo = Brute, metric = metric, leafSize = 30} (MlMatrix.Dense centroidsMat)
    in
      {
        classes = classes,
        classesVec = classesVec,
        centroidsMat = centroidsMat,
        centroidIdx = centroidIdx
      }
    end

  fun predictNearestCentroid (model : nearest_centroid) (x : Tensor.f64) : Tensor.i64 =
    let
      val {indices, ...} = kneighbors (#centroidIdx model) {x = MlMatrix.Dense x, nNeighbors = 1}
      val m = Tensor.dim (indices, 0)
      val iv = Tensor.toVector indices
      val cv = #classesVec model
    in
      Tensor.fromVector TensorDtype.i64 ([m],
        Vector.map (fn cIdx => Vector.sub (cv, Int64.toInt cIdx)) iv)
    end

  fun centroids (model : nearest_centroid) : {classes : Tensor.i64, centroids : Tensor.f64} =
    {classes = #classes model, centroids = #centroidsMat model}

  (* ---- MlPipe Adapters ---- *)

  fun asKnnClassifier (cfg : knn_config) : MlPipe.classifier_spec =
    {
      name = "KNeighborsClassifier",
      fit = fn (x, y, wOpt) =>
        let
          val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
          val _ = MlMatrix.validateWeights (n, wOpt)
          val model = fitKnnClassifier cfg (x, y)
        in
          {
            name = "KNeighborsClassifier",
            classes = #classes model,
            predict = predictKnnClassifier model,
            predictProba = SOME (predictProbaKnn model),
            decisionFunction = NONE
          }
        end
    }

  fun asKnnRegressor (cfg : knn_config) : MlPipe.regressor_spec =
    {
      name = "KNeighborsRegressor",
      fit = fn (x, y, wOpt) =>
        let
          val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
          val _ = MlMatrix.validateWeights (n, wOpt)
          val model = fitKnnRegressor cfg (x, y)
        in
          {
            name = "KNeighborsRegressor",
            predict = predictKnnRegressor model
          }
        end
    }

  fun asRadiusClassifier (cfg : radius_config) : MlPipe.classifier_spec =
    {
      name = "RadiusNeighborsClassifier",
      fit = fn (x, y, wOpt) =>
        let
          val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
          val _ = MlMatrix.validateWeights (n, wOpt)
          val model = fitRadiusClassifier cfg (x, y)
        in
          {
            name = "RadiusNeighborsClassifier",
            classes = #classes model,
            predict = predictRadiusClassifier model,
            predictProba = NONE,
            decisionFunction = NONE
          }
        end
    }

  fun asRadiusRegressor (cfg : radius_config) : MlPipe.regressor_spec =
    {
      name = "RadiusNeighborsRegressor",
      fit = fn (x, y, wOpt) =>
        let
          val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
          val _ = MlMatrix.validateWeights (n, wOpt)
          val model = fitRadiusRegressor cfg (x, y)
        in
          {
            name = "RadiusNeighborsRegressor",
            predict = predictRadiusRegressor model
          }
        end
    }

  fun asNearestCentroid (cfg : {metric : distance_metric, shrinkThreshold : real option})
      : MlPipe.classifier_spec =
    {
      name = "NearestCentroid",
      fit = fn (x, y, wOpt) =>
        let
          val (n, _) = MlMatrix.validateDense2d {allowNaN = false} x
          val _ = MlMatrix.validateWeights (n, wOpt)
          val model = fitNearestCentroid cfg (x, y)
          val cIdx = #centroidIdx model
          val k = Tensor.size (#classes model)
          fun decFn xIn =
            let
              val m = validateQueryDesign (cIdx, MlMatrix.Dense xIn)
              val {distances, indices} = kneighbors cIdx {x = MlMatrix.Dense xIn, nNeighbors = k}
              val dv = Tensor.toRealVector distances
              val iv = Tensor.toVector indices
              val out = RealArray.array (m * k, 0.0)
              fun fillRow r =
                if r >= m then ()
                else
                  let
                    val base = r * k
                    fun fillJ j =
                      if j >= k then ()
                      else
                        let
                          val c = Int64.toInt (Vector.sub (iv, base + j))
                          val dVal = RealVector.sub (dv, base + j)
                        in
                          RealArray.update (out, base + c, ~dVal);
                          fillJ (j + 1)
                        end
                  in
                    fillJ 0;
                    fillRow (r + 1)
                  end
              val () = fillRow 0
            in
              Tensor.fromRealVector ([m, k], RealArray.vector out)
            end
        in
          {
            name = "NearestCentroid",
            classes = #classes model,
            predict = predictNearestCentroid model,
            predictProba = NONE,
            decisionFunction = SOME decFn
          }
        end
    }
end
