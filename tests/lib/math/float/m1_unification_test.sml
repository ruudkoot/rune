(* libraries: test/unit tensor math/float *)
(* Tests for M1b lower-layer unification in lib/math: unboxed SparseLinAlg
   CSR operations/tensor bridges, L-BFGS-B, OWL-QN, and Tensor.f64 optimizers. *)
structure MathM1UnificationTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps : real, u : real vector, v : real vector) : bool =
    Vector.length u = Vector.length v
    andalso List.all (fn i => approx (eps, Vector.sub (u, i), Vector.sub (v, i)))
      (List.tabulate (Vector.length u, fn i => i))

  fun rvApprox (eps : real, u : RealVector.vector, v : RealVector.vector) : bool =
    RealVector.length u = RealVector.length v
    andalso List.all (fn i => approx (eps, RealVector.sub (u, i), RealVector.sub (v, i)))
      (List.tabulate (RealVector.length u, fn i => i))

  fun entriesApprox (eps : real, actual : (int * real) list, expected : (int * real) list) : bool =
    List.length actual = List.length expected
    andalso ListPair.all (fn ((c1, v1), (c2, v2)) => c1 = c2 andalso approx (eps, v1, v2)) (actual, expected)

  fun tensorApprox (eps : real, a : Tensor.f64, b : Tensor.f64) : bool =
    Tensor.shape a = Tensor.shape b
    andalso Tensor.allClose {rtol = 0.0, atol = eps, equalNan = false} (a, b)

  fun isOptError (Optimize.OptimizationError _) = true
    | isOptError _ = false

  fun isDimMismatch (LinAlg.DimensionMismatch _) = true
    | isDimMismatch _ = false

  fun testSparseUnboxedAndTensorOps () =
    let
      (* 1. fromCsrReal (canonical and non-canonical) + accessors *)
      val valsRv = RealVector.fromList [2.0, ~1.5, 4.0, 3.0]
      val a = SparseLinAlg.fromCsrReal {
        rows = 3, cols = 4,
        rowPtr = Vector.fromList [0, 2, 2, 4],
        colIdx = Vector.fromList [0, 3, 1, 2],
        values = valsRv
      }
      val aNonCanon = SparseLinAlg.fromCsrReal {
        rows = 2, cols = 3,
        rowPtr = Vector.fromList [0, 3, 4],
        colIdx = Vector.fromList [2, 0, 2, 1],
        values = RealVector.fromList [1.5, 5.0, 2.5, ~3.0]
      }
      val nan = 0.0 / 0.0

      (* 2. rowEntries and sliceRows *)
      val r0 = SparseLinAlg.rowEntries (a, 0)
      val r1 = SparseLinAlg.rowEntries (a, 1)
      val r2 = SparseLinAlg.rowEntries (a, 2)
      val sliced = SparseLinAlg.sliceRows (a, Vector.fromList [2, 0, 2])
      val emptySlice = SparseLinAlg.sliceRows (a, Vector.fromList [])

      (* 3. scaleRows, scaleCols, colNormsSq *)
      val rowW = Tensor.fromList TensorDtype.f64 ([3], [2.0, ~3.0, 0.5])
      (* Non-contiguous 1-D tensor view with step 2 *)
      val colWRaw = Tensor.fromList TensorDtype.f64 ([8], [1.0, 99.0, 2.0, 99.0, ~1.0, 99.0, 4.0, 99.0])
      val colW = Tensor.slice (colWRaw, [Tensor.Range {start = NONE, stop = NONE, step = SOME 2}])
      val scaledR = SparseLinAlg.scaleRows (a, rowW)
      val scaledC = SparseLinAlg.scaleCols (a, colW)
      val normsSq = SparseLinAlg.colNormsSq a
      val expectedNormsSq = Tensor.fromList TensorDtype.f64 ([4], [4.0, 16.0, 9.0, 2.25])

      (* 4. toTensor and fromTensor *)
      val aDense = SparseLinAlg.toTensor a
      val expectedDense = Tensor.fromList TensorDtype.f64 ([3, 4], [
        2.0, 0.0, 0.0, ~1.5,
        0.0, 0.0, 0.0,  0.0,
        0.0, 4.0, 3.0,  0.0
      ])
      val roundtrip = SparseLinAlg.fromTensor {tol = 0.0} aDense
      val thresholded = SparseLinAlg.fromTensor {tol = 2.5} aDense
      (* Non-contiguous 2-D transposed tensor *)
      val tBase = Tensor.fromList TensorDtype.f64 ([3, 2], [1.0, 0.0, 2.0, ~4.0, 0.0, 5.0])
      val tView = Tensor.transpose2d tBase
      val fromView = SparseLinAlg.fromTensor {tol = 0.0} tView

      (* 5. matMulDense and matMulDenseT (including non-contiguous RHS) *)
      val xMat = Tensor.fromList TensorDtype.f64 ([4, 2], [
        1.0, 2.0,
        ~1.0, 0.5,
        3.0, ~2.0,
        4.0, 1.0
      ])
      val ax = SparseLinAlg.matMulDense (a, xMat)
      val expectedAx = Blas.matmul (aDense, xMat)

      val yBase = Tensor.fromList TensorDtype.f64 ([2, 3], [
        1.0, ~2.0, 0.5,
        3.0,  4.0, ~1.0
      ])
      val yMat = Tensor.transpose2d yBase (* shape [3, 2], non-contiguous *)
      val aty = SparseLinAlg.matMulDenseT (a, yMat)
      val expectedAty = Blas.matmul (Tensor.transpose2d aDense, yMat)

      (* Zero-column dense RHS *)
      val xZeroK = Tensor.zeros TensorDtype.f64 [4, 0]
      val axZeroK = SparseLinAlg.matMulDense (a, xZeroK)
    in
      check ("rowPtr accessor", SparseLinAlg.rowPtr a = Vector.fromList [0, 2, 2, 4]);
      check ("colIdx accessor", SparseLinAlg.colIdx a = Vector.fromList [0, 3, 1, 2]);
      check ("valuesReal accessor", rvApprox (1.0e~15, SparseLinAlg.valuesReal a, valsRv));
      check ("fromCsrReal canonicalizes duplicates",
        SparseLinAlg.nnz aNonCanon = 3
        andalso entriesApprox (1.0e~15, SparseLinAlg.rowEntries (aNonCanon, 0), [(0, 5.0), (2, 4.0)])
        andalso entriesApprox (1.0e~15, SparseLinAlg.rowEntries (aNonCanon, 1), [(1, ~3.0)]));
      check ("rowEntries",
        entriesApprox (1.0e~15, r0, [(0, 2.0), (3, ~1.5)])
        andalso entriesApprox (1.0e~15, r1, [])
        andalso entriesApprox (1.0e~15, r2, [(1, 4.0), (2, 3.0)]));
      check ("sliceRows preserves order and duplicates",
        SparseLinAlg.rows sliced = 3
        andalso SparseLinAlg.cols sliced = 4
        andalso SparseLinAlg.nnz sliced = 6
        andalso entriesApprox (1.0e~15, SparseLinAlg.rowEntries (sliced, 0), [(1, 4.0), (2, 3.0)])
        andalso entriesApprox (1.0e~15, SparseLinAlg.rowEntries (sliced, 1), [(0, 2.0), (3, ~1.5)])
        andalso entriesApprox (1.0e~15, SparseLinAlg.rowEntries (sliced, 2), [(1, 4.0), (2, 3.0)]));
      check ("sliceRows empty",
        SparseLinAlg.rows emptySlice = 0
        andalso SparseLinAlg.cols emptySlice = 4
        andalso SparseLinAlg.nnz emptySlice = 0);
      check ("scaleRows",
        tensorApprox (1.0e~14, SparseLinAlg.toTensor scaledR,
          Tensor.fromList TensorDtype.f64 ([3, 4], [
            4.0, 0.0, 0.0, ~3.0,
            0.0, 0.0, 0.0,  0.0,
            0.0, 2.0, 1.5,  0.0
          ])));
      check ("scaleCols with non-contiguous weights",
        tensorApprox (1.0e~14, SparseLinAlg.toTensor scaledC,
          Tensor.fromList TensorDtype.f64 ([3, 4], [
            2.0, 0.0,  0.0, ~6.0,
            0.0, 0.0,  0.0,  0.0,
            0.0, 8.0, ~3.0,  0.0
          ])));
      check ("colNormsSq", tensorApprox (1.0e~14, normsSq, expectedNormsSq));
      check ("toTensor", tensorApprox (1.0e~14, aDense, expectedDense));
      check ("fromTensor roundtrip",
        SparseLinAlg.nnz roundtrip = 4
        andalso tensorApprox (1.0e~14, SparseLinAlg.toTensor roundtrip, aDense));
      check ("fromTensor tol=2.5",
        SparseLinAlg.nnz thresholded = 2
        andalso entriesApprox (1.0e~15, SparseLinAlg.rowEntries (thresholded, 0), [])
        andalso entriesApprox (1.0e~15, SparseLinAlg.rowEntries (thresholded, 2), [(1, 4.0), (2, 3.0)]));
      check ("fromTensor handles transposed view",
        tensorApprox (1.0e~14, SparseLinAlg.toTensor fromView, tView));
      check ("matMulDense matches Blas.matmul",
        Tensor.shape ax = [3, 2] andalso tensorApprox (1.0e~13, ax, expectedAx));
      check ("matMulDenseT matches Blas.matmul on transposed view",
        Tensor.shape aty = [4, 2] andalso tensorApprox (1.0e~13, aty, expectedAty));
      check ("matMulDense k=0", Tensor.shape axZeroK = [3, 0]);
      Expect.raises ("rowEntries negative index", fn Subscript => true | _ => false,
        fn () => SparseLinAlg.rowEntries (a, ~1));
      Expect.raises ("rowEntries out of range", fn Subscript => true | _ => false,
        fn () => SparseLinAlg.rowEntries (a, 3));
      Expect.raises ("sliceRows out of range", fn Subscript => true | _ => false,
        fn () => SparseLinAlg.sliceRows (a, Vector.fromList [0, 3]));
      Expect.raises ("fromCsrReal NaN raises Domain", fn Domain => true | _ => false,
        fn () => SparseLinAlg.fromCsrReal {
          rows = 1, cols = 1,
          rowPtr = Vector.fromList [0, 1],
          colIdx = Vector.fromList [0],
          values = RealVector.fromList [nan]
        });
      Expect.raises ("scaleRows length mismatch", isDimMismatch,
        fn () => SparseLinAlg.scaleRows (a, Tensor.ones TensorDtype.f64 [2]));
      Expect.raises ("scaleCols NaN raises Domain", fn Domain => true | _ => false,
        fn () => SparseLinAlg.scaleCols (a, Tensor.fromList TensorDtype.f64 ([4], [1.0, nan, 1.0, 1.0])));
      Expect.raises ("matMulDense wrong rank", isDimMismatch,
        fn () => SparseLinAlg.matMulDense (a, Tensor.ones TensorDtype.f64 [4]));
      Expect.raises ("matMulDenseT NaN raises Domain", fn Domain => true | _ => false,
        fn () => SparseLinAlg.matMulDenseT (a, Tensor.fromList TensorDtype.f64 ([3, 1], [1.0, nan, 2.0])));
      Expect.raises ("fromTensor negative tol raises Domain", fn Domain => true | _ => false,
        fn () => SparseLinAlg.fromTensor {tol = ~0.1} aDense);
      Expect.raises ("fromTensor rank-1 raises DimensionMismatch", isDimMismatch,
        fn () => SparseLinAlg.fromTensor {tol = 0.0} (Tensor.ones TensorDtype.f64 [4]))
    end

  fun rosenObj (v : real vector) : real =
    let
      val x = Vector.sub (v, 0)
      val y = Vector.sub (v, 1)
      val t1 = 1.0 - x
      val t2 = y - x * x
    in
      t1 * t1 + 100.0 * t2 * t2
    end

  fun rosenGrad (v : real vector) : real vector =
    let
      val x = Vector.sub (v, 0)
      val y = Vector.sub (v, 1)
    in
      Vector.fromList [
        ~2.0 * (1.0 - x) - 400.0 * x * (y - x * x),
        200.0 * (y - x * x)
      ]
    end

  fun testLbfgsB () =
    let
      (* 1. Unconstrained equivalence to Optimize.lbfgs *)
      val rUnconB = Optimize.lbfgsB {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [~1.2, 1.0],
        lower = Vector.fromList [NONE, NONE],
        upper = Vector.fromList [NONE, NONE],
        historySize = 7,
        gradTol = 1.0e~10,
        stepTol = 1.0e~12,
        maxIter = 200
      }
      val rUncon = Optimize.lbfgs {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [~1.2, 1.0],
        historySize = 7,
        gradTol = 1.0e~10,
        stepTol = 1.0e~12,
        maxIter = 200
      }

      (* 2. Active bound constraints on Rosenbrock: x in [~2, 1.5], y in [1.5, 3.0] *)
      val loR = Vector.fromList [SOME ~2.0, SOME 1.5]
      val hiR = Vector.fromList [SOME 1.5, SOME 3.0]
      val allFeasible = ref true
      fun checkBoundsVec v =
        let
          val x = Vector.sub (v, 0)
          val y = Vector.sub (v, 1)
        in
          if x < ~2.0 orelse x > 1.5 orelse y < 1.5 orelse y > 3.0 then
            allFeasible := false
          else ()
        end
      val rBoxRosen = Optimize.lbfgsB {
        objective = fn v => (checkBoundsVec v; rosenObj v),
        grad = fn v => (checkBoundsVec v; rosenGrad v),
        initial = Vector.fromList [0.0, 2.0],
        lower = loR,
        upper = hiR,
        historySize = 8,
        gradTol = 1.0e~10,
        stepTol = 1.0e~14,
        maxIter = 200
      }
      val gBox = rosenGrad (#params rBoxRosen)
      val xBox = Vector.sub (#params rBoxRosen, 0)
      val yBox = Vector.sub (#params rBoxRosen, 1)

      (* 3. Mixed bounds + fixed variable + out-of-bounds initial projection *)
      (* min 0.5 * sum_i (i+1) * (x_i - target_i)^2 *)
      val targets = Vector.fromList [3.0, ~4.0, 2.0, 1.5, ~1.0]
      val loMix = Vector.fromList [NONE, SOME ~1.0, SOME 5.0, SOME 0.0, NONE]
      val hiMix = Vector.fromList [SOME 1.2, NONE, SOME 5.0, SOME 3.0, SOME ~2.0]
      val mixFeasible = ref true
      fun checkMixVec v =
        let
          fun chk i =
            if i >= 5 then ()
            else
              let
                val xi = Vector.sub (v, i)
                val loOk = case Vector.sub (loMix, i) of NONE => true | SOME l => xi >= l
                val hiOk = case Vector.sub (hiMix, i) of NONE => true | SOME u => xi <= u
              in
                if not (loOk andalso hiOk) then mixFeasible := false else ();
                chk (i + 1)
              end
        in chk 0 end
      val rMix = Optimize.lbfgsB {
        objective = fn v =>
          (checkMixVec v;
           let
             fun s (i, acc) =
               if i >= 5 then acc
               else
                 let val d = Vector.sub (v, i) - Vector.sub (targets, i)
                 in s (i + 1, acc + 0.5 * Real.fromInt (i + 1) * d * d) end
           in s (0, 0.0) end),
        grad = fn v =>
          (checkMixVec v;
           Vector.tabulate (5, fn i =>
             Real.fromInt (i + 1) * (Vector.sub (v, i) - Vector.sub (targets, i)))),
        initial = Vector.fromList [10.0, ~10.0, 0.0, 1.0, 0.0],
        lower = loMix,
        upper = hiMix,
        historySize = 5,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }
      val expectedMix = Vector.fromList [1.2, ~1.0, 5.0, 1.5, ~2.0]
    in
      check ("lbfgsB unconstrained matches lbfgs",
        #converged rUnconB andalso #converged rUncon
        andalso vecApprox (1.0e~8, #params rUnconB, #params rUncon)
        andalso approx (1.0e~15, #objective rUnconB, #objective rUncon));
      check ("lbfgsB Rosenbrock constrained converged & all iterates feasible",
        #converged rBoxRosen andalso !allFeasible);
      check ("lbfgsB Rosenbrock active lower bound y = 1.5 and KKT optimal",
        approx (1.0e~12, yBox, 1.5)
        andalso xBox >= ~2.0 andalso xBox <= 1.5
        andalso Real.abs (Vector.sub (gBox, 0)) < 1.0e~8
        andalso Vector.sub (gBox, 1) >= ~1.0e~10);
      check ("lbfgsB mixed/fixed bounds exact solution & all iterates feasible",
        #converged rMix andalso !mixFeasible
        andalso vecApprox (1.0e~10, #params rMix, expectedMix));
      Expect.raises ("lbfgsB lower > upper raises", isOptError,
        fn () => Optimize.lbfgsB {
          objective = rosenObj, grad = rosenGrad,
          initial = Vector.fromList [0.0, 0.0],
          lower = Vector.fromList [SOME 2.0, NONE],
          upper = Vector.fromList [SOME 1.0, NONE],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        });
      Expect.raises ("lbfgsB NaN bound raises", isOptError,
        fn () => Optimize.lbfgsB {
          objective = rosenObj, grad = rosenGrad,
          initial = Vector.fromList [0.0, 0.0],
          lower = Vector.fromList [SOME (0.0 / 0.0), NONE],
          upper = Vector.fromList [NONE, NONE],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        });
      Expect.raises ("lbfgsB length mismatch raises", isOptError,
        fn () => Optimize.lbfgsB {
          objective = rosenObj, grad = rosenGrad,
          initial = Vector.fromList [0.0, 0.0],
          lower = Vector.fromList [NONE],
          upper = Vector.fromList [NONE, NONE],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        })
    end

  fun testOwlqn () =
    let
      (* 1. Separable weighted quadratic + L1: exact soft-thresholding certificate *)
      val target = Vector.fromList [3.0, ~2.5, 0.4, ~0.2, 1.8, ~1.2]
      val weights = Vector.fromList [0.5, 1.0, 0.8, 0.2, 0.0, 0.3]
      (* Exact solution: [2.5, ~1.5, 0.0, 0.0, 1.8, ~0.9] *)
      val expected = Vector.fromList [2.5, ~1.5, 0.0, 0.0, 1.8, ~0.9]
      val rSep = Optimize.owlqn {
        objective = fn v =>
          let
            fun s (i, acc) =
              if i >= 6 then acc
              else
                let val d = Vector.sub (v, i) - Vector.sub (target, i)
                in s (i + 1, acc + 0.5 * d * d) end
          in s (0, 0.0) end,
        grad = fn v =>
          Vector.tabulate (6, fn i => Vector.sub (v, i) - Vector.sub (target, i)),
        (* Start from opposite signs to exercise orthant switching *)
        initial = Vector.fromList [~2.0, 2.0, ~1.0, 1.0, ~1.0, 2.0],
        l1Weights = weights,
        historySize = 6,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }

      (* 2. Coupled Ridge + L1 regression: verify exact L1 KKT optimality *)
      (* f(x) = 0.5 * ||A x - b||^2 with A = [[2, 1, 0], [1, 3, 1], [0, 1, 2], [1, 0, 1]] *)
      val aRows = [
        Vector.fromList [2.0, 1.0, 0.0],
        Vector.fromList [1.0, 3.0, 1.0],
        Vector.fromList [0.0, 1.0, 2.0],
        Vector.fromList [1.0, 0.0, 1.0]
      ]
      val bVals = [4.0, 1.0, ~0.2, 1.5]
      fun coupledGrad (v : real vector) : real vector =
        let
          val g = Array.array (3, 0.0)
          fun addRow (row, bi) =
            let
              val res =
                Vector.sub (row, 0) * Vector.sub (v, 0)
                + Vector.sub (row, 1) * Vector.sub (v, 1)
                + Vector.sub (row, 2) * Vector.sub (v, 2)
                - bi
              fun up j =
                if j >= 3 then ()
                else (Array.update (g, j, Array.sub (g, j) + res * Vector.sub (row, j)); up (j + 1))
            in up 0 end
          val () = ListPair.app addRow (aRows, bVals)
        in Array.vector g end
      fun coupledObj (v : real vector) : real =
        let
          fun lp ([], [], acc) = 0.5 * acc
            | lp (row :: rs, bi :: bs, acc) =
                let
                  val res =
                    Vector.sub (row, 0) * Vector.sub (v, 0)
                    + Vector.sub (row, 1) * Vector.sub (v, 1)
                    + Vector.sub (row, 2) * Vector.sub (v, 2)
                    - bi
                in lp (rs, bs, acc + res * res) end
            | lp _ = 0.0
        in lp (aRows, bVals, 0.0) end
      val l1C = Vector.fromList [0.5, 4.0, 1.0]
      val rCoupled = Optimize.owlqn {
        objective = coupledObj,
        grad = coupledGrad,
        initial = Vector.fromList [0.0, 1.0, 0.0],
        l1Weights = l1C,
        historySize = 5,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 200
      }
      val gCoupled = coupledGrad (#params rCoupled)
      val kktOk =
        List.all (fn i =>
          let
            val xi = Vector.sub (#params rCoupled, i)
            val gi = Vector.sub (gCoupled, i)
            val wi = Vector.sub (l1C, i)
          in
            if xi > 0.0 then Real.abs (gi + wi) <= 1.0e~9
            else if xi < 0.0 then Real.abs (gi - wi) <= 1.0e~9
            else Real.abs gi <= wi + 1.0e~9
          end) [0, 1, 2]
    in
      check ("owlqn separable converged", #converged rSep);
      check ("owlqn separable params", vecApprox (1.0e~10, #params rSep, expected));
      check ("owlqn exact sparsity at index 2 and 3",
        Real.== (Vector.sub (#params rSep, 2), 0.0)
        andalso Real.== (Vector.sub (#params rSep, 3), 0.0));
      check ("owlqn coupled converged and satisfies L1 KKT",
        #converged rCoupled andalso kktOk);
      Expect.raises ("owlqn negative l1Weight raises", isOptError,
        fn () => Optimize.owlqn {
          objective = coupledObj, grad = coupledGrad,
          initial = Vector.fromList [0.0, 0.0, 0.0],
          l1Weights = Vector.fromList [0.1, ~0.5, 0.1],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        });
      Expect.raises ("owlqn l1Weights length mismatch raises", isOptError,
        fn () => Optimize.owlqn {
          objective = coupledObj, grad = coupledGrad,
          initial = Vector.fromList [0.0, 0.0, 0.0],
          l1Weights = Vector.fromList [0.1, 0.1],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        })
    end

  fun testTensorOptimizers () =
    let
      (* 1. lbfgsTensor on [2, 3] tensor *)
      val target23 = Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, ~2.0, 0.5, 3.0, ~1.5, 2.0])
      val shapeOkL = ref true
      fun quadObj23 t =
        (if Tensor.shape t <> [2, 3] then shapeOkL := false else ();
         let val d = Tensor.sub (t, target23)
         in 0.5 * Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (d, d))) end)
      fun quadGrad23 t =
        (if Tensor.shape t <> [2, 3] then shapeOkL := false else ();
         Tensor.sub (t, target23))
      val resLbfgsT = Optimize.lbfgsTensor {
        objective = quadObj23,
        grad = quadGrad23,
        initial = Tensor.zeros TensorDtype.f64 [2, 3],
        historySize = 5,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 50
      }

      (* 2. lbfgsBTensor on 3-D [2, 2, 2] tensor with -Inf/+Inf bounds *)
      val target3d = Tensor.fromList TensorDtype.f64 ([2, 2, 2], [
        3.0, ~2.0, 1.5, ~4.0, 0.5, 2.5, ~1.0, 5.0
      ])
      val lo3d = Tensor.fromList TensorDtype.f64 ([2, 2, 2], [
        Real.negInf, ~1.0, 0.0, Real.negInf, 0.5, Real.negInf, ~2.0, 1.0
      ])
      val hi3d = Tensor.fromList TensorDtype.f64 ([2, 2, 2], [
        2.0, Real.posInf, 2.0, ~2.5, 0.5, 2.0, Real.posInf, 3.5
      ])
      val expected3d = Tensor.fromList TensorDtype.f64 ([2, 2, 2], [
        2.0, ~1.0, 1.5, ~4.0, 0.5, 2.0, ~1.0, 3.5
      ])
      val shapeOkB = ref true
      val resLbfgsBT = Optimize.lbfgsBTensor {
        objective = fn t =>
          (if Tensor.shape t <> [2, 2, 2] then shapeOkB := false else ();
           let val d = Tensor.sub (t, target3d)
           in 0.5 * Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (d, d))) end),
        grad = fn t =>
          (if Tensor.shape t <> [2, 2, 2] then shapeOkB := false else ();
           Tensor.sub (t, target3d)),
        initial = Tensor.full TensorDtype.f64 ([2, 2, 2], 1.0),
        lower = SOME lo3d,
        upper = SOME hi3d,
        historySize = 6,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }

      (* 3. owlqnTensor on [3, 2] tensor *)
      val target32 = Tensor.fromList TensorDtype.f64 ([3, 2], [2.0, ~0.3, ~1.5, 0.1, 3.0, ~2.0])
      val l1w32 = Tensor.fromList TensorDtype.f64 ([3, 2], [0.5, 0.5, 0.5, 0.5, 0.0, 1.0])
      val expected32 = Tensor.fromList TensorDtype.f64 ([3, 2], [1.5, 0.0, ~1.0, 0.0, 3.0, ~1.0])
      val shapeOkO = ref true
      val resOwlqnT = Optimize.owlqnTensor {
        objective = fn t =>
          (if Tensor.shape t <> [3, 2] then shapeOkO := false else ();
           let val d = Tensor.sub (t, target32)
           in 0.5 * Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (d, d))) end),
        grad = fn t =>
          (if Tensor.shape t <> [3, 2] then shapeOkO := false else ();
           Tensor.sub (t, target32)),
        initial = Tensor.full TensorDtype.f64 ([3, 2], ~0.5),
        l1Weights = l1w32,
        historySize = 6,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }

      (* 4. conjugateGradientTensor on non-contiguous transposed [2, 3] tensor *)
      val weights23 = Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val initTrans = Tensor.transpose2d (Tensor.zeros TensorDtype.f64 [3, 2]) (* shape [2, 3], non-contiguous *)
      val shapeOkC = ref true
      val resCgT = Optimize.conjugateGradientTensor {
        objective = fn t =>
          (if Tensor.shape t <> [2, 3] then shapeOkC := false else ();
           let val d = Tensor.sub (t, target23)
           in 0.5 * Tensor.item (Tensor.sum {axes = NONE, keepdims = false} (Tensor.mul (weights23, Tensor.mul (d, d)))) end),
        grad = fn t =>
          (if Tensor.shape t <> [2, 3] then shapeOkC := false else ();
           Tensor.mul (weights23, Tensor.sub (t, target23))),
        initial = initTrans,
        gradTol = 1.0e~10,
        maxIter = 100
      }
    in
      check ("lbfgsTensor converged & preserved [2, 3] shape",
        #converged resLbfgsT andalso !shapeOkL
        andalso Tensor.shape (#params resLbfgsT) = [2, 3]
        andalso tensorApprox (1.0e~10, #params resLbfgsT, target23));
      check ("lbfgsBTensor converged & preserved [2, 2, 2] shape",
        #converged resLbfgsBT andalso !shapeOkB
        andalso Tensor.shape (#params resLbfgsBT) = [2, 2, 2]
        andalso tensorApprox (1.0e~10, #params resLbfgsBT, expected3d));
      check ("owlqnTensor converged, preserved [3, 2] shape, exact sparsity",
        #converged resOwlqnT andalso !shapeOkO
        andalso Tensor.shape (#params resOwlqnT) = [3, 2]
        andalso tensorApprox (1.0e~10, #params resOwlqnT, expected32)
        andalso Real.== (Tensor.get (#params resOwlqnT, [0, 1]), 0.0)
        andalso Real.== (Tensor.get (#params resOwlqnT, [1, 1]), 0.0));
      check ("conjugateGradientTensor converged on non-contiguous [2, 3] initial",
        #converged resCgT andalso !shapeOkC
        andalso Tensor.shape (#params resCgT) = [2, 3]
        andalso tensorApprox (1.0e~9, #params resCgT, target23));
      Expect.raises ("lbfgsTensor empty tensor raises", isOptError,
        fn () => Optimize.lbfgsTensor {
          objective = fn _ => 0.0,
          grad = fn t => t,
          initial = Tensor.zeros TensorDtype.f64 [0, 3],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      Expect.raises ("lbfgsTensor gradient shape mismatch raises", isOptError,
        fn () => Optimize.lbfgsTensor {
          objective = quadObj23,
          grad = fn _ => Tensor.zeros TensorDtype.f64 [3, 2],
          initial = Tensor.zeros TensorDtype.f64 [2, 3],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      Expect.raises ("lbfgsBTensor bound shape mismatch raises", isOptError,
        fn () => Optimize.lbfgsBTensor {
          objective = quadObj23, grad = quadGrad23,
          initial = Tensor.zeros TensorDtype.f64 [2, 3],
          lower = SOME (Tensor.zeros TensorDtype.f64 [6]),
          upper = NONE,
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      Expect.raises ("owlqnTensor negative l1Weight raises", isOptError,
        fn () => Optimize.owlqnTensor {
          objective = quadObj23, grad = quadGrad23,
          initial = Tensor.zeros TensorDtype.f64 [2, 3],
          l1Weights = Tensor.full TensorDtype.f64 ([2, 3], ~1.0),
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        })
    end

  val tests =
    Test.describe "math/m1_unification"
      [Test.it "sparse-unboxed-and-tensor-ops" testSparseUnboxedAndTensorOps,
       Test.it "lbfgs-b" testLbfgsB,
       Test.it "owlqn" testOwlqn,
       Test.it "tensor-optimizers" testTensorOptimizers]
end

structure MathM1UnificationTestsMain =
  Main (struct val name = "math/m1_unification" val tests = MathM1UnificationTests.tests end)
val () = MathM1UnificationTestsMain.main ()
