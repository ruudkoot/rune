(* libraries: test/unit collections random math/algebra math/float compat/nag/core *)
(* End-to-end acceptance suite exercising all six NAG Mark 31.1 core numerical
   compatibility facades in `lib/compat/nag/core`:
     1. NagC02 (Chapter C02: real/complex polynomial zeros & low-degree solvers)
     2. NagC05 (Chapter C05: 1D Brent, pure step-state reverse-comm c05az,
        Lambert W, and nD Powell hybrid / Newton / Broyden / Anderson)
     3. NagC06Series (Chapter C06: Levin/Wynn/Euler acceleration, Chebyshev,
        Crump/Weeks/Talbot inverse Laplace)
     4. NagD01 (Chapter D01: 1D QUADPACK, pure step-state reverse-comm d01ra
        and d01rk, Gaussian/CC weights, Gill-Miller, 2D/3D, Genz-Malik,
        Smolyak sparse grids, Monte Carlo, and QMC)
     5. NagD04 (Chapter D04: Neville high-order 1D derivatives, Richardson
        grad/Jacobian/Hessian, complex-step, and Savitzky-Golay)
     6. NagS (Chapter S01-S22: full special function parity across all 14
        sub-chapters)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure NagCoreCompatTest =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (1.0e~15, tol * Real.max (1.0, Real.max (Real.abs a, Real.abs b)))

  fun cApprox (eps : real, z : Complex.t, w : Complex.t) : bool =
    approx (eps, #re z, #re w) andalso approx (eps, #im z, #im w)

  fun cRelApprox (tol : real, z : Complex.t, w : Complex.t) : bool =
    Complex.isFinite z andalso Complex.isFinite w
    andalso Complex.abs (Complex.sub (z, w))
            <= Real.max (1.0e~14, tol * Real.max (1.0, Real.max (Complex.abs z, Complex.abs w)))

  fun isMathError (MathError.Error _) = true
    | isMathError _ = false

  fun isDimError (MathError.Error {kind = MathError.DimensionMismatch, ...}) = true
    | isDimError _ = false

  fun isBudgetError (MathError.Error {kind = MathError.Budget, ...}) = true
    | isBudgetError _ = false

  fun raisesMath (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle MathError.Error _ => true | _ => false

  fun rootPresent (tol : real, roots : Complex.t vector, target : Complex.t) : bool =
    Vector.exists (fn r => Complex.abs (Complex.sub (r, target)) <= tol) roots

  (* ---- 1. NagC02 (Chapter C02: Polynomial Zeros) ---- *)

  fun testNagC02 () : unit =
    let
      val (q1, q2) = NagC02.c02aj (1.0, ~3.0, 2.0)
      val (q1a, q2a) = NagC02.nag_zeros_quadratic_real (1.0, ~3.0, 2.0)
      val qVec = Vector.fromList [q1, q2]
      val () = check ("C02 c02aj roots {1, 2}",
        rootPresent (1.0e~14, qVec, Complex.fromReal 1.0)
        andalso rootPresent (1.0e~14, qVec, Complex.fromReal 2.0))
      val () = check ("C02 nag_zeros_quadratic_real matches c02aj",
        cApprox (0.0, q1, q1a) andalso cApprox (0.0, q2, q2a))

      val (qh1, qh2) = NagC02.c02aj (1.0e200, ~3.0e200, 2.0e200)
      val qhVec = Vector.fromList [qh1, qh2]
      val () = check ("C02 c02aj 1e200 overflow-safe",
        rootPresent (1.0e~13, qhVec, Complex.fromReal 1.0)
        andalso rootPresent (1.0e~13, qhVec, Complex.fromReal 2.0))

      val (c1, c2, c3) = NagC02.c02ak (1.0, ~6.0, 11.0, ~6.0)
      val (c1a, c2a, c3a) = NagC02.nag_zeros_cubic_real (1.0, ~6.0, 11.0, ~6.0)
      val cVec = Vector.fromList [c1, c2, c3]
      val () = check ("C02 c02ak roots {1, 2, 3}",
        rootPresent (1.0e~13, cVec, Complex.fromReal 1.0)
        andalso rootPresent (1.0e~13, cVec, Complex.fromReal 2.0)
        andalso rootPresent (1.0e~13, cVec, Complex.fromReal 3.0))
      val () = check ("C02 nag_zeros_cubic_real matches c02ak",
        cApprox (0.0, c1, c1a) andalso cApprox (0.0, c2, c2a) andalso cApprox (0.0, c3, c3a))

      val (f1, f2, f3, f4) = NagC02.c02al (1.0, 0.0, 0.0, 0.0, 4.0)
      val (f1a, _, _, _) = NagC02.nag_zeros_quartic_real (1.0, 0.0, 0.0, 0.0, 4.0)
      val fVec = Vector.fromList [f1, f2, f3, f4]
      val () = check ("C02 c02al z^4 + 4 = 0 roots +/-1 +/- i",
        rootPresent (1.0e~12, fVec, Complex.rect (1.0, 1.0))
        andalso rootPresent (1.0e~12, fVec, Complex.rect (1.0, ~1.0))
        andalso rootPresent (1.0e~12, fVec, Complex.rect (~1.0, 1.0))
        andalso rootPresent (1.0e~12, fVec, Complex.rect (~1.0, ~1.0))
        andalso cApprox (0.0, f1, f1a))

      (* Real polynomial: (z - 1)(z - 2)(z - 3)(z - 4)(z - 5) *)
      val rCoeffs = RealVector.fromList [1.0, ~15.0, 85.0, ~225.0, 274.0, ~120.0]
      val rRoots = NagC02.c02ag rCoeffs
      val rRootsAlias = NagC02.nag_zeros_poly_real rCoeffs
      val rCert = NagC02.nag_zeros_poly_real_with NagC02.defaultPolyOpts rCoeffs
      val () = check ("C02 c02ag finds 5 real roots",
        Vector.length rRoots = 5
        andalso Vector.length rRootsAlias = 5
        andalso #converged rCert
        andalso #maxBackwardError rCert < 1.0e~13
        andalso rootPresent (1.0e~11, rRoots, Complex.fromReal 1.0)
        andalso rootPresent (1.0e~11, rRoots, Complex.fromReal 5.0))
      val () = check ("C02 evalReal and backwardErrorReal at root",
        Complex.abs (NagC02.nag_poly_eval_real (rCoeffs, Complex.fromReal 3.0)) < 1.0e~12
        andalso NagC02.nag_poly_backward_error_real (rCoeffs, Vector.sub (rRoots, 0)) < 1.0e~13)

      (* Complex polynomial: (z - (1+i))(z - (2-3i))(z + 4i)
         = (z^2 + (-3+2i)z + (5-i))(z + 4i)
         = z^3 + (-3+6i)z^2 + (-3-13i)z + (4+20i) *)
      val cCoeffs = Vector.fromList [
        Complex.one,
        Complex.rect (~3.0, 6.0),
        Complex.rect (~3.0, ~13.0),
        Complex.rect (4.0, 20.0)
      ]
      val cRoots = NagC02.c02af cCoeffs
      val cRootsAlias = NagC02.nag_zeros_poly_complex cCoeffs
      val cCert = NagC02.nag_zeros_poly_complex_with NagC02.defaultPolyOpts cCoeffs
      val () = check ("C02 c02af finds 3 complex roots",
        Vector.length cRoots = 3
        andalso Vector.length cRootsAlias = 3
        andalso #converged cCert
        andalso #maxBackwardError cCert < 1.0e~13
        andalso rootPresent (1.0e~12, cRoots, Complex.rect (1.0, 1.0))
        andalso rootPresent (1.0e~12, cRoots, Complex.rect (2.0, ~3.0))
        andalso rootPresent (1.0e~12, cRoots, Complex.rect (0.0, ~4.0)))
      val () = check ("C02 evalComplex and backwardErrorComplex at root",
        Complex.abs (NagC02.nag_poly_eval_complex (cCoeffs, Complex.rect (1.0, 1.0))) < 1.0e~12
        andalso NagC02.nag_poly_backward_error_complex (cCoeffs, Vector.sub (cRoots, 0)) < 1.0e~13)

      val () = check ("C02 invalid inputs raise MathError.Error",
        raisesMath (fn () => NagC02.c02aj (0.0, 1.0, 1.0))
        andalso raisesMath (fn () => NagC02.c02ag (RealVector.fromList [])))
    in () end

  (* ---- 2. NagC05 (Chapter C05: Roots, Reverse-Comm c05az, Lambert W, nD Systems) ---- *)

  fun runC05azLoop (f : real -> real, a : real, b : real, tol : real, maxIter : int) : NagC05.root_result * int =
    let
      fun loop (NagC05.C05azDone res, evals) = (res, evals)
        | loop (NagC05.C05azNeedEval {x, state}, evals) =
            loop (NagC05.c05az (NagC05.C05azEval {state = state, fx = f x}), evals + 1)
    in
      loop (NagC05.c05az (NagC05.C05azStart {a = a, b = b, tol = tol, maxIter = maxIter}), 0)
    end

  fun testNagC05 () : unit =
    let
      fun fDottie x = Math.cos x - x
      val rAy = NagC05.c05ay {f = fDottie, a = 0.0, b = 1.0, tol = 1.0e~13, maxIter = 100}
      val rAyAlias = NagC05.nag_zero_cont_func_bd_1 {f = fDottie, a = 0.0, b = 1.0, tol = 1.0e~13, maxIter = 100}
      val (rAz, azEvals) = runC05azLoop (fDottie, 0.0, 1.0, 1.0e~13, 100)
      val () = check ("C05 c05ay finds Dottie root",
        #converged rAy
        andalso approx (1.0e~12, #root rAy, 0.7390851332151607)
        andalso Real.== (#root rAy, #root rAyAlias))
      val () = check ("C05 c05az reverse-comm matches c05ay bit-for-bit",
        #converged rAz
        andalso azEvals >= 3
        andalso Real.== (#root rAz, #root rAy)
        andalso Real.== (#value rAz, #value rAy)
        andalso #iterations rAz = #iterations rAy)

      (* Pure immutability/forking check on c05azInit/c05azStep *)
      val s0 = NagC05.c05azInit {a = 1.0, b = 2.0, tol = 1.0e~12, maxIter = 100}
      val forkOk =
        case s0 of
          NagC05.C05azNeedEval {x = x0, state = st0} =>
            let
              val branchA = NagC05.c05azStep (st0, x0 * x0 - 2.0)
              val branchB = NagC05.c05azStep (st0, x0 * x0 * x0 - 3.0)
              fun finish (f, NagC05.C05azDone r) = r
                | finish (f, NagC05.C05azNeedEval {x, state}) =
                    finish (f, NagC05.nag_zero_cont_func_bd_rcomm (NagC05.C05azEval {state = state, fx = f x}))
              val resA = finish (fn x => x * x - 2.0, branchA)
              val resB = finish (fn x => x * x * x - 3.0, branchB)
            in
              #converged resA andalso #converged resB
              andalso approx (1.0e~11, #root resA, Math.sqrt 2.0)
              andalso approx (1.0e~11, #root resB, Special.cbrt 3.0)
            end
        | NagC05.C05azDone _ => false
      val () = check ("C05 c05az pure immutable state fork", forkOk)
      val () = check ("C05 c05az unbracketed raises MathError.Error",
        raisesMath (fn () => runC05azLoop (fn x => x * x + 1.0, 0.0, 2.0, 1.0e~10, 50)))

      (* Lambert W *)
      val w0 = NagC05.c05ba (NagC05.PrincipalBranch, 1.0)
      val wm1 = NagC05.c05ba (NagC05.LowerBranch, ~0.2)
      val wk = NagC05.c05bb (1, Complex.rect (1.0, 2.0))
      val () = check ("C05 c05ba W_0 and W_-1",
        approx (1.0e~14, w0, 0.5671432904097838)
        andalso Real.== (w0, NagC05.nag_lambert_w0 1.0)
        andalso Real.== (w0, NagC05.nag_lambert_w (NagC05.PrincipalBranch, 1.0))
        andalso approx (1.0e~13, wm1, ~2.5426413577735265)
        andalso Real.== (wm1, NagC05.nag_lambert_wm1 ~0.2))
      val () = check ("C05 c05bb complex Lambert W satisfies w*exp(w) = z",
        cApprox (1.0e~12, Complex.mul (wk, Complex.exp wk), Complex.rect (1.0, 2.0))
        andalso cApprox (0.0, wk, NagC05.nag_lambert_w_complex (1, Complex.rect (1.0, 2.0))))

      (* 1D companion aliases *)
      val brkOpt = NagC05.nag_zero_bracket {f = fn x => x * x - 10.0, a = 1.0, b = 2.0, factor = 2.0, maxIter = 20}
      val () = check ("C05 nag_zero_bracket finds bracket", Option.isSome brkOpt)
      val r748 = NagC05.nag_zero_cont_func_toms748 {
        f = fDottie, a = 0.0, b = 1.0, absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 50
      }
      val rNewt = NagC05.nag_zero_cont_func_newton {
        f = fn x => x * x - 2.0, df = fn x => 2.0 * x, x0 = 1.5,
        bracket = SOME (1.0, 2.0), absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 30
      }
      val rHall = NagC05.nag_zero_cont_func_halley {
        f = fn x => x * x * x - 2.0, df = fn x => 3.0 * x * x, d2f = fn x => 6.0 * x,
        x0 = 1.5, bracket = SOME (1.0, 2.0), absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 30
      }
      val () = check ("C05 TOMS-748 / Newton / Halley 1D",
        #converged r748 andalso approx (1.0e~13, #root r748, 0.7390851332151607)
        andalso #converged rNewt andalso approx (1.0e~14, #root rNewt, Math.sqrt 2.0)
        andalso #converged rHall andalso approx (1.0e~14, #root rHall, Special.cbrt 2.0))

      (* nD nonlinear systems: 2D Rosenbrock F(x, y) = (1 - x, 10 * (y - x^2)) *)
      fun fRosen (v : RealVector.vector) : RealVector.vector =
        let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
        in RealVector.fromList [1.0 - x, 10.0 * (y - x * x)] end
      fun jRosen (v : RealVector.vector) : RealVector.vector vector =
        let val x = RealVector.sub (v, 0)
        in Vector.fromList [
             RealVector.fromList [~1.0, 0.0],
             RealVector.fromList [~20.0 * x, 10.0]
           ] end
      val x0 = RealVector.fromList [~1.2, 1.0]
      val rQb = NagC05.c05qb {f = fRosen, x0 = x0, tol = 1.0e~11}
      val rQc = NagC05.c05qc {f = fRosen, x0 = x0, tol = 1.0e~11, maxEval = 500}
      val rRb = NagC05.c05rb {f = fRosen, jac = jRosen, x0 = x0, tol = 1.0e~11}
      val rRc = NagC05.c05rc {f = fRosen, jac = jRosen, x0 = x0, tol = 1.0e~11, maxEval = 500}
      val rQbA = NagC05.nag_zero_nonlin_eqns_hybrd_easy {f = fRosen, x0 = x0, tol = 1.0e~11}
      val rQcA = NagC05.nag_zero_nonlin_eqns_hybrd {f = fRosen, x0 = x0, tol = 1.0e~11, maxEval = 500}
      val rRbA = NagC05.nag_zero_nonlin_eqns_hybrj_easy {f = fRosen, jac = jRosen, x0 = x0, tol = 1.0e~11}
      val rRcA = NagC05.nag_zero_nonlin_eqns_hybrj {f = fRosen, jac = jRosen, x0 = x0, tol = 1.0e~11, maxEval = 500}
      val rDn = NagC05.nag_zero_nonlin_eqns_newton {f = fRosen, jac = SOME jRosen, x0 = x0, tol = 1.0e~11, maxIter = 50}
      val rBr = NagC05.nag_zero_nonlin_eqns_broyden {
        f = fRosen, x0 = RealVector.fromList [0.5, 0.5], kind = RootFind.GoodBroyden, tol = 1.0e~10, maxIter = 80
      }
      val rAnd = NagC05.nag_fixed_point_anderson {
        g = fn v => RealVector.fromList [0.5 * Math.cos (RealVector.sub (v, 1)), 0.5 * Math.sin (RealVector.sub (v, 0))],
        x0 = RealVector.fromList [0.1, 0.1], kind = RootFind.TypeII, m = 4, beta = 1.0, tol = 1.0e~11, maxIter = 50
      }
      fun sysAtOne (r : NagC05.sys_result) =
        #converged r andalso #residualNorm r < 1.0e~9
        andalso approx (1.0e~9, RealVector.sub (#x r, 0), 1.0)
        andalso approx (1.0e~9, RealVector.sub (#x r, 1), 1.0)
      val () = check ("C05 c05qb/qc/rb/rc & long aliases solve Rosenbrock",
        sysAtOne rQb andalso sysAtOne rQc andalso sysAtOne rRb andalso sysAtOne rRc
        andalso sysAtOne rQbA andalso sysAtOne rQcA andalso sysAtOne rRbA andalso sysAtOne rRcA
        andalso sysAtOne rDn andalso sysAtOne rBr)
      val () = check ("C05 Anderson fixed point converges",
        #converged rAnd andalso #residualNorm rAnd < 1.0e~10)
    in () end

  (* ---- 3. NagC06Series (Chapter C06: Series Acceleration & Inverse Laplace) ---- *)

  fun testNagC06Series () : unit =
    let
      val baselTerms = RealVector.tabulate (25, fn k =>
        let val n = Real.fromInt (k + 1) in 1.0 / (n * n) end)
      val piSqOver6 = Math.pi * Math.pi / 6.0
      val levU = NagC06Series.c06ba baselTerms
      val levUA = NagC06Series.nag_sum_accelerate_levin baselTerms
      val () = check ("C06 c06ba Levin u accelerates Basel series",
        #converged levU andalso approx (1.0e~9, #value levU, piSqOver6)
        andalso Real.== (#value levU, #value levUA))

      val altTerms = RealVector.tabulate (20, fn k =>
        let val sgn = if (k mod 2) = 0 then 1.0 else ~1.0
        in sgn / Real.fromInt (k + 1) end)
      val levT = NagC06Series.nag_sum_accelerate_levin_t altTerms
      val levD = NagC06Series.nag_sum_accelerate_levin_d altTerms
      val eul = NagC06Series.nag_sum_euler_alt altTerms
      val partialAlt = RealVector.tabulate (20, fn n =>
        let
          fun sumTo (i, acc) =
            if i > n then acc
            else sumTo (i + 1, acc + RealVector.sub (altTerms, i))
        in sumTo (0, 0.0) end)
      val wynn = NagC06Series.nag_sum_wynn partialAlt
      val () = check ("C06 Levin t/d, Euler, Wynn sum alternating ln 2",
        approx (1.0e~8, #value levT, FloatConst.ln2)
        andalso approx (1.0e~7, #value levD, FloatConst.ln2)
        andalso approx (1.0e~9, #value eul, FloatConst.ln2)
        andalso approx (1.0e~8, #value wynn, FloatConst.ln2))

      (* Chebyshev: T_0(t) + 2*T_1(t) + 3*T_2(t) = 1 + 2t + 3(2t^2 - 1) = 6t^2 + 2t - 2 *)
      val chebCoeffs = RealVector.fromList [1.0, 2.0, 3.0]
      val chUnit = NagC06Series.nag_sum_chebyshev_unit (chebCoeffs, 0.5)
      val chInt = NagC06Series.c06da {coeffs = chebCoeffs, a = 0.0, b = 4.0, x = 3.0}
      val chIntA = NagC06Series.nag_sum_chebyshev {coeffs = chebCoeffs, a = 0.0, b = 4.0, x = 3.0}
      val () = check ("C06 c06da Chebyshev evaluation",
        approx (1.0e~14, chUnit, 0.5)
        andalso approx (1.0e~14, chInt, 0.5)
        andalso Real.== (chInt, chIntA))

      (* Inverse Laplace: F(s) = 1 / (s + 1) -> exp(-t) *)
      fun invSplus1 s = Complex.divide (Complex.one, Complex.add (s, Complex.one))
      val t = 1.5
      val expNegT = Math.exp (~t)
      val rCrump = NagC06Series.c06la {f = invSplus1, t = t, alpha = 0.0, tol = 1.0e~8, maxTerms = 40}
      val rCrumpA = NagC06Series.nag_invlaplace_crump {f = invSplus1, t = t, alpha = 0.0, tol = 1.0e~8, maxTerms = 40}
      val rWeeks = NagC06Series.c06lb {f = invSplus1, t = t, sigma = NONE, b = NONE, n = 64}
      val rWeeksA = NagC06Series.nag_invlaplace_weeks {f = invSplus1, t = t, sigma = NONE, b = NONE, n = 64}
      val rTalbot = NagC06Series.nag_invlaplace_talbot {f = invSplus1, t = t, shift = 0.0, m = 32}
      val () = check ("C06 c06la/c06lb/Talbot inverse Laplace exp(-1.5)",
        #converged rCrump andalso approx (1.0e~7, #value rCrump, expNegT)
        andalso Real.== (#value rCrump, #value rCrumpA)
        andalso #converged rWeeks andalso approx (1.0e~7, #value rWeeks, expNegT)
        andalso Real.== (#value rWeeks, #value rWeeksA)
        andalso #converged rTalbot andalso approx (1.0e~9, #value rTalbot, expNegT))
    in () end

  (* ---- 4. NagD01 (Chapter D01: 1D/Multi-D Quadrature & Reverse-Comm d01ra/d01rk) ---- *)

  fun runD01raLoop (opts : NagD01.quad_opts, f : real -> real,
                    a : NagD01.bound, b : NagD01.bound) : NagD01.quad_result * int =
    let
      fun loop (NagD01.D01raDone res, steps) = (res, steps)
        | loop (NagD01.D01raNeedEval {points, state}, steps) =
            let val vals = RealVector.map f points
            in loop (NagD01.d01ra (NagD01.D01raEval {state = state, values = vals}), steps + 1) end
    in
      loop (NagD01.d01ra (NagD01.D01raStart {opts = opts, a = a, b = b}), 0)
    end

  fun runD01rkLoop (opts : NagD01.quad_opts, f : real -> real,
                    a : NagD01.bound, b : NagD01.bound) : NagD01.quad_result * int =
    let
      fun loop (NagD01.D01rkDone res, steps) = (res, steps)
        | loop (NagD01.D01rkNeedEval {x, state}, steps) =
            loop (NagD01.d01rk (NagD01.D01rkEval {state = state, fx = f x}), steps + 1)
    in
      loop (NagD01.d01rk (NagD01.D01rkStart {opts = opts, a = a, b = b}), 0)
    end

  fun testNagD01 () : unit =
    let
      val opts = NagD01.defaultQuadOpts

      (* 1D QUADPACK family *)
      val rAj = NagD01.d01aj opts (Math.sin, 0.0, Math.pi)
      val rAk = NagD01.d01ak opts (fn x => Math.cos (5.0 * x), 0.0, Math.pi * 0.5)
      val rAl = NagD01.d01al opts (fn x => Real.abs (x - 0.3), 0.0, 1.0, RealVector.fromList [0.3])
      val rAm = NagD01.d01am opts (fn x => Math.exp (~x), Integrate.Finite 0.0, Integrate.PosInf)
      val rAn = NagD01.d01an opts {f = fn x => Math.exp (~x), a = 0.0, b = 1.0, omega = 10.0, weight = Integrate.CosWeight}
      val expAn = (1.0 - Math.exp ~1.0 * (Math.cos 10.0 - 10.0 * Math.sin 10.0)) / 101.0
      val rFour = NagD01.nag_quad_1d_inf_wt_trig opts {f = fn x => Math.exp (~x), a = 0.0, omega = 2.0, weight = Integrate.SinWeight}
      val rAp = NagD01.d01ap opts {f = fn _ => 1.0, a = 0.0, b = 1.0, alpha = ~0.5, beta = ~0.5, mu = 0, nu = 0}
      val rAq = NagD01.d01aq opts {f = fn _ => 1.0, a = ~1.0, b = 1.0, c = 0.5}
      val rTs = NagD01.nag_quad_1d_tanh_sinh opts (fn x => 1.0 / Math.sqrt x, 0.0, 1.0)
      val rRj = NagD01.d01rj opts (Math.sin, Integrate.Finite 0.0, Integrate.Finite Math.pi)
      val () = check ("D01 d01aj/ak/al/am/rj finite and semi-infinite",
        #converged rAj andalso approx (1.0e~12, #value rAj, 2.0)
        andalso Real.== (#value rAj, #value (NagD01.nag_quad_1d_fin_gen opts (Math.sin, 0.0, Math.pi)))
        andalso #converged rAk andalso approx (1.0e~11, #value rAk, 0.2)
        andalso Real.== (#value rAk, #value (NagD01.nag_quad_1d_osc_gen opts (fn x => Math.cos (5.0 * x), 0.0, Math.pi * 0.5)))
        andalso #converged rAl andalso approx (1.0e~12, #value rAl, 0.29)
        andalso Real.== (#value rAl, #value (NagD01.nag_quad_1d_fin_breakpts opts (fn x => Real.abs (x - 0.3), 0.0, 1.0, RealVector.fromList [0.3])))
        andalso #converged rAm andalso approx (1.0e~10, #value rAm, 1.0)
        andalso Real.== (#value rAm, #value (NagD01.nag_quad_1d_inf opts (fn x => Math.exp (~x), Integrate.Finite 0.0, Integrate.PosInf)))
        andalso #converged rRj andalso Real.== (#value rRj, #value rAj)
        andalso Real.== (#value rRj, #value (NagD01.nag_quad_1d_gen opts (Math.sin, Integrate.Finite 0.0, Integrate.Finite Math.pi))))
      val () = check ("D01 d01an/QAWF/d01ap/d01aq/tanhSinh",
        #converged rAn andalso approx (1.0e~9, #value rAn, expAn)
        andalso Real.== (#value rAn, #value (NagD01.nag_quad_1d_fin_wt_trig opts {f = fn x => Math.exp (~x), a = 0.0, b = 1.0, omega = 10.0, weight = Integrate.CosWeight}))
        andalso #converged rFour andalso approx (1.0e~7, #value rFour, 0.4)
        andalso #converged rAp andalso approx (1.0e~9, #value rAp, Math.pi)
        andalso Real.== (#value rAp, #value (NagD01.nag_quad_1d_fin_wt_alglog opts {f = fn _ => 1.0, a = 0.0, b = 1.0, alpha = ~0.5, beta = ~0.5, mu = 0, nu = 0}))
        andalso #converged rAq andalso approx (1.0e~9, #value rAq, ~(Math.ln 3.0))
        andalso Real.== (#value rAq, #value (NagD01.nag_quad_1d_fin_wt_cauchy opts {f = fn _ => 1.0, a = ~1.0, b = 1.0, c = 0.5}))
        andalso #converged rTs andalso approx (1.0e~9, #value rTs, 2.0))

      (* Reverse-communication d01ra (vectorized) and d01rk (scalar) *)
      val (rRaFin, raSteps) = runD01raLoop (opts, Math.sin, Integrate.Finite 0.0, Integrate.Finite Math.pi)
      val (rRaInf, _) = runD01raLoop (opts, fn x => Math.exp (~x), Integrate.Finite 0.0, Integrate.PosInf)
      val rRjExp = NagD01.d01rj opts (Math.exp, Integrate.Finite 0.0, Integrate.Finite 1.0)
      val (rRkExp, rkSteps) = runD01rkLoop (opts, Math.exp, Integrate.Finite 0.0, Integrate.Finite 1.0)
      val () = check ("D01 d01ra vectorized reverse-comm matches d01rj bit-for-bit",
        #converged rRaFin andalso raSteps = 21
        andalso Real.== (#value rRaFin, #value rRj)
        andalso Real.== (#absError rRaFin, #absError rRj)
        andalso #converged rRaInf andalso Real.== (#value rRaInf, #value rAm))
      val () = check ("D01 d01rk scalar reverse-comm matches d01rj bit-for-bit",
        #converged rRkExp andalso rkSteps = 21
        andalso Real.== (#value rRkExp, #value rRjExp)
        andalso approx (1.0e~12, #value rRkExp, Math.e - 1.0))

      (* Degenerate interval, bad length error, and immutable state forking on d01ra *)
      val degStep = NagD01.nag_quad_1d_gen_vec_multi_rcomm (
        NagD01.D01raStart {opts = opts, a = Integrate.Finite 1.0, b = Integrate.Finite 1.0})
      val degOk =
        case degStep of
          NagD01.D01raDone r => Real.== (#value r, 0.0) andalso #evaluations r = 0
        | NagD01.D01raNeedEval _ => false
      val () = check ("D01 d01ra zero-width interval terminates immediately", degOk)

      val sInit = NagD01.d01raInit opts (Integrate.Finite 0.0, Integrate.Finite 1.0)
      val () =
        case sInit of
          NagD01.D01raNeedEval {state, ...} =>
            (Expect.raises ("D01 d01ra mismatched values length raises DimensionMismatch", isDimError,
               fn () => NagD01.d01raStep (state, RealVector.fromList [1.0, 2.0]));
             let
               fun finish (f, NagD01.D01raDone r) = r
                 | finish (f, NagD01.D01raNeedEval {points, state = st}) =
                     finish (f, NagD01.d01raStep (st, RealVector.map f points))
               val resSq = finish (fn x => x * x, sInit)
               val resCu = finish (fn x => x * x * x, sInit)
             in
               check ("D01 d01ra pure immutable state fork",
                 approx (1.0e~12, #value resSq, 1.0 / 3.0)
                 andalso approx (1.0e~12, #value resCu, 0.25))
             end)
        | NagD01.D01raDone _ => check ("D01 d01ra expected NeedEval", false)

      (* Gaussian & Clenshaw-Curtis weights (d01tb) *)
      val gl = NagD01.d01tb (NagD01.GaussLegendre, 4)
      val gh = NagD01.nag_quad_gauss_weights (NagD01.GaussHermite, 3)
      val glag = NagD01.d01tb (NagD01.GaussLaguerre 0.0, 3)
      val gjac = NagD01.d01tb (NagD01.GaussJacobi (0.0, 0.0), 4)
      val gc1 = NagD01.d01tb (NagD01.GaussChebyshev1, 4)
      val gc2 = NagD01.d01tb (NagD01.GaussChebyshev2, 4)
      val glob = NagD01.d01tb (NagD01.GaussLobatto, 4)
      val grad = NagD01.d01tb (NagD01.GaussRadau, 4)
      val cc = NagD01.d01tb (NagD01.ClenshawCurtis, 5)
      fun sumW v = RealVector.foldl (op +) 0.0 v
      val () = check ("D01 d01tb all 9 weight families",
        approx (1.0e~13, sumW (#weights gl), 2.0)
        andalso approx (1.0e~13, sumW (#weights gh), Math.sqrt Math.pi)
        andalso approx (1.0e~13, sumW (#weights glag), 1.0)
        andalso approx (1.0e~13, sumW (#weights gjac), 2.0)
        andalso approx (1.0e~13, sumW (#weights gc1), Math.pi)
        andalso approx (1.0e~13, sumW (#weights gc2), 0.5 * Math.pi)
        andalso approx (1.0e~13, sumW (#weights glob), 2.0)
        andalso approx (1.0e~13, sumW (#weights grad), 2.0)
        andalso approx (1.0e~13, sumW (#weights cc), 2.0))

      (* Tabulated data: Gill-Miller d01ga, trapz, simpson *)
      val xs = RealVector.tabulate (21, fn i => Real.fromInt i * (Math.pi / 20.0))
      val ys = RealVector.map Math.sin xs
      val rGa = NagD01.d01ga (xs, ys)
      val rGaA = NagD01.nag_quad_1d_data (xs, ys)
      val rTr = NagD01.nag_quad_1d_trapz (xs, ys)
      val rSp = NagD01.nag_quad_1d_simpson (xs, ys)
      val () = check ("D01 d01ga Gill-Miller, trapz, and simpson",
        approx (1.0e~4, #value rGa, 2.0)
        andalso Real.== (#value rGa, #value rGaA)
        andalso approx (1.0e~2, rTr, 2.0)
        andalso approx (1.0e~4, rSp, 2.0))

      (* 2D / 3D iterated quadrature *)
      val rDa = NagD01.d01da opts {
        f = fn (x, y) => x * y,
        xMin = 0.0, xMax = 1.0,
        yMin = fn _ => 0.0, yMax = fn x => x
      }
      val r3d = NagD01.nag_quad_3d_fin {absTol = 1.0e~7, relTol = 1.0e~7, maxSubdivisions = 50} {
        f = fn (_, _, _) => 1.0,
        xMin = 0.0, xMax = 1.0,
        yMin = fn _ => 0.0, yMax = fn x => 1.0 - x,
        zMin = fn _ => 0.0, zMax = fn (x, y) => 1.0 - x - y
      }
      val () = check ("D01 d01da 2D and 3D iterated integrals",
        #converged rDa andalso approx (1.0e~10, #value rDa, 0.125)
        andalso #converged r3d andalso approx (1.0e~7, #value r3d, 1.0 / 6.0))

      (* Genz-Malik cubature d01fc *)
      val lo3 = RealVector.fromList [0.0, 0.0, 0.0]
      val hi3 = RealVector.fromList [1.0, 1.0, 1.0]
      fun fExpSum (v : RealVector.vector) : real =
        Math.exp (RealVector.foldl (op +) 0.0 v)
      val expCube = (Math.e - 1.0) * (Math.e - 1.0) * (Math.e - 1.0)
      val rFc = NagD01.d01fc NagD01.defaultCubatureOpts {f = fExpSum, lower = lo3, upper = hi3}
      val rFcA = NagD01.nag_quad_md_adapt NagD01.defaultCubatureOpts {f = fExpSum, lower = lo3, upper = hi3}
      val () = check ("D01 d01fc Genz-Malik 3D cubature",
        #converged rFc andalso approx (1.0e~7, #value rFc, expCube)
        andalso Real.== (#value rFc, #value rFcA))

      (* Smolyak sparse grids d01es (both NestedClenshawCurtis and KronrodPatterson) *)
      val lo4 = RealVector.fromList [0.0, 0.0, 0.0, 0.0]
      val hi4 = RealVector.fromList [1.0, 1.0, 1.0, 1.0]
      fun fPoly4 (v : RealVector.vector) : real =
        let
          val x0 = RealVector.sub (v, 0)
          val x1 = RealVector.sub (v, 1)
          val x2 = RealVector.sub (v, 2)
          val x3 = RealVector.sub (v, 3)
        in
          x0 * x0 + x1 * x2 + x3 * x3 * x3
        end
      val expPoly4 = 1.0 / 3.0 + 0.25 + 0.25
      val rEsCc = NagD01.d01es {
        f = fPoly4, lower = lo4, upper = hi4, level = 3,
        rule = Integrate.NestedClenshawCurtis, maxEval = 5000
      }
      val rEsKp = NagD01.nag_quad_md_sgq_multi_vec {
        f = fPoly4, lower = lo4, upper = hi4, level = 2,
        rule = Integrate.KronrodPatterson, maxEval = 5000
      }
      val () = check ("D01 d01es Smolyak sparse grid CC and KP",
        #converged rEsCc andalso approx (1.0e~11, #value rEsCc, expPoly4)
        andalso #converged rEsKp andalso approx (1.0e~11, #value rEsKp, expPoly4))

      (* Monte Carlo d01gb and QMC d01xb *)
      val rng0 = Random.fromSeed 0wxD01C04E
      val rGb = NagD01.d01gb {
        f = fExpSum, lower = lo3, upper = hi3,
        samples = 4000, antithetic = true, rng = rng0
      }
      val rXb = NagD01.d01xb {
        f = fExpSum, lower = lo3, upper = hi3,
        samples = 512, shifts = 8, sequence = Qmc.Sobol, rng = #rng rGb
      }
      val () = check ("D01 d01gb Monte Carlo and d01xb QMC",
        approx (0.15, #value rGb, expCube)
        andalso approx (0.05, #value rXb, expCube)
        andalso #evaluations rGb = 4000
        andalso #evaluations rXb = 4096)

      (* 16 MiB bomb-bound checks: Smolyak node budget & non-integrable singularity *)
      val () = Expect.raises ("D01 d01es budget guard raises Budget", isBudgetError, fn () =>
        NagD01.d01es {
          f = fPoly4, lower = lo4, upper = hi4, level = 5,
          rule = Integrate.NestedClenshawCurtis, maxEval = 10
        })
      val rBomb = NagD01.d01aj {absTol = 1.0e~10, relTol = 1.0e~10, maxSubdivisions = 50}
        (fn x => if Real.== (x, 0.0) then 1.0e30 else 1.0 / (x * x), 0.0, 1.0)
      val () = check ("D01 d01aj non-integrable bomb stops cleanly without OOM",
        not (#converged rBomb))
    in () end

  (* ---- 5. NagD04 (Chapter D04: Numerical Differentiation) ---- *)

  fun testNagD04 () : unit =
    let
      val x0 = 0.5
      val expX0 = Math.exp x0
      val rHo = NagD04.d04aa {f = Math.exp, x = x0, maxOrder = 6, step = 0.25}
      val rHoA = NagD04.nag_numdiff_1d_high_order {f = Math.exp, x = x0, maxOrder = 6, step = 0.25}
      val () = check ("D04 d04aa orders 1..6 of exp(0.5)",
        RealVector.length (#derivs rHo) = 6
        andalso Real.== (RealVector.sub (#derivs rHo, 0), RealVector.sub (#derivs rHoA, 0))
        andalso approx (1.0e~10, RealVector.sub (#derivs rHo, 0), expX0)
        andalso approx (1.0e~9, RealVector.sub (#derivs rHo, 1), expX0)
        andalso approx (1.0e~7, RealVector.sub (#derivs rHo, 3), expX0)
        andalso approx (1.0e~4, RealVector.sub (#derivs rHo, 5), expX0))

      val d1 = NagD04.nag_numdiff_1d {f = Math.sin, x = 0.7, step = NONE, order = 1}
      val d2 = NagD04.nag_numdiff_1d {f = Math.sin, x = 0.7, step = NONE, order = 2}
      val () = check ("D04 nag_numdiff_1d orders 1 and 2",
        approx (1.0e~10, #value d1, Math.cos 0.7)
        andalso approx (1.0e~7, #value d2, ~(Math.sin 0.7)))

      (* Scalar f(x, y) = x^2 * y + sin(y) *)
      fun fScal (v : RealVector.vector) : real =
        let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
        in x * x * y + Math.sin y end
      val pt = RealVector.fromList [2.0, 0.5]
      val gRes = NagD04.nag_numdiff_grad {f = fScal, x = pt, step = NONE}
      val hRes = NagD04.nag_numdiff_hessian {f = fScal, x = pt, step = NONE}
      val () = check ("D04 nag_numdiff_grad matches analytic",
        approx (1.0e~9, RealVector.sub (#value gRes, 0), 2.0)
        andalso approx (1.0e~9, RealVector.sub (#value gRes, 1), 4.0 + Math.cos 0.5))
      val () = check ("D04 nag_numdiff_hessian matches analytic",
        approx (1.0e~6, RealVector.sub (Vector.sub (#value hRes, 0), 0), 1.0)
        andalso approx (1.0e~6, RealVector.sub (Vector.sub (#value hRes, 0), 1), 4.0)
        andalso approx (1.0e~6, RealVector.sub (Vector.sub (#value hRes, 1), 0), 4.0)
        andalso approx (1.0e~6, RealVector.sub (Vector.sub (#value hRes, 1), 1), ~(Math.sin 0.5)))

      val jRes = NagD04.nag_numdiff_jacobian {
        f = fn v =>
          let val x = RealVector.sub (v, 0) val y = RealVector.sub (v, 1)
          in RealVector.fromList [x * y, x * x - y] end,
        x = pt, step = NONE
      }
      val () = check ("D04 nag_numdiff_jacobian matches analytic",
        approx (1.0e~9, RealVector.sub (Vector.sub (#value jRes, 0), 0), 0.5)
        andalso approx (1.0e~9, RealVector.sub (Vector.sub (#value jRes, 0), 1), 2.0)
        andalso approx (1.0e~9, RealVector.sub (Vector.sub (#value jRes, 1), 0), 4.0)
        andalso approx (1.0e~9, RealVector.sub (Vector.sub (#value jRes, 1), 1), ~1.0))

      val cs = NagD04.nag_numdiff_complex_step {
        f = fn z => Complex.mul (Complex.exp z, Complex.sin z),
        x = 0.5, step = NONE
      }
      val csRef = Math.exp 0.5 * (Math.sin 0.5 + Math.cos 0.5)
      val () = check ("D04 nag_numdiff_complex_step machine precision",
        approx (1.0e~14, cs, csRef))

      val sgNodes = RealVector.fromList [~2.0, ~1.0, 0.0, 1.0, 2.0]
      val sgW = NagD04.nag_numdiff_savgol_weights {nodes = sgNodes, evalAt = 0.0, polyOrder = 2, derivOrder = 1}
      val sgYs = RealVector.tabulate (9, fn i => let val x = Real.fromInt i * 0.5 in x * x end)
      val sgDer = NagD04.nag_numdiff_savgol {ys = sgYs, windowLength = 5, polyOrder = 2, derivOrder = 1, delta = 0.5}
      val sgXsNu = RealVector.fromList [0.0, 0.2, 0.5, 1.0, 1.4, 2.0, 2.5]
      val sgYsNu = RealVector.map (fn x => x * x) sgXsNu
      val sgDerNu = NagD04.nag_numdiff_savgol_nonuniform {
        xs = sgXsNu, ys = sgYsNu, windowLength = 5, polyOrder = 2, derivOrder = 1
      }
      val () = check ("D04 Savitzky-Golay weights, uniform, and non-uniform",
        approx (1.0e~12, RealVector.sub (sgW, 4), 0.2)
        andalso approx (1.0e~11, RealVector.sub (sgDer, 4), 4.0)
        andalso approx (1.0e~11, RealVector.sub (sgDerNu, 3), 2.0))
    in () end

  (* ---- 6. NagS (Chapter S01-S22: Complete Special Functions Parity) ---- *)

  fun testNagS01ToS15 () : unit =
    let
      (* S01-S11 *)
      val () = check ("S01-S10 elementary functions",
        approx (1.0e~23, NagS.s01ba 1.0e~12, 1.0e~12)
        andalso Real.== (NagS.s01ba 0.5, NagS.nag_specfun_log1p 0.5)
        andalso cApprox (1.0e~14, NagS.s01ea (Complex.rect (0.0, Math.pi)), Complex.rect (~1.0, 0.0))
        andalso cApprox (0.0, NagS.s01ea Complex.i, NagS.nag_specfun_complex_exp Complex.i)
        andalso approx (1.0e~14, NagS.s07aa (0.25 * Math.pi), 1.0)
        andalso approx (1.0e~14, NagS.s09aa 0.5, Math.pi / 6.0)
        andalso approx (1.0e~14, NagS.s09ab 0.5, Math.pi / 3.0)
        andalso approx (1.0e~14, NagS.s10aa 0.0, 0.0)
        andalso approx (1.0e~14, NagS.s10ab 1.0, Math.sinh 1.0)
        andalso approx (1.0e~14, NagS.s10ac 1.0, Math.cosh 1.0))
      val () = check ("S11 inverse hyperbolic and helpers",
        approx (1.0e~14, NagS.s11aa 0.5, 0.5 * Math.ln 3.0)
        andalso Real.isNan (NagS.s11aa 2.0)
        andalso approx (1.0e~14, NagS.s11ab (Math.sinh 1.2), 1.2)
        andalso approx (1.0e~14, NagS.s11ac (Math.cosh 1.2), 1.2)
        andalso Real.isNan (NagS.s11ac 0.5)
        andalso approx (1.0e~14, NagS.nag_specfun_cbrt ~27.0, ~3.0)
        andalso Real.== (NagS.nag_specfun_sin_pi 1.0, 0.0)
        andalso Real.== (NagS.nag_specfun_cos_pi 1.0, ~1.0)
        andalso Real.== (NagS.nag_specfun_sinc 0.0, 1.0)
        andalso Real.== (NagS.nag_specfun_sinc_pi 0.0, 1.0)
        andalso relApprox (1.0e~14, NagS.nag_specfun_hypot (3.0e200, 4.0e200), 5.0e200)
        andalso approx (1.0e~14, NagS.nag_specfun_expm1 1.0e~12, 1.0e~12)
        andalso approx (1.0e~14, NagS.nag_specfun_log1mexp (Math.ln 2.0), Math.ln 0.5)
        andalso approx (1.0e~14, NagS.nag_specfun_log1pexp 50.0, 50.0)
        andalso Real.== (NagS.nag_specfun_logit 0.5, 0.0)
        andalso Real.== (NagS.nag_specfun_expit 0.0, 0.5))

      (* S13 *)
      val () = check ("S13 exponential/trig/hyperbolic/log integrals",
        approx (1.0e~13, NagS.s13aa 1.0, 0.21938393439552027)
        andalso Real.== (NagS.s13aa 1.0, NagS.nag_specfun_exp_integral_e1 1.0)
        andalso approx (1.0e~13, NagS.s13ab 1.0, 1.8951178163559368)
        andalso approx (1.0e~13, NagS.s13ac 1.0, 0.33740392290096813)
        andalso approx (1.0e~13, NagS.s13ad 1.0, 0.946083070367183)
        andalso approx (1.0e~13, NagS.nag_specfun_exp_integral_en (2, 1.0), Math.exp ~1.0 - NagS.s13aa 1.0)
        andalso approx (1.0e~12, NagS.nag_specfun_log_integral 2.0, 1.0451637801174928)
        andalso approx (1.0e~13, NagS.nag_specfun_sinh_integral 1.0, 1.0572508753757285)
        andalso approx (1.0e~13, NagS.nag_specfun_cosh_integral 1.0, 0.8378669409802082))

      (* S14 *)
      val incG = NagS.s14ba (2.5, 1.7)
      val zG = Complex.rect (0.5, 1.5)
      val () = check ("S14 Gamma, polygamma, Beta, incomplete Gamma/Beta & inverses",
        relApprox (1.0e~13, NagS.s14aa 5.0, 24.0)
        andalso approx (1.0e~13, NagS.s14ab 5.0, Math.ln 24.0)
        andalso approx (1.0e~13, NagS.s14ae 1.0, ~(FloatConst.eulerGamma))
        andalso approx (1.0e~13, NagS.s14af 1.0, Math.pi * Math.pi / 6.0)
        andalso approx (1.0e~13, NagS.s14ad (1, 1.0), NagS.s14af 1.0)
        andalso cRelApprox (1.0e~12, Complex.exp (NagS.s14ag zG), NagS.s14ah zG)
        andalso approx (1.0e~14, #p incG + #q incG, 1.0)
        andalso approx (1.0e~13, NagS.nag_specfun_beta (2.0, 3.0), 1.0 / 12.0)
        andalso approx (1.0e~13, NagS.nag_specfun_lbeta (2.0, 3.0), ~(Math.ln 12.0))
        andalso approx (1.0e~12, NagS.nag_specfun_gamma_inc_p (2.5, NagS.nag_specfun_gamma_inc_p_inv (2.5, 0.7)), 0.7)
        andalso approx (1.0e~12, NagS.nag_specfun_gamma_inc_q (2.5, NagS.nag_specfun_gamma_inc_q_inv (2.5, 0.3)), 0.3)
        andalso approx (1.0e~13, NagS.nag_specfun_beta_inc (2.0, 3.0, 0.5), 0.6875)
        andalso approx (1.0e~12, NagS.nag_specfun_beta_inc (2.0, 3.0, NagS.nag_specfun_beta_inc_inv (2.0, 3.0, 0.6875)), 0.6875))

      (* S15 *)
      val () = check ("S15 error, Normal CDF, Dawson, Faddeeva, inverses, Owen T",
        approx (1.0e~14, NagS.s15ab 0.0, 0.5)
        andalso approx (1.0e~14, NagS.s15ab 1.2 + NagS.s15ac 1.2, 1.0)
        andalso approx (1.0e~14, NagS.s15ae 1.0 + NagS.s15ad 1.0, 1.0)
        andalso approx (1.0e~13, NagS.s15af 1.0, 0.5380795069127684)
        andalso approx (1.0e~14, NagS.s15ag 100.0, 0.005641613782989433)
        andalso cApprox (1.0e~13, NagS.s15dd Complex.zero, Complex.one)
        andalso approx (1.0e~12, NagS.s15df 1.0, 1.6504257587975428)
        andalso approx (1.0e~13, NagS.s15ae (NagS.nag_specfun_erfinv 0.5), 0.5)
        andalso approx (1.0e~13, NagS.s15ad (NagS.nag_specfun_erfcinv 0.25), 0.25)
        andalso approx (1.0e~9, NagS.nag_specfun_log_ndtr ~1000.0, ~500007.8266948122)
        andalso approx (1.0e~14, NagS.nag_specfun_owens_t (0.0, 1.0), 0.125))
    in () end

  fun testNagS17ToS22 () : unit =
    let
      (* S17: Bessel J/Y, Airy, Hankel, spherical, zeros *)
      val x = 2.0
      val airyW = NagS.s17ag x * NagS.s17ak x - NagS.s17aj x * NagS.s17ah x
      val besW = NagS.s17ae x * NagS.s17ad x - NagS.s17af x * NagS.s17ac x
      val z = Complex.rect (1.5, 0.7)
      val cJ = NagS.s17de {nu = 1.0, z = z, scale = NagS.Unscaled}
      val cY = NagS.s17dc {nu = 1.0, z = z, scale = NagS.Unscaled}
      val h1 = NagS.s17dl {kind = NagS.FirstKind, nu = 1.0, z = z, scale = NagS.Unscaled}
      val h2 = NagS.s17dl {kind = NagS.SecondKind, nu = 1.0, z = z, scale = NagS.Unscaled}
      val h1e = NagS.s17dl {kind = NagS.FirstKind, nu = 1.0, z = z, scale = NagS.Scaled}
      val cAi = NagS.s17dg {deriv = false, z = z, scale = NagS.Unscaled}
      val cBi = NagS.s17dh {deriv = false, z = z, scale = NagS.Unscaled}
      val cAip = NagS.s17dg {deriv = true, z = z, scale = NagS.Unscaled}
      val cBip = NagS.s17dh {deriv = true, z = z, scale = NagS.Unscaled}
      val cAiryW = Complex.sub (Complex.mul (cAi, cBip), Complex.mul (cAip, cBi))
      val () = check ("S17 Airy & Bessel Wronskians, Hankel, spherical, zeros",
        approx (1.0e~12, airyW, FloatConst.invPi)
        andalso approx (1.0e~12, besW, ~2.0 / (Math.pi * x))
        andalso cRelApprox (1.0e~12, Complex.scale (0.5, Complex.add (h1, h2)), cJ)
        andalso cRelApprox (1.0e~12, Complex.divide (Complex.sub (h1, h2), Complex.rect (0.0, 2.0)), cY)
        andalso Complex.isFinite h1e
        andalso cRelApprox (1.0e~11, cAiryW, Complex.fromReal FloatConst.invPi)
        andalso approx (1.0e~13, NagS.nag_specfun_sph_bessel_j (0, 1.0), Math.sin 1.0)
        andalso approx (1.0e~13, NagS.nag_specfun_sph_bessel_y (0, 1.0), ~(Math.cos 1.0))
        andalso approx (1.0e~13, NagS.nag_specfun_bessel_jn (0, 2.0), NagS.s17ae 2.0)
        andalso approx (1.0e~13, NagS.nag_specfun_bessel_yn (0, 2.0), NagS.s17ac 2.0)
        andalso approx (1.0e~13, NagS.nag_specfun_bessel_j (0.5, 1.0), Math.sqrt (2.0 / Math.pi) * Math.sin 1.0)
        andalso approx (1.0e~13, NagS.nag_specfun_bessel_y (0.5, 1.0), ~(Math.sqrt (2.0 / Math.pi) * Math.cos 1.0))
        andalso Real.== (NagS.nag_specfun_bessel_je (0.5, 1.0), NagS.nag_specfun_bessel_j (0.5, 1.0))
        andalso Real.== (NagS.nag_specfun_bessel_ye (0.5, 1.0), NagS.nag_specfun_bessel_y (0.5, 1.0))
        andalso Real.isFinite (NagS.nag_specfun_airy_ai_scaled 2.0)
        andalso Real.isFinite (NagS.nag_specfun_airy_bi_scaled 2.0)
        andalso Real.isFinite (NagS.nag_specfun_airy_ai_deriv_scaled 2.0)
        andalso Real.isFinite (NagS.nag_specfun_airy_bi_deriv_scaled 2.0)
        andalso approx (1.0e~12, NagS.nag_specfun_bessel_j_zero (0.0, 1), 2.4048255576957728)
        andalso approx (1.0e~12, NagS.nag_specfun_bessel_y_zero (0.0, 1), 0.8935769662791675))

      (* S18: Modified Bessel I and K *)
      val modW = NagS.s18ae x * NagS.s18ad x + NagS.s18af x * NagS.s18ac x
      val cI = NagS.s18de {nu = 0.5, z = z, scale = NagS.Unscaled}
      val cIe = NagS.s18de {nu = 0.5, z = z, scale = NagS.Scaled}
      val cK = NagS.s18dc {nu = 0.5, z = z, scale = NagS.Unscaled}
      val cKe = NagS.s18dc {nu = 0.5, z = z, scale = NagS.Scaled}
      val () = check ("S18 modified Bessel I/K real, scaled, complex, spherical",
        approx (1.0e~12, modW, 1.0 / x)
        andalso approx (1.0e~12, NagS.s18ce 100.0, 0.03994437929909668)
        andalso approx (1.0e~12, NagS.s18cc 10.0, Math.exp 10.0 * NagS.s18ac 10.0)
        andalso approx (1.0e~12, NagS.s18cd 10.0, Math.exp 10.0 * NagS.s18ad 10.0)
        andalso approx (1.0e~12, NagS.s18cf 10.0, Math.exp ~10.0 * NagS.s18af 10.0)
        andalso approx (1.0e~12, NagS.s18ek (0.5, 1.0), Math.sqrt (2.0 / Math.pi) * Math.sinh 1.0)
        andalso approx (1.0e~12, NagS.s18gk (0.5, 1.0), Math.sqrt (0.5 * Math.pi) * Math.exp ~1.0)
        andalso Real.== (NagS.nag_specfun_bessel_ie (0.0, 100.0), NagS.s18ce 100.0)
        andalso Real.== (NagS.nag_specfun_bessel_ke (0.0, 10.0), NagS.s18cc 10.0)
        andalso cRelApprox (1.0e~12, cIe, Complex.scale (Math.exp (~(Real.abs (#re z))), cI))
        andalso cRelApprox (1.0e~12, cKe, Complex.mul (Complex.exp z, cK))
        andalso approx (1.0e~13, NagS.nag_specfun_sph_bessel_i (0, 1.0), Math.sinh 1.0)
        andalso approx (1.0e~13, NagS.nag_specfun_sph_bessel_k (0, 1.0), 0.5 * Math.pi * Math.exp ~1.0))

      (* S19 & S20: Kelvin, Struve, Fresnel *)
      val () = check ("S19 Kelvin & Struve and S20 Fresnel",
        approx (1.0e~14, NagS.s19aa 0.0, 1.0)
        andalso approx (1.0e~14, NagS.s19ab 0.0, 0.0)
        andalso Real.isFinite (NagS.s19ac 1.0)
        andalso Real.isFinite (NagS.s19ad 1.0)
        andalso approx (1.0e~12, NagS.nag_specfun_struve_h (0.5, 2.0),
          Math.sqrt (1.0 / Math.pi) * (1.0 - Math.cos 2.0))
        andalso approx (1.0e~12, NagS.nag_specfun_struve_l (0.5, 2.0),
          Math.sqrt (1.0 / Math.pi) * (Math.cosh 2.0 - 1.0))
        andalso approx (1.0e~13, NagS.s20ac 1.0, 0.43825914739035476)
        andalso approx (1.0e~13, NagS.s20ad 1.0, 0.7798934003768229))

      (* S21: Elliptic integrals & Jacobian elliptic functions *)
      val je = NagS.s21ca (0.7, 0.4)
      val () = check ("S21 Carlson, Legendre, and Jacobian elliptic functions",
        approx (1.0e~14, NagS.s21ba (0.0, 1.0), 0.5 * Math.pi)
        andalso approx (1.0e~14, NagS.s21bb (1.0, 1.0, 1.0), 1.0)
        andalso approx (1.0e~14, NagS.s21bc (1.0, 1.0, 1.0), 1.0)
        andalso approx (1.0e~14, NagS.s21bd (1.0, 1.0, 1.0, 1.0), 1.0)
        andalso approx (1.0e~13, NagS.s21be (0.5 * Math.pi, 0.5), NagS.s21bh 0.5)
        andalso approx (1.0e~13, NagS.s21bf (0.5 * Math.pi, 0.5), NagS.s21bj 0.5)
        andalso approx (1.0e~13, NagS.s21bg (0.0, 0.7, 0.3), NagS.s21be (0.7, 0.3))
        andalso approx (1.0e~13, #sn je * #sn je + #cn je * #cn je, 1.0)
        andalso approx (1.0e~13, #dn je * #dn je + 0.4 * #sn je * #sn je, 1.0))

      (* S22: Hypergeometric, Mathieu, orthogonal polys, harmonics, zeta, dilog *)
      val y00 = NagS.nag_specfun_spherical_harmonic (0, 0, 0.5, 0.5)
      val h2f1c = NagS.s22bf (Complex.one, Complex.one, Complex.fromReal 2.0, Complex.fromReal 0.5)
      val () = check ("S22 hypergeometric, Mathieu, orthogonal polys, zeta, dilog",
        approx (1.0e~14, NagS.s22aa (2, 0, 0.5), ~0.125)
        andalso approx (1.0e~14, NagS.nag_specfun_legendre_poly (2, 0.5), ~0.125)
        andalso approx (1.0e~12, NagS.s22ba (1.0, 1.0, 2.0), Math.exp 2.0)
        andalso approx (1.0e~12, NagS.s22bb (1.0, 1.0, 1.0), Math.exp 1.0 * NagS.s13aa 1.0)
        andalso approx (1.0e~13, NagS.s22be (1.0, 1.0, 2.0, 0.5), 2.0 * Math.ln 2.0)
        andalso cApprox (1.0e~12, h2f1c, Complex.fromReal (2.0 * Math.ln 2.0))
        andalso approx (1.0e~14, NagS.s22za (0, 0.0), 0.0)
        andalso approx (1.0e~14, NagS.s22zb (1, 0.0), 1.0)
        andalso approx (1.0e~13, NagS.nag_specfun_mathieu_ce (0, 0.0, 0.5), Math.sqrt 0.5)
        andalso approx (1.0e~13, NagS.nag_specfun_mathieu_se (1, 0.0, 0.5), Math.sin 0.5)
        andalso Real.isFinite (NagS.nag_specfun_mathieu_mc (1, 0, 1.0, 0.5))
        andalso Real.isFinite (NagS.nag_specfun_mathieu_ms (1, 1, 1.0, 0.5))
        andalso approx (1.0e~14, NagS.nag_specfun_chebyshev_t (3, 0.5), ~1.0)
        andalso approx (1.0e~14, NagS.nag_specfun_chebyshev_u (2, 0.5), 0.0)
        andalso cApprox (1.0e~13, y00, Complex.fromReal (0.5 / Math.sqrt Math.pi))
        andalso approx (1.0e~14, NagS.nag_specfun_hermite_h (3, 1.0), ~4.0)
        andalso approx (1.0e~14, NagS.nag_specfun_laguerre_l (2, 0.0, 1.0), ~0.5)
        andalso approx (1.0e~14, NagS.nag_specfun_jacobi_p (2, 0.0, 0.0, 0.5), ~0.125)
        andalso approx (1.0e~13, NagS.nag_specfun_riemann_zeta 2.0, Math.pi * Math.pi / 6.0)
        andalso cApprox (1.0e~12, NagS.nag_specfun_complex_zeta (Complex.fromReal 2.0),
          Complex.fromReal (Math.pi * Math.pi / 6.0))
        andalso approx (1.0e~12, NagS.nag_specfun_hurwitz_zeta (2.0, 1.0), Math.pi * Math.pi / 6.0)
        andalso approx (1.0e~13, NagS.nag_specfun_dilog 1.0, Math.pi * Math.pi / 6.0))
    in () end

  val tests =
    Test.describe "compat/nag/core"
      [Test.it "nag-c02-poly-roots" testNagC02,
       Test.it "nag-c05-roots-rcomm-systems" testNagC05,
       Test.it "nag-c06-series-laplace" testNagC06Series,
       Test.it "nag-d01-quadrature-rcomm-md" testNagD01,
       Test.it "nag-d04-num-diff" testNagD04,
       Test.it "nag-s01-s15-special" testNagS01ToS15,
       Test.it "nag-s17-s22-special" testNagS17ToS22]
end

structure NagCoreCompatTestMain =
  Main (struct val name = "compat/nag/core" val tests = NagCoreCompatTest.tests end)
val () = NagCoreCompatTestMain.main ()
