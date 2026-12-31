(* libraries: test/unit math/float math/algebra *)
(* Tests for lower-layer unification in lib/math/float: L-BFGS-B and OWL-QN
   over RealVector.vector, unified on MathError.Error. *)
structure MathM1UnificationTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps : real, u : RealVector.vector, v : RealVector.vector) : bool =
    RealVector.length u = RealVector.length v
    andalso List.all (fn i => approx (eps, RealVector.sub (u, i), RealVector.sub (v, i)))
      (List.tabulate (RealVector.length u, fn i => i))

  fun isDomainError (MathError.Error {kind = MathError.Domain, ...}) = true
    | isDomainError _ = false

  fun isDimError (MathError.Error {kind = MathError.DimensionMismatch, ...}) = true
    | isDimError _ = false

  fun rosenObj (v : RealVector.vector) : real =
    let
      val x = RealVector.sub (v, 0)
      val y = RealVector.sub (v, 1)
      val t1 = 1.0 - x
      val t2 = y - x * x
    in
      t1 * t1 + 100.0 * t2 * t2
    end

  fun rosenGrad (v : RealVector.vector) : RealVector.vector =
    let
      val x = RealVector.sub (v, 0)
      val y = RealVector.sub (v, 1)
    in
      RealVector.fromList [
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
        initial = RealVector.fromList [~1.2, 1.0],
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
        initial = RealVector.fromList [~1.2, 1.0],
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
          val x = RealVector.sub (v, 0)
          val y = RealVector.sub (v, 1)
        in
          if x < ~2.0 orelse x > 1.5 orelse y < 1.5 orelse y > 3.0 then
            allFeasible := false
          else ()
        end
      val rBoxRosen = Optimize.lbfgsB {
        objective = fn v => (checkBoundsVec v; rosenObj v),
        grad = fn v => (checkBoundsVec v; rosenGrad v),
        initial = RealVector.fromList [0.0, 2.0],
        lower = loR,
        upper = hiR,
        historySize = 8,
        gradTol = 1.0e~10,
        stepTol = 1.0e~14,
        maxIter = 200
      }
      val gBox = rosenGrad (#params rBoxRosen)
      val xBox = RealVector.sub (#params rBoxRosen, 0)
      val yBox = RealVector.sub (#params rBoxRosen, 1)

      (* 3. Mixed bounds + fixed variable + out-of-bounds initial projection *)
      (* min 0.5 * sum_i (i+1) * (x_i - target_i)^2 *)
      val targets = RealVector.fromList [3.0, ~4.0, 2.0, 1.5, ~1.0]
      val loMix = Vector.fromList [NONE, SOME ~1.0, SOME 5.0, SOME 0.0, NONE]
      val hiMix = Vector.fromList [SOME 1.2, NONE, SOME 5.0, SOME 3.0, SOME ~2.0]
      val mixFeasible = ref true
      fun checkMixVec v =
        let
          fun chk i =
            if i >= 5 then ()
            else
              let
                val xi = RealVector.sub (v, i)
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
                 let val d = RealVector.sub (v, i) - RealVector.sub (targets, i)
                 in s (i + 1, acc + 0.5 * Real.fromInt (i + 1) * d * d) end
           in s (0, 0.0) end),
        grad = fn v =>
          (checkMixVec v;
           RealVector.tabulate (5, fn i =>
             Real.fromInt (i + 1) * (RealVector.sub (v, i) - RealVector.sub (targets, i)))),
        initial = RealVector.fromList [10.0, ~10.0, 0.0, 1.0, 0.0],
        lower = loMix,
        upper = hiMix,
        historySize = 5,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }
      val expectedMix = RealVector.fromList [1.2, ~1.0, 5.0, 1.5, ~2.0]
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
        andalso Real.abs (RealVector.sub (gBox, 0)) < 1.0e~8
        andalso RealVector.sub (gBox, 1) >= ~1.0e~10);
      check ("lbfgsB mixed/fixed bounds exact solution & all iterates feasible",
        #converged rMix andalso !mixFeasible
        andalso vecApprox (1.0e~10, #params rMix, expectedMix));
      Expect.raises ("lbfgsB lower > upper raises MathError.Domain", isDomainError,
        fn () => Optimize.lbfgsB {
          objective = rosenObj, grad = rosenGrad,
          initial = RealVector.fromList [0.0, 0.0],
          lower = Vector.fromList [SOME 2.0, NONE],
          upper = Vector.fromList [SOME 1.0, NONE],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        });
      Expect.raises ("lbfgsB NaN bound raises MathError.Domain", isDomainError,
        fn () => Optimize.lbfgsB {
          objective = rosenObj, grad = rosenGrad,
          initial = RealVector.fromList [0.0, 0.0],
          lower = Vector.fromList [SOME (0.0 / 0.0), NONE],
          upper = Vector.fromList [NONE, NONE],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        });
      Expect.raises ("lbfgsB length mismatch raises MathError.DimensionMismatch", isDimError,
        fn () => Optimize.lbfgsB {
          objective = rosenObj, grad = rosenGrad,
          initial = RealVector.fromList [0.0, 0.0],
          lower = Vector.fromList [NONE],
          upper = Vector.fromList [NONE, NONE],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        })
    end

  fun testOwlqn () =
    let
      (* 1. Separable weighted quadratic + L1: exact soft-thresholding certificate *)
      val target = RealVector.fromList [3.0, ~2.5, 0.4, ~0.2, 1.8, ~1.2]
      val weights = RealVector.fromList [0.5, 1.0, 0.8, 0.2, 0.0, 0.3]
      (* Exact solution: [2.5, ~1.5, 0.0, 0.0, 1.8, ~0.9] *)
      val expected = RealVector.fromList [2.5, ~1.5, 0.0, 0.0, 1.8, ~0.9]
      val rSep = Optimize.owlqn {
        objective = fn v =>
          let
            fun s (i, acc) =
              if i >= 6 then acc
              else
                let val d = RealVector.sub (v, i) - RealVector.sub (target, i)
                in s (i + 1, acc + 0.5 * d * d) end
          in s (0, 0.0) end,
        grad = fn v =>
          RealVector.tabulate (6, fn i => RealVector.sub (v, i) - RealVector.sub (target, i)),
        (* Start from opposite signs to exercise orthant switching *)
        initial = RealVector.fromList [~2.0, 2.0, ~1.0, 1.0, ~1.0, 2.0],
        l1Weights = weights,
        historySize = 6,
        gradTol = 1.0e~11,
        stepTol = 1.0e~14,
        maxIter = 100
      }

      (* 2. Coupled Ridge + L1 regression: verify exact L1 KKT optimality *)
      (* f(x) = 0.5 * ||A x - b||^2 with A = [[2, 1, 0], [1, 3, 1], [0, 1, 2], [1, 0, 1]] *)
      val aRows = [
        RealVector.fromList [2.0, 1.0, 0.0],
        RealVector.fromList [1.0, 3.0, 1.0],
        RealVector.fromList [0.0, 1.0, 2.0],
        RealVector.fromList [1.0, 0.0, 1.0]
      ]
      val bVals = [4.0, 1.0, ~0.2, 1.5]
      fun coupledGrad (v : RealVector.vector) : RealVector.vector =
        let
          val g = RealArray.array (3, 0.0)
          fun addRow (row, bi) =
            let
              val res =
                RealVector.sub (row, 0) * RealVector.sub (v, 0)
                + RealVector.sub (row, 1) * RealVector.sub (v, 1)
                + RealVector.sub (row, 2) * RealVector.sub (v, 2)
                - bi
              fun up j =
                if j >= 3 then ()
                else (RealArray.update (g, j, RealArray.sub (g, j) + res * RealVector.sub (row, j)); up (j + 1))
            in up 0 end
          val () = ListPair.app addRow (aRows, bVals)
        in RealArray.vector g end
      fun coupledObj (v : RealVector.vector) : real =
        let
          fun lp ([], [], acc) = 0.5 * acc
            | lp (row :: rs, bi :: bs, acc) =
                let
                  val res =
                    RealVector.sub (row, 0) * RealVector.sub (v, 0)
                    + RealVector.sub (row, 1) * RealVector.sub (v, 1)
                    + RealVector.sub (row, 2) * RealVector.sub (v, 2)
                    - bi
                in lp (rs, bs, acc + res * res) end
            | lp _ = 0.0
        in lp (aRows, bVals, 0.0) end
      val l1C = RealVector.fromList [0.5, 4.0, 1.0]
      val rCoupled = Optimize.owlqn {
        objective = coupledObj,
        grad = coupledGrad,
        initial = RealVector.fromList [0.0, 1.0, 0.0],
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
            val xi = RealVector.sub (#params rCoupled, i)
            val gi = RealVector.sub (gCoupled, i)
            val wi = RealVector.sub (l1C, i)
          in
            if xi > 0.0 then Real.abs (gi + wi) <= 1.0e~9
            else if xi < 0.0 then Real.abs (gi - wi) <= 1.0e~9
            else Real.abs gi <= wi + 1.0e~9
          end) [0, 1, 2]
    in
      check ("owlqn separable converged", #converged rSep);
      check ("owlqn separable params", vecApprox (1.0e~10, #params rSep, expected));
      check ("owlqn exact sparsity at index 2 and 3",
        Real.== (RealVector.sub (#params rSep, 2), 0.0)
        andalso Real.== (RealVector.sub (#params rSep, 3), 0.0));
      check ("owlqn coupled converged and satisfies L1 KKT",
        #converged rCoupled andalso kktOk);
      Expect.raises ("owlqn negative l1Weight raises MathError.Domain", isDomainError,
        fn () => Optimize.owlqn {
          objective = coupledObj, grad = coupledGrad,
          initial = RealVector.fromList [0.0, 0.0, 0.0],
          l1Weights = RealVector.fromList [0.1, ~0.5, 0.1],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        });
      Expect.raises ("owlqn l1Weights length mismatch raises MathError.DimensionMismatch", isDimError,
        fn () => Optimize.owlqn {
          objective = coupledObj, grad = coupledGrad,
          initial = RealVector.fromList [0.0, 0.0, 0.0],
          l1Weights = RealVector.fromList [0.1, 0.1],
          historySize = 5, gradTol = 1.0e~8, stepTol = 1.0e~10, maxIter = 20
        })
    end

  val tests =
    Test.describe "math/m1_unification"
      [Test.it "lbfgs-b" testLbfgsB,
       Test.it "owlqn" testOwlqn]
end

structure MathM1UnificationTestsMain =
  Main (struct val name = "math/m1_unification" val tests = MathM1UnificationTests.tests end)
val () = MathM1UnificationTestsMain.main ()
