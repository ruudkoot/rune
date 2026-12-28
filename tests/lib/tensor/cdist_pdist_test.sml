(* libraries: test/unit random tensor *)
(* Unit and edge-case tests for Tensor.cdist, Tensor.pdist, Tensor.randChoice,
   and shared TensorInternal dgemm / Blas.withBackend hook dispatch and unwind safety. *)
structure TensorCdistPdistTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun realListApprox (eps, xs, ys) =
    List.length xs = List.length ys
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (xs, ys)

  fun realListEq (xs : real list, ys : real list) : bool =
    List.length xs = List.length ys andalso ListPair.all Real.== (xs, ys)

  fun naivePair (metric : T.dist_metric, x : T.f64, y : T.f64, i : int, j : int, d : int) : real =
    let
      fun diff k = T.get (x, [i, k]) - T.get (y, [j, k])
    in
      case metric of
        T.DistSqEuclidean =>
          let fun lp (k, acc) = if k >= d then acc else let val dv = diff k in lp (k + 1, acc + dv * dv) end
          in lp (0, 0.0) end
      | T.DistEuclidean =>
          Math.sqrt (naivePair (T.DistSqEuclidean, x, y, i, j, d))
      | T.DistManhattan =>
          let fun lp (k, acc) = if k >= d then acc else lp (k + 1, acc + Real.abs (diff k))
          in lp (0, 0.0) end
      | T.DistChebyshev =>
          let fun lp (k, mx) = if k >= d then mx else lp (k + 1, Real.max (mx, Real.abs (diff k)))
          in lp (0, 0.0) end
      | T.DistCosine =>
          let
            fun lp (k, dot, nx, ny) =
              if k >= d then (dot, nx, ny)
              else
                let
                  val xk = T.get (x, [i, k])
                  val yk = T.get (y, [j, k])
                in
                  lp (k + 1, dot + xk * yk, nx + xk * xk, ny + yk * yk)
                end
            val (dot, nx, ny) = lp (0, 0.0, 0.0, 0.0)
          in
            if nx <= 0.0 orelse ny <= 0.0 then 1.0
            else Real.max (0.0, Real.min (2.0, 1.0 - dot / (Math.sqrt nx * Math.sqrt ny)))
          end
      | T.DistMinkowski p =>
          let
            fun lp (k, acc) = if k >= d then acc else lp (k + 1, acc + Math.pow (Real.abs (diff k), p))
          in
            Math.pow (lp (0, 0.0), 1.0 / p)
          end
    end

  fun naiveCdist (metric : T.dist_metric, x : T.f64, y : T.f64) : T.f64 =
    let
      val (m, d) = case T.shape x of [r, c] => (r, c) | _ => (0, 0)
      val n = case T.shape y of [r, _] => r | _ => 0
    in
      T.tabulate D.f64 ([m, n], fn [i, j] => naivePair (metric, x, y, i, j, d) | _ => 0.0)
    end

  fun testAllMetricsCdistAndPdist () =
    let
      val g0 = Random.fromSeed 0wx123456789ABCDEF0
      val (x5x70, g1) = T.randUniform {low = ~3.0, high = 3.0} [5, 70] g0
      val (y7x70, g2) = T.randUniform {low = ~3.0, high = 3.0} [7, 70] g1
      val (x4x1, _) = T.randUniform {low = ~5.0, high = 5.0} [4, 1] g2
      val metrics = [
        ("Euclidean", T.DistEuclidean),
        ("SqEuclidean", T.DistSqEuclidean),
        ("Manhattan", T.DistManhattan),
        ("Chebyshev", T.DistChebyshev),
        ("Cosine", T.DistCosine),
        ("Minkowski(0.5)", T.DistMinkowski 0.5),
        ("Minkowski(1.0)", T.DistMinkowski 1.0),
        ("Minkowski(2.0)", T.DistMinkowski 2.0),
        ("Minkowski(3.0)", T.DistMinkowski 3.0),
        ("Minkowski(10.0)", T.DistMinkowski 10.0)
      ]
    in
      List.app (fn (label, m) =>
        let
          val gotC = T.cdist m (x5x70, y7x70)
          val refC = naiveCdist (m, x5x70, y7x70)
          val gotP = T.pdist m x5x70
          val refP = naiveCdist (m, x5x70, x5x70)
          val got1 = T.pdist m x4x1
          val diagZero = List.all (fn i => Real.== (T.get (gotP, [i, i]), 0.0)) [0, 1, 2, 3, 4]
          val symOk =
            List.all (fn i =>
              List.all (fn j =>
                Real.== (T.get (gotP, [i, j]), T.get (gotP, [j, i]))) [0, 1, 2, 3, 4]) [0, 1, 2, 3, 4]
        in
          check ("cdist 5x70 vs 7x70 (" ^ label ^ ")",
            T.shape gotC = [5, 7]
            andalso realListApprox (1.0e~9, T.toList gotC, T.toList refC));
          check ("pdist 5x70 diag=0, exact symmetry, matches cdist (" ^ label ^ ")",
            T.shape gotP = [5, 5]
            andalso diagZero
            andalso symOk
            andalso realListApprox (1.0e~9, T.toList gotP, T.toList refP));
          check ("pdist d=1 shape (" ^ label ^ ")",
            T.shape got1 = [4, 4])
        end) metrics
    end

  fun testCancellationGuardAndOverflow () =
    let
      (* Near-identical large-norm vectors: ||x||^2 ~ 5e16, true diff = 2^-10 (exact in float64 at 1e8).
         r_i + s_j ~ 1e17 has ULP > 8.0, so naive Gram subtraction loses d^2 = 2^-20 completely. *)
      val delta = 1.0 / 1024.0
      val x = T.fromList D.f64 ([3, 2], [
        1.0e8 + 1.0, 1.0e8 + 2.0,
        1.0e9, 2.0e9,
        1.0e200, 0.0
      ])
      val y = T.fromList D.f64 ([3, 2], [
        1.0e8 + 1.0 + delta, 1.0e8 + 2.0,
        1.0e9, 2.0e9,
        1.0e200, 3.0
      ])
      val dEuc = T.cdist T.DistEuclidean (x, y)
      val dSq = T.cdist T.DistSqEuclidean (x, y)
      val pEuc = T.pdist T.DistEuclidean x

      (* Cosine zero-norm, parallel, antiparallel, orthogonal, and extreme-scale *)
      val cX = T.fromList D.f64 ([4, 2], [
        0.0, 0.0,
        3.0, 4.0,
        ~3.0, ~4.0,
        3.0e307, 4.0e307
      ])
      val cY = T.fromList D.f64 ([3, 2], [
        0.0, 0.0,
        ~4.0, 3.0,
        6.0, 8.0
      ])
      val dCos = T.cdist T.DistCosine (cX, cY)
      val pCos = T.pdist T.DistCosine cX
    in
      check ("cancellation guard near-identical 1e8 vector",
        approx (1.0e~12, T.get (dEuc, [0, 0]), delta)
        andalso approx (1.0e~15, T.get (dSq, [0, 0]), delta * delta));
      check ("cancellation guard identical 1e9 vector -> exact 0.0",
        Real.== (T.get (dEuc, [1, 1]), 0.0)
        andalso Real.== (T.get (dSq, [1, 1]), 0.0));
      check ("non-finite Gram fallback on 1e200 identical/near-identical vectors",
        approx (1.0e~12, T.get (dEuc, [2, 2]), 3.0)
        andalso Real.== (T.get (pEuc, [2, 2]), 0.0));
      let
        val tinyX = T.fromList D.f64 ([2, 2], [0.0, 0.0, 3.0e~200, 4.0e~200])
        val tinyY = T.fromList D.f64 ([2, 2], [3.0e~200, 4.0e~200, 0.0, 0.0])
        val dTiny = T.cdist T.DistEuclidean (tinyX, tinyY)
        val pTiny = T.pdist T.DistEuclidean tinyX
      in
        check ("underflow-safe Euclidean cdist/pdist at 1e-200",
          approx (1.0e~214, T.get (dTiny, [0, 0]), 5.0e~200)
          andalso approx (1.0e~214, T.get (dTiny, [1, 1]), 5.0e~200)
          andalso Real.== (T.get (dTiny, [0, 1]), 0.0)
          andalso approx (1.0e~214, T.get (pTiny, [0, 1]), 5.0e~200)
          andalso approx (1.0e~214, T.get (pTiny, [1, 0]), 5.0e~200))
      end;
      check ("DistCosine zero-norm row gives 1.0 in cdist",
        Real.== (T.get (dCos, [0, 0]), 1.0)
        andalso Real.== (T.get (dCos, [0, 1]), 1.0)
        andalso Real.== (T.get (dCos, [0, 2]), 1.0)
        andalso Real.== (T.get (dCos, [1, 0]), 1.0));
      check ("DistCosine orthogonal, parallel, antiparallel, and huge-scale",
        approx (1.0e~14, T.get (dCos, [1, 1]), 1.0)
        andalso approx (1.0e~14, T.get (dCos, [1, 2]), 0.0)
        andalso approx (1.0e~14, T.get (dCos, [2, 2]), 2.0)
        andalso approx (1.0e~14, T.get (dCos, [3, 2]), 0.0));
      check ("DistCosine pdist diagonal is exact 0.0 even for zero-norm row",
        Real.== (T.get (pCos, [0, 0]), 0.0)
        andalso Real.== (T.get (pCos, [0, 1]), 1.0)
        andalso Real.== (T.get (pCos, [1, 0]), 1.0))
    end

  fun testNonContiguousAndEmpty () =
    let
      (* Non-contiguous strided views via slice and transpose *)
      val big = T.tabulate D.f64 ([6, 8], fn [i, j] => Real.fromInt (i * 10 + j) * 0.5 | _ => 0.0)
      val xView = T.transpose (T.slice (big, [
        T.Range {start = SOME 1, stop = SOME 6, step = SOME 2},
        T.Range {start = SOME 0, stop = SOME 8, step = SOME 2}
      ])) (* [4, 3], non-contiguous *)
      val yView = T.slice (big, [
        T.Range {start = SOME 5, stop = SOME 0, step = SOME ~2},
        T.Range {start = SOME 1, stop = SOME 7, step = SOME 2}
      ]) (* [3, 3], negative stride *)
      val xContig = T.contiguous xView
      val yContig = T.contiguous yView

      val empty0x3 = T.zeros D.f64 [0, 3]
      val empty2x0 = T.zeros D.f64 [2, 0]
      val empty3x0 = T.zeros D.f64 [3, 0]
      val oneRow = T.fromList D.f64 ([1, 3], [1.0, 2.0, 3.0])
    in
      List.app (fn m =>
        let
          val dView = T.cdist m (xView, yView)
          val dContig = T.cdist m (xContig, yContig)
          val pView = T.pdist m xView
          val pContig = T.pdist m xContig
        in
          check ("strided view cdist matches contiguous",
            realListApprox (1.0e~12, T.toList dView, T.toList dContig));
          check ("strided view pdist matches contiguous",
            realListApprox (1.0e~12, T.toList pView, T.toList pContig))
        end) [T.DistEuclidean, T.DistSqEuclidean, T.DistManhattan, T.DistChebyshev, T.DistCosine, T.DistMinkowski 3.0];
      check ("empty m=0 or n=0 cdist",
        T.shape (T.cdist T.DistEuclidean (empty0x3, yContig)) = [0, 3]
        andalso T.shape (T.cdist T.DistEuclidean (xContig, empty0x3)) = [4, 0]
        andalso T.shape (T.pdist T.DistEuclidean empty0x3) = [0, 0]
        andalso T.shape (T.pdist T.DistCosine oneRow) = [1, 1]
        andalso Real.== (T.get (T.pdist T.DistCosine oneRow, [0, 0]), 0.0));
      check ("d=0 distances (0.0 for Euclidean, 1.0 for Cosine off-diag)",
        realListEq (T.toList (T.cdist T.DistEuclidean (empty2x0, empty3x0)), [0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
        andalso realListEq (T.toList (T.cdist T.DistCosine (empty2x0, empty3x0)), [1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
        andalso realListEq (T.toList (T.pdist T.DistCosine empty2x0), [0.0, 1.0, 1.0, 0.0]))
    end

  fun testBlasHookAndUnwind () =
    let
      val calls = ref 0
      val lastShape = ref (0, 0, 0)
      fun mockDgemm (args : B.f64_gemm_args) : unit =
        let
          val m = #m args
          val n = #n args
          val k = #k args
          val a = #a args
          val aOff = #aOff args
          val lda = #lda args
          val b = #b args
          val bOff = #bOff args
          val ldb = #ldb args
          val c = #c args
          val cOff = #cOff args
          val ldc = #ldc args
          val alpha = #alpha args
          val beta = #beta args
          val trA = case #transA args of B.NoTrans => false | _ => true
          val trB = case #transB args of B.NoTrans => false | _ => true
          fun getA (i, p) = RealVector.sub (a, aOff + (if trA then p * lda + i else i * lda + p))
          fun getB (p, j) = RealVector.sub (b, bOff + (if trB then j * ldb + p else p * ldb + j))
          fun row i =
            if i >= m then ()
            else
              let
                fun col j =
                  if j >= n then ()
                  else
                    let
                      fun dot (p, acc) =
                        if p >= k then acc else dot (p + 1, acc + getA (i, p) * getB (p, j))
                      val idx = cOff + i * ldc + j
                      val prev = if Real.== (beta, 0.0) then 0.0 else beta * RealArray.sub (c, idx)
                    in
                      RealArray.update (c, idx, prev + alpha * dot (0, 0.0));
                      col (j + 1)
                    end
              in col 0; row (i + 1) end
        in
          calls := !calls + 1;
          lastShape := (m, n, k);
          row 0
        end
      val mock : B.backend = {
        name = "mock-cdist",
        minFlops = IntInf.fromInt 1000,
        dgemm = SOME mockDgemm,
        sgemm = NONE,
        zgemm = NONE,
        cgemm = NONE
      }
      val smallX = T.tabulate D.f64 ([3, 4], fn [i, j] => Real.fromInt (i + j) | _ => 0.0)
      val smallY = T.tabulate D.f64 ([3, 4], fn [i, j] => Real.fromInt (i * 2 - j) | _ => 0.0)
      val bigX = T.tabulate D.f64 ([10, 10], fn [i, j] => Real.fromInt (i + j) * 0.25 | _ => 0.0)
      val bigY = T.tabulate D.f64 ([12, 10], fn [i, j] => Real.fromInt (i - j) * 0.25 | _ => 0.0)
      val refBigC = naiveCdist (T.DistEuclidean, bigX, bigY)
      val refBigCos = naiveCdist (T.DistCosine, bigX, bigY)
      exception TestBoom
      val cBelow = ref (T.zeros D.f64 [1])
      val cAbove = ref (T.zeros D.f64 [1])
      val pAbove = ref (T.zeros D.f64 [1])
      val cosAbove = ref (T.zeros D.f64 [1])
    in
      B.withBackend mock (fn () =>
        (cBelow := T.cdist T.DistEuclidean (smallX, smallY);
         check ("cdist below minFlops skips mock dgemm", !calls = 0);
         cAbove := T.cdist T.DistEuclidean (bigX, bigY);
         check ("cdist above minFlops invokes mock dgemm",
           !calls = 1 andalso !lastShape = (10, 12, 10)
           andalso realListApprox (1.0e~11, T.toList (!cAbove), T.toList refBigC));
         pAbove := T.pdist T.DistSqEuclidean bigX;
         check ("pdist above minFlops invokes mock dgemm",
           !calls = 2 andalso !lastShape = (10, 10, 10));
         cosAbove := T.cdist T.DistCosine (bigX, bigY);
         check ("cdist DistCosine above minFlops invokes mock dgemm",
           !calls = 3 andalso realListApprox (1.0e~11, T.toList (!cosAbove), T.toList refBigCos))));
      (* After normal return, hook must be restored so pure backend runs without incrementing calls *)
      let
        val callsBefore = !calls
        val _ = T.cdist T.DistEuclidean (bigX, bigY)
      in
        check ("withBackend restores shared dgemmHook on normal return",
          !calls = callsBefore andalso #name (B.currentBackend ()) = "pure-sml")
      end;
      (* After exception unwind, hook must also be restored *)
      (B.withBackend mock (fn () => raise TestBoom)) handle TestBoom => ();
      let
        val callsBefore = !calls
        val _ = T.cdist T.DistEuclidean (bigX, bigY)
      in
        check ("withBackend restores shared dgemmHook on exception unwind",
          !calls = callsBefore andalso #name (B.currentBackend ()) = "pure-sml")
      end
    end

  fun testValidationErrors () =
    let
      val nan = 0.0 / 0.0
      val v1 = T.fromList D.f64 ([3], [1.0, 2.0, 3.0])
      val m2x3 = T.zeros D.f64 [2, 3]
      val m2x4 = T.zeros D.f64 [2, 4]
      val mNan = T.fromList D.f64 ([2, 2], [1.0, nan, 2.0, 3.0])
      val mInf = T.fromList D.f64 ([2, 2], [1.0, Real.posInf, 2.0, 3.0])
      fun isShapeErr (E.TensorError {code = E.ShapeMismatch, ...}) = true | isShapeErr _ = false
      fun isInvalidErr (E.TensorError {code = E.InvalidShape, ...}) = true | isInvalidErr _ = false
      fun isNonFinErr (E.TensorError {code = E.NonFiniteInput, ...}) = true | isNonFinErr _ = false
    in
      Expect.raises ("cdist rejects rank-1 x", isShapeErr, fn () => T.cdist T.DistEuclidean (v1, m2x3));
      Expect.raises ("cdist rejects rank-1 y", isShapeErr, fn () => T.cdist T.DistEuclidean (m2x3, v1));
      Expect.raises ("cdist rejects feature mismatch", isShapeErr, fn () => T.cdist T.DistEuclidean (m2x3, m2x4));
      Expect.raises ("pdist rejects rank-1", isShapeErr, fn () => T.pdist T.DistEuclidean v1);
      Expect.raises ("cdist rejects NaN", isNonFinErr, fn () => T.cdist T.DistManhattan (mNan, T.zeros D.f64 [2, 2]));
      Expect.raises ("cdist rejects Inf even when other side empty", isNonFinErr,
        fn () => T.cdist T.DistEuclidean (T.zeros D.f64 [0, 2], mInf));
      Expect.raises ("pdist rejects Inf", isNonFinErr, fn () => T.pdist T.DistCosine mInf);
      Expect.raises ("Minkowski p <= 0 raises InvalidShape", isInvalidErr,
        fn () => T.cdist (T.DistMinkowski 0.0) (m2x3, m2x3));
      Expect.raises ("Minkowski negative p raises InvalidShape", isInvalidErr,
        fn () => T.pdist (T.DistMinkowski ~2.0) m2x3);
      Expect.raises ("Minkowski Inf raises NonFiniteInput", isNonFinErr,
        fn () => T.cdist (T.DistMinkowski Real.posInf) (m2x3, m2x3))
    end

  fun testRandChoice () =
    let
      val g0 = Random.fromSeed 0wxCAFEBABE12345678
      (* Unweighted with replacement *)
      val (uRep, g1) = T.randChoice {n = 5, k = 12, replace = true, weights = NONE} g0
      val (uRepDup, _) = T.randChoice {n = 5, k = 12, replace = true, weights = NONE} g0
      val uRepList = T.toList uRep
      (* Unweighted without replacement (dense Fisher-Yates) *)
      val (uNoRep, g2) = T.randChoice {n = 10, k = 10, replace = false, weights = NONE} g1
      val uNoRepSorted = T.toList (T.sort {axis = 0, descending = false} uNoRep)
      (* Unweighted without replacement (sparse Floyd: n > 4096, k * 4 < n) *)
      val (floyd, g3) = T.randChoice {n = 10000, k = 25, replace = false, weights = NONE} g2
      val floydSorted = T.toList (T.sort {axis = 0, descending = false} floyd)
      fun allDistinctSorted [] = true
        | allDistinctSorted [_] = true
        | allDistinctSorted (a :: (b :: rest)) = a < b andalso allDistinctSorted (b :: rest)

      (* Weighted with replacement (zero weights never drawn, skewed frequencies) *)
      val wRepT = T.fromList D.f64 ([4], [0.0, 1.0, 9.0, 0.0])
      val (wRep, g4) = T.randChoice {n = 4, k = 1000, replace = true, weights = SOME wRepT} g3
      val wRepCounts = T.bincount {minlength = 4} wRep
      val c0 = Int64.toInt (T.get (wRepCounts, [0]))
      val c1 = Int64.toInt (T.get (wRepCounts, [1]))
      val c2 = Int64.toInt (T.get (wRepCounts, [2]))
      val c3 = Int64.toInt (T.get (wRepCounts, [3]))

      (* Weighted without replacement (Efraimidis-Spirakis: zero weights excluded, distinct) *)
      val wNoRepT = T.fromList D.f64 ([5], [0.0, 100.0, 1.0, 0.0, 10.0])
      val (wNoRep, g5) = T.randChoice {n = 5, k = 3, replace = false, weights = SOME wNoRepT} g4
      val wNoRepSorted = T.toList (T.sort {axis = 0, descending = false} wNoRep)

      (* Weighted huge/tiny scales *)
      val wHuge = T.fromList D.f64 ([2], [1.0e200, 3.0e200])
      val (wHugeRes, g6) = T.randChoice {n = 2, k = 20, replace = true, weights = SOME wHuge} g5
      val wExtremeRatio = T.fromList D.f64 ([3], [1.0e200, 1.0e~200, 1.0e~180])
      val (wExtNoRep, g6b) = T.randChoice {n = 3, k = 3, replace = false, weights = SOME wExtremeRatio} g6
      val wExtSorted = T.toList (T.sort {axis = 0, descending = false} wExtNoRep)

      (* Empty k = 0 cases *)
      val (emp0, g7) = T.randChoice {n = 0, k = 0, replace = false, weights = NONE} g6b
      val (empW, _) = T.randChoice {n = 3, k = 0, replace = false, weights = SOME (T.ones D.f64 [3])} g7

      val nan = 0.0 / 0.0
      fun isInvalidErr (E.TensorError {code = E.InvalidShape, ...}) = true | isInvalidErr _ = false
      fun isShapeErr (E.TensorError {code = E.ShapeMismatch, ...}) = true | isShapeErr _ = false
      fun isNonFinErr (E.TensorError {code = E.NonFiniteInput, ...}) = true | isNonFinErr _ = false
    in
      check ("randChoice unweighted replace deterministic and in [0, n)",
        T.shape uRep = [12]
        andalso uRepList = T.toList uRepDup
        andalso List.all (fn v => v >= Int64.fromInt 0 andalso v < Int64.fromInt 5) uRepList);
      check ("randChoice unweighted without replace full permutation",
        uNoRepSorted = List.tabulate (10, Int64.fromInt));
      check ("randChoice sparse Floyd without replace produces 25 distinct indices in [0, 10000)",
        T.shape floyd = [25]
        andalso allDistinctSorted floydSorted
        andalso List.all (fn v => v >= Int64.fromInt 0 andalso v < Int64.fromInt 10000) floydSorted);
      check ("randChoice weighted with replacement excludes 0 weights & matches proportions",
        c0 = 0 andalso c3 = 0 andalso c1 + c2 = 1000
        andalso c1 > 50 andalso c1 < 160 andalso c2 > 840);
      check ("randChoice Efraimidis-Spirakis selects all 3 positive-weight indices",
        wNoRepSorted = [Int64.fromInt 1, Int64.fromInt 2, Int64.fromInt 4]);
      check ("randChoice handles huge weights without overflow",
        T.shape wHugeRes = [20]
        andalso List.all (fn v => v = Int64.fromInt 0 orelse v = Int64.fromInt 1) (T.toList wHugeRes));
      check ("randChoice weighted without replacement handles 1e200 vs 1e-200 ratio",
        wExtSorted = [Int64.fromInt 0, Int64.fromInt 1, Int64.fromInt 2]);
      check ("randChoice k=0 returns empty [0]",
        T.shape emp0 = [0] andalso T.shape empW = [0]);
      Expect.raises ("randChoice negative n", isInvalidErr,
        fn () => T.randChoice {n = ~1, k = 0, replace = true, weights = NONE} g0);
      Expect.raises ("randChoice k > n without replace", isInvalidErr,
        fn () => T.randChoice {n = 3, k = 4, replace = false, weights = NONE} g0);
      Expect.raises ("randChoice n = 0, k = 1", isInvalidErr,
        fn () => T.randChoice {n = 0, k = 1, replace = true, weights = NONE} g0);
      Expect.raises ("randChoice weights shape mismatch", isShapeErr,
        fn () => T.randChoice {n = 3, k = 1, replace = true, weights = SOME (T.ones D.f64 [4])} g0);
      Expect.raises ("randChoice NaN weights", isNonFinErr,
        fn () => T.randChoice {n = 2, k = 1, replace = true, weights = SOME (T.fromList D.f64 ([2], [1.0, nan]))} g0);
      Expect.raises ("randChoice negative weight", isInvalidErr,
        fn () => T.randChoice {n = 2, k = 1, replace = true, weights = SOME (T.fromList D.f64 ([2], [1.0, ~0.1]))} g0);
      Expect.raises ("randChoice all-zero weights", isInvalidErr,
        fn () => T.randChoice {n = 3, k = 1, replace = true, weights = SOME (T.zeros D.f64 [3])} g0);
      Expect.raises ("randChoice too few positive weights without replace", isInvalidErr,
        fn () => T.randChoice {n = 3, k = 2, replace = false, weights = SOME (T.fromList D.f64 ([3], [1.0, 0.0, 0.0]))} g0)
    end

  val tests =
    Test.describe "tensor/cdist_pdist"
      [Test.it "all-metrics-cdist-and-pdist" testAllMetricsCdistAndPdist,
       Test.it "cancellation-guard-and-overflow" testCancellationGuardAndOverflow,
       Test.it "non-contiguous-and-empty" testNonContiguousAndEmpty,
       Test.it "blas-hook-and-unwind" testBlasHookAndUnwind,
       Test.it "validation-errors" testValidationErrors,
       Test.it "rand-choice" testRandChoice]
end

structure TensorCdistPdistTestsMain =
  Main (struct val name = "tensor/cdist_pdist" val tests = TensorCdistPdistTests.tests end)
val () = TensorCdistPdistTestsMain.main ()
