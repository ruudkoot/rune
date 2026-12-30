(* libraries: test/unit unicode *)
(* Unit tests for Ode: DormandPrince45 (forward/backward, harmonic oscillator
   dense output, Lorenz attractor, blowup, maxSteps) and Rosenbrock23Stiff
   (Van der Pol mu=1000, Robertson stiff kinetics, non-autonomous stiff). *)
structure MathOdeTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun dp45LinearAndHarmonic () =
    let
      (* Forward and backward exponential y' = -0.5*y *)
      val solFwd = Ode.solveIvp Ode.defaultOptions {
        rhs = fn (_, y) => RealVector.fromList [~0.5 * RealVector.sub (y, 0)],
        t0 = 0.0,
        t1 = 4.0,
        y0 = RealVector.fromList [2.0]
      }
      val solBwd = Ode.solveIvp Ode.defaultOptions {
        rhs = fn (_, y) => RealVector.fromList [~0.5 * RealVector.sub (y, 0)],
        t0 = 4.0,
        t1 = 0.0,
        y0 = RealVector.fromList [2.0 * Math.exp ~2.0]
      }

      (* Harmonic oscillator y1' = y2, y2' = -y1 on [0, 2*pi] *)
      val optsTight : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~8,
        atol = 1.0e~11,
        minStep = 1.0e~12,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 50000
      }
      val solHarm = Ode.solveIvp optsTight {
        rhs = fn (_, y) => RealVector.fromList [RealVector.sub (y, 1), ~(RealVector.sub (y, 0))],
        t0 = 0.0,
        t1 = 2.0 * Math.pi,
        y0 = RealVector.fromList [1.0, 0.0]
      }
      val denseOk =
        List.all (fn k =>
          let
            val t = (2.0 * Math.pi) * Real.fromInt k / 50.0
            val y = #eval solHarm t
          in
            approx (1.0e~6, RealVector.sub (y, 0), Math.cos t)
            andalso approx (1.0e~6, RealVector.sub (y, 1), ~(Math.sin t))
          end) (List.tabulate (51, fn k => k))

      (* Trivial t0 = t1 *)
      val solTriv = Ode.solveIvp Ode.defaultOptions {
        rhs = fn (_, y) => y,
        t0 = 3.0,
        t1 = 3.0,
        y0 = RealVector.fromList [5.0]
      }
    in
      check ("DP45 forward completed", #status solFwd = Ode.Completed);
      check ("DP45 forward accuracy",
        approx (1.0e~6, RealVector.sub (#eval solFwd 4.0, 0), 2.0 * Math.exp ~2.0));
      check ("DP45 backward completed", #status solBwd = Ode.Completed);
      check ("DP45 backward accuracy",
        approx (1.0e~6, RealVector.sub (#eval solBwd 0.0, 0), 2.0));
      check ("DP45 backward midpoint dense eval",
        approx (1.0e~5, RealVector.sub (#eval solBwd 2.0, 0), 2.0 * Math.exp ~1.0));
      check ("DP45 harmonic completed", #status solHarm = Ode.Completed);
      check ("DP45 harmonic endpoint",
        approx (1.0e~6, RealVector.sub (#eval solHarm (2.0 * Math.pi), 0), 1.0)
        andalso approx (1.0e~6, RealVector.sub (#eval solHarm (2.0 * Math.pi), 1), 0.0));
      check ("DP45 harmonic dense output 51 pts", denseOk);
      check ("DP45 trivial t0=t1", #status solTriv = Ode.Completed andalso #stepsTaken solTriv = 0)
    end

  fun dp45LorenzAndLimits () =
    let
      (* Lorenz chaotic attractor on [0, 5] *)
      fun lorenzRhs (_, y) =
        let
          val x = RealVector.sub (y, 0)
          val yy = RealVector.sub (y, 1)
          val z = RealVector.sub (y, 2)
        in
          RealVector.fromList [10.0 * (yy - x), x * (28.0 - z) - yy, x * yy - (8.0 / 3.0) * z]
        end
      val opts1 : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~7,
        atol = 1.0e~10,
        minStep = 1.0e~12,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 50000
      }
      val opts2 : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~9,
        atol = 1.0e~12,
        minStep = 1.0e~12,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 50000
      }
      val s1 = Ode.solveIvp opts1 {rhs = lorenzRhs, t0 = 0.0, t1 = 5.0, y0 = RealVector.fromList [1.0, 1.0, 1.0]}
      val s2 = Ode.solveIvp opts2 {rhs = lorenzRhs, t0 = 0.0, t1 = 5.0, y0 = RealVector.fromList [1.0, 1.0, 1.0]}
      val y1 = #eval s1 5.0
      val y2 = #eval s2 5.0

      (* Finite-time blowup y' = y^2, y(0) = 1 blows up at t = 1 *)
      val optsBlow : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~6,
        atol = 1.0e~9,
        minStep = 1.0e~10,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 5000
      }
      val solBlow = Ode.solveIvp optsBlow {
        rhs = fn (_, y) =>
          let val v = RealVector.sub (y, 0)
          in RealVector.fromList [v * v] end,
        t0 = 0.0,
        t1 = 2.0,
        y0 = RealVector.fromList [1.0]
      }

      (* Explicit maxSteps cap *)
      val optsCap : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~8,
        atol = 1.0e~11,
        minStep = 1.0e~12,
        maxStep = SOME 0.05,
        initialStep = SOME 0.05,
        maxSteps = 10
      }
      val solCap = Ode.solveIvp optsCap {
        rhs = fn (_, y) => RealVector.fromList [~(RealVector.sub (y, 0))],
        t0 = 0.0,
        t1 = 5.0,
        y0 = RealVector.fromList [1.0]
      }
    in
      check ("Lorenz completed", #status s1 = Ode.Completed andalso #status s2 = Ode.Completed);
      check ("Lorenz bounded and consistent",
        approx (1.0e~3, RealVector.sub (y1, 0), RealVector.sub (y2, 0))
        andalso approx (1.0e~3, RealVector.sub (y1, 1), RealVector.sub (y2, 1))
        andalso approx (1.0e~3, RealVector.sub (y1, 2), RealVector.sub (y2, 2)));
      check ("DP45 blowup terminates gracefully",
        #status solBlow <> Ode.Completed andalso #stepsTaken solBlow <= 5000);
      check ("DP45 maxSteps respected",
        #status solCap = Ode.StepLimitReached andalso #stepsTaken solCap = 10)
    end

  fun rosenbrock23StiffBenchmarks () =
    let
      (* 1. Van der Pol mu = 1000 on [0, 2000] *)
      val optsVdp : Ode.options = {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~5,
        atol = 1.0e~8,
        minStep = 1.0e~12,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 20000
      }
      val solVdp = Ode.solveIvp optsVdp {
        rhs = fn (_, y) =>
          let
            val y0 = RealVector.sub (y, 0)
            val y1 = RealVector.sub (y, 1)
          in
            RealVector.fromList [y1, 1000.0 * (1.0 - y0 * y0) * y1 - y0]
          end,
        t0 = 0.0,
        t1 = 2000.0,
        y0 = RealVector.fromList [2.0, 0.0]
      }
      val yVdp = #eval solVdp 2000.0

      (* 2. Robertson stiff chemical kinetics on [0, 1e5] *)
      val optsRob : Ode.options = {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~6,
        atol = 1.0e~10,
        minStep = 1.0e~12,
        maxStep = NONE,
        initialStep = SOME 1.0e~5,
        maxSteps = 20000
      }
      val solRob = Ode.solveIvp optsRob {
        rhs = fn (_, y) =>
          let
            val y1 = RealVector.sub (y, 0)
            val y2 = RealVector.sub (y, 1)
            val y3 = RealVector.sub (y, 2)
          in
            RealVector.fromList [
              ~0.04 * y1 + 1.0e4 * y2 * y3,
              0.04 * y1 - 1.0e4 * y2 * y3 - 3.0e7 * y2 * y2,
              3.0e7 * y2 * y2
            ]
          end,
        t0 = 0.0,
        t1 = 1.0e5,
        y0 = RealVector.fromList [1.0, 0.0, 0.0]
      }
      val yRob = #eval solRob 1.0e5
      val massSum = RealVector.sub (yRob, 0) + RealVector.sub (yRob, 1) + RealVector.sub (yRob, 2)

      (* 3. Non-autonomous stiff: y' = -100*(y - cos t) - sin t, exact y(t) = cos t *)
      val optsNonAut : Ode.options = {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~6,
        atol = 1.0e~9,
        minStep = 1.0e~12,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 20000
      }
      val solNonAut = Ode.solveIvp optsNonAut {
        rhs = fn (t, y) => RealVector.fromList [~100.0 * (RealVector.sub (y, 0) - Math.cos t) - Math.sin t],
        t0 = 0.0,
        t1 = 5.0,
        y0 = RealVector.fromList [1.0]
      }
      val nonAutDenseOk =
        List.all (fn k =>
          let val t = 0.5 * Real.fromInt k
          in approx (1.0e~4, RealVector.sub (#eval solNonAut t, 0), Math.cos t) end)
          (List.tabulate (11, fn k => k))

      (* 4. Blowup y' = y^2 with Rosenbrock23Stiff *)
      val optsBlow : Ode.options = {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~5,
        atol = 1.0e~8,
        minStep = 1.0e~10,
        maxStep = NONE,
        initialStep = NONE,
        maxSteps = 2000
      }
      val solBlow = Ode.solveIvp optsBlow {
        rhs = fn (_, y) =>
          let val v = RealVector.sub (y, 0)
          in RealVector.fromList [v * v] end,
        t0 = 0.0,
        t1 = 2.0,
        y0 = RealVector.fromList [1.0]
      }
    in
      check ("VdP mu=1000 completed cleanly",
        #status solVdp = Ode.Completed andalso #stepsTaken solVdp < 10000);
      check ("VdP mu=1000 matches Radau ref",
        approx (1.0e~3, RealVector.sub (yVdp, 0), 1.70616773)
        andalso approx (1.0e~5, RealVector.sub (yVdp, 1), ~8.92809701e~4));
      check ("Robertson completed cleanly",
        #status solRob = Ode.Completed andalso #stepsTaken solRob < 5000);
      check ("Robertson mass conservation", approx (1.0e~12, massSum, 1.0));
      check ("Robertson matches Radau ref",
        approx (1.0e~5, RealVector.sub (yRob, 0), 0.0178659211)
        andalso approx (1.0e~9, RealVector.sub (yRob, 1), 7.27475147e~8)
        andalso approx (1.0e~5, RealVector.sub (yRob, 2), 0.982134006));
      check ("Non-autonomous stiff completed", #status solNonAut = Ode.Completed);
      check ("Non-autonomous stiff dense output", nonAutDenseOk);
      check ("Rosenbrock blowup terminates gracefully",
        #status solBlow <> Ode.Completed andalso #stepsTaken solBlow <= 2000)
    end

  fun odeAuditRegressions () =
    let
      (* 1. Ultra-short interval t1 = 5e-16 (formerly swallowed by 1e-15 * max(1.0, ...)!) *)
      val optsFastDp : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~8,
        atol = 1.0e~11,
        minStep = 0.0,
        maxStep = NONE,
        initialStep = SOME 1.0e~16,
        maxSteps = 1000
      }
      val solFastDp = Ode.solveIvp optsFastDp {
        rhs = fn (_, y) => RealVector.fromList [1.0e16 * RealVector.sub (y, 0)],
        t0 = 0.0,
        t1 = 5.0e~16,
        y0 = RealVector.fromList [1.0]
      }
      val optsFastRos : Ode.options = {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~7,
        atol = 1.0e~10,
        minStep = 0.0,
        maxStep = NONE,
        initialStep = SOME 1.0e~16,
        maxSteps = 1000
      }
      val solFastRos = Ode.solveIvp optsFastRos {
        rhs = fn (_, y) => RealVector.fromList [1.0e16 * RealVector.sub (y, 0)],
        t0 = 0.0,
        t1 = 5.0e~16,
        y0 = RealVector.fromList [1.0]
      }
      val solFastRosDecay = Ode.solveIvp {
        method = Ode.Rosenbrock23Stiff,
        rtol = 1.0e~6,
        atol = 1.0e~9,
        minStep = 0.0,
        maxStep = NONE,
        initialStep = SOME 1.0e~16,
        maxSteps = 1000
      } {
        rhs = fn (_, y) => RealVector.fromList [~1.0e16 * RealVector.sub (y, 0)],
        t0 = 0.0,
        t1 = 5.0e~16,
        y0 = RealVector.fromList [1.0]
      }
      val exactFast = Math.exp 5.0
      val exactFastDecay = Math.exp ~5.0

      (* 2. Invalid options (negative rtol, NaN atol, both zero) return StiffOrNonFinite *)
      val solNegRtol = Ode.solveIvp {
        method = Ode.DormandPrince45, rtol = ~1.0e~6, atol = 1.0e~9,
        minStep = 1.0e~12, maxStep = NONE, initialStep = NONE, maxSteps = 100
      } {rhs = fn (_, y) => y, t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0]}
      val solZeroTol = Ode.solveIvp {
        method = Ode.DormandPrince45, rtol = 0.0, atol = 0.0,
        minStep = 1.0e~12, maxStep = NONE, initialStep = NONE, maxSteps = 100
      } {rhs = fn (_, y) => y, t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0]}

      (* 3. ULP step stagnation at large t0 with minStep = 0 returns StepUnderflow cleanly *)
      val solUlp = Ode.solveIvp {
        method = Ode.DormandPrince45, rtol = 1.0e~8, atol = 1.0e~11,
        minStep = 0.0, maxStep = SOME 1.0e~6, initialStep = SOME 1.0e~6, maxSteps = 500
      } {rhs = fn (_, y) => y, t0 = 1.0e12, t1 = 1.0e12 + 1.0, y0 = RealVector.fromList [1.0]}
    in
      check ("DP45 integrates ultra-short [0, 5e-16] interval accurately",
        #status solFastDp = Ode.Completed
        andalso #stepsTaken solFastDp > 0
        andalso approx (1.0e~4, RealVector.sub (#eval solFastDp 5.0e~16, 0), exactFast));
      check ("Rosenbrock23 integrates ultra-short [0, 5e-16] interval accurately",
        #status solFastRos = Ode.Completed
        andalso #stepsTaken solFastRos > 0
        andalso approx (1.0e~2, RealVector.sub (#eval solFastRos 5.0e~16, 0), exactFast)
        andalso #status solFastRosDecay = Ode.Completed
        andalso #stepsTaken solFastRosDecay > 0
        andalso approx (1.0e~5, RealVector.sub (#eval solFastRosDecay 5.0e~16, 0), exactFastDecay));
      check ("Invalid tolerances return StiffOrNonFinite",
        #status solNegRtol = Ode.StiffOrNonFinite
        andalso #status solZeroTol = Ode.StiffOrNonFinite);
      check ("ULP step stagnation terminates with StepUnderflow",
        #status solUlp = Ode.StepUnderflow andalso #stepsTaken solUlp = 0)
    end

  val tests =
    Test.describe "math/float/ode"
      [Test.it "dp45-linear-harmonic" dp45LinearAndHarmonic,
       Test.it "dp45-lorenz-limits" dp45LorenzAndLimits,
       Test.it "rosenbrock23-stiff-benchmarks" rosenbrock23StiffBenchmarks,
       Test.it "ode-audit-regressions" odeAuditRegressions]
end

structure MathOdeTestsMain =
  Main (struct val name = "math/float/ode" val tests = MathOdeTests.tests end)
val () = MathOdeTestsMain.main ()
