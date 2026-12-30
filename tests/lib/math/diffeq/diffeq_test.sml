(* libraries: test/unit collections math/algebra math/float tensor sparse pretty pretty/repl math/diffeq *)
(* Comprehensive verification suite for `lib/math/diffeq`:
   - Ivp explicit (RK23, RK45, DOP853 w/ 7th-order dense output & stiffness detector, Adams 1-12)
   - Ivp stiff (Van der Pol mu=1000, Robertson, Oregonator via Bdf & RadauIIA5;
     dense, CPR banded, graph-colored sparse, analytic, and matrix-free GMRES Jacobians;
     constant & state-dependent mass matrices)
   - Ivp symplectic (Kepler elliptic orbit energy conservation: StormerVerlet, Yoshida4, ImplicitMidpoint)
   - Ivp multi-event detection (bouncing projectile terminal/non-terminal Brent localization)
   - Dae (consistent IC projection, Robertson DAE BdfDassl & RadauIIA5, Cartesian pendulum Index-3 DAE)
   - Bvp (Bratu, Troesch, Mathieu unknown-parameter BVP via Lobatto IIIA 4/6, deferred-correction FD, shooting)
   - SturmLiouville (regular Dirichlet/Neumann/Robin, Mathieu, Harmonic Oscillator, Bessel J0/J1, Legendre)
   - IntEq (El-Gendi & Nystrom Fredholm smooth + Green's split kernel, Volterra 1st/2nd kind,
     Lubich fractional BDF Abel 1st/2nd kind with alpha=1/2 & 1/3 empirical convergence order)
   - DiffEqPretty / DiffEqRepl & 16 MiB fixed-heap limit/blowup/singular bombs. *)
structure DiffEqTest =
struct
  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun approxRel (rtol : real, atol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= atol + rtol * Real.max (Real.abs a, Real.abs b)

  fun expectsCode (label : string, expected : DiffEqError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle DiffEqError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ DiffEqError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected DiffEqError." ^ DiffEqError.codeToString expected)
    end

  fun lastY (ys : RealVector.vector vector) : RealVector.vector =
    Vector.sub (ys, Vector.length ys - 1)

  (* ---- 1. Explicit IVP: RK23, RK45, DOP853, Adams ---- *)

  fun testIvpExplicit () : unit =
    let
      (* Harmonic oscillator y0' = y1, y1' = -y0, y(0) = [1, 0] -> [cos t, -sin t] *)
      fun harmRhs (_, y) =
        RealVector.fromList [RealVector.sub (y, 1), ~(RealVector.sub (y, 0))]
      val y0 = RealVector.fromList [1.0, 0.0]
      val tEnd = 10.0

      fun runExplicit (m : Ivp.method, rtol : real, atol : real) =
        Ivp.solve {
          method = m, rtol = rtol, atol = atol, atolVec = NONE,
          initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
          maxOrder = NONE, stiffCheck = false, limits = NONE
        } {rhs = harmRhs, t0 = 0.0, t1 = tEnd, y0 = y0,
           jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []}

      val s23 = runExplicit (Ivp.RK23, 1.0e~6, 1.0e~9)
      val s45 = runExplicit (Ivp.RK45, 1.0e~8, 1.0e~11)
      val s853 = runExplicit (Ivp.DOP853, 1.0e~11, 1.0e~13)
      val sAdams = runExplicit (Ivp.Adams, 1.0e~9, 1.0e~11)

      val exact0 = Math.cos tEnd
      val exact1 = ~(Math.sin tEnd)
      val () = check ("RK23 harmonic oscillator Completed & accurate",
        #status s23 = Ivp.Completed
        andalso approx (1.0e~4, RealVector.sub (lastY (#ys s23), 0), exact0)
        andalso approx (1.0e~4, RealVector.sub (lastY (#ys s23), 1), exact1))
      val () = check ("RK45 harmonic oscillator accurate < 1e-6",
        #status s45 = Ivp.Completed
        andalso approx (1.0e~6, RealVector.sub (lastY (#ys s45), 0), exact0)
        andalso approx (1.0e~6, RealVector.sub (lastY (#ys s45), 1), exact1))
      val () = check ("DOP853 harmonic oscillator accurate < 1e-10",
        #status s853 = Ivp.Completed
        andalso approx (1.0e~10, RealVector.sub (lastY (#ys s853), 0), exact0)
        andalso approx (1.0e~10, RealVector.sub (lastY (#ys s853), 1), exact1))
      (* DOP853 7th-order dense output at arbitrary interior points *)
      val yMid = #eval s853 4.321
      val () = check ("DOP853 7th-order dense output < 1e-9",
        approx (1.0e~9, RealVector.sub (yMid, 0), Math.cos 4.321)
        andalso approx (1.0e~9, RealVector.sub (yMid, 1), ~(Math.sin 4.321)))
      val () = check ("Adams variable-order (1-12) harmonic oscillator < 1e-6",
        #status sAdams = Ivp.Completed
        andalso approx (1.0e~6, RealVector.sub (lastY (#ys sAdams), 0), exact0)
        andalso approx (1.0e~6, RealVector.sub (lastY (#ys sAdams), 1), exact1))
      val yMidA = #eval sAdams 5.5
      val () = check ("Adams C1 dense output accurate",
        approx (1.0e~5, RealVector.sub (yMidA, 0), Math.cos 5.5))

      (* DOP853 stiffness detector on stiff linear decay y' = -5000 y *)
      val sStiff = Ivp.solve {
        method = Ivp.DOP853, rtol = 1.0e~6, atol = 1.0e~9, atolVec = NONE,
        initialStep = SOME 1.0e~4, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = true, limits = SOME DiffEqLimits.strict
      } {
        rhs = fn (_, y) => RealVector.fromList [~5000.0 * RealVector.sub (y, 0)],
        t0 = 0.0, t1 = 10.0, y0 = RealVector.fromList [1.0],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
      }
      val () = check ("DOP853 stiffCheck detects stiffness",
        #status sStiff = Ivp.StiffnessDetected)
    in () end

  (* ---- 2. Stiff IVP: Van der Pol mu=1000, Robertson, Oregonator, Jacobians, Mass ---- *)

  fun testIvpStiff () : unit =
    let
      (* Hairer-Wanner Van der Pol mu = 1000, t in [0, 2000] *)
      val mu = 1000.0
      fun vdpRhs (_, y) =
        let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
        in RealVector.fromList [y1, mu * (1.0 - y0 * y0) * y1 - y0] end
      fun vdpJac (_, y) =
        let val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
        in Tensor.fromList TensorDtype.f64 ([2, 2], [0.0, 1.0, ~2.0 * mu * y0 * y1 - 1.0, mu * (1.0 - y0 * y0)]) end

      val sVdpBdf = Ivp.solve {
        method = Ivp.Bdf, rtol = 1.0e~7, atol = 1.0e~10, atolVec = NONE,
        initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = SOME 5, stiffCheck = false, limits = NONE
      } {rhs = vdpRhs, t0 = 0.0, t1 = 2000.0, y0 = RealVector.fromList [2.0, 0.0],
         jacobian = Ivp.AnalyticDense vdpJac, mass = Ivp.MassIdentity, events = []}
      val yVdpB = lastY (#ys sVdpBdf)
      (* SciPy Radau reference at t=2000: [1.706167732170449, -0.0008928097010248339] *)
      val () = check ("Van der Pol mu=1000 Bdf t=2000 matches Hairer-Wanner/SciPy",
        #status sVdpBdf = Ivp.Completed
        andalso approx (5.0e~3, RealVector.sub (yVdpB, 0), 1.706167732170449)
        andalso approx (2.0e~5, RealVector.sub (yVdpB, 1), ~0.0008928097010248339))

      val sVdpRadau = Ivp.solve {
        method = Ivp.RadauIIA5, rtol = 1.0e~7, atol = 1.0e~10, atolVec = NONE,
        initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = NONE
      } {rhs = vdpRhs, t0 = 0.0, t1 = 2000.0, y0 = RealVector.fromList [2.0, 0.0],
         jacobian = Ivp.AnalyticDense vdpJac, mass = Ivp.MassIdentity, events = []}
      val yVdpR = lastY (#ys sVdpRadau)
      val () = check ("Van der Pol mu=1000 RadauIIA5 t=2000 matches Hairer-Wanner/SciPy",
        #status sVdpRadau = Ivp.Completed
        andalso approx (2.0e~3, RealVector.sub (yVdpR, 0), 1.706167732170449)
        andalso approx (1.0e~5, RealVector.sub (yVdpR, 1), ~0.0008928097010248339))

      (* Hairer-Wanner Robertson stiff chemical kinetics t in [0, 40] & [0, 1e4] *)
      fun robRhs (_, y) =
        let val y1 = RealVector.sub (y, 0) val y2 = RealVector.sub (y, 1) val y3 = RealVector.sub (y, 2)
        in RealVector.fromList [
          ~0.04 * y1 + 1.0e4 * y2 * y3,
          0.04 * y1 - 1.0e4 * y2 * y3 - 3.0e7 * y2 * y2,
          3.0e7 * y2 * y2
        ] end
      val sRob = Ivp.solve {
        method = Ivp.RadauIIA5, rtol = 1.0e~7, atol = 1.0e~11, atolVec = NONE,
        initialStep = SOME 1.0e~6, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = NONE
      } {rhs = robRhs, t0 = 0.0, t1 = 1.0e4, y0 = RealVector.fromList [1.0, 0.0, 0.0],
         jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []}
      val yRob = lastY (#ys sRob)
      (* SciPy reference at t=1e4: [0.10730042853908113, 4.800166972635535e-07, 0.892699091444223] *)
      val () = check ("Robertson t=1e4 RadauIIA5 matches SciPy & conserves mass",
        #status sRob = Ivp.Completed
        andalso approx (5.0e~5, RealVector.sub (yRob, 0), 0.10730042853908113)
        andalso approx (5.0e~9, RealVector.sub (yRob, 1), 4.800166972635535e~7)
        andalso approx (1.0e~10, RealVector.sub (yRob, 0) + RealVector.sub (yRob, 1) + RealVector.sub (yRob, 2), 1.0))

      (* Oregonator stiff oscillator t in [0, 30] *)
      fun oregRhs (_, y) =
        let val y1 = RealVector.sub (y, 0) val y2 = RealVector.sub (y, 1) val y3 = RealVector.sub (y, 2)
        in RealVector.fromList [
          77.27 * (y2 + y1 * (1.0 - 8.375e~6 * y1 - y2)),
          (y3 - (1.0 + y1) * y2) / 77.27,
          0.161 * (y1 - y3)
        ] end
      val sOreg = Ivp.solve {
        method = Ivp.RadauIIA5, rtol = 1.0e~7, atol = 1.0e~10, atolVec = NONE,
        initialStep = SOME 1.0e~4, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = NONE
      } {rhs = oregRhs, t0 = 0.0, t1 = 30.0, y0 = RealVector.fromList [1.0, 2.0, 3.0],
         jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []}
      val yOreg = lastY (#ys sOreg)
      (* SciPy reference at t=30: [1.00066146718049, 1512.7789373482285, 10358.54312767273] *)
      val () = check ("Oregonator t=30 RadauIIA5 matches SciPy",
        #status sOreg = Ivp.Completed
        andalso approxRel (1.0e~3, 1.0e~3, RealVector.sub (yOreg, 0), 1.00066146718049)
        andalso approxRel (1.0e~3, 1.0, RealVector.sub (yOreg, 1), 1512.7789373482285)
        andalso approxRel (1.0e~3, 1.0, RealVector.sub (yOreg, 2), 10358.54312767273))

      (* Pluggable Jacobian modes on stiff 1D discrete heat equation (tridiagonal, N = 16):
         u_i' = alpha * (u_{i-1} - 2 u_i + u_{i+1}) with Dirichlet u=0 at ends *)
      val nHeat = 16
      val cDiff = 50.0
      fun heatRhs (_, u) =
        RealVector.tabulate (nHeat, fn i =>
          let
            val l = if i = 0 then 0.0 else RealVector.sub (u, i - 1)
            val c = RealVector.sub (u, i)
            val r = if i = nHeat - 1 then 0.0 else RealVector.sub (u, i + 1)
          in cDiff * (l - 2.0 * c + r) end)
      val u0Heat = RealVector.tabulate (nHeat, fn i =>
        Math.sin (Math.pi * Real.fromInt (i + 1) / Real.fromInt (nHeat + 1)))
      val bldPat = SparseBuild.CooBuilder.create TensorDtype.bool (nHeat, nHeat)
      val bldMat = SparseBuild.CooBuilder.create TensorDtype.f64 (nHeat, nHeat)
      val () =
        let
          fun fill i =
            if i >= nHeat then ()
            else
              (SparseBuild.CooBuilder.push (bldPat, i, i, true);
               SparseBuild.CooBuilder.push (bldMat, i, i, ~2.0 * cDiff);
               if i > 0 then
                 (SparseBuild.CooBuilder.push (bldPat, i, i - 1, true);
                  SparseBuild.CooBuilder.push (bldMat, i, i - 1, cDiff)) else ();
               if i < nHeat - 1 then
                 (SparseBuild.CooBuilder.push (bldPat, i, i + 1, true);
                  SparseBuild.CooBuilder.push (bldMat, i, i + 1, cDiff)) else ();
               fill (i + 1))
        in fill 0 end
      val heatPat = SparseBuild.CooBuilder.toCsr SparseBuild.KeepLast bldPat
      val heatSparseJ = SparseBuild.CooBuilder.toCsr SparseBuild.Sum bldMat
      val heatBandJ = Tensor.tabulate TensorDtype.f64 ([3, nHeat], fn [br, j] =>
        if br = 1 then ~2.0 * cDiff
        else if br = 0 andalso j > 0 then cDiff
        else if br = 2 andalso j < nHeat - 1 then cDiff
        else 0.0 | _ => 0.0)

      val bdfOpts : Ivp.options = {
        method = Ivp.Bdf, rtol = 1.0e~7, atol = 1.0e~10, atolVec = NONE,
        initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = SOME 5, stiffCheck = false, limits = NONE
      }
      fun runHeat jac = Ivp.solve bdfOpts {
        rhs = heatRhs, t0 = 0.0, t1 = 0.05, y0 = u0Heat,
        jacobian = jac, mass = Ivp.MassIdentity, events = []
      }
      val hDense = runHeat Ivp.FiniteDiffDense
      val hBandFd = runHeat (Ivp.FiniteDiffBanded {ml = 1, mu = 1})
      val hBandAn = runHeat (Ivp.AnalyticBanded {ml = 1, mu = 1, eval = fn _ => heatBandJ})
      val hSpFd = runHeat (Ivp.FiniteDiffSparse heatPat)
      val hSpAn = runHeat (Ivp.AnalyticSparse (fn _ => heatSparseJ))
      val hJfnk = runHeat (Ivp.MatrixFreeJvp {
        jvp = fn (_, _, v) => heatRhs (0.0, v),
        precond = NONE
      })
      val refMid = RealVector.sub (lastY (#ys hDense), nHeat div 2)
      val () = check ("All 6 Jacobian modes (Dense/Banded/Sparse/JFNK GMRES) agree on stiff heat PDE",
        approx (1.0e~6, RealVector.sub (lastY (#ys hBandFd), nHeat div 2), refMid)
        andalso approx (1.0e~6, RealVector.sub (lastY (#ys hBandAn), nHeat div 2), refMid)
        andalso approx (1.0e~6, RealVector.sub (lastY (#ys hSpFd), nHeat div 2), refMid)
        andalso approx (1.0e~6, RealVector.sub (lastY (#ys hSpAn), nHeat div 2), refMid)
        andalso approx (1.0e~5, RealVector.sub (lastY (#ys hJfnk), nHeat div 2), refMid))

      (* State-dependent mass matrix: (1 + y^2) y' = -y (exact: ln|y| + y^2/2 = -t + C) *)
      val sMass = Ivp.solve {
        method = Ivp.RadauIIA5, rtol = 1.0e~8, atol = 1.0e~11, atolVec = NONE,
        initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = NONE
      } {
        rhs = fn (_, y) => RealVector.fromList [~(RealVector.sub (y, 0))],
        t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0],
        jacobian = Ivp.FiniteDiffDense,
        mass = Ivp.MassStateDense (fn (_, y) =>
          let val v = RealVector.sub (y, 0) in Tensor.fromList TensorDtype.f64 ([1, 1], [1.0 + v * v]) end),
        events = []
      }
      val yM = RealVector.sub (lastY (#ys sMass), 0)
      (* Exact invariant: ln(y) + 0.5*y^2 - 0.5 = -t = -1.0 *)
      val invErr = Real.abs (Math.ln yM + 0.5 * yM * yM - 0.5 + 1.0)
      val () = check ("State-dependent mass matrix M(t,y) y' = f(t,y) exact invariant < 1e-7",
        #status sMass = Ivp.Completed andalso invErr < 1.0e~7)
    in () end

  (* ---- 3. Symplectic Integrators (Kepler) & Event Detection (Bouncing Ball) ---- *)

  fun testIvpSymplecticAndEvents () : unit =
    let
      (* Kepler problem e = 0.6: q0 = (1-e, 0), p0 = (0, sqrt((1+e)/(1-e))), H = |p|^2/2 - 1/|q| = -0.5 *)
      val ecc = 0.6
      val q0 = RealVector.fromList [1.0 - ecc, 0.0]
      val p0 = RealVector.fromList [0.0, Math.sqrt ((1.0 + ecc) / (1.0 - ecc))]
      fun dq p = p
      fun dp q =
        let
          val x = RealVector.sub (q, 0) val y = RealVector.sub (q, 1)
          val r2 = x * x + y * y
          val invR3 = 1.0 / (r2 * Math.sqrt r2)
        in RealVector.fromList [~x * invR3, ~y * invR3] end
      fun energy y =
        let
          val qx = RealVector.sub (y, 0) val qy = RealVector.sub (y, 1)
          val px = RealVector.sub (y, 2) val py = RealVector.sub (y, 3)
        in 0.5 * (px * px + py * py) - 1.0 / Math.sqrt (qx * qx + qy * qy) end

      val tFinal = 20.0 * Math.pi (* 10 full orbits *)
      val sVerlet = Ivp.solveHamiltonian {
        dq = dq, dp = dp, t0 = 0.0, t1 = tFinal, q0 = q0, p0 = p0,
        step = 0.02, method = Ivp.StormerVerlet, limits = NONE
      }
      val sYosh = Ivp.solveHamiltonian {
        dq = dq, dp = dp, t0 = 0.0, t1 = tFinal, q0 = q0, p0 = p0,
        step = 0.04, method = Ivp.Yoshida4, limits = NONE
      }
      val e0 = ~0.5
      val eDriftV = Real.abs (energy (lastY (#ys sVerlet)) - e0)
      val eDriftY = Real.abs (energy (lastY (#ys sYosh)) - e0)
      val () = check ("StormerVerlet 10-orbit Kepler energy conserved < 2e-3",
        #status sVerlet = Ivp.Completed andalso eDriftV < 2.0e~3)
      val () = check ("Yoshida4 10-orbit Kepler 4th-order energy conserved < 5e-5",
        #status sYosh = Ivp.Completed andalso eDriftY < 5.0e~5)

      (* ImplicitMidpoint on harmonic oscillator: exact energy conservation! *)
      val sImpMid = Ivp.solve {
        method = Ivp.ImplicitMidpoint, rtol = 1.0e~9, atol = 1.0e~12, atolVec = NONE,
        initialStep = SOME 0.05, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = NONE
      } {
        rhs = fn (_, y) => RealVector.fromList [RealVector.sub (y, 1), ~(RealVector.sub (y, 0))],
        t0 = 0.0, t1 = 10.0, y0 = RealVector.fromList [1.0, 0.0],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
      }
      val ym = lastY (#ys sImpMid)
      val eMid = 0.5 * (RealVector.sub (ym, 0) * RealVector.sub (ym, 0) + RealVector.sub (ym, 1) * RealVector.sub (ym, 1))
      val () = check ("ImplicitMidpoint quadratic Hamiltonian energy exact < 1e-11",
        #status sImpMid = Ivp.Completed andalso approx (1.0e~11, eMid, 0.5))

      (* Multi-event bouncing projectile: h'' = -9.81, h(0) = 1.0, v(0) = 5.0
         Apex at v = 0 => t_apex = 5 / 9.81 = 0.509683995922528
         Ground hit h = 0 => t_hit = (5 + sqrt(25 + 2*9.81)) / 9.81 = 1.1904400669415453 *)
      val gAcc = 9.81
      val tApexExact = 5.0 / gAcc
      val tHitExact = (5.0 + Math.sqrt (25.0 + 2.0 * gAcc)) / gAcc
      val sEv = Ivp.solve {
        method = Ivp.RK45, rtol = 1.0e~9, atol = 1.0e~12, atolVec = NONE,
        initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = NONE
      } {
        rhs = fn (_, y) => RealVector.fromList [RealVector.sub (y, 1), ~gAcc],
        t0 = 0.0, t1 = 5.0, y0 = RealVector.fromList [1.0, 5.0],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity,
        events = [
          {name = "apex", g = fn (_, y) => RealVector.sub (y, 1), direction = Ivp.Falling, terminal = false},
          {name = "ground", g = fn (_, y) => RealVector.sub (y, 0), direction = Ivp.Falling, terminal = true}
        ]
      }
      val evs = #events sEv
      val () = check ("Multi-event projectile terminates at ground and localizes apex & ground to < 1e-11",
        #status sEv = Ivp.TerminatedByEvent "ground"
        andalso Vector.length evs = 2
        andalso #name (Vector.sub (evs, 0)) = "apex"
        andalso approx (1.0e~11, #t (Vector.sub (evs, 0)), tApexExact)
        andalso #name (Vector.sub (evs, 1)) = "ground"
        andalso approx (1.0e~11, #t (Vector.sub (evs, 1)), tHitExact))
    in () end

  (* ---- 4. DAEs: Consistent IC, Robertson DAE (BdfDassl & RadauIIA5), Pendulum Index-3 ---- *)

  fun testDae () : unit =
    let
      (* Robertson index-1 DAE: F(t, y, y') = 0
         y1' + 0.04 y1 - 1e4 y2 y3 = 0
         y2' - 0.04 y1 + 1e4 y2 y3 + 3e7 y2^2 = 0
         y1 + y2 + y3 - 1 = 0  (algebraic!) *)
      fun robDaeRes (_, y, yp) =
        let
          val y1 = RealVector.sub (y, 0) val y2 = RealVector.sub (y, 1) val y3 = RealVector.sub (y, 2)
          val yp1 = RealVector.sub (yp, 0) val yp2 = RealVector.sub (yp, 1)
        in
          RealVector.fromList [
            yp1 + 0.04 * y1 - 1.0e4 * y2 * y3,
            yp2 - 0.04 * y1 + 1.0e4 * y2 * y3 + 3.0e7 * y2 * y2,
            y1 + y2 + y3 - 1.0
          ]
        end
      val vksRob = Vector.fromList [Dae.Differential, Dae.Differential, Dae.Algebraic]

      (* Consistent IC solver from inconsistent guess y0 = [1, 0, 0.5], yp0 = [0, 0, 0] *)
      val icRes = Dae.solveConsistentIC {
        residual = robDaeRes, t0 = 0.0,
        y0 = RealVector.fromList [1.0, 0.0, 0.5],
        yp0 = RealVector.fromList [0.0, 0.0, 0.0],
        varKinds = vksRob, jacobian = Dae.DaeFiniteDiffDense,
        tol = 1.0e~12, limits = NONE
      }
      val () = check ("Dae.solveConsistentIC projects Robertson DAE to consistent manifold",
        #converged icRes
        andalso #residualNorm icRes < 1.0e~11
        andalso approx (1.0e~11, RealVector.sub (#y0 icRes, 2), 0.0)
        andalso approx (1.0e~11, RealVector.sub (#yp0 icRes, 0), ~0.04)
        andalso approx (1.0e~11, RealVector.sub (#yp0 icRes, 1), 0.04))

      (* Solve Robertson DAE via BdfDassl from inconsistent IC to t = 40 *)
      val sRobDassl = Dae.solve {
        method = Dae.BdfDassl, rtol = 1.0e~6, atol = 1.0e~10, atolVec = NONE,
        initialStep = SOME 1.0e~6, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = SOME 5, excludeAlgebraic = true, computeConsistentIC = true, limits = NONE
      } {
        residual = robDaeRes, t0 = 0.0, t1 = 40.0,
        y0 = RealVector.fromList [1.0, 0.0, 0.3],
        yp0 = RealVector.fromList [0.0, 0.0, 0.0],
        varKinds = SOME vksRob, jacobian = Dae.DaeFiniteDiffDense, events = []
      }
      val yRD = lastY (#ys sRobDassl)
      (* SciPy reference at t=40: [0.7158270687199084, 9.185534764578342e-06, 0.28416374574532827] *)
      val () = check ("Robertson DAE BdfDassl t=40 matches Hairer-Wanner/SciPy",
        #status sRobDassl = Ivp.Completed
        andalso approx (2.0e~4, RealVector.sub (yRD, 0), 0.7158270687199084)
        andalso approx (2.0e~8, RealVector.sub (yRD, 1), 9.185534764578342e~6)
        andalso approx (1.0e~11, RealVector.sub (yRD, 0) + RealVector.sub (yRD, 1) + RealVector.sub (yRD, 2), 1.0))

      (* Cartesian Pendulum Index-3 DAE via RadauIIA5 solveMassMatrix:
         M = diag(1, 1, 1, 1, 0), state = (x, y, vx, vy, lambda)
         x' = vx, y' = vy, vx' = -lambda*x, vy' = -lambda*y - g, 0 = x^2 + y^2 - 1 *)
      val mPend = Tensor.fromList TensorDtype.f64 ([5, 5], [
        1.0, 0.0, 0.0, 0.0, 0.0,
        0.0, 1.0, 0.0, 0.0, 0.0,
        0.0, 0.0, 1.0, 0.0, 0.0,
        0.0, 0.0, 0.0, 1.0, 0.0,
        0.0, 0.0, 0.0, 0.0, 0.0
      ])
      fun pendRhs (_, s) =
        let
          val x = RealVector.sub (s, 0) val y = RealVector.sub (s, 1)
          val vx = RealVector.sub (s, 2) val vy = RealVector.sub (s, 3)
          val lam = RealVector.sub (s, 4)
        in
          RealVector.fromList [vx, vy, ~(lam * x), ~(lam * y) - 9.81, x * x + y * y - 1.0]
        end
      val sPend = Dae.solveMassMatrix {
        method = Dae.RadauIIA5, rtol = 1.0e~6, atol = 1.0e~8, atolVec = NONE,
        initialStep = SOME 1.0e~3, minStep = 1.0e~14, maxStep = SOME 0.05,
        maxOrder = NONE, excludeAlgebraic = false, computeConsistentIC = false, limits = NONE
      } {
        mass = mPend, rhs = pendRhs, t0 = 0.0, t1 = 2.0,
        y0 = RealVector.fromList [1.0, 0.0, 0.0, 0.0, 0.0],
        varKinds = SOME (Vector.fromList [Dae.Differential, Dae.Differential, Dae.Index2, Dae.Index2, Dae.Index3]),
        jacobian = Ivp.FiniteDiffDense, events = []
      }
      val yP = lastY (#ys sPend)
      (* SciPy exact angle-ODE reference at t=2: [0.7935661953432835, -0.6084839304438414, 2.102437874436359, 2.7419353930104564, 17.90768207296197] *)
      val () = check ("Cartesian Pendulum Index-3 DAE RadauIIA5 t=2 matches reference",
        #status sPend = Ivp.Completed
        andalso approx (5.0e~4, RealVector.sub (yP, 0), 0.7935661953432835)
        andalso approx (5.0e~4, RealVector.sub (yP, 1), ~0.6084839304438414)
        andalso approx (2.0e~3, RealVector.sub (yP, 2), 2.102437874436359)
        andalso approx (2.0e~3, RealVector.sub (yP, 3), 2.7419353930104564)
        andalso approx (1.0e~6, RealVector.sub (yP, 0) * RealVector.sub (yP, 0) + RealVector.sub (yP, 1) * RealVector.sub (yP, 1), 1.0))
    in () end

  (* ---- 5. BVPs: Bratu, Troesch, Mathieu (Lobatto4/6, DeferredCorr, Shooting) ---- *)

  fun testBvp () : unit =
    let
      val emptyP = RealVector.fromList []

      (* Bratu BVP: y'' + exp(y) = 0, y(0) = 0, y(1) = 0 *)
      fun bratuRhs (_, y, _) = RealVector.fromList [RealVector.sub (y, 1), ~(Math.exp (RealVector.sub (y, 0)))]
      fun bratuBc (ya, yb, _) = RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0)]
      val xsB = RealVector.tabulate (11, fn i => Real.fromInt i / 10.0)
      val yInitB = Vector.tabulate (11, fn _ => RealVector.fromList [0.0, 0.0])

      val bC4 = Bvp.collocate Bvp.defaultCollocateOptions {
        rhs = bratuRhs, bc = bratuBc, xs = xsB, yInit = yInitB, pInit = emptyP, jacobians = Bvp.noJacobians
      }
      val bC6 = Bvp.collocate {
        order = Bvp.Order6, tol = 1.0e~7, bcTol = 1.0e~9,
        maxMeshNodes = 400, maxMeshIter = 15, maxNewtonIter = 25, limits = NONE
      } {
        rhs = bratuRhs, bc = bratuBc, xs = xsB, yInit = yInitB, pInit = emptyP, jacobians = Bvp.noJacobians
      }
      val bFd = Bvp.deferredCorr Bvp.defaultFdOptions {
        rhs = bratuRhs, bc = bratuBc, xs = xsB, yInit = yInitB, pInit = emptyP, jacobians = Bvp.noJacobians
      }
      val bSh = Bvp.shooting Bvp.defaultShootingOptions {
        rhs = bratuRhs, bc = bratuBc,
        xs = RealVector.fromList [0.0, 0.5, 1.0],
        yInit = Vector.fromList [RealVector.fromList [0.0, 0.5], RealVector.fromList [0.1, 0.0], RealVector.fromList [0.0, ~0.5]],
        pInit = emptyP
      }
      (* SciPy solve_bvp reference: y(0.5) = 0.1405392144004592, y'(0) = 0.5493527287752622 *)
      val () = check ("Bratu BVP Lobatto4 matches SciPy solve_bvp < 1e-7",
        #status bC4 = Bvp.Converged
        andalso approx (1.0e~7, RealVector.sub (#eval bC4 0.5, 0), 0.1405392144004592)
        andalso approx (1.0e~7, RealVector.sub (#eval bC4 0.0, 1), 0.5493527287752622))
      val () = check ("Bratu BVP Lobatto6 matches SciPy solve_bvp < 1e-8",
        #status bC6 = Bvp.Converged
        andalso approx (1.0e~8, RealVector.sub (#eval bC6 0.5, 0), 0.1405392144004592)
        andalso approx (1.0e~8, RealVector.sub (#eval bC6 0.0, 1), 0.5493527287752622))
      val () = check ("Bratu BVP DeferredCorr FD matches SciPy solve_bvp < 1e-6",
        #status bFd = Bvp.Converged
        andalso approx (1.0e~6, RealVector.sub (#eval bFd 0.5, 0), 0.1405392144004592))
      val () = check ("Bratu BVP Multiple Shooting matches SciPy solve_bvp < 1e-7",
        #status bSh = Bvp.Converged
        andalso approx (1.0e~7, RealVector.sub (#eval bSh 0.5, 0), 0.1405392144004592))

      (* Troesch boundary-layer BVP: y'' = mu * sinh(mu * y), mu = 5, y(0) = 0, y(1) = 1 *)
      fun troeschRhs (_, y, _) =
        let val u = RealVector.sub (y, 0) val v = RealVector.sub (y, 1)
        in RealVector.fromList [v, 5.0 * Math.sinh (5.0 * u)] end
      fun troeschBc (ya, yb, _) = RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - 1.0]
      val xsT = RealVector.tabulate (17, fn i => Real.fromInt i / 16.0)
      val yInitT = Vector.tabulate (17, fn i =>
        let val x = Real.fromInt i / 16.0 in RealVector.fromList [x * x, 2.0 * x] end)
      val bTr = Bvp.collocate {
        order = Bvp.Order4, tol = 1.0e~5, bcTol = 1.0e~8,
        maxMeshNodes = 400, maxMeshIter = 15, maxNewtonIter = 30, limits = NONE
      } {rhs = troeschRhs, bc = troeschBc, xs = xsT, yInit = yInitT, pInit = emptyP, jacobians = Bvp.noJacobians}
      (* SciPy reference: y(0.5) = 0.05543739698281633, y'(0) = 0.04575046202468253 *)
      val () = check ("Troesch mu=5 adaptive Lobatto4 matches SciPy solve_bvp",
        #status bTr = Bvp.Converged
        andalso approx (1.0e~5, RealVector.sub (#eval bTr 0.5, 0), 0.05543739698281633)
        andalso approx (1.0e~5, RealVector.sub (#eval bTr 0.0, 1), 0.04575046202468253))

      (* Mathieu BVP with unknown eigenvalue parameter p:
         y'' + (p - 2*q*cos(2x)) y = 0, q = 5, y'(0) = 0, y'(pi) = 0, y(0) = 1 *)
      fun mathRhs (x, y, p) =
        let val u = RealVector.sub (y, 0) val v = RealVector.sub (y, 1) val lam = RealVector.sub (p, 0)
        in RealVector.fromList [v, ~(lam - 10.0 * Math.cos (2.0 * x)) * u] end
      fun mathBc (ya, yb, _) =
        RealVector.fromList [RealVector.sub (ya, 1), RealVector.sub (yb, 1), RealVector.sub (ya, 0) - 1.0]
      val xsM = RealVector.tabulate (21, fn i => Math.pi * Real.fromInt i / 20.0)
      val yInitM = Vector.tabulate (21, fn i =>
        let val x = RealVector.sub (xsM, i) in RealVector.fromList [Math.cos (2.0 * x), ~2.0 * Math.sin (2.0 * x)] end)
      val bMath = Bvp.collocate {
        order = Bvp.Order4, tol = 1.0e~6, bcTol = 1.0e~8,
        maxMeshNodes = 400, maxMeshIter = 15, maxNewtonIter = 25, limits = NONE
      } {rhs = mathRhs, bc = mathBc, xs = xsM, yInit = yInitM,
         pInit = RealVector.fromList [7.0], jacobians = Bvp.noJacobians}
      (* SciPy mathieu_a(2, 5.0) = 7.449109739529177 *)
      val () = check ("Mathieu unknown-parameter BVP recovers a_2(5) = 7.44910974",
        #status bMath = Bvp.Converged
        andalso approx (1.0e~5, RealVector.sub (#params bMath, 0), 7.449109739529177))
    in () end

  (* ---- 6. Sturm-Liouville: Regular, Mathieu, Harmonic Oscillator, Bessel, Legendre ---- *)

  fun testSturmLiouville () : unit =
    let
      val slOpts = SturmLiouville.defaultOptions

      (* 1. Regular Dirichlet on [0, pi]: lambda_k = (k + 1)^2 *)
      val pReg : SturmLiouville.problem = {
        p = fn _ => 1.0, q = fn _ => 0.0, w = fn _ => 1.0,
        a = SturmLiouville.Finite 0.0, b = SturmLiouville.Finite Math.pi,
        bcA = SturmLiouville.Regular {alpha = 1.0, beta = 0.0},
        bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
      }
      val specReg = SturmLiouville.spectrum slOpts pReg [0, 1, 2, 3]
      val () = check ("Regular Dirichlet SL exact spectrum 1, 4, 9, 16",
        ListPair.all (fn (r, ex) => #converged r andalso approx (1.0e~7, #lambda r, ex))
          (specReg, [1.0, 4.0, 9.0, 16.0]))

      (* Eigenpair L2 normalization & residual check for k = 1: y_1(x) = sqrt(2/pi) sin(2x) *)
      val ep1 = SturmLiouville.eigenpair slOpts pReg 1
      val normChk = Integrate.simpson (#xs ep1, RealVector.map (fn y => y * y) (#ys ep1))
      val () = check ("Regular SL eigenpair k=1 L2-normalized & matches sqrt(2/pi)*sin(2x)",
        #converged ep1
        andalso approx (1.0e~6, normChk, 1.0)
        andalso approx (1.0e~5, Real.abs (#eval ep1 (Math.pi / 4.0)), Math.sqrt (2.0 / Math.pi)))

      (* 2. Mathieu q = 5 on [0, pi] Neumann BCs: a_0(5), a_1(5), a_2(5) *)
      val pMath : SturmLiouville.problem = {
        p = fn _ => 1.0, q = fn x => 10.0 * Math.cos (2.0 * x), w = fn _ => 1.0,
        a = SturmLiouville.Finite 0.0, b = SturmLiouville.Finite Math.pi,
        bcA = SturmLiouville.Regular {alpha = 0.0, beta = 1.0},
        bcB = SturmLiouville.Regular {alpha = 0.0, beta = 1.0}
      }
      val m0 = SturmLiouville.eigenvalue slOpts pMath 0
      val m1 = SturmLiouville.eigenvalue slOpts pMath 1
      val m2 = SturmLiouville.eigenvalue slOpts pMath 2
      val () = check ("Mathieu q=5 SL eigenvalues match SciPy mathieu_a(0,1,2; 5)",
        approx (1.0e~6, #lambda m0, ~5.800046020851508)
        andalso approx (1.0e~6, #lambda m1, 1.8581875415477507)
        andalso approx (1.0e~6, #lambda m2, 7.449109739529177))

      (* 3. Quantum Harmonic Oscillator on (-inf, +inf): -y'' + x^2 y = lambda y => 1, 3, 5, 7 *)
      val pQho : SturmLiouville.problem = {
        p = fn _ => 1.0, q = fn x => x * x, w = fn _ => 1.0,
        a = SturmLiouville.NegInf, b = SturmLiouville.PosInf,
        bcA = SturmLiouville.SingularAuto, bcB = SturmLiouville.SingularAuto
      }
      val qhoSpec = SturmLiouville.spectrum {
        tol = 1.0e~7, splitPoint = SOME 0.0, initialBracket = NONE, outputNodes = 201, limits = NONE
      } pQho [0, 1, 2, 3]
      val () = check ("Harmonic oscillator (-inf, inf) exact eigenvalues 1, 3, 5, 7",
        ListPair.all (fn (r, ex) => approx (1.0e~6, #lambda r, ex)) (qhoSpec, [1.0, 3.0, 5.0, 7.0]))

      (* 4. Singular Bessel on (0, 1], y(1) = 0: nu=0 & nu=1 *)
      val pBes0 : SturmLiouville.problem = {
        p = fn x => x, q = fn _ => 0.0, w = fn x => x,
        a = SturmLiouville.Finite 0.0, b = SturmLiouville.Finite 1.0,
        bcA = SturmLiouville.SingularAuto,
        bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
      }
      val b0_0 = SturmLiouville.eigenvalue {tol = 1.0e~6, splitPoint = SOME 0.5, initialBracket = NONE, outputNodes = 101, limits = NONE} pBes0 0
      val b0_1 = SturmLiouville.eigenvalue {tol = 1.0e~6, splitPoint = SOME 0.5, initialBracket = NONE, outputNodes = 101, limits = NONE} pBes0 1
      val () = check ("Singular Bessel J0 zeros^2 match SciPy",
        approx (1.0e~5, #lambda b0_0, 5.783185962946785)
        andalso approx (1.0e~4, #lambda b0_1, 30.471262343662087))

      val pBes1 : SturmLiouville.problem = {
        p = fn x => x, q = fn x => 1.0 / x, w = fn x => x,
        a = SturmLiouville.Finite 0.0, b = SturmLiouville.Finite 1.0,
        bcA = SturmLiouville.SingularAuto,
        bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
      }
      val b1_0 = SturmLiouville.eigenvalue {tol = 1.0e~6, splitPoint = SOME 0.5, initialBracket = NONE, outputNodes = 101, limits = NONE} pBes1 0
      val () = check ("Singular Bessel J1 zero^2 matches SciPy",
        approx (1.0e~4, #lambda b1_0, 14.681970642123892))

      (* 5. Singular Legendre on (-1, 1): -((1 - x^2) y')' = lambda y => l(l+1) = 0, 2, 6, 12 *)
      val pLeg : SturmLiouville.problem = {
        p = fn x => 1.0 - x * x, q = fn _ => 0.0, w = fn _ => 1.0,
        a = SturmLiouville.Finite ~1.0, b = SturmLiouville.Finite 1.0,
        bcA = SturmLiouville.SingularAuto, bcB = SturmLiouville.SingularAuto
      }
      val legSpec = SturmLiouville.spectrum {
        tol = 1.0e~5, splitPoint = SOME 0.0, initialBracket = NONE, outputNodes = 101, limits = NONE
      } pLeg [0, 1, 2, 3]
      val () = check ("Singular Legendre (-1, 1) exact eigenvalues 0, 2, 6, 12",
        ListPair.all (fn (r, ex) => approx (1.0e~4, #lambda r, ex)) (legSpec, [0.0, 2.0, 6.0, 12.0]))
    in () end

  (* ---- 7. Integral Equations (D05): Fredholm, Split-Kernel, Volterra, Abel ---- *)

  fun testIntEq () : unit =
    let
      (* 1. Smooth Fredholm 2nd kind: y(x) - 0.5 * int_0^1 x*exp(t) y(t) dt = exp(-x) - 0.5*x
         Exact solution: y(x) = exp(-x) (since int_0^1 exp(t)*exp(-t) dt = 1)! *)
      val fElg = IntEq.fredholm2 {
        method = IntEq.ElGendiChebyshev, nodes = 17, tol = 1.0e~12, refine = true, limits = NONE
      } {
        kernel = fn (x, t) => x * Math.exp t,
        g = fn x => Math.exp (~x) - 0.5 * x,
        lambda = 0.5, a = 0.0, b = 1.0
      }
      val fNys = IntEq.fredholm2 {
        method = IntEq.NystromGaussLegendre, nodes = 16, tol = 1.0e~12, refine = true, limits = NONE
      } {
        kernel = fn (x, t) => x * Math.exp t,
        g = fn x => Math.exp (~x) - 0.5 * x,
        lambda = 0.5, a = 0.0, b = 1.0
      }
      val () = check ("Fredholm2 ElGendi Chebyshev spectral accuracy < 1e-12",
        #converged fElg andalso #maxResidual fElg < 1.0e~11
        andalso approx (1.0e~12, #eval fElg 0.37, Math.exp (~0.37))
        andalso approx (1.0e~12, #eval fElg 0.83, Math.exp (~0.83)))
      val () = check ("Fredholm2 Nystrom Gauss-Legendre spectral accuracy < 1e-12",
        #converged fNys andalso #maxResidual fNys < 1.0e~11
        andalso approx (1.0e~12, #eval fNys 0.37, Math.exp (~0.37)))

      (* 2. Split-kernel Fredholm (Green's function for -y'' + y = 1, y(0)=y(1)=0):
         y(x) + int_0^1 G(x, t) y(t) dt = 0.5*x*(1-x), where G(x,t) = t(1-x) (t<=x), x(1-t) (t>x).
         Wait: y'' = y - 1, y(0)=y(1)=0 => exact y(x) = 1 - cosh(x - 0.5)/cosh(0.5)!
         Check: int_0^1 G(x, t) (1 - y(t)) dt = y(x) => y(x) + int_0^1 G(x,t) y(t) dt = int_0^1 G(x,t) dt = 0.5*x*(1-x)! *)
      val fSplit = IntEq.fredholm2Split {
        method = IntEq.ElGendiChebyshev, nodes = 17, tol = 1.0e~11, refine = true, limits = NONE
      } {
        kLower = fn (x, t) => t * (1.0 - x),
        kUpper = fn (x, t) => x * (1.0 - t),
        g = fn x => 0.5 * x * (1.0 - x),
        lambda = ~1.0, a = 0.0, b = 1.0
      }
      fun greenExact x = 1.0 - Math.cosh (x - 0.5) / Math.cosh 0.5
      val () = check ("Fredholm2Split Green's kernel spectral accuracy < 1e-11",
        #converged fSplit andalso #maxResidual fSplit < 1.0e~10
        andalso approx (1.0e~11, #eval fSplit 0.5, greenExact 0.5)
        andalso approx (1.0e~11, #eval fSplit 0.23, greenExact 0.23))

      (* 3. Nonlinear Volterra 2nd kind: y(x) = g(x) + int_0^x (x - t) * y(t)^2 dt
         Choose exact y(x) = exp(x): int_0^x (x - t) exp(2t) dt = (exp(2x) - 2x - 1)/4
         => g(x) = exp(x) - (exp(2x) - 2x - 1)/4. *)
      fun v2Exact x = Math.exp x
      fun v2G x = Math.exp x - 0.25 * (Math.exp (2.0 * x) - 2.0 * x - 1.0)
      val v2Col = IntEq.volterra2 {
        method = IntEq.VolterraCollocation 2, steps = 32, newtonTol = 1.0e~13, limits = NONE
      } {kernel = fn (x, t, y) => (x - t) * y * y, g = v2G, a = 0.0, b = 1.0}
      val v2Col3 = IntEq.volterra2 {
        method = IntEq.VolterraCollocation 3, steps = 16, newtonTol = 1.0e~13, limits = NONE
      } {kernel = fn (x, t, y) => (x - t) * y * y, g = v2G, a = 0.0, b = 1.0}
      val v2Greg = IntEq.volterra2 {
        method = IntEq.VolterraGregory 4, steps = 64, newtonTol = 1.0e~13, limits = NONE
      } {kernel = fn (x, t, y) => (x - t) * y * y, g = v2G, a = 0.0, b = 1.0}
      val () = check ("Nonlinear Volterra2 Brunner collocation (m=2 O(h^4), m=3 O(h^6) & superconvergent eval)",
        #converged v2Col andalso #converged v2Col3
        andalso approx (5.0e~8, RealVector.sub (#ys v2Col, 32), v2Exact 1.0)
        andalso approx (5.0e~8, #eval v2Col 0.5, v2Exact 0.5)
        andalso approx (1.0e~10, RealVector.sub (#ys v2Col3, 16), v2Exact 1.0))
      val () = check ("Nonlinear Volterra2 Gregory(4) < 5e-7",
        #converged v2Greg
        andalso approx (5.0e~7, RealVector.sub (#ys v2Greg, 64), v2Exact 1.0))

      (* 4. Linear Volterra 1st kind: int_0^x exp(x - t) y(t) dt = x * exp(x)
         Differentiate: y(x) + int_0^x exp(x-t) y(t) dt = (1 + x) exp(x) => y(x) = exp(x)! *)
      val v1Sol16 = IntEq.volterra1 {
        method = IntEq.VolterraCollocation 3, steps = 16, newtonTol = 1.0e~12, limits = NONE
      } {kernel = fn (x, t) => Math.exp (x - t), g = fn x => x * Math.exp x, a = 0.0, b = 1.0}
      val v1Sol32 = IntEq.volterra1 {
        method = IntEq.VolterraCollocation 3, steps = 32, newtonTol = 1.0e~12, limits = NONE
      } {kernel = fn (x, t) => Math.exp (x - t), g = fn x => x * Math.exp x, a = 0.0, b = 1.0}
      val v1Sol4 = IntEq.volterra1 {
        method = IntEq.VolterraCollocation 4, steps = 32, newtonTol = 1.0e~12, limits = NONE
      } {kernel = fn (x, t) => Math.exp (x - t), g = fn x => x * Math.exp x, a = 0.0, b = 1.0}
      val eV1_16 = Real.abs (RealVector.sub (#ys v1Sol16, 16) - Math.exp 1.0)
      val eV1_32 = Real.abs (RealVector.sub (#ys v1Sol32, 32) - Math.exp 1.0)
      val rateV1 = Math.ln (eV1_16 / Real.max (1.0e~16, eV1_32)) / Math.ln 2.0
      val () = check ("Volterra1 A-stable Radau(3) order-3 rate ~3 & Radau(4) < 1e-8",
        rateV1 > 2.8
        andalso approx (2.0e~6, RealVector.sub (#ys v1Sol32, 32), Math.exp 1.0)
        andalso approx (1.0e~6, RealVector.sub (#ys v1Sol32, 0), 1.0)
        andalso approx (1.0e~8, RealVector.sub (#ys v1Sol4, 32), Math.exp 1.0))

      (* 5. Weakly-singular Abel 2nd kind:
         (a) Singular Mittag-Leffler alpha = 1/2:
             y(x) = 1 - (1/sqrt(pi)) int_0^x (x-t)^(-1/2) y(t) dt => y(x) = exp(x)*erfc(sqrt(x)) *)
      val invSqrtPi = 1.0 / Math.sqrt Math.pi
      val abML = IntEq.abel2 {order = 4, steps = 64, newtonTol = 1.0e~12, limits = NONE} {
        alpha = 0.5,
        kernel = fn (_, _, y) => ~invSqrtPi * y,
        g = fn _ => 1.0,
        a = 0.0, b = 1.0
      }
      (* SciPy exact: exp(1)*erfc(1) = 0.42758357615580705, at 0.5 = 0.5231565837302469 *)
      val () = check ("Abel2 singular Mittag-Leffler alpha=1/2 matches exp(x)*erfc(sqrt(x))",
        #converged abML
        andalso approx (5.0e~4, RealVector.sub (#ys abML, 64), 0.42758357615580705)
        andalso approx (5.0e~4, #eval abML 0.5, 0.5231565837302469))

      (* (b) Smooth nonlinear Abel 2nd kind alpha = 1/3 with empirical O(h^p) convergence check!
         Choose exact y(x) = x^2 + 1 on [0, 1], kernel K(x, t, y) = -0.25 * y^2:
         y(t)^2 = t^4 + 2 t^2 + 1;
         int_0^x (x-t)^(-1/3) t^m dt = Gamma(2/3)*Gamma(m+1)/Gamma(m + 5/3) * x^(m + 2/3) *)
      val alpha3 = 1.0 / 3.0
      val beta3 = 2.0 / 3.0
      fun fracPow (m : int, x : real) : real =
        if Real.== (x, 0.0) then 0.0
        else
          let val mf = Real.fromInt m
          in (Special.gamma beta3 * Special.gamma (mf + 1.0) / Special.gamma (mf + 1.0 + beta3))
             * Math.pow (x, mf + beta3) end
      fun ab3Exact x = x * x + 1.0
      fun ab3G x = ab3Exact x + 0.25 * (fracPow (4, x) + 2.0 * fracPow (2, x) + fracPow (0, x))
      fun errAb3 (ord, steps) =
        let
          val sol = IntEq.abel2 {order = ord, steps = steps, newtonTol = 1.0e~13, limits = NONE} {
            alpha = alpha3, kernel = fn (_, _, y) => ~0.25 * y * y, g = ab3G, a = 0.0, b = 1.0
          }
        in Real.abs (RealVector.sub (#ys sol, steps) - ab3Exact 1.0) end
      val e3_16 = errAb3 (3, 16)
      val e3_32 = errAb3 (3, 32)
      val ordEmp3 = Math.ln (e3_16 / e3_32) / Math.ln 2.0
      val e4_32 = errAb3 (4, 32)
      val () = check ("Nonlinear Abel2 alpha=1/3 order-3 empirical convergence rate ~ 3 & order-4 < 1e-6",
        ordEmp3 > 2.6 andalso e4_32 < 1.0e~6)

      (* 6. Weakly-singular Abel 1st kind (alpha = 1/2 and alpha = 1/3):
         int_0^x (x-t)^(-alpha) (1 + 0.2*(x-t)) y(t) dt = g(x) for exact y(x) = exp(-x) -> test polynomial y(x)=1+2x+x^2 first,
         and non-polynomial y(x) = cos(x) / smooth exponential!
         With K(x, t) = 1.0 and y(t) = 1 + t + t^2 + t^3 + t^4, exact g(x) = sum fracPow(m, x). *)
      fun ab1Exact x = 1.0 + x + 0.5 * x * x + (1.0 / 6.0) * x * x * x + (1.0 / 24.0) * x * x * x * x
      fun ab1G (alpha, x) =
        if Real.== (x, 0.0) then 0.0
        else
          let
            val b = 1.0 - alpha
            fun term (m, c) =
              let val mf = Real.fromInt m
              in c * (Special.gamma b * Special.gamma (mf + 1.0) / Special.gamma (mf + 1.0 + b)) * Math.pow (x, mf + b) end
          in term (0, 1.0) + term (1, 1.0) + term (2, 0.5) + term (3, 1.0 / 6.0) + term (4, 1.0 / 24.0) end
      val sAb1Half16 = IntEq.abel1 {order = 3, steps = 16, newtonTol = 1.0e~12, limits = NONE} {
        alpha = 0.5, kernel = fn _ => 1.0, g = fn x => ab1G (0.5, x), a = 0.0, b = 1.0
      }
      val sAb1Half32 = IntEq.abel1 {order = 3, steps = 32, newtonTol = 1.0e~12, limits = NONE} {
        alpha = 0.5, kernel = fn _ => 1.0, g = fn x => ab1G (0.5, x), a = 0.0, b = 1.0
      }
      val ea16 = Real.abs (RealVector.sub (#ys sAb1Half16, 16) - ab1Exact 1.0)
      val ea32 = Real.abs (RealVector.sub (#ys sAb1Half32, 32) - ab1Exact 1.0)
      val rateAb1 = Math.ln (ea16 / Real.max (1.0e~16, ea32)) / Math.ln 2.0
      val sAb1Third = IntEq.abel1 {order = 4, steps = 32, newtonTol = 1.0e~12, limits = NONE} {
        alpha = 1.0 / 3.0, kernel = fn _ => 1.0, g = fn x => ab1G (1.0 / 3.0, x), a = 0.0, b = 1.0
      }
      val () = check ("Abel1 alpha=1/2 order-3 convergence rate ~ 3 & alpha=1/3 order-4 accurate < 1e-6",
        rateAb1 > 2.6 andalso ea32 < 1.0e~4
        andalso approx (1.0e~6, RealVector.sub (#ys sAb1Third, 32), ab1Exact 1.0))
    in () end

  (* ---- 8. Pretty, REPL, and 16 MiB Fixed-Heap Bomb Tests ---- *)

  fun testPrettyAndBombs () : unit =
    let
      (* Smoke-test DiffEqPretty and DiffEqRepl on every solution type *)
      val sIvp = Ivp.solve {
        method = Ivp.RK45, rtol = 1.0e~5, atol = 1.0e~8, atolVec = NONE,
        initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = SOME DiffEqLimits.strict
      } {
        rhs = fn (_, y) => RealVector.fromList [~(RealVector.sub (y, 0))],
        t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
      }
      val sDae = Dae.solve {
        method = Dae.BdfDassl, rtol = 1.0e~5, atol = 1.0e~8, atolVec = NONE,
        initialStep = SOME 1.0e~2, minStep = 1.0e~14, maxStep = NONE,
        maxOrder = SOME 3, excludeAlgebraic = true, computeConsistentIC = true, limits = SOME DiffEqLimits.strict
      } {
        residual = fn (_, y, yp) => RealVector.fromList [RealVector.sub (yp, 0) + RealVector.sub (y, 0)],
        t0 = 0.0, t1 = 1.0, y0 = RealVector.fromList [1.0], yp0 = RealVector.fromList [~1.0],
        varKinds = NONE, jacobian = Dae.DaeFiniteDiffDense, events = []
      }
      val sBvp = Bvp.collocate {
        order = Bvp.Order4, tol = 1.0e~5, bcTol = 1.0e~7,
        maxMeshNodes = 100, maxMeshIter = 10, maxNewtonIter = 15, limits = SOME DiffEqLimits.strict
      } {
        rhs = fn (_, y, _) => RealVector.fromList [RealVector.sub (y, 1), 0.0],
        bc = fn (ya, yb, _) => RealVector.fromList [RealVector.sub (ya, 0), RealVector.sub (yb, 0) - 1.0],
        xs = RealVector.fromList [0.0, 0.5, 1.0],
        yInit = Vector.fromList [RealVector.fromList [0.0, 1.0], RealVector.fromList [0.5, 1.0], RealVector.fromList [1.0, 1.0]],
        pInit = RealVector.fromList [], jacobians = Bvp.noJacobians
      }
      val sSl = SturmLiouville.eigenpair {
        tol = 1.0e~6, splitPoint = NONE, initialBracket = NONE, outputNodes = 41, limits = SOME DiffEqLimits.strict
      } {
        p = fn _ => 1.0, q = fn _ => 0.0, w = fn _ => 1.0,
        a = SturmLiouville.Finite 0.0, b = SturmLiouville.Finite Math.pi,
        bcA = SturmLiouville.Regular {alpha = 1.0, beta = 0.0},
        bcB = SturmLiouville.Regular {alpha = 1.0, beta = 0.0}
      } 0
      val sIe = IntEq.fredholm2 {
        method = IntEq.ElGendiChebyshev, nodes = 9, tol = 1.0e~8, refine = false, limits = SOME DiffEqLimits.strict
      } {kernel = fn _ => 0.0, g = fn x => x, lambda = 1.0, a = 0.0, b = 1.0}

      val () = check ("DiffEqPretty renders all solution summaries non-empty",
        String.size (DiffEqPretty.toStringIvp sIvp) > 10
        andalso String.size (DiffEqPretty.toStringDae sDae) > 10
        andalso String.size (DiffEqPretty.toStringBvp sBvp) > 10
        andalso String.size (DiffEqPretty.toStringSlEigenpair sSl) > 10
        andalso String.size (DiffEqPretty.toStringIntEq sIe) > 10)
      val () = DiffEqRepl.setPrintOptions {precision = 4, maxItems = 4, lineWidth = 72}
      val () = check ("DiffEqRepl get/setPrintOptions & pretty printers work",
        #precision (DiffEqRepl.getPrintOptions ()) = 4
        andalso (ignore (DiffEqRepl.prettyIvp 3 () sIvp);
                 ignore (DiffEqRepl.prettyDae 3 () sDae);
                 ignore (DiffEqRepl.prettyBvp 3 () sBvp);
                 ignore (DiffEqRepl.prettySlEigenpair 3 () sSl);
                 ignore (DiffEqRepl.prettyIntEq 3 () sIe); true))

      (* 16 MiB Fixed-Heap Bomb 1: Finite-time blowup ODE y' = y^2, y(0) = 1, t in [0, 2]
         (exact solution y(t) = 1 / (1 - t) blows up at t = 1!) *)
      val sBlow = Ivp.solve {
        method = Ivp.RK45, rtol = 1.0e~6, atol = 1.0e~9, atolVec = NONE,
        initialStep = SOME 0.05, minStep = 1.0e~12, maxStep = NONE,
        maxOrder = NONE, stiffCheck = false, limits = SOME DiffEqLimits.strict
      } {
        rhs = fn (_, y) => let val v = RealVector.sub (y, 0) in RealVector.fromList [v * v] end,
        t0 = 0.0, t1 = 2.0, y0 = RealVector.fromList [1.0],
        jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
      }
      val () = check ("Blowup ODE y'=y^2 halts cleanly under DiffEqLimits.strict",
        #status sBlow = Ivp.StepUnderflow orelse #status sBlow = Ivp.StepLimitReached)

      (* Bomb 2: Oversized state-dimension bomb rejected pre-allocation *)
      val () = expectsCode ("Ivp rejects state dim > strict.maxStateDim", DiffEqError.LimitExceeded, fn () =>
        Ivp.solve {
          method = Ivp.Bdf, rtol = 1.0e~6, atol = 1.0e~9, atolVec = NONE,
          initialStep = NONE, minStep = 1.0e~14, maxStep = NONE,
          maxOrder = NONE, stiffCheck = false, limits = SOME DiffEqLimits.strict
        } {
          rhs = fn (_, y) => y, t0 = 0.0, t1 = 1.0,
          y0 = RealVector.tabulate (300, fn _ => 1.0),
          jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
        })

      (* Bomb 3: Oversized quadrature node bomb rejected pre-allocation *)
      val () = expectsCode ("IntEq rejects quad nodes > strict.maxQuadNodes", DiffEqError.LimitExceeded, fn () =>
        IntEq.fredholm2 {
          method = IntEq.ElGendiChebyshev, nodes = 600, tol = 1.0e~8, refine = false,
          limits = SOME DiffEqLimits.strict
        } {kernel = fn _ => 0.0, g = fn x => x, lambda = 1.0, a = 0.0, b = 1.0})

      (* Bomb 4: Singular DAE & inconsistent initial condition *)
      val () = expectsCode ("Dae rejects unsolvable/singular DAE cleanly", DiffEqError.SingularJacobian, fn () =>
        Dae.solveConsistentIC {
          residual = fn (_, _, _) => RealVector.fromList [1.0, 2.0],
          t0 = 0.0, y0 = RealVector.fromList [0.0, 0.0], yp0 = RealVector.fromList [0.0, 0.0],
          varKinds = Vector.fromList [Dae.Differential, Dae.Algebraic],
          jacobian = Dae.DaeFiniteDiffDense, tol = 1.0e~10, limits = SOME DiffEqLimits.strict
        })

      (* Bomb 5: Unsolvable BVP (contradictory BCs y(0)=0, y(1)=0 on y'=1) returns SingularSystem *)
      val sUnsolv = Bvp.collocate {
        order = Bvp.Order4, tol = 1.0e~6, bcTol = 1.0e~8,
        maxMeshNodes = 64, maxMeshIter = 5, maxNewtonIter = 10, limits = SOME DiffEqLimits.strict
      } {
        rhs = fn (_, _, _) => RealVector.fromList [1.0],
        bc = fn (ya, yb, _) => RealVector.fromList [RealVector.sub (ya, 0) - RealVector.sub (yb, 0)],
        xs = RealVector.fromList [0.0, 0.5, 1.0],
        yInit = Vector.fromList [RealVector.fromList [0.0], RealVector.fromList [0.5], RealVector.fromList [1.0]],
        pInit = RealVector.fromList [], jacobians = Bvp.noJacobians
      }
      val () = check ("Unsolvable singular BVP fails cleanly without crash",
        #status sUnsolv = Bvp.SingularSystem orelse #status sUnsolv <> Bvp.Converged)

      (* Bomb 6: Non-finite NaN input *)
      val () = expectsCode ("Ivp rejects NaN initial state", DiffEqError.NonFiniteInput, fn () =>
        Ivp.solve Ivp.defaultOptions {
          rhs = fn (_, y) => y, t0 = 0.0, t1 = 1.0,
          y0 = RealVector.fromList [Real.posInf * 0.0],
          jacobian = Ivp.FiniteDiffDense, mass = Ivp.MassIdentity, events = []
        })
    in () end

  val tests =
    Test.describe "math/diffeq"
      [Test.it "ivp-explicit" testIvpExplicit,
       Test.it "ivp-stiff-jacobians-mass" testIvpStiff,
       Test.it "ivp-symplectic-and-events" testIvpSymplecticAndEvents,
       Test.it "dae-dassl-ic-radau-index3" testDae,
       Test.it "bvp-collocation-fd-shooting" testBvp,
       Test.it "sturm-liouville-regular-and-singular" testSturmLiouville,
       Test.it "int-eq-fredholm-volterra-abel" testIntEq,
       Test.it "pretty-repl-and-16mib-bombs" testPrettyAndBombs]
end

structure DiffEqTestMain =
  Main (struct val name = "math/diffeq" val tests = DiffEqTest.tests end)
val () = DiffEqTestMain.main ()
