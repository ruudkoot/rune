(* libraries: test/unit unicode math/algebra *)
(* Unit tests for Optimize: safeguarded Brent 1D root finder, Brent 1D
   minimization, Levenberg-Marquardt nonlinear least squares, Nelder-Mead
   simplex search, L-BFGS, and conjugate gradient, unified on MathError.Error. *)
structure MathOptimizeTests =
struct
  val check = Expect.that

  fun isDomainError (MathError.Error {kind = MathError.Domain, ...}) = true
    | isDomainError _ = false

  fun isDimError (MathError.Error {kind = MathError.DimensionMismatch, ...}) = true
    | isDimError _ = false

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, a : real vector, b : real vector) =
    Vector.length a = Vector.length b
    andalso List.all (fn i => approx (eps, Vector.sub (a, i), Vector.sub (b, i)))
      (List.tabulate (Vector.length a, fn i => i))

  fun numGrad (f : real vector -> real, x : real vector) : real vector =
    let
      val n = Vector.length x
    in
      Vector.tabulate (n, fn i =>
        let
          val xi = Vector.sub (x, i)
          val h = 1.0e~6 * Real.max (1.0, Real.abs xi)
          val xp = Vector.tabulate (n, fn j => if j = i then xi + h else Vector.sub (x, j))
          val xm = Vector.tabulate (n, fn j => if j = i then xi - h else Vector.sub (x, j))
        in
          (f xp - f xm) / (2.0 * h)
        end)
    end

  fun testBrent () =
    let
      val rSqrt2 = Optimize.brent {
        f = fn x => x * x - 2.0,
        a = 1.0,
        b = 2.0,
        tol = 1.0e~13,
        maxIter = 100
      }
      val rCos = Optimize.brent {
        f = fn x => Math.cos x - x,
        a = 0.0,
        b = 1.0,
        tol = 1.0e~13,
        maxIter = 100
      }
      val rCubic = Optimize.brent {
        f = fn x => x * x * x - x - 2.0,
        a = 1.0,
        b = 2.0,
        tol = 1.0e~13,
        maxIter = 100
      }
      val rEndpoint = Optimize.brent {
        f = fn x => x - 3.0,
        a = 3.0,
        b = 5.0,
        tol = 1.0e~12,
        maxIter = 10
      }
      val rNoConv = Optimize.brent {
        f = fn x => x * x - 2.0,
        a = 1.0,
        b = 2.0,
        tol = 1.0e~14,
        maxIter = 1
      }
    in
      check ("brent sqrt(2) converged", #converged rSqrt2);
      check ("brent sqrt(2) root", approx (1.0e~12, #root rSqrt2, Math.sqrt 2.0));
      check ("brent sqrt(2) residual", Real.abs (#value rSqrt2) < 1.0e~12);
      check ("brent cos(x)=x Dottie number",
        #converged rCos andalso approx (1.0e~12, #root rCos, 0.7390851332151607));
      check ("brent cubic x^3-x-2=0",
        #converged rCubic andalso approx (1.0e~12, #root rCubic, 1.5213797068045676));
      check ("brent exact endpoint root",
        #converged rEndpoint andalso #iterations rEndpoint = 0 andalso approx (0.0, #root rEndpoint, 3.0));
      check ("brent maxIter=1 reports non-convergence", not (#converged rNoConv));
      Expect.raises ("brent unbracketed raises MathError.Domain",
        isDomainError,
        fn () => Optimize.brent {f = fn x => x * x + 1.0, a = 0.0, b = 2.0, tol = 1.0e~10, maxIter = 50});
      Expect.raises ("brent NaN raises MathError.Domain",
        isDomainError,
        fn () => Optimize.brent {f = fn _ => 0.0 / 0.0, a = 0.0, b = 1.0, tol = 1.0e~10, maxIter = 50})
    end

  fun testBrentMin () =
    let
      val rQuad = Optimize.brentMin {
        f = fn x => (x - 1.7) * (x - 1.7) + 2.5,
        a = ~1.0,
        b = 5.0,
        tol = 1.0e~12,
        maxIter = 100
      }
      val rNegSin = Optimize.brentMin {
        f = fn x => ~(Math.sin x),
        a = 0.0,
        b = Math.pi,
        tol = 1.0e~12,
        maxIter = 100
      }
      val rCos = Optimize.brentMin {
        f = fn x => Math.cos x,
        a = 2.0,
        b = 4.0,
        tol = 1.0e~12,
        maxIter = 100
      }
      val rPoly = Optimize.brentMin {
        f = fn x => x * x * x * x - 3.0 * x * x + x,
        a = ~2.0,
        b = 0.0,
        tol = 1.0e~12,
        maxIter = 100
      }
      val xPoly = #argMin rPoly
      val gradPoly = 4.0 * xPoly * xPoly * xPoly - 6.0 * xPoly + 1.0
      val rMax1 = Optimize.brentMin {
        f = fn x => (x - 0.1) * (x - 0.1),
        a = 0.0,
        b = 10.0,
        tol = 1.0e~12,
        maxIter = 1
      }
    in
      check ("brentMin quadratic converged", #converged rQuad);
      check ("brentMin quadratic argMin = 1.7", approx (1.0e~10, #argMin rQuad, 1.7));
      check ("brentMin quadratic value = 2.5", approx (1.0e~12, #value rQuad, 2.5));
      check ("brentMin -sin(x) converged at pi/2",
        #converged rNegSin
        andalso approx (5.0e~8, #argMin rNegSin, 0.5 * Math.pi)
        andalso approx (1.0e~12, #value rNegSin, ~1.0));
      check ("brentMin cos(x) converged at pi",
        #converged rCos
        andalso approx (5.0e~8, #argMin rCos, Math.pi)
        andalso approx (1.0e~12, #value rCos, ~1.0));
      check ("brentMin quartic zero derivative at minimum",
        #converged rPoly andalso Real.abs gradPoly < 1.0e~8 andalso #argMin rPoly < ~1.0);
      check ("brentMin maxIter=1 reports non-convergence",
        not (#converged rMax1) andalso #iterations rMax1 = 1);
      Expect.raises ("brentMin a >= b raises MathError.Domain", isDomainError,
        fn () => Optimize.brentMin {f = fn x => x * x, a = 2.0, b = 1.0, tol = 1.0e~8, maxIter = 50});
      Expect.raises ("brentMin a = b raises MathError.Domain", isDomainError,
        fn () => Optimize.brentMin {f = fn x => x * x, a = 1.0, b = 1.0, tol = 1.0e~8, maxIter = 50});
      Expect.raises ("brentMin tol <= 0 raises MathError.Domain", isDomainError,
        fn () => Optimize.brentMin {f = fn x => x * x, a = 0.0, b = 1.0, tol = 0.0, maxIter = 50});
      Expect.raises ("brentMin maxIter <= 0 raises MathError.Domain", isDomainError,
        fn () => Optimize.brentMin {f = fn x => x * x, a = 0.0, b = 1.0, tol = 1.0e~8, maxIter = 0});
      Expect.raises ("brentMin NaN objective raises MathError.Domain", isDomainError,
        fn () => Optimize.brentMin {f = fn _ => 0.0 / 0.0, a = 0.0, b = 1.0, tol = 1.0e~8, maxIter = 20})
    end

  fun testLevenbergMarquardt () =
    let
      (* 1. Rosenbrock residuals: r0 = 1 - x, r1 = 10 * (y - x^2), exact min at (1, 1) *)
      val rRosen = Optimize.levenbergMarquardt {
        residuals = fn v =>
          let val x = Vector.sub (v, 0) val y = Vector.sub (v, 1)
          in Vector.fromList [1.0 - x, 10.0 * (y - x * x)] end,
        initial = Vector.fromList [~1.2, 1.0],
        tol = 1.0e~12,
        maxIter = 100
      }

      (* 2. Nonlinear exponential decay fit: y_i = a * exp(-b * t_i) + c *)
      val ts = Vector.fromList [0.0, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0]
      val ys = Vector.map (fn t => 2.5 * Math.exp (~0.7 * t) + 0.4) ts
      val rExp = Optimize.levenbergMarquardt {
        residuals = fn p =>
          let
            val a = Vector.sub (p, 0)
            val b = Vector.sub (p, 1)
            val c = Vector.sub (p, 2)
          in
            Vector.tabulate (Vector.length ts, fn i =>
              let val t = Vector.sub (ts, i)
              in a * Math.exp (~b * t) + c - Vector.sub (ys, i) end)
          end,
        initial = Vector.fromList [1.5, 0.3, 0.1],
        tol = 1.0e~12,
        maxIter = 100
      }
    in
      check ("LM Rosenbrock converged", #converged rRosen);
      check ("LM Rosenbrock x=1", approx (1.0e~9, Vector.sub (#params rRosen, 0), 1.0));
      check ("LM Rosenbrock y=1", approx (1.0e~9, Vector.sub (#params rRosen, 1), 1.0));
      check ("LM Rosenbrock obj=0", #objective rRosen < 1.0e~18);
      check ("LM exponential fit converged", #converged rExp);
      check ("LM exponential a=2.5", approx (1.0e~9, Vector.sub (#params rExp, 0), 2.5));
      check ("LM exponential b=0.7", approx (1.0e~9, Vector.sub (#params rExp, 1), 0.7));
      check ("LM exponential c=0.4", approx (1.0e~9, Vector.sub (#params rExp, 2), 0.4));
      check ("LM exponential obj=0", #objective rExp < 1.0e~20);
      Expect.raises ("LM empty initial raises MathError.Domain",
        isDomainError,
        fn () => Optimize.levenbergMarquardt {
          residuals = fn _ => Vector.fromList [0.0],
          initial = Vector.fromList [],
          tol = 1.0e~8,
          maxIter = 10
        });
      Expect.raises ("LM NaN residual raises MathError.Domain",
        isDomainError,
        fn () => Optimize.levenbergMarquardt {
          residuals = fn _ => Vector.fromList [0.0 / 0.0],
          initial = Vector.fromList [1.0],
          tol = 1.0e~8,
          maxIter = 10
        })
    end

  fun testNelderMead () =
    let
      (* 1. 2D Rosenbrock *)
      val rRosen = Optimize.nelderMead {
        objective = fn v =>
          let
            val x = Vector.sub (v, 0)
            val y = Vector.sub (v, 1)
            val t1 = 1.0 - x
            val t2 = y - x * x
          in
            t1 * t1 + 100.0 * t2 * t2
          end,
        initial = Vector.fromList [~1.2, 1.0],
        step = Vector.fromList [0.25, 0.25],
        tol = 1.0e~14,
        maxIter = 500
      }

      (* 2. 1D quadratic *)
      val r1d = Optimize.nelderMead {
        objective = fn v => let val x = Vector.sub (v, 0) - 3.25 in x * x end,
        initial = Vector.fromList [0.0],
        step = Vector.fromList [0.5],
        tol = 1.0e~14,
        maxIter = 200
      }

      (* 3. 3D shifted ellipsoid *)
      val r3d = Optimize.nelderMead {
        objective = fn v =>
          let
            val d0 = Vector.sub (v, 0) - 1.0
            val d1 = Vector.sub (v, 1) + 2.0
            val d2 = Vector.sub (v, 2) - 0.5
          in
            d0 * d0 + 4.0 * d1 * d1 + 9.0 * d2 * d2
          end,
        initial = Vector.fromList [0.0, 0.0, 0.0],
        step = Vector.fromList [0.5, 0.5, 0.5],
        tol = 1.0e~14,
        maxIter = 400
      }
    in
      check ("NM Rosenbrock converged", #converged rRosen);
      check ("NM Rosenbrock x=1", approx (1.0e~5, Vector.sub (#params rRosen, 0), 1.0));
      check ("NM Rosenbrock y=1", approx (1.0e~5, Vector.sub (#params rRosen, 1), 1.0));
      check ("NM 1D quadratic",
        #converged r1d andalso approx (1.0e~6, Vector.sub (#params r1d, 0), 3.25));
      check ("NM 3D ellipsoid",
        #converged r3d
        andalso approx (1.0e~5, Vector.sub (#params r3d, 0), 1.0)
        andalso approx (1.0e~5, Vector.sub (#params r3d, 1), ~2.0)
        andalso approx (1.0e~5, Vector.sub (#params r3d, 2), 0.5));
      Expect.raises ("NM empty initial raises MathError.Domain",
        isDomainError,
        fn () => Optimize.nelderMead {
          objective = fn _ => 0.0,
          initial = Vector.fromList [],
          step = Vector.fromList [],
          tol = 1.0e~8,
          maxIter = 10
        });
      Expect.raises ("NM step mismatch raises MathError.DimensionMismatch",
        isDimError,
        fn () => Optimize.nelderMead {
          objective = fn _ => 0.0,
          initial = Vector.fromList [1.0, 2.0],
          step = Vector.fromList [0.1],
          tol = 1.0e~8,
          maxIter = 10
        });
      Expect.raises ("NM NaN objective raises MathError.Domain",
        isDomainError,
        fn () => Optimize.nelderMead {
          objective = fn _ => 0.0 / 0.0,
          initial = Vector.fromList [1.0],
          step = Vector.fromList [0.1],
          tol = 1.0e~8,
          maxIter = 10
        })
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
      val gx = ~2.0 * (1.0 - x) - 400.0 * x * (y - x * x)
      val gy = 200.0 * (y - x * x)
    in
      Vector.fromList [gx, gy]
    end

  fun testLbfgs () =
    let
      (* Analytic vs numerical gradient checks on Rosenbrock and coupled trig-quadratic *)
      val pCheck1 = Vector.fromList [~1.2, 1.0]
      val pCheck2 = Vector.fromList [0.4, ~0.7]
      fun trigObj (v : real vector) : real =
        let
          val x = Vector.sub (v, 0)
          val y = Vector.sub (v, 1)
          val z = Vector.sub (v, 2)
        in
          (1.0 - Math.cos x) + 2.0 * (y - 1.5) * (y - 1.5) + 0.5 * (z - 0.5 * x) * (z - 0.5 * x)
        end
      fun trigGrad (v : real vector) : real vector =
        let
          val x = Vector.sub (v, 0)
          val y = Vector.sub (v, 1)
          val z = Vector.sub (v, 2)
        in
          Vector.fromList [
            Math.sin x - 0.5 * (z - 0.5 * x),
            4.0 * (y - 1.5),
            z - 0.5 * x
          ]
        end
      val pTrig = Vector.fromList [1.1, ~0.3, 2.2]

      val rRosen = Optimize.lbfgs {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [~1.2, 1.0],
        historySize = 7,
        gradTol = 1.0e~10,
        stepTol = 1.0e~12,
        maxIter = 200
      }

      (* 10D shifted quadratic *)
      val target10 = Vector.tabulate (10, fn i => Real.fromInt i - 4.5)
      val rQuad10 = Optimize.lbfgs {
        objective = fn v =>
          let
            fun sum (i, acc) =
              if i >= 10 then acc
              else
                let val d = Vector.sub (v, i) - Vector.sub (target10, i)
                in sum (i + 1, acc + Real.fromInt (i + 1) * d * d) end
          in sum (0, 0.0) end,
        grad = fn v =>
          Vector.tabulate (10, fn i =>
            2.0 * Real.fromInt (i + 1) * (Vector.sub (v, i) - Vector.sub (target10, i))),
        initial = Vector.tabulate (10, fn _ => 0.0),
        historySize = 8,
        gradTol = 1.0e~10,
        stepTol = 1.0e~12,
        maxIter = 100
      }

      (* Ill-conditioned 6D quadratic: cond = 10^5 *)
      val scales6 = Vector.fromList [1.0, 10.0, 100.0, 1000.0, 10000.0, 100000.0]
      val rIll = Optimize.lbfgs {
        objective = fn v =>
          let
            fun sum (i, acc) =
              if i >= 6 then acc
              else
                let val d = Vector.sub (v, i) - 1.0
                in sum (i + 1, acc + 0.5 * Vector.sub (scales6, i) * d * d) end
          in sum (0, 0.0) end,
        grad = fn v =>
          Vector.tabulate (6, fn i =>
            Vector.sub (scales6, i) * (Vector.sub (v, i) - 1.0)),
        initial = Vector.fromList [~2.0, 3.0, ~1.5, 2.5, ~0.5, 1.8],
        historySize = 6,
        gradTol = 1.0e~8,
        stepTol = 1.0e~14,
        maxIter = 200
      }

      (* Non-quadratic / saddle-like curvature reset check & stepTol convergence *)
      val rStepTol = Optimize.lbfgs {
        objective = fn v =>
          let val x = Vector.sub (v, 0) - 3.0 in x * x end,
        grad = fn v =>
          Vector.fromList [2.0 * (Vector.sub (v, 0) - 3.0)],
        initial = Vector.fromList [0.0],
        historySize = 3,
        gradTol = 0.0,
        stepTol = 1.0e~6,
        maxIter = 50
      }

      val rMax0 = Optimize.lbfgs {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [~1.2, 1.0],
        historySize = 5,
        gradTol = 1.0e~10,
        stepTol = 1.0e~12,
        maxIter = 0
      }

      val rExact0 = Optimize.lbfgs {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [1.0, 1.0],
        historySize = 5,
        gradTol = 1.0e~10,
        stepTol = 1.0e~12,
        maxIter = 0
      }
    in
      check ("L-BFGS rosenGrad matches numerical (pt1)",
        vecApprox (1.0e~6, rosenGrad pCheck1, numGrad (rosenObj, pCheck1)));
      check ("L-BFGS rosenGrad matches numerical (pt2)",
        vecApprox (1.0e~6, rosenGrad pCheck2, numGrad (rosenObj, pCheck2)));
      check ("L-BFGS trigGrad matches numerical",
        vecApprox (1.0e~7, trigGrad pTrig, numGrad (trigObj, pTrig)));
      check ("L-BFGS Rosenbrock converged", #converged rRosen);
      check ("L-BFGS Rosenbrock params",
        vecApprox (1.0e~8, #params rRosen, Vector.fromList [1.0, 1.0]));
      check ("L-BFGS Rosenbrock obj", #objective rRosen < 1.0e~16);
      check ("L-BFGS 10D quadratic converged", #converged rQuad10);
      check ("L-BFGS 10D quadratic params", vecApprox (1.0e~9, #params rQuad10, target10));
      check ("L-BFGS ill-conditioned 6D converged", #converged rIll);
      check ("L-BFGS ill-conditioned 6D params",
        vecApprox (1.0e~7, #params rIll, Vector.tabulate (6, fn _ => 1.0)));
      check ("L-BFGS stepTol convergence",
        #converged rStepTol andalso Real.isFinite (#objective rStepTol));
      check ("L-BFGS maxIter=0 non-min reports not converged",
        not (#converged rMax0) andalso #iterations rMax0 = 0);
      check ("L-BFGS maxIter=0 at min reports converged",
        #converged rExact0 andalso #iterations rExact0 = 0);
      Expect.raises ("L-BFGS empty initial raises MathError.Domain",
        isDomainError,
        fn () => Optimize.lbfgs {
          objective = fn _ => 0.0,
          grad = fn _ => Vector.fromList [],
          initial = Vector.fromList [],
          historySize = 5,
          gradTol = 1.0e~8,
          stepTol = 1.0e~10,
          maxIter = 10
        });
      Expect.raises ("L-BFGS historySize=0 raises MathError.Domain",
        isDomainError,
        fn () => Optimize.lbfgs {
          objective = rosenObj,
          grad = rosenGrad,
          initial = Vector.fromList [0.0, 0.0],
          historySize = 0,
          gradTol = 1.0e~8,
          stepTol = 1.0e~10,
          maxIter = 10
        });
      Expect.raises ("L-BFGS negative gradTol raises MathError.Domain",
        isDomainError,
        fn () => Optimize.lbfgs {
          objective = rosenObj,
          grad = rosenGrad,
          initial = Vector.fromList [0.0, 0.0],
          historySize = 5,
          gradTol = ~1.0e~8,
          stepTol = 1.0e~10,
          maxIter = 10
        });
      Expect.raises ("L-BFGS NaN initial objective raises MathError.Domain",
        isDomainError,
        fn () => Optimize.lbfgs {
          objective = fn _ => 0.0 / 0.0,
          grad = rosenGrad,
          initial = Vector.fromList [0.0, 0.0],
          historySize = 5,
          gradTol = 1.0e~8,
          stepTol = 1.0e~10,
          maxIter = 10
        });
      Expect.raises ("L-BFGS bad grad length raises MathError.DimensionMismatch",
        isDimError,
        fn () => Optimize.lbfgs {
          objective = rosenObj,
          grad = fn _ => Vector.fromList [0.0],
          initial = Vector.fromList [0.0, 0.0],
          historySize = 5,
          gradTol = 1.0e~8,
          stepTol = 1.0e~10,
          maxIter = 10
        })
    end

  fun testConjugateGradient () =
    let
      val rRosen = Optimize.conjugateGradient {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [~1.2, 1.0],
        gradTol = 1.0e~8,
        maxIter = 1000
      }

      val target8 = Vector.tabulate (8, fn i => Real.fromInt i - 3.5)
      val rQuad8 = Optimize.conjugateGradient {
        objective = fn v =>
          let
            fun sum (i, acc) =
              if i >= 8 then acc
              else
                let val d = Vector.sub (v, i) - Vector.sub (target8, i)
                in sum (i + 1, acc + Real.fromInt (i + 1) * d * d) end
          in sum (0, 0.0) end,
        grad = fn v =>
          Vector.tabulate (8, fn i =>
            2.0 * Real.fromInt (i + 1) * (Vector.sub (v, i) - Vector.sub (target8, i))),
        initial = Vector.tabulate (8, fn _ => 1.0),
        gradTol = 1.0e~10,
        maxIter = 200
      }

      (* Ill-conditioned 4D quadratic: cond = 1000 *)
      val w4 = Vector.fromList [1.0, 10.0, 100.0, 1000.0]
      val rIll4 = Optimize.conjugateGradient {
        objective = fn v =>
          let
            fun sum (i, acc) =
              if i >= 4 then acc
              else
                let val d = Vector.sub (v, i) + 2.0
                in sum (i + 1, acc + 0.5 * Vector.sub (w4, i) * d * d) end
          in sum (0, 0.0) end,
        grad = fn v =>
          Vector.tabulate (4, fn i =>
            Vector.sub (w4, i) * (Vector.sub (v, i) + 2.0)),
        initial = Vector.fromList [3.0, ~1.0, 0.5, 4.0],
        gradTol = 1.0e~8,
        maxIter = 300
      }

      val rMax0 = Optimize.conjugateGradient {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [~1.2, 1.0],
        gradTol = 1.0e~8,
        maxIter = 0
      }
    in
      check ("CG Rosenbrock converged", #converged rRosen);
      check ("CG Rosenbrock params",
        vecApprox (1.0e~6, #params rRosen, Vector.fromList [1.0, 1.0]));
      check ("CG Rosenbrock obj", #objective rRosen < 1.0e~12);
      check ("CG 8D quadratic converged", #converged rQuad8);
      check ("CG 8D quadratic params", vecApprox (1.0e~9, #params rQuad8, target8));
      check ("CG ill-conditioned 4D converged", #converged rIll4);
      check ("CG ill-conditioned 4D params",
        vecApprox (1.0e~7, #params rIll4, Vector.tabulate (4, fn _ => ~2.0)));
      check ("CG maxIter=0 reports non-convergence",
        not (#converged rMax0) andalso #iterations rMax0 = 0);
      Expect.raises ("CG empty initial raises MathError.Domain",
        isDomainError,
        fn () => Optimize.conjugateGradient {
          objective = fn _ => 0.0,
          grad = fn _ => Vector.fromList [],
          initial = Vector.fromList [],
          gradTol = 1.0e~8,
          maxIter = 10
        });
      Expect.raises ("CG negative maxIter raises MathError.Domain",
        isDomainError,
        fn () => Optimize.conjugateGradient {
          objective = rosenObj,
          grad = rosenGrad,
          initial = Vector.fromList [0.0, 0.0],
          gradTol = 1.0e~8,
          maxIter = ~1
        });
      Expect.raises ("CG NaN grad raises MathError.Domain",
        isDomainError,
        fn () => Optimize.conjugateGradient {
          objective = rosenObj,
          grad = fn _ => Vector.fromList [0.0, 0.0 / 0.0],
          initial = Vector.fromList [0.0, 0.0],
          gradTol = 1.0e~8,
          maxIter = 10
        })
    end

  fun testAuditRegressions () =
    let
      (* 1. LM small-scale residuals must not stop at iter 0 with gradInf < 1e-15 or swamp J^T J with diagFloor *)
      val rSmallLm = Optimize.levenbergMarquardt {
        residuals = fn v => Vector.fromList [1.0e~10 * (Vector.sub (v, 0) - 5.0)],
        initial = Vector.fromList [0.0],
        tol = 1.0e~20,
        maxIter = 50
      }
      val rTinyLm = Optimize.levenbergMarquardt {
        residuals = fn v => Vector.fromList [1.0e~20 * (Vector.sub (v, 0) - 5.0)],
        initial = Vector.fromList [0.0],
        tol = 1.0e~30,
        maxIter = 50
      }

      (* 2. L-BFGS-B starting near box boundary with projected steepest step stays feasible *)
      val rNearBound = Optimize.lbfgsB {
        objective = fn v =>
          let val x = Vector.sub (v, 0) - 10.0
              val y = Vector.sub (v, 1) + 10.0
          in x * x + y * y end,
        grad = fn v =>
          Vector.fromList [2.0 * (Vector.sub (v, 0) - 10.0), 2.0 * (Vector.sub (v, 1) + 10.0)],
        initial = Vector.fromList [0.9999, ~0.9999],
        lower = Vector.fromList [SOME ~1.0, SOME ~1.0],
        upper = Vector.fromList [SOME 1.0, SOME 1.0],
        historySize = 5,
        gradTol = 1.0e~10,
        stepTol = 1.0e~14,
        maxIter = 50
      }

      (* 3. CG with fixed prevSlopeAlpha prediction converges efficiently on Rosenbrock *)
      val rCgFast = Optimize.conjugateGradient {
        objective = rosenObj,
        grad = rosenGrad,
        initial = Vector.fromList [~1.2, 1.0],
        gradTol = 1.0e~10,
        maxIter = 500
      }

      val callCnt = ref 0
    in
      check ("LM small-scale residual converges to x = 5.0",
        #converged rSmallLm
        andalso #iterations rSmallLm > 0
        andalso approx (1.0e~8, Vector.sub (#params rSmallLm, 0), 5.0)
        andalso #converged rTinyLm
        andalso #iterations rTinyLm > 0
        andalso approx (1.0e~8, Vector.sub (#params rTinyLm, 0), 5.0));
      check ("L-BFGS-B near-boundary converges to corner (1, -1)",
        #converged rNearBound
        andalso vecApprox (1.0e~10, #params rNearBound, Vector.fromList [1.0, ~1.0]));
      check ("CG Rosenbrock converges to 1e-10 gradTol",
        #converged rCgFast
        andalso vecApprox (1.0e~8, #params rCgFast, Vector.fromList [1.0, 1.0]));
      Expect.raises ("LM inconsistent residual length during trial raises DimensionMismatch",
        isDimError,
        fn () => Optimize.levenbergMarquardt {
          residuals = fn v =>
            (callCnt := !callCnt + 1;
             if !callCnt <= 3 then Vector.fromList [Vector.sub (v, 0) - 5.0]
             else Vector.fromList [Vector.sub (v, 0) - 5.0, 0.0]),
          initial = Vector.fromList [0.0],
          tol = 1.0e~10,
          maxIter = 10
        })
    end

  val tests =
    Test.describe "math/float/optimize"
      [Test.it "brent" testBrent,
       Test.it "brent-min" testBrentMin,
       Test.it "levenberg-marquardt" testLevenbergMarquardt,
       Test.it "nelder-mead" testNelderMead,
       Test.it "lbfgs" testLbfgs,
       Test.it "conjugate-gradient" testConjugateGradient,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MathOptimizeTestsMain =
  Main (struct val name = "math/float/optimize" val tests = MathOptimizeTests.tests end)
val () = MathOptimizeTestsMain.main ()
