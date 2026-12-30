(* libraries: test/unit random math/algebra math/float tensor *)
(* Black-box acceptance tests for `TensorOptimize` (`lbfgs`, `lbfgsB`, `owlqn`,
   `conjugateGradient`) and `Lapack.svd3x3`. *)
structure TensorOptimizeTests =
struct
  structure E = TensorError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure L = Lapack
  structure O = TensorOptimize

  val check = Expect.that
  val eps64 = 2.220446049250313e~16

  fun froF64 (a : T.f64) : real =
    T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false} a)

  fun tensorApprox (tol : real, a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b andalso T.allClose {rtol = tol, atol = tol, equalNan = false} (a, b)

  fun expectTensorErr (label, expectedCode, f) =
    Expect.raises (label,
      fn E.TensorError {code, ...} => code = expectedCode | _ => false,
      f)

  fun testTensorOptimizers () =
    let
      (* 1. lbfgs on [2, 3] tensor *)
      val target23 = T.fromList D.f64 ([2, 3], [1.0, ~2.0, 0.5, 3.0, ~1.5, 2.0])
      val shapeOkL = ref true
      fun quadObj23 t =
        (if T.shape t <> [2, 3] then shapeOkL := false else ();
         let val d = T.sub (t, target23)
         in 0.5 * T.item (T.sum {axes = NONE, keepdims = false} (T.mul (d, d))) end)
      fun quadGrad23 t =
        (if T.shape t <> [2, 3] then shapeOkL := false else ();
         T.sub (t, target23))
      val resLbfgs = O.lbfgs {
        objective = quadObj23,
        grad = quadGrad23,
        initial = T.zeros D.f64 [2, 3],
        historySize = 5,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 50
      }

      (* 2. lbfgsB on 3-D [2, 2, 2] tensor with real option vector bounds *)
      val target3d = T.fromList D.f64 ([2, 2, 2], [
        3.0, ~2.0, 1.5, ~4.0, 0.5, 2.5, ~1.0, 5.0
      ])
      val loVec = Vector.fromList [
        NONE, SOME ~1.0, SOME 0.0, NONE, SOME 0.5, NONE, SOME ~2.0, SOME 1.0
      ]
      val hiVec = Vector.fromList [
        SOME 2.0, NONE, SOME 2.0, SOME ~2.5, SOME 0.5, SOME 2.0, NONE, SOME 3.5
      ]
      val expected3d = T.fromList D.f64 ([2, 2, 2], [
        2.0, ~1.0, 1.5, ~4.0, 0.5, 2.0, ~1.0, 3.5
      ])
      val shapeOkB = ref true
      val resLbfgsB = O.lbfgsB {
        objective = fn t =>
          (if T.shape t <> [2, 2, 2] then shapeOkB := false else ();
           let val d = T.sub (t, target3d)
           in 0.5 * T.item (T.sum {axes = NONE, keepdims = false} (T.mul (d, d))) end),
        grad = fn t =>
          (if T.shape t <> [2, 2, 2] then shapeOkB := false else ();
           T.sub (t, target3d)),
        initial = T.full D.f64 ([2, 2, 2], 1.0),
        lower = loVec,
        upper = hiVec,
        historySize = 6,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }

      (* 3. owlqn on [3, 2] tensor *)
      val target32 = T.fromList D.f64 ([3, 2], [2.0, ~0.3, ~1.5, 0.1, 3.0, ~2.0])
      val l1w32 = T.fromList D.f64 ([3, 2], [0.5, 0.5, 0.5, 0.5, 0.0, 1.0])
      val expected32 = T.fromList D.f64 ([3, 2], [1.5, 0.0, ~1.0, 0.0, 3.0, ~1.0])
      val shapeOkO = ref true
      val resOwlqn = O.owlqn {
        objective = fn t =>
          (if T.shape t <> [3, 2] then shapeOkO := false else ();
           let val d = T.sub (t, target32)
           in 0.5 * T.item (T.sum {axes = NONE, keepdims = false} (T.mul (d, d))) end),
        grad = fn t =>
          (if T.shape t <> [3, 2] then shapeOkO := false else ();
           T.sub (t, target32)),
        initial = T.full D.f64 ([3, 2], ~0.5),
        l1Weights = l1w32,
        historySize = 6,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }

      (* 4. conjugateGradient on non-contiguous transposed [2, 3] tensor *)
      val weights23 = T.fromList D.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])
      val initTrans = T.transpose2d (T.zeros D.f64 [3, 2])
      val shapeOkC = ref true
      val resCg = O.conjugateGradient {
        objective = fn t =>
          (if T.shape t <> [2, 3] then shapeOkC := false else ();
           let val d = T.sub (t, target23)
           in 0.5 * T.item (T.sum {axes = NONE, keepdims = false} (T.mul (weights23, T.mul (d, d)))) end),
        grad = fn t =>
          (if T.shape t <> [2, 3] then shapeOkC := false else ();
           T.mul (weights23, T.sub (t, target23))),
        initial = initTrans,
        gradTol = 1.0e~10,
        maxIter = 100
      }
    in
      check ("lbfgs converged & preserved [2, 3] shape",
        #converged resLbfgs andalso !shapeOkL
        andalso T.shape (#params resLbfgs) = [2, 3]
        andalso tensorApprox (1.0e~10, #params resLbfgs, target23));
      check ("lbfgsB converged & preserved [2, 2, 2] shape",
        #converged resLbfgsB andalso !shapeOkB
        andalso T.shape (#params resLbfgsB) = [2, 2, 2]
        andalso tensorApprox (1.0e~10, #params resLbfgsB, expected3d));
      check ("owlqn converged, preserved [3, 2] shape, exact sparsity",
        #converged resOwlqn andalso !shapeOkO
        andalso T.shape (#params resOwlqn) = [3, 2]
        andalso tensorApprox (1.0e~10, #params resOwlqn, expected32)
        andalso Real.== (T.get (#params resOwlqn, [0, 1]), 0.0)
        andalso Real.== (T.get (#params resOwlqn, [1, 1]), 0.0));
      check ("conjugateGradient converged on non-contiguous [2, 3] initial",
        #converged resCg andalso !shapeOkC
        andalso T.shape (#params resCg) = [2, 3]
        andalso tensorApprox (1.0e~9, #params resCg, target23));
      expectTensorErr ("lbfgs empty tensor raises InvalidShape", E.InvalidShape,
        fn () => O.lbfgs {
          objective = fn _ => 0.0,
          grad = fn t => t,
          initial = T.zeros D.f64 [0, 3],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      expectTensorErr ("lbfgs non-finite initial raises NonFiniteInput", E.NonFiniteInput,
        fn () => O.lbfgs {
          objective = fn _ => 0.0,
          grad = fn t => t,
          initial = T.fromList D.f64 ([2], [1.0, 0.0 / 0.0]),
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      expectTensorErr ("lbfgs gradient shape mismatch raises ShapeMismatch", E.ShapeMismatch,
        fn () => O.lbfgs {
          objective = quadObj23,
          grad = fn _ => T.zeros D.f64 [3, 2],
          initial = T.zeros D.f64 [2, 3],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      expectTensorErr ("lbfgsB bound length mismatch raises ShapeMismatch", E.ShapeMismatch,
        fn () => O.lbfgsB {
          objective = quadObj23, grad = quadGrad23,
          initial = T.zeros D.f64 [2, 3],
          lower = Vector.fromList [NONE, NONE],
          upper = Vector.tabulate (6, fn _ => NONE),
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      expectTensorErr ("lbfgsB lower > upper raises InvalidShape", E.InvalidShape,
        fn () => O.lbfgsB {
          objective = quadObj23, grad = quadGrad23,
          initial = T.zeros D.f64 [2, 3],
          lower = Vector.fromList [SOME 2.0, NONE, NONE, NONE, NONE, NONE],
          upper = Vector.fromList [SOME 1.0, NONE, NONE, NONE, NONE, NONE],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      expectTensorErr ("owlqn negative l1Weight raises InvalidShape", E.InvalidShape,
        fn () => O.owlqn {
          objective = quadObj23, grad = quadGrad23,
          initial = T.zeros D.f64 [2, 3],
          l1Weights = T.full D.f64 ([2, 3], ~1.0),
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      expectTensorErr ("lbfgs historySize = 0 raises TensorError.Error (InvalidShape)", E.InvalidShape,
        fn () => O.lbfgs {
          objective = quadObj23, grad = quadGrad23,
          initial = T.zeros D.f64 [2, 3],
          historySize = 0, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
        });
      Expect.raises ("lbfgs negative maxIter raises canonical TensorError.Error",
        fn E.Error {code = E.InvalidShape, ...} => true | _ => false,
        fn () => O.lbfgs {
          objective = quadObj23, grad = quadGrad23,
          initial = T.zeros D.f64 [2, 3],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = ~1
        });
      Expect.raises ("conjugateGradient negative gradTol raises canonical TensorError.Error",
        fn E.Error {code = E.InvalidShape, ...} => true | _ => false,
        fn () => O.conjugateGradient {
          objective = quadObj23, grad = quadGrad23,
          initial = T.zeros D.f64 [2, 3],
          gradTol = ~1.0, maxIter = 10
        });
      (* 5. Backtracking out of non-finite trial steps (log-barrier f(x) = x - 0.1*ln(x),
            minimum at x = 0.1; from x0 = 0.5, initial step jumps to x = -0.3 -> NaN) *)
      let
        val nan = 0.0 / 0.0
        fun logBarrierObj t =
          let val x = T.item t
          in if x <= 0.0 then nan else x - 0.1 * Math.ln x end
        fun logBarrierGrad t =
          let val x = T.item t
          in T.scalar D.f64 (if x <= 0.0 then nan else 1.0 - 0.1 / x) end
        val lbLbfgs = O.lbfgs {
          objective = logBarrierObj, grad = logBarrierGrad,
          initial = T.scalar D.f64 0.5,
          historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~14, maxIter = 50
        }
        val lbCg = O.conjugateGradient {
          objective = logBarrierObj, grad = logBarrierGrad,
          initial = T.scalar D.f64 0.5,
          gradTol = 1.0e~10, maxIter = 50
        }
        val lbBox = O.lbfgsB {
          objective = logBarrierObj, grad = logBarrierGrad,
          initial = T.scalar D.f64 0.5,
          lower = Vector.fromList [NONE],
          upper = Vector.fromList [SOME 2.0],
          historySize = 5, gradTol = 1.0e~10, stepTol = 1.0e~14, maxIter = 50
        }
      in
        check ("lbfgs backtracks past non-finite trial step on 0-D log-barrier",
          #converged lbLbfgs andalso T.shape (#params lbLbfgs) = []
          andalso Real.abs (T.item (#params lbLbfgs) - 0.1) < 1.0e~9);
        check ("conjugateGradient backtracks past non-finite trial step on 0-D log-barrier",
          #converged lbCg andalso T.shape (#params lbCg) = []
          andalso Real.abs (T.item (#params lbCg) - 0.1) < 1.0e~9);
        check ("lbfgsB backtracks past non-finite trial step on 0-D log-barrier",
          #converged lbBox andalso T.shape (#params lbBox) = []
          andalso Real.abs (T.item (#params lbBox) - 0.1) < 1.0e~9);
        expectTensorErr ("lbfgs initial non-finite objective still raises NonFiniteInput", E.NonFiniteInput,
          fn () => O.lbfgs {
            objective = fn _ => nan, grad = fn t => t,
            initial = T.scalar D.f64 1.0,
            historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 10
          })
      end
    end

  fun testLapackSvd3x3 () =
    let
      fun mat3 (r0, r1, r2) = T.fromList D.f64 ([3, 3], r0 @ r1 @ r2)
      val id3 = T.identity D.f64 3
      fun checkSvd3 (label : string, a : T.f64) : unit =
        let
          val {u, s = (s1, s2, s3), vt} = L.svd3x3 a
          val sm = T.fromList D.f64 ([3, 3], [s1, 0.0, 0.0, 0.0, s2, 0.0, 0.0, 0.0, s3])
          val recA = B.matmul (B.matmul (u, sm), vt)
          val utu = B.matmul (T.transpose2d u, u)
          val vtv = B.matmul (vt, T.transpose2d vt)
          val sc = Real.max (1.0, froF64 a)
        in
          check (label ^ " shapes [3, 3]", T.shape u = [3, 3] andalso T.shape vt = [3, 3]);
          check (label ^ " s1 >= s2 >= s3 >= 0", s1 >= s2 andalso s2 >= s3 andalso s3 >= 0.0);
          check (label ^ " U^T U = I & Vt Vt^T = I",
            froF64 (T.sub (utu, id3)) <= 100.0 * eps64
            andalso froF64 (T.sub (vtv, id3)) <= 100.0 * eps64);
          check (label ^ " U S Vt = A",
            froF64 (T.sub (recA, a)) <= 200.0 * sc * eps64)
        end

      val aGen = mat3 ([1.2, ~0.5, 2.3], [0.7, 3.1, ~1.4], [~2.0, 0.8, 1.5])
      val aDiag = mat3 ([~2.0, 0.0, 0.0], [0.0, 0.5, 0.0], [0.0, 0.0, 4.0])
      val aZero = T.zeros D.f64 [3, 3]
      val aRank2 = mat3 ([1.0, 2.0, 3.0], [2.0, 4.0, 6.0], [0.0, 1.0, ~1.0])
      val aRank1 = mat3 ([1.0, ~2.0, 3.0], [2.0, ~4.0, 6.0], [~1.0, 2.0, ~3.0])
      val aMult = mat3 ([5.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, ~5.0])
      val aHuge = T.map D.f64 (fn x => x * 1.0e200) aGen
      val aTiny = T.map D.f64 (fn x => x * 1.0e~200) aGen

      val svdDiag = L.svd3x3 aDiag
      val svdRank2 = L.svd3x3 aRank2
      val svdRank1 = L.svd3x3 aRank1
      val svdMult = L.svd3x3 aMult
      val svdTiny = L.svd3x3 aTiny
    in
      checkSvd3 ("svd3x3 general", aGen);
      checkSvd3 ("svd3x3 diag", aDiag);
      checkSvd3 ("svd3x3 zero", aZero);
      checkSvd3 ("svd3x3 rank2", aRank2);
      checkSvd3 ("svd3x3 rank1", aRank1);
      checkSvd3 ("svd3x3 repeated", aMult);
      checkSvd3 ("svd3x3 huge", aHuge);
      checkSvd3 ("svd3x3 tiny", aTiny);
      check ("svd3x3 diag values [4, 2, 0.5]",
        Real.abs (#1 (#s svdDiag) - 4.0) < 1.0e~12
        andalso Real.abs (#2 (#s svdDiag) - 2.0) < 1.0e~12
        andalso Real.abs (#3 (#s svdDiag) - 0.5) < 1.0e~12);
      check ("svd3x3 rank2 has zero s3", #3 (#s svdRank2) < 1.0e~13);
      check ("svd3x3 rank1 has zero s2, s3", #2 (#s svdRank1) < 1.0e~13 andalso #3 (#s svdRank1) < 1.0e~13);
      check ("svd3x3 repeated [5, 5, 1]",
        Real.abs (#1 (#s svdMult) - 5.0) < 1.0e~12
        andalso Real.abs (#2 (#s svdMult) - 5.0) < 1.0e~12
        andalso Real.abs (#3 (#s svdMult) - 1.0) < 1.0e~12);
      check ("svd3x3 tiny positive s1", #1 (#s svdTiny) > 1.0e~205);
      expectTensorErr ("svd3x3 2x3 raises ShapeMismatch", E.ShapeMismatch,
        fn () => L.svd3x3 (T.ones D.f64 [2, 3]));
      expectTensorErr ("svd3x3 4x4 raises ShapeMismatch", E.ShapeMismatch,
        fn () => L.svd3x3 (T.identity D.f64 4));
      expectTensorErr ("svd3x3 NaN raises NonFiniteInput", E.NonFiniteInput,
        fn () => L.svd3x3 (mat3 ([1.0, 0.0, 0.0], [0.0, 0.0 / 0.0, 0.0], [0.0, 0.0, 1.0])))
    end

  val tests =
    Test.describe "tensor/optimize"
      [Test.it "tensor-optimize" testTensorOptimizers,
       Test.it "lapack-svd3x3" testLapackSvd3x3]
end

structure TensorOptimizeTestsMain =
  Main (struct val name = "tensor/optimize" val tests = TensorOptimizeTests.tests end)
val () = TensorOptimizeTestsMain.main ()
