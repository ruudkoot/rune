(* libraries: test/unit unicode *)
(* Unit tests for Optimize: safeguarded Brent 1D root finder, Levenberg-Marquardt
   nonlinear least squares, and Nelder-Mead simplex search. *)
structure MathOptimizeTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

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
      Expect.raises ("brent unbracketed raises",
        fn Optimize.OptimizationError _ => true | _ => false,
        fn () => Optimize.brent {f = fn x => x * x + 1.0, a = 0.0, b = 2.0, tol = 1.0e~10, maxIter = 50});
      Expect.raises ("brent NaN raises",
        fn Optimize.OptimizationError _ => true | _ => false,
        fn () => Optimize.brent {f = fn _ => 0.0 / 0.0, a = 0.0, b = 1.0, tol = 1.0e~10, maxIter = 50})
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
      Expect.raises ("LM empty initial raises",
        fn Optimize.OptimizationError _ => true | _ => false,
        fn () => Optimize.levenbergMarquardt {
          residuals = fn _ => Vector.fromList [0.0],
          initial = Vector.fromList [],
          tol = 1.0e~8,
          maxIter = 10
        });
      Expect.raises ("LM NaN residual raises",
        fn Optimize.OptimizationError _ => true | _ => false,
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
      Expect.raises ("NM empty initial raises",
        fn Optimize.OptimizationError _ => true | _ => false,
        fn () => Optimize.nelderMead {
          objective = fn _ => 0.0,
          initial = Vector.fromList [],
          step = Vector.fromList [],
          tol = 1.0e~8,
          maxIter = 10
        });
      Expect.raises ("NM step mismatch raises",
        fn Optimize.OptimizationError _ => true | _ => false,
        fn () => Optimize.nelderMead {
          objective = fn _ => 0.0,
          initial = Vector.fromList [1.0, 2.0],
          step = Vector.fromList [0.1],
          tol = 1.0e~8,
          maxIter = 10
        });
      Expect.raises ("NM NaN objective raises",
        fn Optimize.OptimizationError _ => true | _ => false,
        fn () => Optimize.nelderMead {
          objective = fn _ => 0.0 / 0.0,
          initial = Vector.fromList [1.0],
          step = Vector.fromList [0.1],
          tol = 1.0e~8,
          maxIter = 10
        })
    end

  val tests =
    Test.describe "math/float/optimize"
      [Test.it "brent" testBrent,
       Test.it "levenberg-marquardt" testLevenbergMarquardt,
       Test.it "nelder-mead" testNelderMead]
end

structure MathOptimizeTestsMain =
  Main (struct val name = "math/float/optimize" val tests = MathOptimizeTests.tests end)
val () = MathOptimizeTestsMain.main ()
