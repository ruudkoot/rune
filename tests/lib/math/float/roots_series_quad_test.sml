(* libraries: test/unit random math/algebra math/float *)
(* Comprehensive verification suite for Pillar 1 Track B:
   1. PolyRoots (C02): overflow-safe quadratic/cubic/quartic, Wilkinson W_20,
      clustered/multiple/ill-scaled real & complex polynomials, backward-error
      certificates, and degree-1000 16 MiB bomb bound.
   2. RootFind (C05): 1D bracket, brent, toms748, newton1d, halley1d; nD
      More-Garbow-Hillstrom benchmarks (Rosenbrock, Powell singular, Helical
      valley, Wood, Broyden tridiagonal) via Powell hybrid (FD & analytic),
      damped Newton, Good/Bad Broyden, and Type-I/II Anderson acceleration.
   3. Series (C06): Wynn epsilon, Levin u/t/d, van Wijngaarden Euler, Clenshaw
      Chebyshev, divergent series guard, and Talbot/Crump/Weeks inverse Laplace
      transforms cross-checked against mpmath.
   4. NumDiff (D04): Lyness-Moler / Neville order-14 differentiation, Richardson
      deriv1d/gradient/Jacobian/Hessian, complex-step derivative, and uniform &
      non-uniform Savitzky-Golay weights/filters cross-checked against SciPy/mpmath.
   5. Integrate (D01): QUADPACK QAGP/QAWO/QAWF/QAWC/QAWS, Gauss-Jacobi/Cheb1/
      Cheb2/Lobatto/Radau/Clenshaw-Curtis, tanh-sinh, trapz/simpson/Gill-Miller,
      dblQuad/tplQuad, Genz-Malik cubature, Smolyak sparse grids (CC & KP),
      Monte Carlo & QMC, plus 16 MiB bomb bounds. *)
structure RootsSeriesQuadTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun approxC (eps : real, z : Complex.t, w : Complex.t) : bool =
    approx (eps, #re z, #re w) andalso approx (eps, #im z, #im w)

  fun isDomain (MathError.Error {kind = MathError.Domain, ...}) = true
    | isDomain _ = false

  fun isBudget (MathError.Error {kind = MathError.Budget, ...}) = true
    | isBudget _ = false

  fun isDim (MathError.Error {kind = MathError.DimensionMismatch, ...}) = true
    | isDim _ = false

  (* Match two unordered multisets of complex roots greedily and return max distance. *)
  fun maxRootMatchDist (got : Complex.t vector, expected : Complex.t vector) : real =
    let
      val n = Vector.length expected
      val used = Array.array (n, false)
      fun matchEach (i, maxD) =
        if i >= n then maxD
        else
          let
            val target = Vector.sub (expected, i)
            fun findBest (j, bestJ, bestD) =
              if j >= n then (bestJ, bestD)
              else if Array.sub (used, j) then findBest (j + 1, bestJ, bestD)
              else
                let val d = Complex.abs (Complex.sub (Vector.sub (got, j), target))
                in if d < bestD then findBest (j + 1, j, d) else findBest (j + 1, bestJ, bestD) end
            val (bj, bd) = findBest (0, ~1, FloatConst.maxFinite)
          in
            if bj >= 0 then Array.update (used, bj, true) else ();
            matchEach (i + 1, Real.max (maxD, bd))
          end
    in
      if Vector.length got <> n then FloatConst.maxFinite
      else matchEach (0, 0.0)
    end

  (* Expand real polynomial prod (x - r_k) into descending coefficients. *)
  fun polyFromRealRoots (rs : real list) : RealVector.vector =
    let
      fun mulLinear (r, cs) =
        let
          val m = List.length cs
          val arr = Array.array (m + 1, 0.0)
          fun lp ([], _) = ()
            | lp (c :: rest, i) =
                (Array.update (arr, i, Array.sub (arr, i) + c);
                 Array.update (arr, i + 1, Array.sub (arr, i + 1) - r * c);
                 lp (rest, i + 1))
        in
          lp (cs, 0);
          List.tabulate (m + 1, fn i => Array.sub (arr, i))
        end
    in
      RealVector.fromList (List.foldl mulLinear [1.0] rs)
    end

  (* Expand complex polynomial prod (z - r_k) into descending coefficients. *)
  fun polyFromComplexRoots (rs : Complex.t list) : Complex.t vector =
    let
      fun mulLinear (r, cs) =
        let
          val m = List.length cs
          val arr = Array.array (m + 1, Complex.zero)
          fun lp ([], _) = ()
            | lp (c :: rest, i) =
                (Array.update (arr, i, Complex.add (Array.sub (arr, i), c));
                 Array.update (arr, i + 1, Complex.sub (Array.sub (arr, i + 1), Complex.mul (r, c)));
                 lp (rest, i + 1))
        in
          lp (cs, 0);
          List.tabulate (m + 1, fn i => Array.sub (arr, i))
        end
    in
      Vector.fromList (List.foldl mulLinear [Complex.one] rs)
    end

  (* ========================================================================
     1. PolyRoots (C02)
     ======================================================================== *)

  fun testPolyRootsLowDegree () =
    let
      (* Kahan near-double quadratic: (z - 1)(z - (1 + 2^-26)) = z^2 - (2 + 2^-26)z + (1 + 2^-26).
         Naive b*b - 4*a*c rounds to 0.0 (losing 8 digits), whereas Kahan's compensated discriminant is exact! *)
      val eps26 = Real.fromManExp {man = 1.0, exp = ~26}
      val (q1, q2) = PolyRoots.solveQuadratic (1.0, ~(2.0 + eps26), 1.0 + eps26)
      val dKahan = maxRootMatchDist (
        Vector.fromList [q1, q2],
        Vector.fromList [Complex.fromReal 1.0, Complex.fromReal (1.0 + eps26)])

      (* Overflow-safe extreme scale quadratics: 1e200 and 1e-200 *)
      val (qHi1, qHi2) = PolyRoots.solveQuadratic (1.0e200, ~3.0e200, 2.0e200)
      val (qLo1, qLo2) = PolyRoots.solveQuadratic (1.0e~200, ~3.0e~200, 2.0e~200)
      val qExpected = Vector.fromList [Complex.fromReal 1.0, Complex.fromReal 2.0]

      (* Complex quadratic: z^2 + 2z + 5 = 0 -> -1 +/- 2i *)
      val (qc1, qc2) = PolyRoots.solveQuadratic (1.0, 2.0, 5.0)
      val dQc = maxRootMatchDist (
        Vector.fromList [qc1, qc2],
        Vector.fromList [Complex.rect (~1.0, 2.0), Complex.rect (~1.0, ~2.0)])

      (* Cubic: 3 real roots (1, 2, 5), complex pair + real, triple root (z-3)^3, extreme scale *)
      val (c1, c2, c3) = PolyRoots.solveCubic (1.0, ~8.0, 17.0, ~10.0)
      val dCReal = maxRootMatchDist (
        Vector.fromList [c1, c2, c3],
        Vector.fromList [Complex.fromReal 1.0, Complex.fromReal 2.0, Complex.fromReal 5.0])
      val (cc1, cc2, cc3) = PolyRoots.solveCubic (1.0, ~3.0, 4.0, ~2.0) (* (z-1)(z^2-2z+2) *)
      val dCComp = maxRootMatchDist (
        Vector.fromList [cc1, cc2, cc3],
        Vector.fromList [Complex.fromReal 1.0, Complex.rect (1.0, 1.0), Complex.rect (1.0, ~1.0)])
      val (ct1, ct2, ct3) = PolyRoots.solveCubic (1.0, ~9.0, 27.0, ~27.0)
      val dCTrip = maxRootMatchDist (
        Vector.fromList [ct1, ct2, ct3],
        Vector.fromList [Complex.fromReal 3.0, Complex.fromReal 3.0, Complex.fromReal 3.0])
      val (cs1, cs2, cs3) = PolyRoots.solveCubic (1.0e~180, ~6.0e~180, 11.0e~180, ~6.0e~180)
      val dCScale = maxRootMatchDist (
        Vector.fromList [cs1, cs2, cs3],
        Vector.fromList [Complex.fromReal 1.0, Complex.fromReal 2.0, Complex.fromReal 3.0])

      (* Quartic: 4 distinct real, biquadratic z^4 + 4 = 0, general 4 complex, quadruple (z-2)^4 *)
      val (f1, f2, f3, f4) = PolyRoots.solveQuartic (1.0, ~10.0, 35.0, ~50.0, 24.0)
      val dFReal = maxRootMatchDist (
        Vector.fromList [f1, f2, f3, f4],
        Vector.fromList [Complex.fromReal 1.0, Complex.fromReal 2.0, Complex.fromReal 3.0, Complex.fromReal 4.0])
      val (fb1, fb2, fb3, fb4) = PolyRoots.solveQuartic (1.0, 0.0, 0.0, 0.0, 4.0)
      val dFBiquad = maxRootMatchDist (
        Vector.fromList [fb1, fb2, fb3, fb4],
        Vector.fromList [Complex.rect (1.0, 1.0), Complex.rect (1.0, ~1.0),
                         Complex.rect (~1.0, 1.0), Complex.rect (~1.0, ~1.0)])
      (* (z^2 - 2z + 5)(z^2 + 4z + 13) = z^4 + 2z^3 + 10z^2 - 6z + 65 *)
      val (fg1, fg2, fg3, fg4) = PolyRoots.solveQuartic (1.0, 2.0, 10.0, ~6.0, 65.0)
      val dFGen = maxRootMatchDist (
        Vector.fromList [fg1, fg2, fg3, fg4],
        Vector.fromList [Complex.rect (1.0, 2.0), Complex.rect (1.0, ~2.0),
                         Complex.rect (~2.0, 3.0), Complex.rect (~2.0, ~3.0)])
      val (fq1, fq2, fq3, fq4) = PolyRoots.solveQuartic (1.0, ~8.0, 24.0, ~32.0, 16.0)
      val dFQuad = maxRootMatchDist (
        Vector.fromList [fq1, fq2, fq3, fq4],
        Vector.fromList [Complex.fromReal 2.0, Complex.fromReal 2.0,
                         Complex.fromReal 2.0, Complex.fromReal 2.0])
    in
      check ("solveQuadratic Kahan near-double root", dKahan < 1.0e~12);
      check ("solveQuadratic extreme 1e200 & 1e-200 overflow-safe",
        maxRootMatchDist (Vector.fromList [qHi1, qHi2], qExpected) < 1.0e~14
        andalso maxRootMatchDist (Vector.fromList [qLo1, qLo2], qExpected) < 1.0e~14);
      check ("solveQuadratic complex conjugate roots", dQc < 1.0e~14);
      check ("solveCubic 3 distinct real roots", dCReal < 1.0e~13);
      check ("solveCubic real + complex conjugate pair", dCComp < 1.0e~13);
      check ("solveCubic triple root (z-3)^3", dCTrip < 1.0e~4);
      check ("solveCubic extreme 1e-180 scale", dCScale < 1.0e~13);
      check ("solveQuartic 4 distinct real roots", dFReal < 1.0e~12);
      check ("solveQuartic biquadratic z^4 + 4 = 0", dFBiquad < 1.0e~13);
      check ("solveQuartic general 4 complex roots", dFGen < 1.0e~12);
      check ("solveQuartic quadruple root (z-2)^4", dFQuad < 1.0e~3);
      Expect.raises ("solveQuadratic a=0 raises Domain", isDomain,
        fn () => PolyRoots.solveQuadratic (0.0, 1.0, 2.0));
      Expect.raises ("solveCubic a=0 raises Domain", isDomain,
        fn () => PolyRoots.solveCubic (0.0, 1.0, 2.0, 3.0));
      Expect.raises ("solveQuartic a=0 raises Domain", isDomain,
        fn () => PolyRoots.solveQuartic (0.0, 1.0, 2.0, 3.0, 4.0))
    end

  fun testPolyRootsGeneral () =
    let
      (* 1. Wilkinson W_20 (exact float64 rounded coefficients of prod_{k=1}^{20}(x - k)) *)
      val w20Coeffs = RealVector.fromList [
        1.0, ~210.0, 20615.0, ~1256850.0, 53327946.0, ~1672280820.0,
        40171771630.0, ~756111184500.0, 11310276995381.0, ~135585182899530.0,
        1307535010540395.0, ~1.014229986551145e16, 6.30308120992949e16,
        ~3.1133364316139066e17, 1.2066478037803732e18, ~3.599979517947607e18,
        8.037811822645051e18, ~1.2870931245150988e19, 1.3803759753640704e19,
        ~8.7529480367616e18, 2.43290200817664e18
      ]
      val w20Res = PolyRoots.rootsRealWith PolyRoots.defaultPolyOpts w20Coeffs
      val w20Exp = Vector.tabulate (20, fn k => Complex.fromReal (Real.fromInt (k + 1)))
      val w20Dist = maxRootMatchDist (#roots w20Res, w20Exp)

      (* 2. Clustered roots: tight [1.00..1.04] (accurate roots) & ultra-tight [1.0000..1.0004] (machine backward error) *)
      val clustList = [1.0, 1.01, 1.02, 1.03, 1.04]
      val clustCoeffs = polyFromRealRoots clustList
      val clustRes = PolyRoots.rootsRealWith PolyRoots.defaultPolyOpts clustCoeffs
      val clustDist = maxRootMatchDist (#roots clustRes, Vector.fromList (List.map Complex.fromReal clustList))
      val ultraCoeffs = polyFromRealRoots [1.0, 1.0001, 1.0002, 1.0003, 1.0004]
      val ultraRes = PolyRoots.rootsRealWith PolyRoots.defaultPolyOpts ultraCoeffs

      (* 3. High-multiplicity roots: (z - 2)^5 * (z + 3)^3 *)
      val multList = [2.0, 2.0, 2.0, 2.0, 2.0, ~3.0, ~3.0, ~3.0]
      val multCoeffs = polyFromRealRoots multList
      val multRes = PolyRoots.rootsRealWith PolyRoots.defaultPolyOpts multCoeffs
      val multDist = maxRootMatchDist (#roots multRes, Vector.fromList (List.map Complex.fromReal multList))

      (* 4. Ill-scaled polynomial with widely separated radii: (z^2 - 1e20)(z^2 - 1)(z^2 - 1e-20)
            = z^6 - (1e20+1+1e-20)z^4 + (1e20+1+1e-20)z^2 - 1 *)
      val illCoeffs = RealVector.fromList [1.0, 0.0, ~(1.0e20 + 1.0), 0.0, 1.0e20 + 1.0, 0.0, ~1.0]
      val illRes = PolyRoots.rootsRealWith PolyRoots.defaultPolyOpts illCoeffs
      val illExp = Vector.fromList [
        Complex.fromReal ~1.0e10, Complex.fromReal 1.0e10,
        Complex.fromReal ~1.0, Complex.fromReal 1.0,
        Complex.fromReal ~1.0e~10, Complex.fromReal 1.0e~10
      ]
      (* Check relative accuracy on each scale *)
      val illOk =
        #converged illRes
        andalso #maxBackwardError illRes < 1.0e~13
        andalso Vector.all (fn target =>
          Vector.exists (fn r =>
            Complex.abs (Complex.sub (r, target)) <= 1.0e~8 * Real.max (1.0e~10, Complex.abs target))
            (#roots illRes)) illExp

      (* 5. General complex polynomial with 5 distinct complex roots *)
      val cRoots = [
        Complex.rect (1.0, 2.0), Complex.rect (~3.0, 1.0),
        Complex.rect (0.5, ~4.0), Complex.rect (2.0, 2.0), Complex.rect (~1.0, ~3.0)
      ]
      val cCoeffs = polyFromComplexRoots cRoots
      val cRes = PolyRoots.rootsComplexWith PolyRoots.defaultPolyOpts cCoeffs
      val cDist = maxRootMatchDist (#roots cRes, Vector.fromList cRoots)

      (* 6. Leading/trailing zeros & constant polynomial *)
      val zTrim = PolyRoots.rootsReal (RealVector.fromList [0.0, 0.0, 1.0, ~3.0, 2.0, 0.0, 0.0])
      val zConst = PolyRoots.rootsReal (RealVector.fromList [5.0])

      (* 7. 16 MiB bomb test: degree-1000 polynomial z^1000 - 1 *)
      val deg1000 = RealVector.tabulate (1001, fn k => if k = 0 then 1.0 else if k = 1000 then ~1.0 else 0.0)
      val r1000 = PolyRoots.rootsRealWith {maxIter = 20, tol = 1.0e~12} deg1000
      val r1000OnCircle =
        Vector.length (#roots r1000) = 1000
        andalso Vector.all (fn z => Real.abs (Complex.abs z - 1.0) < 1.0e~10) (#roots r1000)
    in
      check ("Wilkinson W_20 beats np.roots (dist < 1e-3, maxBackErr < 1e-13)",
        #converged w20Res andalso w20Dist < 1.0e~3 andalso #maxBackwardError w20Res < 1.0e~13);
      check ("clustered roots (1.00..1.04 accurate & 1.0000..1.0004 machine backward error)",
        #converged clustRes andalso clustDist < 1.0e~6 andalso #maxBackwardError clustRes < 1.0e~14
        andalso #converged ultraRes andalso #maxBackwardError ultraRes < 1.0e~15);
      check ("high-multiplicity (z-2)^5 (z+3)^3 recovered",
        multDist < 5.0e~3 andalso #maxBackwardError multRes < 1.0e~13);
      check ("ill-scaled radii (1e10, 1, 1e-10) recovered via Newton polygon", illOk);
      check ("complex degree-5 polynomial roots & certificate",
        #converged cRes andalso cDist < 1.0e~11 andalso #maxBackwardError cRes < 1.0e~13);
      check ("leading/trailing zeros & constant polynomial",
        Vector.length zTrim = 4
        andalso maxRootMatchDist (zTrim, Vector.fromList [Complex.zero, Complex.zero, Complex.fromReal 1.0, Complex.fromReal 2.0]) < 1.0e~14
        andalso Vector.length zConst = 0);
      check ("degree-1000 bomb polynomial completes cleanly inside 16 MiB", r1000OnCircle);
      Expect.raises ("rootsReal empty raises Domain", isDomain,
        fn () => PolyRoots.rootsReal (RealVector.fromList []));
      Expect.raises ("rootsReal zero poly raises Domain", isDomain,
        fn () => PolyRoots.rootsReal (RealVector.fromList [0.0, 0.0]))
    end

  (* ========================================================================
     2. RootFind (C05)
     ======================================================================== *)

  fun testRootFind1D () =
    let
      val dottie = 0.73908513321516064
      val omega = 0.56714329040978387
      fun fCos x = Math.cos x - x
      fun dfCos x = ~(Math.sin x) - 1.0
      fun d2fCos x = ~(Math.cos x)

      val br1 = RootFind.bracket {f = fn x => x * x * x - 2.0 * x - 5.0, a = 0.0, b = 0.5, factor = 1.6, maxIter = 50}
      val brNone = RootFind.bracket {f = fn x => x * x + 1.0, a = ~1.0, b = 1.0, factor = 1.6, maxIter = 10}

      val rBrent = RootFind.brent {f = fCos, a = 0.0, b = 1.0, tol = 1.0e~14, maxIter = 100}
      val rToms1 = RootFind.toms748 {f = fCos, a = 0.0, b = 1.0, absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 50}
      val rToms2 = RootFind.toms748 {f = fn x => x * Math.exp x - 1.0, a = 0.0, b = 2.0, absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 50}
      val rToms3 = RootFind.toms748 {f = fn x => Math.exp (20.0 * (x - 0.5)) - 1.0, a = 0.0, b = 1.0, absTol = 1.0e~13, relTol = 1.0e~13, maxIter = 50}

      val rNewtB = RootFind.newton1d {f = fCos, df = dfCos, x0 = 0.2, bracket = SOME (0.0, 1.0), absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 50}
      val rNewtU = RootFind.newton1d {f = fCos, df = dfCos, x0 = 0.2, bracket = NONE, absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 50}
      val rHallB = RootFind.halley1d {f = fCos, df = dfCos, d2f = d2fCos, x0 = 0.2, bracket = SOME (0.0, 1.0), absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 50}
      val rHallU = RootFind.halley1d {f = fCos, df = dfCos, d2f = d2fCos, x0 = 0.2, bracket = NONE, absTol = 1.0e~14, relTol = 1.0e~14, maxIter = 50}
    in
      check ("bracket expands to enclose cubic root",
        case br1 of
          SOME {fa, fb, ...} => fa * fb <= 0.0
        | NONE => false);
      check ("bracket returns NONE for strictly positive function", not (Option.isSome brNone));
      check ("brent wraps Optimize.brent on cos(x)-x=0",
        #converged rBrent andalso approx (1.0e~13, #root rBrent, dottie));
      check ("toms748 cos(x)-x=0 rapid superlinear convergence",
        #converged rToms1 andalso approx (1.0e~13, #root rToms1, dottie) andalso #iterations rToms1 <= 6);
      check ("toms748 x*exp(x)-1=0 (Omega constant)",
        #converged rToms2 andalso approx (1.0e~13, #root rToms2, omega));
      check ("toms748 steep exponential root at 0.5",
        #converged rToms3 andalso approx (1.0e~12, #root rToms3, 0.5));
      check ("newton1d bracketed & unbracketed",
        #converged rNewtB andalso approx (1.0e~13, #root rNewtB, dottie)
        andalso #converged rNewtU andalso approx (1.0e~13, #root rNewtU, dottie));
      check ("halley1d cubic convergence (<= 4 iters) bracketed & unbracketed",
        #converged rHallB andalso approx (1.0e~13, #root rHallB, dottie) andalso #iterations rHallB <= 4
        andalso #converged rHallU andalso approx (1.0e~13, #root rHallU, dottie) andalso #iterations rHallU <= 4)
    end

  fun testRootFindND () =
    let
      (* 1. MGH Rosenbrock 2D *)
      fun fRosen v =
        let val x1 = RealVector.sub (v, 0); val x2 = RealVector.sub (v, 1)
        in RealVector.fromList [10.0 * (x2 - x1 * x1), 1.0 - x1] end
      fun jRosen v =
        let val x1 = RealVector.sub (v, 0)
        in Vector.fromList [RealVector.fromList [~20.0 * x1, 10.0], RealVector.fromList [~1.0, 0.0]] end
      val x0Rosen = RealVector.fromList [~1.2, 1.0]
      val rHybFD = RootFind.powellHybrid {f = fRosen, jac = NONE, x0 = x0Rosen, tol = 1.0e~11, maxEval = 500}
      val rHybJac = RootFind.powellHybrid {f = fRosen, jac = SOME jRosen, x0 = x0Rosen, tol = 1.0e~11, maxEval = 500}
      val rNewt = RootFind.dampedNewton {f = fRosen, jac = SOME jRosen, x0 = x0Rosen, tol = 1.0e~11, maxIter = 50}
      val rBroyG = RootFind.broyden {f = fRosen, x0 = x0Rosen, kind = RootFind.GoodBroyden, tol = 1.0e~10, maxIter = 100}
      val rBroyB = RootFind.broyden {f = fRosen, x0 = x0Rosen, kind = RootFind.BadBroyden, tol = 1.0e~10, maxIter = 100}

      (* 2. MGH Powell Singular 4D (singular Jacobian at x* = 0!) *)
      fun fPowell v =
        let
          val x1 = RealVector.sub (v, 0); val x2 = RealVector.sub (v, 1)
          val x3 = RealVector.sub (v, 2); val x4 = RealVector.sub (v, 3)
        in
          RealVector.fromList [
            x1 + 10.0 * x2,
            Math.sqrt 5.0 * (x3 - x4),
            (x2 - 2.0 * x3) * (x2 - 2.0 * x3),
            Math.sqrt 10.0 * (x1 - x4) * (x1 - x4)
          ]
        end
      val rPow = RootFind.powellHybrid {
        f = fPowell, jac = NONE, x0 = RealVector.fromList [3.0, ~1.0, 0.0, 1.0],
        tol = 1.0e~9, maxEval = 2000
      }

      (* 3. MGH Helical Valley 3D -> [1, 0, 0] *)
      fun fHelical v =
        let
          val x1 = RealVector.sub (v, 0); val x2 = RealVector.sub (v, 1); val x3 = RealVector.sub (v, 2)
          val theta =
            if x1 > 0.0 then Math.atan (x2 / x1) / FloatConst.twoPi
            else if x1 < 0.0 then Math.atan (x2 / x1) / FloatConst.twoPi + 0.5
            else if x2 >= 0.0 then 0.25 else ~0.25
        in
          RealVector.fromList [
            10.0 * (x3 - 10.0 * theta),
            10.0 * (Math.sqrt (x1 * x1 + x2 * x2) - 1.0),
            x3
          ]
        end
      val rHel = RootFind.powellHybrid {
        f = fHelical, jac = NONE, x0 = RealVector.fromList [~1.0, 0.0, 0.0],
        tol = 1.0e~10, maxEval = 1000
      }

      (* 3b. MGH Wood 4D gradient system -> [1, 1, 1, 1] *)
      fun fWood v =
        let
          val x1 = RealVector.sub (v, 0); val x2 = RealVector.sub (v, 1)
          val x3 = RealVector.sub (v, 2); val x4 = RealVector.sub (v, 3)
        in
          RealVector.fromList [
            ~400.0 * x1 * (x2 - x1 * x1) - 2.0 * (1.0 - x1),
            200.0 * (x2 - x1 * x1) + 20.2 * (x2 - 1.0) + 19.8 * (x4 - 1.0),
            ~360.0 * x3 * (x4 - x3 * x3) - 2.0 * (1.0 - x3),
            180.0 * (x4 - x3 * x3) + 20.2 * (x4 - 1.0) + 19.8 * (x2 - 1.0)
          ]
        end
      val rWood = RootFind.powellHybrid {
        f = fWood, jac = NONE, x0 = RealVector.fromList [~3.0, ~1.0, ~3.0, ~1.0],
        tol = 1.0e~10, maxEval = 3000
      }
      val rWoodOpt = RootFind.powellHybrid {
        f = fWood, jac = NONE, x0 = RealVector.fromList [1.5, 1.5, 1.5, 1.5],
        tol = 1.0e~10, maxEval = 3000
      }

      (* 4. MGH Broyden Tridiagonal 5D (cross-checked against SciPy) *)
      fun fBroyTri v =
        let val n = RealVector.length v
        in
          RealVector.tabulate (n, fn i =>
            let
              val xi = RealVector.sub (v, i)
              val xm = if i > 0 then RealVector.sub (v, i - 1) else 0.0
              val xp = if i + 1 < n then RealVector.sub (v, i + 1) else 0.0
            in (3.0 - 2.0 * xi) * xi - xm - 2.0 * xp + 1.0 end)
        end
      val btRef = RealVector.fromList [
        ~0.5648283986961291, ~0.6662737170855518, ~0.6609170439438629,
        ~0.5950500479928289, ~0.4162011083149392
      ]
      val x0BT = RealVector.tabulate (5, fn _ => ~1.0)
      val rBT = RootFind.powellHybrid {f = fBroyTri, jac = NONE, x0 = x0BT, tol = 1.0e~11, maxEval = 1000}
      val rBTNewt = RootFind.dampedNewton {f = fBroyTri, jac = NONE, x0 = x0BT, tol = 1.0e~11, maxIter = 50}
      val rBTBroy = RootFind.broyden {f = fBroyTri, x0 = x0BT, kind = RootFind.GoodBroyden, tol = 1.0e~10, maxIter = 100}

      (* 5. Anderson Acceleration (Type-I & Type-II) on coupled 4D nonlinear fixed point *)
      fun gFixed v =
        RealVector.tabulate (4, fn i =>
          let
            val xi = RealVector.sub (v, i)
            val xNext = RealVector.sub (v, (i + 1) mod 4)
          in 0.25 * Math.cos xi + 0.35 * xNext + 0.2 * Real.fromInt (i + 1) end)
      val x0And = RealVector.fromList [0.0, 0.0, 0.0, 0.0]
      val rAnd1 = RootFind.anderson {g = gFixed, x0 = x0And, kind = RootFind.TypeI, m = 4, beta = 1.0, tol = 1.0e~12, maxIter = 100}
      val rAnd2 = RootFind.anderson {g = gFixed, x0 = x0And, kind = RootFind.TypeII, m = 4, beta = 1.0, tol = 1.0e~12, maxIter = 100}

      fun vecClose (eps, a, b) =
        RealVector.length a = RealVector.length b
        andalso List.all (fn i => approx (eps, RealVector.sub (a, i), RealVector.sub (b, i)))
          (List.tabulate (RealVector.length a, fn i => i))
      val ones2 = RealVector.fromList [1.0, 1.0]
    in
      check ("powellHybrid FD Rosenbrock", #converged rHybFD andalso vecClose (1.0e~10, #x rHybFD, ones2));
      check ("powellHybrid analytic Jac Rosenbrock", #converged rHybJac andalso vecClose (1.0e~10, #x rHybJac, ones2));
      check ("dampedNewton Rosenbrock", #converged rNewt andalso vecClose (1.0e~10, #x rNewt, ones2));
      check ("Good & Bad Broyden Rosenbrock",
        #converged rBroyG andalso vecClose (1.0e~9, #x rBroyG, ones2)
        andalso #converged rBroyB andalso vecClose (1.0e~9, #x rBroyB, ones2));
      check ("powellHybrid Powell Singular 4D",
        #converged rPow andalso #residualNorm rPow <= 1.0e~9
        andalso vecClose (1.0e~3, #x rPow, RealVector.fromList [0.0, 0.0, 0.0, 0.0]));
      check ("powellHybrid Helical Valley 3D",
        #converged rHel andalso vecClose (1.0e~9, #x rHel, RealVector.fromList [1.0, 0.0, 0.0]));
      check ("powellHybrid Wood 4D matches SciPy MINPACK stationary root & [1,1,1,1]",
        #converged rWood andalso #residualNorm rWood <= 1.0e~10
        andalso vecClose (1.0e~6, #x rWood, RealVector.fromList [~0.96797402, 0.94713914, ~0.96951631, 0.95124767])
        andalso #converged rWoodOpt andalso vecClose (1.0e~9, #x rWoodOpt, RealVector.fromList [1.0, 1.0, 1.0, 1.0]));
      check ("MGH Broyden Tridiagonal 5D (hybrd, dampedNewton, Broyden match SciPy)",
        #converged rBT andalso vecClose (1.0e~8, #x rBT, btRef)
        andalso #converged rBTNewt andalso vecClose (1.0e~8, #x rBTNewt, btRef)
        andalso #converged rBTBroy andalso vecClose (1.0e~8, #x rBTBroy, btRef));
      check ("Anderson Type-I & Type-II agree to 1e-11",
        #converged rAnd1 andalso #converged rAnd2
        andalso #residualNorm rAnd1 <= 1.0e~12 andalso #residualNorm rAnd2 <= 1.0e~12
        andalso vecClose (1.0e~11, #x rAnd1, #x rAnd2))
    end

  (* ========================================================================
     3. Series (C06)
     ======================================================================== *)

  fun testSeriesAcceleration () =
    let
      val pi = FloatConst.pi
      val ln2 = FloatConst.ln2
      val zeta3 = 1.2020569031595942854

      fun partialSumsOf (terms : RealVector.vector) : RealVector.vector =
        let
          val n = RealVector.length terms
          val arr = RealArray.array (n, 0.0)
          fun lp (i, s) =
            if i >= n then ()
            else
              let val s' = s + RealVector.sub (terms, i)
              in RealArray.update (arr, i, s'); lp (i + 1, s') end
        in
          lp (0, 0.0);
          RealArray.vector arr
        end

      val leibnizTerms = RealVector.tabulate (22, fn k =>
        (if (k mod 2) = 0 then 1.0 else ~1.0) / Real.fromInt (2 * k + 1))
      val altLn2Terms = RealVector.tabulate (22, fn k =>
        (if (k mod 2) = 0 then 1.0 else ~1.0) / Real.fromInt (k + 1))
      val baselTerms = RealVector.tabulate (22, fn k =>
        let val m = Real.fromInt (k + 1) in 1.0 / (m * m) end)
      val zeta3Terms = RealVector.tabulate (18, fn k =>
        let val m = Real.fromInt (k + 1) in 1.0 / (m * m * m) end)

      val rWynn = Series.wynnEpsilon (partialSumsOf leibnizTerms)
      val rLevU = Series.levinU baselTerms
      val rLevUZ3 = Series.levinU zeta3Terms
      val rLevT = Series.levinT altLn2Terms
      val rLevD = Series.levinD leibnizTerms
      val rEuler = Series.eulerAlt (RealVector.tabulate (32, fn k =>
        (if (k mod 2) = 0 then 1.0 else ~1.0) / Real.fromInt (k + 1)))

      (* Divergent series bomb checks: harmonic sum 1/n and alternating factorial (-1)^k * k! *)
      val harmTerms = RealVector.tabulate (50, fn k => 1.0 / Real.fromInt (k + 1))
      val rHarmWynn = Series.wynnEpsilon (partialSumsOf harmTerms)
      val rHarmLevU = Series.levinU harmTerms
      val divFact = RealVector.tabulate (16, fn k =>
        let
          fun fac (0, a) = a | fac (j, a) = fac (j - 1, a * Real.fromInt j)
          val f = fac (k, 1.0)
        in if (k mod 2) = 0 then f else ~f end)
      val rDivEuler = Series.eulerAlt divFact

      (* Chebyshev Clenshaw evaluation *)
      val t = 0.6
      val cVec = RealVector.fromList [1.0, 2.0, ~3.0, 4.0]
      (* T_0=1, T_1=t, T_2=2t^2-1, T_3=4t^3-3t *)
      val exactCheb = 1.0 + 2.0 * t - 3.0 * (2.0 * t * t - 1.0) + 4.0 * (4.0 * t * t * t - 3.0 * t)
      val gotUnit = Series.chebEvalUnit (cVec, t)
      val gotMapped = Series.chebEval {coeffs = cVec, a = 1.0, b = 5.0, x = 3.0 + 2.0 * t}
    in
      check ("wynnEpsilon Leibniz pi/4 to 1e-11 from 22 terms",
        #converged rWynn andalso approx (1.0e~11, #value rWynn, 0.25 * pi));
      check ("levinU Basel pi^2/6 to 1e-11 from 22 terms",
        #converged rLevU andalso approx (1.0e~11, #value rLevU, pi * pi / 6.0));
      check ("levinU zeta(3) to 1e-11 from 18 terms",
        #converged rLevUZ3 andalso approx (1.0e~11, #value rLevUZ3, zeta3));
      check ("levinT alternating ln 2 to 1e-12 from 22 terms",
        #converged rLevT andalso approx (1.0e~12, #value rLevT, ln2));
      check ("levinD Leibniz pi/4 to 1e-11 from 22 terms",
        #converged rLevD andalso approx (1.0e~11, #value rLevD, 0.25 * pi));
      check ("eulerAlt alternating ln 2 to 1e-11 from 32 terms",
        #converged rEuler andalso approx (1.0e~11, #value rEuler, ln2));
      check ("divergent harmonic & factorial series return converged = false cleanly",
        not (#converged rHarmWynn) andalso not (#converged rHarmLevU) andalso not (#converged rDivEuler));
      check ("chebEvalUnit & chebEval exact on degree-3 Chebyshev series",
        approx (1.0e~14, gotUnit, exactCheb) andalso approx (1.0e~14, gotMapped, exactCheb))
    end

  fun testInverseLaplace () =
    let
      val cOne = Complex.one
      (* F1(s) = 1/(s+2) -> exp(-2t) at t=1.5 *)
      fun f1 s = Complex.divide (cOne, Complex.add (s, Complex.fromReal 2.0))
      val ex1 = 4.9787068367863944e~2

      (* F2(s) = 3/(s^2+9) -> sin(3t) at t=2.0 *)
      fun f2 s = Complex.divide (Complex.fromReal 3.0, Complex.add (Complex.mul (s, s), Complex.fromReal 9.0))
      val ex2 = ~2.7941549819892586e~1

      (* F3(s) = 1/(s+1)^4 -> t^3/6 * exp(-t) at t=2.5 *)
      fun f3 s =
        let val u = Complex.add (s, cOne); val u2 = Complex.mul (u, u)
        in Complex.divide (cOne, Complex.mul (u2, u2)) end
      val ex3 = 2.1376301724973645e~1

      (* F4(s) = 1/sqrt(s) -> 1/sqrt(pi*t) at t=1.2 *)
      fun f4 s = Complex.divide (cOne, Complex.sqrt s)
      val ex4 = 5.1503226936425284e~1

      (* F5(s) = exp(-sqrt(s))/s -> erfc(1/(2*sqrt(t))) at t=1.0 *)
      fun f5 s = Complex.divide (Complex.exp (Complex.neg (Complex.sqrt s)), s)
      val ex5 = 4.7950012218695348e~1

      (* F6(s) = 1/sqrt(s^2+1) -> J0(t) at t=2.0 *)
      fun f6 s = Complex.divide (cOne, Complex.sqrt (Complex.add (Complex.mul (s, s), cOne)))
      val ex6 = 2.2389077914123567e~1

      (* F7(s) = 1/(s-2) -> exp(2t) at t=1.0 (requires shift/alpha/sigma > 2) *)
      fun f7 s = Complex.divide (cOne, Complex.sub (s, Complex.fromReal 2.0))
      val ex7 = 7.3890560989306504

      val t1 = Series.inverseLaplaceTalbot {f = f1, t = 1.5, shift = 0.0, m = 24}
      val t2 = Series.inverseLaplaceTalbot {f = f2, t = 2.0, shift = 0.0, m = 28}
      val t3 = Series.inverseLaplaceTalbot {f = f3, t = 2.5, shift = 0.0, m = 24}
      val t4 = Series.inverseLaplaceTalbot {f = f4, t = 1.2, shift = 0.0, m = 24}
      val t5 = Series.inverseLaplaceTalbot {f = f5, t = 1.0, shift = 0.0, m = 24}
      val t7 = Series.inverseLaplaceTalbot {f = f7, t = 1.0, shift = 2.5, m = 24}

      val c1 = Series.inverseLaplaceCrump {f = f1, t = 1.5, alpha = 0.0, tol = 1.0e~10, maxTerms = 24}
      val c2 = Series.inverseLaplaceCrump {f = f2, t = 2.0, alpha = 0.0, tol = 1.0e~10, maxTerms = 24}
      val c3 = Series.inverseLaplaceCrump {f = f3, t = 2.5, alpha = 0.0, tol = 1.0e~10, maxTerms = 24}
      val c4 = Series.inverseLaplaceCrump {f = f4, t = 1.2, alpha = 0.0, tol = 1.0e~10, maxTerms = 24}
      val c5 = Series.inverseLaplaceCrump {f = f5, t = 1.0, alpha = 0.0, tol = 1.0e~10, maxTerms = 24}
      val c6 = Series.inverseLaplaceCrump {f = f6, t = 2.0, alpha = 0.0, tol = 1.0e~10, maxTerms = 24}
      val c7 = Series.inverseLaplaceCrump {f = f7, t = 1.0, alpha = 2.5, tol = 1.0e~10, maxTerms = 24}

      val w1 = Series.inverseLaplaceWeeks {f = f1, t = 1.5, sigma = NONE, b = NONE, n = 64}
      val w2 = Series.inverseLaplaceWeeks {f = f2, t = 2.0, sigma = NONE, b = NONE, n = 64}
      val w3 = Series.inverseLaplaceWeeks {f = f3, t = 2.5, sigma = NONE, b = NONE, n = 64}
      val w6 = Series.inverseLaplaceWeeks {f = f6, t = 2.0, sigma = NONE, b = NONE, n = 64}
      val w7 = Series.inverseLaplaceWeeks {f = f7, t = 1.0, sigma = SOME 3.0, b = SOME 2.0, n = 64}
    in
      check ("Talbot inverse Laplace (exp, sin, t^3*exp, 1/sqrt(t), erfc, shifted exp)",
        approx (1.0e~8, #value t1, ex1)
        andalso approx (1.0e~6, #value t2, ex2)
        andalso approx (1.0e~8, #value t3, ex3)
        andalso approx (1.0e~8, #value t4, ex4)
        andalso approx (1.0e~8, #value t5, ex5)
        andalso approx (1.0e~7, #value t7, ex7));
      check ("Crump (de Hoog qd) inverse Laplace all 7 pairs to 1e-8",
        #converged c1 andalso approx (1.0e~9, #value c1, ex1)
        andalso #converged c2 andalso approx (1.0e~8, #value c2, ex2)
        andalso #converged c3 andalso approx (1.0e~9, #value c3, ex3)
        andalso #converged c4 andalso approx (1.0e~8, #value c4, ex4)
        andalso #converged c5 andalso approx (1.0e~8, #value c5, ex5)
        andalso #converged c6 andalso approx (1.0e~8, #value c6, ex6)
        andalso #converged c7 andalso approx (1.0e~8, #value c7, ex7));
      check ("Weeks Laguerre-FFT inverse Laplace (exp, sin, t^3*exp, J0, shifted exp)",
        approx (1.0e~8, #value w1, ex1)
        andalso approx (1.0e~6, #value w2, ex2)
        andalso approx (1.0e~7, #value w3, ex3)
        andalso approx (1.0e~6, #value w6, ex6)
        andalso approx (1.0e~7, #value w7, ex7))
    end

  (* ========================================================================
     4. NumDiff (D04)
     ======================================================================== *)

  fun testNumDiff () =
    let
      (* 1. High-order 1D derivatives up to order 14: exp(x) at 0.5 (step = 1.6), 1/(1+x^2) at 0.3 *)
      val exExp = Math.exp 0.5
      val rExp14 = NumDiff.derivHighOrder {f = Math.exp, x = 0.5, maxOrder = 14, step = 1.6}
      val expOrdersOk =
        List.all (fn k =>
          let
            val got = RealVector.sub (#derivs rExp14, k - 1)
            val errBnd = RealVector.sub (#errors rExp14, k - 1)
            val tol = if k <= 8 then 1.0e~7 else if k <= 12 then 1.0e~3 else 2.0e~2
          in
            approxRel (tol, tol, got, exExp) andalso errBnd >= 0.0
          end) (List.tabulate (14, fn i => i + 1))

      val rRat14 = NumDiff.derivHighOrder {f = fn x => 1.0 / (1.0 + x * x), x = 0.3, maxOrder = 14, step = 0.35}
      val ratChecks = [
        (1, ~5.0500799595993606e~1, 1.0e~10),
        (2, ~1.1273878808891538, 1.0e~9),
        (5, ~9.1198849139245340e1, 1.0e~6),
        (8, ~2.3763338397756168e4, 1.0e~4),
        (10, 2.2543180291568260e6, 5.0e~3),
        (12, ~2.1822144866534179e8, 5.0e~2),
        (14, 1.5256237962666636e10, 1.5e~1)
      ]
      val ratOk =
        List.all (fn (k, exact, relTol) =>
          approxRel (relTol, 1.0e~10, RealVector.sub (#derivs rRat14, k - 1), exact)) ratChecks

      (* 2. deriv1d, gradient, jacobian, hessian *)
      val d1 = NumDiff.deriv1d {f = fn x => Math.exp x * Math.sin x, x = 0.7, step = NONE, order = 1}
      val d2 = NumDiff.deriv1d {f = fn x => Math.exp x * Math.sin x, x = 0.7, step = NONE, order = 2}
      val exD1 = Math.exp 0.7 * (Math.sin 0.7 + Math.cos 0.7)
      val exD2 = 2.0 * Math.exp 0.7 * Math.cos 0.7

      fun fScal v =
        let val x = RealVector.sub (v, 0); val y = RealVector.sub (v, 1); val z = RealVector.sub (v, 2)
        in x * x * Math.sin y + Math.exp (y * z) + z * z * z end
      val pt3 = RealVector.fromList [1.2, 0.5, ~0.8]
      val gRes = NumDiff.gradient {f = fScal, x = pt3, step = NONE}
      val hRes = NumDiff.hessian {f = fScal, x = pt3, step = NONE}
      val eYZ = Math.exp (0.5 * ~0.8)
      val gxEx = 2.4 * Math.sin 0.5
      val gyEx = 1.44 * Math.cos 0.5 + (~0.8) * eYZ
      val gzEx = 0.5 * eYZ + 3.0 * 0.64
      val h00Ex = 2.0 * Math.sin 0.5
      val h01Ex = 2.4 * Math.cos 0.5
      val h11Ex = ~1.44 * Math.sin 0.5 + 0.64 * eYZ
      val h12Ex = (1.0 + 0.5 * ~0.8) * eYZ
      val h22Ex = 0.25 * eYZ + 6.0 * ~0.8

      fun fVec v =
        let val x = RealVector.sub (v, 0); val y = RealVector.sub (v, 1)
        in RealVector.fromList [x * x * y, Math.sin (x + 2.0 * y), Math.exp (x - y)] end
      val jRes = NumDiff.jacobian {f = fVec, x = RealVector.fromList [1.1, ~0.4], step = NONE}

      (* 3. Complex-step derivative: f(x) = exp(x) / (cos(x)^3 + sin(x)^3) at x = 1.5 *)
      fun fCS z =
        let
          val c = Complex.cos z; val s = Complex.sin z
          val c3 = Complex.mul (c, Complex.mul (c, c))
          val s3 = Complex.mul (s, Complex.mul (s, s))
        in Complex.divide (Complex.exp z, Complex.add (c3, s3)) end
      val csVal = NumDiff.complexStepDeriv {f = fCS, x = 1.5, step = NONE}
      val csExact = 3.6220337007163259

      (* 4. Savitzky-Golay weights cross-checked against SciPy savgol_coeffs *)
      val uniNodes = RealVector.tabulate (7, fn i => Real.fromInt i * 0.5)
      val sg0 = NumDiff.savitzkyGolayWeights {nodes = uniNodes, evalAt = 1.5, polyOrder = 3, derivOrder = 0}
      val sg1 = NumDiff.savitzkyGolayWeights {nodes = uniNodes, evalAt = 1.5, polyOrder = 3, derivOrder = 1}
      val sg2 = NumDiff.savitzkyGolayWeights {nodes = uniNodes, evalAt = 1.5, polyOrder = 3, derivOrder = 2}
      val refSg0 = RealVector.fromList [
        ~0.09523809523809529, 0.14285714285714313, 0.28571428571428586, 0.3333333333333335,
        0.2857142857142857, 0.14285714285714277, ~0.09523809523809515
      ]
      val refSg1 = RealVector.fromList [
        0.17460317460317484, ~0.5317460317460319, ~0.4603174603174607, 0.0,
        0.46031746031746057, 0.531746031746032, ~0.17460317460317473
      ]
      val refSg2 = RealVector.fromList [
        0.4761904761904763, 0.0, ~0.28571428571428537, ~0.3809523809523806,
        ~0.28571428571428514, 0.0, 0.47619047619047616
      ]
      fun vecApprox (eps, a, b) =
        RealVector.length a = RealVector.length b
        andalso List.all (fn i => approx (eps, RealVector.sub (a, i), RealVector.sub (b, i)))
          (List.tabulate (RealVector.length a, fn i => i))

      (* Uniform and non-uniform Savitzky-Golay filter exactness on cubic p(x) = 2x^3 - 3x^2 + x + 5 *)
      fun poly3 x = ((2.0 * x - 3.0) * x + 1.0) * x + 5.0
      fun dpoly3 x = (6.0 * x - 6.0) * x + 1.0
      val ysUni = RealVector.tabulate (15, fn i => poly3 (Real.fromInt i * 0.25))
      val sgFilt1 = NumDiff.savitzkyGolay {ys = ysUni, windowLength = 5, polyOrder = 3, derivOrder = 1, delta = 0.25}
      val sgUniOk =
        List.all (fn i => approx (1.0e~11, RealVector.sub (sgFilt1, i), dpoly3 (Real.fromInt i * 0.25)))
          (List.tabulate (15, fn i => i))

      val xsNonUni = RealVector.fromList [0.0, 0.1, 0.35, 0.5, 0.9, 1.15, 1.6, 2.0, 2.2, 2.8]
      val ysNonUni = RealVector.tabulate (10, fn i => poly3 (RealVector.sub (xsNonUni, i)))
      val sgNonUni1 = NumDiff.savitzkyGolayNonUniform {
        xs = xsNonUni, ys = ysNonUni, windowLength = 5, polyOrder = 3, derivOrder = 1
      }
      val sgNonUniOk =
        List.all (fn i => approx (1.0e~10, RealVector.sub (sgNonUni1, i), dpoly3 (RealVector.sub (xsNonUni, i))))
          (List.tabulate (10, fn i => i))
    in
      check ("derivHighOrder exp(x) orders 1..14", expOrdersOk andalso #evaluations rExp14 = 25);
      check ("derivHighOrder 1/(1+x^2) orders 1..14 match mpmath", ratOk);
      check ("deriv1d Richardson orders 1 and 2",
        approx (1.0e~11, #value d1, exD1) andalso approx (1.0e~9, #value d2, exD2));
      check ("gradient Richardson 3D",
        approx (1.0e~10, RealVector.sub (#value gRes, 0), gxEx)
        andalso approx (1.0e~10, RealVector.sub (#value gRes, 1), gyEx)
        andalso approx (1.0e~10, RealVector.sub (#value gRes, 2), gzEx));
      check ("hessian Richardson 3D symmetric & accurate",
        approx (1.0e~8, RealVector.sub (Vector.sub (#value hRes, 0), 0), h00Ex)
        andalso approx (1.0e~8, RealVector.sub (Vector.sub (#value hRes, 0), 1), h01Ex)
        andalso Real.== (RealVector.sub (Vector.sub (#value hRes, 0), 1),
                         RealVector.sub (Vector.sub (#value hRes, 1), 0))
        andalso approx (1.0e~8, RealVector.sub (Vector.sub (#value hRes, 1), 1), h11Ex)
        andalso approx (1.0e~8, RealVector.sub (Vector.sub (#value hRes, 1), 2), h12Ex)
        andalso approx (1.0e~8, RealVector.sub (Vector.sub (#value hRes, 2), 2), h22Ex));
      check ("jacobian Richardson 3x2",
        approx (1.0e~10, RealVector.sub (Vector.sub (#value jRes, 0), 0), 2.0 * 1.1 * ~0.4)
        andalso approx (1.0e~10, RealVector.sub (Vector.sub (#value jRes, 1), 1), 2.0 * Math.cos (1.1 - 0.8))
        andalso approx (1.0e~10, RealVector.sub (Vector.sub (#value jRes, 2), 1), ~(Math.exp 1.5)));
      check ("complexStepDeriv matches mpmath to 1e-14", approx (1.0e~14, csVal, csExact));
      check ("savitzkyGolayWeights match SciPy savgol_coeffs (deriv=0,1,2)",
        vecApprox (1.0e~13, sg0, refSg0)
        andalso vecApprox (1.0e~12, sg1, refSg1)
        andalso vecApprox (1.0e~12, sg2, refSg2));
      check ("savitzkyGolay uniform & non-uniform exact on cubic incl. boundaries",
        sgUniOk andalso sgNonUniOk)
    end

  (* ========================================================================
     5. Integrate (D01)
     ======================================================================== *)

  fun testIntegrateQuadpack () =
    let
      val opts = Integrate.defaultQuadOpts
      val pi = FloatConst.pi

      (* QAGP: interior singularity 1/sqrt(|x - 0.3|) on [0, 1] -> 2*(sqrt 0.3 + sqrt 0.7) *)
      val rQagp = Integrate.quadPoints opts
        (fn x => 1.0 / Math.sqrt (Real.abs (x - 0.3)), 0.0, 1.0, RealVector.fromList [0.3])
      val exQagp = 2.0 * (Math.sqrt 0.3 + Math.sqrt 0.7)

      (* QAWO: highly oscillatory omega = 1000 *)
      val rQawoC = Integrate.quadOsc opts {f = Math.exp, a = 0.0, b = 1.0, omega = 1000.0, weight = Integrate.CosWeight}
      val rQawoS = Integrate.quadOsc opts {f = Math.exp, a = 0.0, b = 1.0, omega = 1000.0, weight = Integrate.SinWeight}

      (* QAWF: semi-infinite oscillatory cos(2x)/(1+x^2) and sin(x)/x *)
      val rQawfC = Integrate.quadFourier {absTol = 1.0e~8, relTol = 1.0e~8, maxSubdivisions = 50}
        {f = fn x => 1.0 / (1.0 + x * x), a = 0.0, omega = 2.0, weight = Integrate.CosWeight}
      val rQawfS = Integrate.quadFourier {absTol = 1.0e~7, relTol = 1.0e~7, maxSubdivisions = 50}
        {f = fn x => if Real.== (x, 0.0) then 1.0 else 1.0 / x, a = 1.0, omega = 1.0, weight = Integrate.SinWeight}
      (* Actually test sin(x)/(1+x) or sin(x)/x from 0 via f(x)=1/(x+1e-300)? Even cleaner: int_0^inf exp(-0.1*x)*sin(x) = 1/(1.01) *)
      val rQawfExp = Integrate.quadFourier {absTol = 1.0e~8, relTol = 1.0e~8, maxSubdivisions = 50}
        {f = fn x => Math.exp (~0.1 * x), a = 0.0, omega = 1.0, weight = Integrate.SinWeight}

      (* QAWC: Cauchy principal value P.V. int_0^2 exp(x)/(x - 0.7) dx *)
      val rQawc = Integrate.quadCauchy opts {f = Math.exp, a = 0.0, b = 2.0, c = 0.7}

      (* QAWS: algebraic-logarithmic singularities *)
      val rQaws1 = Integrate.quadAlgLog opts {
        f = Math.exp, a = 0.0, b = 1.0, alpha = ~0.5, beta = ~0.25, mu = 1, nu = 0
      }
      val rQaws2 = Integrate.quadAlgLog opts {
        f = Math.cos, a = 0.0, b = 2.0, alpha = 0.5, beta = ~0.5, mu = 1, nu = 1
      }

      (* Non-integrable 1/x^2 singularity bomb test with maxSubdivisions = 500 *)
      val bomb1x2Ok =
        (let val r = Integrate.quad {absTol = 1.0e~10, relTol = 1.0e~10, maxSubdivisions = 500}
               (fn x => 1.0 / (x * x), Integrate.Finite 0.0, Integrate.Finite 1.0)
         in not (#converged r) end)
        handle MathError.Error _ => true
    in
      check ("quadPoints (QAGP) interior 1/sqrt(|x-0.3|) singularity",
        #converged rQagp andalso approx (1.0e~7, #value rQagp, exQagp));
      check ("quadOsc (QAWO) exp(x)*cos/sin(1000x) matches mpmath in <= 50 evals",
        #converged rQawoC andalso approx (1.0e~12, #value rQawoC, 2.2482180859584077e~3) andalso #evaluations rQawoC <= 50
        andalso #converged rQawoS andalso approx (1.0e~12, #value rQawoS, ~5.2645660570064265e~4) andalso #evaluations rQawoS <= 50);
      check ("quadFourier (QAWF) cos(2x)/(1+x^2) and exp(-0.1x)*sin(x)",
        #converged rQawfC andalso approx (1.0e~7, #value rQawfC, 2.1258416579381817e~1)
        andalso #converged rQawfExp andalso approx (1.0e~7, #value rQawfExp, 1.0 / 1.01)
        andalso Real.isFinite (#value rQawfS));
      check ("quadCauchy (QAWC) P.V. exp(x)/(x-0.7) matches SciPy",
        #converged rQawc andalso approx (1.0e~10, #value rQawc, 6.2329023832039452));
      check ("quadAlgLog (QAWS) alg-loga and alg-log match SciPy",
        #converged rQaws1 andalso approx (1.0e~10, #value rQaws1, ~4.7956595749741631)
        andalso #converged rQaws2 andalso approx (1.0e~10, #value rQaws2, 1.0324265380402413));
      check ("1/x^2 bomb with maxSubdivisions=500 handles cleanly", bomb1x2Ok)
    end

  fun testIntegrateRulesAndTabular () =
    let
      val pi = FloatConst.pi
      fun applyRule ({nodes, weights} : {nodes : RealVector.vector, weights : RealVector.vector}, f : real -> real) =
        let
          val n = RealVector.length nodes
          fun lp (i, acc) =
            if i >= n then acc
            else lp (i + 1, acc + RealVector.sub (weights, i) * f (RealVector.sub (nodes, i)))
        in lp (0, 0.0) end

      (* Gauss-Jacobi (alpha=0.5, beta=1.5): int_{-1}^1 (1-x)^0.5 (1+x)^1.5 * x^4 dx *)
      val gj = Integrate.gaussJacobi (5, 0.5, 1.5)
      (* Weight sum = 2^3 * Gamma(1.5)*Gamma(2.5)/Gamma(4) = 8 * (sqrt(pi)/2)*(3*sqrt(pi)/4)/6 = pi/2 *)
      val gjWsum = applyRule (gj, fn _ => 1.0)
      (* Gauss-Chebyshev 1 & 2 *)
      val gc1 = Integrate.gaussChebyshev1 6
      val gc2 = Integrate.gaussChebyshev2 6
      (* int_{-1}^1 x^4 / sqrt(1-x^2) dx = 3*pi/8; int_{-1}^1 x^4 * sqrt(1-x^2) dx = pi/16 *)
      val vC1 = applyRule (gc1, fn x => x * x * x * x)
      val vC2 = applyRule (gc2, fn x => x * x * x * x)

      (* Gauss-Lobatto n=6 (exact up to deg 9, includes -1 and +1) *)
      val gLob = Integrate.gaussLobatto 6
      val lobExact9 =
        approx (1.0e~13, applyRule (gLob, fn x => Math.pow (x, 8.0)), 2.0 / 9.0)
        andalso approx (1.0e~13, applyRule (gLob, fn x => Math.pow (x, 9.0)), 0.0)
        andalso Real.== (RealVector.sub (#nodes gLob, 0), ~1.0)
        andalso Real.== (RealVector.sub (#nodes gLob, 5), 1.0)

      (* Gauss-Radau n=5 (exact up to deg 8, includes -1) *)
      val gRad = Integrate.gaussRadau 5
      val radExact8 =
        approx (1.0e~13, applyRule (gRad, fn x => Math.pow (x, 8.0)), 2.0 / 9.0)
        andalso approx (1.0e~13, applyRule (gRad, fn x => Math.pow (x, 7.0)), 0.0)
        andalso Real.== (RealVector.sub (#nodes gRad, 0), ~1.0)

      (* Clenshaw-Curtis n=17 on exp(x) -> 2*sinh(1) *)
      val cc17 = Integrate.clenshawCurtis 17
      val vCC = applyRule (cc17, Math.exp)

      (* Tanh-sinh on strong algebraic and logarithmic endpoint singularities *)
      val ts1 = Integrate.tanhSinh Integrate.defaultQuadOpts (fn x => 1.0 / Math.sqrt (x * (1.0 - x)), 0.0, 1.0)
      val ts2 = Integrate.tanhSinh Integrate.defaultQuadOpts (fn x => Math.pow (x, ~0.9) * Math.ln x, 0.0, 1.0)
      val ts3 = Integrate.tanhSinh Integrate.defaultQuadOpts (fn x => Math.exp (~x) / Math.sqrt x, 0.0, 1.0)

      (* Tabular: trapz, simpson, gillMiller on irregular grid *)
      val xsIrr = RealVector.fromList [0.0, 0.08, 0.21, 0.35, 0.52, 0.67, 0.81, 0.93, 1.0]
      val ysCubic = RealVector.tabulate (9, fn i =>
        let val x = RealVector.sub (xsIrr, i) in 4.0 * x * x * x - 3.0 * x * x + 2.0 * x + 1.0 end)
      val ysSin = RealVector.tabulate (9, fn i => Math.sin (RealVector.sub (xsIrr, i)))
      val vTrapz = Integrate.trapz (RealVector.fromList [0.0, 0.5, 1.0], RealVector.fromList [1.0, 2.0, 3.0])
      val vSimp = Integrate.simpson (xsIrr, ysCubic) (* exact for cubic on odd uniform; very close on irregular *)
      val gmCubic = Integrate.gillMiller (xsIrr, ysCubic)
      val gmSin = Integrate.gillMiller (xsIrr, ysSin)
    in
      check ("gaussJacobi(5, 0.5, 1.5) weight sum = pi/2", approx (1.0e~13, gjWsum, 0.5 * pi));
      check ("gaussChebyshev1 & 2 exact on x^4",
        approx (1.0e~13, vC1, 3.0 * pi / 8.0) andalso approx (1.0e~13, vC2, pi / 16.0));
      check ("gaussLobatto(6) endpoints & exact degree 9", lobExact9);
      check ("gaussRadau(5) left endpoint & exact degree 8", radExact8);
      check ("clenshawCurtis(17) spectral accuracy on exp(x)",
        approx (1.0e~13, vCC, Math.exp 1.0 - Math.exp ~1.0));
      check ("tanhSinh singular 1/sqrt(x(1-x)), x^-0.9 ln(x) = -100, and exp(-x)/sqrt(x)",
        #converged ts1 andalso approx (1.0e~7, #value ts1, pi)
        andalso #converged ts2 andalso approx (1.0e~9, #value ts2, ~100.0)
        andalso #converged ts3 andalso approx (1.0e~11, #value ts3, Math.sqrt pi * Special.erf 1.0));
      check ("trapz exact on linear", approx (1.0e~14, vTrapz, 2.0));
      check ("simpson accurate on irregular grid", approx (1.0e~2, vSimp, 2.0));
      check ("gillMiller (d01ga) exact to 1e-13 on cubic over irregular grid",
        approx (1.0e~13, #value gmCubic, 2.0));
      check ("gillMiller (d01ga) 4th-order accurate on sin(x) over 9 irregular pts",
        approx (1.0e~4, #value gmSin, 1.0 - Math.cos 1.0))
    end

  fun testIntegrateMultiD () =
    let
      val opts = Integrate.defaultQuadOpts
      (* 1. dblQuad & tplQuad variable limits *)
      val rDbl = Integrate.dblQuad opts {
        f = fn (x, y) => Math.exp (x + 2.0 * y),
        xMin = 0.0, xMax = 1.0,
        yMin = fn _ => 0.0, yMax = fn x => 1.0 - x
      }
      val rTpl = Integrate.tplQuad {absTol = 1.0e~8, relTol = 1.0e~8, maxSubdivisions = 50} {
        f = fn (x, y, z) => x + 2.0 * y + 3.0 * z + 1.0,
        xMin = 0.0, xMax = 1.0,
        yMin = fn _ => 0.0, yMax = fn x => 1.0 - x,
        zMin = fn (_, _) => 0.0, zMax = fn (x, y) => 1.0 - x - y
      }

      (* 2. Genz 4D test families on [0, 1]^4 *)
      val lo4 = RealVector.fromList [0.0, 0.0, 0.0, 0.0]
      val hi4 = RealVector.fromList [1.0, 1.0, 1.0, 1.0]
      val cOsc = RealVector.fromList [0.5, 0.7, 0.9, 1.1]
      val cPP = RealVector.fromList [1.5, 2.0, 1.2, 1.8]
      val uPP = RealVector.fromList [0.2, 0.5, 0.7, 0.3]

      fun genzOsc v =
        Math.cos (FloatConst.twoPi * 0.3 + DotAcc.dot2 (cOsc, v))
      fun genzProdPeak v =
        let
          fun lp (i, acc) =
            if i >= 4 then acc
            else
              let
                val ci = RealVector.sub (cPP, i)
                val d = RealVector.sub (v, i) - RealVector.sub (uPP, i)
              in lp (i + 1, acc / (1.0 / (ci * ci) + d * d)) end
        in lp (0, 1.0) end
      fun genzGauss v =
        let
          fun lp (i, acc) =
            if i >= 4 then Math.exp (~acc)
            else
              let val cd = RealVector.sub (cPP, i) * (RealVector.sub (v, i) - RealVector.sub (uPP, i))
              in lp (i + 1, acc + cd * cd) end
        in lp (0, 0.0) end
      fun genzC0 v =
        let
          fun lp (i, acc) =
            if i >= 4 then Math.exp (~acc)
            else lp (i + 1, acc + RealVector.sub (cPP, i) * Real.abs (RealVector.sub (v, i) - RealVector.sub (uPP, i)))
        in lp (0, 0.0) end
      fun genzCorner3 v =
        let val s = 1.0 + 0.5 * RealVector.sub (v, 0) + 0.8 * RealVector.sub (v, 1) + 1.1 * RealVector.sub (v, 2)
        in Math.pow (s, ~4.0) end

      val exOsc4 = ~8.3861788867954878e~1
      val exPP4 = 1.7311872745530128e1
      val exGauss4 = 3.3966857474332873e~1
      val exC04 = 1.8445862420071205e~1
      val exCorner3 = 6.5036073502428557e~2

      val cubOpts : Integrate.cubature_opts = {absTol = 1.0e~6, relTol = 1.0e~6, maxEval = 80000}
      val rCubOsc = Integrate.cubature cubOpts {f = genzOsc, lower = lo4, upper = hi4}
      val rCubPP = Integrate.cubature cubOpts {f = genzProdPeak, lower = lo4, upper = hi4}
      val rCubG = Integrate.cubature cubOpts {f = genzGauss, lower = lo4, upper = hi4}
      val rCubC0 = Integrate.cubature {absTol = 1.0e~3, relTol = 1.0e~3, maxEval = 50000}
        {f = genzC0, lower = lo4, upper = hi4}
      val rCubCP3 = Integrate.cubature cubOpts {
        f = genzCorner3,
        lower = RealVector.fromList [0.0, 0.0, 0.0],
        upper = RealVector.fromList [1.0, 1.0, 1.0]
      }

      (* 3. Smolyak Sparse Grids: NestedClenshawCurtis & KronrodPatterson *)
      val rSgCC = Integrate.sparseGrid {
        f = genzOsc, lower = lo4, upper = hi4, level = 5,
        rule = Integrate.NestedClenshawCurtis, maxEval = 10000
      }
      val rSgKP = Integrate.sparseGrid {
        f = genzGauss, lower = lo4, upper = hi4, level = 5,
        rule = Integrate.KronrodPatterson, maxEval = 10000
      }
      val rSgKPPoly = Integrate.sparseGrid {
        f = fn v =>
          let val x = RealVector.sub (v, 0); val y = RealVector.sub (v, 1)
              val z = RealVector.sub (v, 2); val w = RealVector.sub (v, 3)
          in x * x * x * x * y * y * z * z + w * w * w * w * w * w end,
        lower = lo4, upper = hi4, level = 4,
        rule = Integrate.KronrodPatterson, maxEval = 5000
      }

      (* 4. Monte Carlo (antithetic) & QMC (Sobol & Halton) *)
      val rng0 = Random.fromSeed 0w20261230
      val rMc = Integrate.quadMc {
        f = genzGauss, lower = lo4, upper = hi4, samples = 4000, antithetic = true, rng = rng0
      }
      val rQmcSobol = Integrate.quadQmc {
        f = genzGauss, lower = lo4, upper = hi4, samples = 512, shifts = 8,
        sequence = Qmc.Sobol, rng = #rng rMc
      }
      val rQmcHalton = Integrate.quadQmc {
        f = genzOsc, lower = lo4, upper = hi4, samples = 512, shifts = 8,
        sequence = Qmc.Halton, rng = #rng rQmcSobol
      }

      (* 5. 16 MiB bomb bounds: dim-50 Genz-Malik cap & high-level Smolyak node budget *)
      val lo50 = RealVector.tabulate (50, fn _ => 0.0)
      val hi50 = RealVector.tabulate (50, fn _ => 1.0)
      val lo20 = RealVector.tabulate (20, fn _ => 0.0)
      val hi20 = RealVector.tabulate (20, fn _ => 1.0)
    in
      check ("dblQuad variable-limit triangle matches SciPy",
        #converged rDbl andalso approx (1.0e~10, #value rDbl, 1.4762462210062799));
      check ("tplQuad variable-limit simplex matches SciPy",
        #converged rTpl andalso approx (1.0e~9, #value rTpl, 4.1666666666666669e~1));
      check ("cubature (Genz-Malik d01fc) Genz 4D oscillatory",
        #converged rCubOsc andalso approx (1.0e~6, #value rCubOsc, exOsc4));
      check ("cubature (Genz-Malik d01fc) Genz 4D product peak",
        #converged rCubPP andalso approx (1.0e~4, #value rCubPP, exPP4));
      check ("cubature (Genz-Malik d01fc) Genz 4D Gaussian",
        #converged rCubG andalso approx (1.0e~6, #value rCubG, exGauss4));
      check ("cubature (Genz-Malik d01fc) Genz 4D C0",
        approx (1.0e~3, #value rCubC0, exC04));
      check ("cubature (Genz-Malik d01fc) Genz 3D corner peak",
        #converged rCubCP3 andalso approx (1.0e~7, #value rCubCP3, exCorner3));
      check ("sparseGrid NestedClenshawCurtis 4D Genz oscillatory to 1e-8",
        approx (1.0e~8, #value rSgCC, exOsc4));
      check ("sparseGrid KronrodPatterson 4D Genz Gaussian & exact deg-8 polynomial",
        approx (1.0e~5, #value rSgKP, exGauss4)
        andalso approx (1.0e~13, #value rSgKPPoly, 1.0 / 45.0 + 1.0 / 7.0));
      check ("quadMc antithetic 4D Genz Gaussian accurate & advances rng",
        approx (2.0e~2, #value rMc, exGauss4) andalso #absError rMc > 0.0
        andalso Random.toString (#rng rMc) <> Random.toString rng0);
      check ("quadQmc Sobol & Halton 4D Genz accurate with low error",
        approx (2.0e~3, #value rQmcSobol, exGauss4)
        andalso approx (5.0e~3, #value rQmcHalton, exOsc4));
      Expect.raises ("dim-50 Genz-Malik bomb raises MathError.Domain", isDomain,
        fn () => Integrate.cubature cubOpts {f = fn _ => 1.0, lower = lo50, upper = hi50});
      Expect.raises ("high-level Smolyak sparse-grid bomb raises MathError.Budget before alloc", isBudget,
        fn () => Integrate.sparseGrid {
          f = fn _ => 1.0, lower = lo20, upper = hi20, level = 5,
          rule = Integrate.KronrodPatterson, maxEval = 10000
        })
    end

  val tests =
    Test.describe "math/float/roots_series_quad"
      [Test.it "poly-roots-low-degree" testPolyRootsLowDegree,
       Test.it "poly-roots-general" testPolyRootsGeneral,
       Test.it "root-find-1d" testRootFind1D,
       Test.it "root-find-nd-mgh" testRootFindND,
       Test.it "series-acceleration" testSeriesAcceleration,
       Test.it "series-inverse-laplace" testInverseLaplace,
       Test.it "num-diff-d04" testNumDiff,
       Test.it "integrate-quadpack-d01" testIntegrateQuadpack,
       Test.it "integrate-rules-and-tabular" testIntegrateRulesAndTabular,
       Test.it "integrate-multid-and-bombs" testIntegrateMultiD]
end

structure RootsSeriesQuadTestsMain =
  Main (struct val name = "math/float/roots_series_quad" val tests = RootsSeriesQuadTests.tests end)
val () = RootsSeriesQuadTestsMain.main ()
