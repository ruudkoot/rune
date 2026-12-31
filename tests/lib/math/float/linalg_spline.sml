(* libraries: test/unit unicode math/algebra *)
(* Unit tests for Spline: interpolating splines (NaturalCubic, ClampedCubic,
   NotAKnotCubic, MonotonePchip, Akima) and Cox-de Boor B-spline / natural
   cubic regression bases, unified on MathError.Error. *)
structure MathLinAlgSplineTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, u : RealVector.vector, v : RealVector.vector) =
    RealVector.length u = RealVector.length v
    andalso List.all (fn i => approx (eps, RealVector.sub (u, i), RealVector.sub (v, i)))
      (List.tabulate (RealVector.length u, fn i => i))

  fun isDomainError (MathError.Error {kind = MathError.Domain, ...}) = true
    | isDomainError _ = false

  fun isDimError (MathError.Error {kind = MathError.DimensionMismatch, ...}) = true
    | isDimError _ = false

  fun splineCubicExactness () =
    let
      (* Cubic polynomial p(x) = 2 - 3x + 0.5x^2 - 0.25x^3 *)
      fun poly x = 2.0 - 3.0 * x + 0.5 * x * x - 0.25 * x * x * x
      fun polyD1 x = ~3.0 + x - 0.75 * x * x
      fun polyD2 x = 1.0 - 1.5 * x
      val xs = RealVector.fromList [~2.0, ~0.5, 0.2, 1.5, 3.0, 4.2]
      val ys = RealVector.map poly xs
      val sNak = Spline.fit Spline.NotAKnotCubic (xs, ys)
      val sClamp = Spline.fit (Spline.ClampedCubic (polyD1 ~2.0, polyD1 4.2)) (xs, ys)
      val sNat = Spline.fit Spline.NaturalCubic (xs, ys)
      val (dLo, dHi) = Spline.domain sNak
      val testPts = [~1.8, ~0.9, 0.0, 0.8, 2.2, 3.7]
      val sampled = Spline.sample (sNak, 11)
    in
      check ("domain", approx (0.0, dLo, ~2.0) andalso approx (0.0, dHi, 4.2));
      check ("sample count and endpoints",
        Vector.length sampled = 11
        andalso approx (1.0e~14, #1 (Vector.sub (sampled, 0)), ~2.0)
        andalso approx (1.0e~14, #1 (Vector.sub (sampled, 10)), 4.2));
      List.app (fn x =>
        (check ("NotAKnot exact poly", approx (1.0e~12, Spline.eval (sNak, x), poly x));
         check ("NotAKnot exact deriv", approx (1.0e~12, Spline.deriv (sNak, x), polyD1 x));
         check ("NotAKnot exact secondDeriv", approx (1.0e~12, Spline.secondDeriv (sNak, x), polyD2 x));
         check ("Clamped exact poly", approx (1.0e~12, Spline.eval (sClamp, x), poly x));
         check ("Clamped exact deriv", approx (1.0e~12, Spline.deriv (sClamp, x), polyD1 x))))
        testPts;
      check ("Natural zero endpoint secondDeriv",
        approx (1.0e~13, Spline.secondDeriv (sNat, ~2.0), 0.0)
        andalso approx (1.0e~13, Spline.secondDeriv (sNat, 4.2), 0.0));
      check ("Clamped exact endpoint slopes",
        approx (1.0e~13, Spline.deriv (sClamp, ~2.0), polyD1 ~2.0)
        andalso approx (1.0e~13, Spline.deriv (sClamp, 4.2), polyD1 4.2))
    end

  fun splinePchipAndAkima () =
    let
      (* Step-like monotone data: cubic overshoots, PCHIP MUST NOT overshoot! *)
      val xs = RealVector.fromList [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
      val ys = RealVector.fromList [0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0]
      val sPchip = Spline.fit Spline.MonotonePchip (xs, ys)
      val sAkima = Spline.fit Spline.Akima (xs, ys)
      val pts = Spline.sample (sPchip, 201)
      val noOvershoot =
        Vector.all (fn (_, y) => y >= ~1.0e~15 andalso y <= 1.0 + 1.0e~15) pts
      val monotoneNonDec =
        List.all (fn i =>
          #2 (Vector.sub (pts, i)) <= #2 (Vector.sub (pts, i + 1)) + 1.0e~14)
          (List.tabulate (200, fn i => i))
      val derivNonNeg =
        Vector.all (fn (x, _) => Spline.deriv (sPchip, x) >= ~1.0e~14) pts

      (* Finite difference check for Akima deriv and secondDeriv *)
      val h = 1.0e~6
      val xMid = 2.65
      val fd1 = (Spline.eval (sAkima, xMid + h) - Spline.eval (sAkima, xMid - h)) / (2.0 * h)
      val fd2 = (Spline.deriv (sAkima, xMid + h) - Spline.deriv (sAkima, xMid - h)) / (2.0 * h)
    in
      check ("PCHIP zero overshoot", noOvershoot);
      check ("PCHIP monotone non-decreasing", monotoneNonDec);
      check ("PCHIP non-negative derivative", derivNonNeg);
      check ("Akima flat region exact 0", approx (1.0e~14, Spline.eval (sAkima, 0.5), 0.0));
      check ("Akima flat region exact 1", approx (1.0e~14, Spline.eval (sAkima, 5.5), 1.0));
      check ("Akima deriv matches FD", approx (1.0e~7, Spline.deriv (sAkima, xMid), fd1));
      check ("Akima secondDeriv matches FD", approx (1.0e~6, Spline.secondDeriv (sAkima, xMid), fd2));
      Expect.raises ("Spline length mismatch raises MathError.DimensionMismatch", isDimError,
        fn () => Spline.fit Spline.NaturalCubic (RealVector.fromList [0.0, 1.0], RealVector.fromList [0.0]));
      Expect.raises ("Spline non-increasing xs raises MathError.Domain", isDomainError,
        fn () => Spline.fit Spline.NaturalCubic (RealVector.fromList [0.0, 2.0, 1.0], RealVector.fromList [0.0, 1.0, 2.0]));
      Expect.raises ("Spline sample < 1 raises MathError.Domain", isDomainError,
        fn () => Spline.sample (sPchip, 0))
    end

  fun bsplineBasisAndDerivsTests () =
    let
      val interior = RealVector.fromList [0.25, 0.6]
      val ks0 = Spline.clampedKnotVector {interiorKnots = interior, degree = 0, lo = 0.0, hi = 1.0}
      val ks1 = Spline.clampedKnotVector {interiorKnots = interior, degree = 1, lo = 0.0, hi = 1.0}
      val ks2 = Spline.clampedKnotVector {interiorKnots = interior, degree = 2, lo = 0.0, hi = 1.0}
      val ks3 = Spline.clampedKnotVector {interiorKnots = interior, degree = 3, lo = 0.0, hi = 1.0}
      val ksEmpty = Spline.clampedKnotVector {interiorKnots = RealVector.fromList [], degree = 3, lo = ~1.0, hi = 2.0}

      val eval0 = Spline.bsplineBasis {knots = ks0, degree = 0, extrap = Spline.ExtrapZero}
      val eval1 = Spline.bsplineBasis {knots = ks1, degree = 1, extrap = Spline.ExtrapZero}
      val eval2 = Spline.bsplineBasis {knots = ks2, degree = 2, extrap = Spline.ExtrapZero}
      val eval3Zero = Spline.bsplineBasis {knots = ks3, degree = 3, extrap = Spline.ExtrapZero}
      val eval3Clamp = Spline.bsplineBasis {knots = ks3, degree = 3, extrap = Spline.ExtrapClamp}
      val eval3Lin = Spline.bsplineBasis {knots = ks3, degree = 3, extrap = Spline.ExtrapLinear}
      val eval3Per = Spline.bsplineBasis {knots = ks3, degree = 3, extrap = Spline.ExtrapPeriodic}

      val eval3Der = Spline.bsplineBasisAndDerivs {knots = ks3, degree = 3, maxDeriv = 4, extrap = Spline.ExtrapZero}
      val eval3LinDer = Spline.bsplineBasisAndDerivs {knots = ks3, degree = 3, maxDeriv = 2, extrap = Spline.ExtrapLinear}

      fun sumVec v = RealVector.foldl op+ 0.0 v
      fun nonNeg v = RealVector.all (fn x => x >= ~1.0e~15) v

      val sampleXs = [0.0, 0.05, 0.25, 0.4, 0.6, 0.85, 1.0]
      val fdPts = [0.1, 0.42, 0.78]
      val h = 1.0e~5
    in
      check ("clampedKnotVector lengths",
        RealVector.length ks0 = 4
        andalso RealVector.length ks1 = 6
        andalso RealVector.length ks2 = 8
        andalso RealVector.length ks3 = 10
        andalso RealVector.length ksEmpty = 8);

      List.app (fn x =>
        (check ("deg 0 partition of unity at " ^ Real.toString x,
           approx (1.0e~14, sumVec (eval0 x), 1.0) andalso nonNeg (eval0 x));
         check ("deg 1 partition of unity at " ^ Real.toString x,
           approx (1.0e~14, sumVec (eval1 x), 1.0) andalso nonNeg (eval1 x));
         check ("deg 2 partition of unity at " ^ Real.toString x,
           approx (1.0e~14, sumVec (eval2 x), 1.0) andalso nonNeg (eval2 x));
         check ("deg 3 partition of unity at " ^ Real.toString x,
           approx (1.0e~14, sumVec (eval3Zero x), 1.0) andalso nonNeg (eval3Zero x))))
        sampleXs;

      check ("clamped endpoint Kronecker delta at lo and hi",
        approx (1.0e~14, RealVector.sub (eval3Zero 0.0, 0), 1.0)
        andalso approx (1.0e~14, RealVector.sub (eval3Zero 1.0, 5), 1.0));

      (* Extrapolation modes outside [0.0, 1.0] *)
      check ("ExtrapZero outside domain returns zeros",
        vecApprox (0.0, eval3Zero ~0.2, RealVector.tabulate (6, fn _ => 0.0))
        andalso vecApprox (0.0, eval3Zero 1.3, RealVector.tabulate (6, fn _ => 0.0)));
      check ("ExtrapClamp outside domain matches endpoints",
        vecApprox (1.0e~14, eval3Clamp ~0.5, eval3Zero 0.0)
        andalso vecApprox (1.0e~14, eval3Clamp 2.5, eval3Zero 1.0));
      check ("ExtrapPeriodic wraps modulo span",
        vecApprox (1.0e~13, eval3Per ~0.7, eval3Zero 0.3)
        andalso vecApprox (1.0e~13, eval3Per 2.45, eval3Zero 0.45));
      check ("ExtrapLinear partition of unity & Taylor formula outside domain",
        approx (1.0e~13, sumVec (eval3Lin ~0.4), 1.0)
        andalso approx (1.0e~13, sumVec (eval3Lin 1.4), 1.0)
        andalso vecApprox (1.0e~13, Vector.sub (eval3LinDer ~0.4, 0), eval3Lin ~0.4)
        andalso vecApprox (1.0e~13, Vector.sub (eval3LinDer 1.4, 1),
          Vector.sub (eval3Der 1.0, 1))
        andalso vecApprox (0.0, Vector.sub (eval3LinDer ~0.4, 2),
          RealVector.tabulate (6, fn _ => 0.0)));

      (* Derivatives vs central finite differences and sum(deriv) = 0 *)
      List.app (fn x =>
        let
          val tbl = eval3Der x
          val tblP = eval3Der (x + h)
          val tblM = eval3Der (x - h)
          val d0 = Vector.sub (tbl, 0)
          val d1 = Vector.sub (tbl, 1)
          val d2 = Vector.sub (tbl, 2)
          val d3 = Vector.sub (tbl, 3)
          val d4 = Vector.sub (tbl, 4)
          val fd1 = RealVector.tabulate (6, fn j =>
            (RealVector.sub (Vector.sub (tblP, 0), j) - RealVector.sub (Vector.sub (tblM, 0), j)) / (2.0 * h))
          val fd2 = RealVector.tabulate (6, fn j =>
            (RealVector.sub (Vector.sub (tblP, 1), j) - RealVector.sub (Vector.sub (tblM, 1), j)) / (2.0 * h))
          val fd3 = RealVector.tabulate (6, fn j =>
            (RealVector.sub (Vector.sub (tblP, 2), j) - RealVector.sub (Vector.sub (tblM, 2), j)) / (2.0 * h))
        in
          check ("bsplineBasisAndDerivs matches bsplineBasis at " ^ Real.toString x,
            vecApprox (1.0e~14, d0, eval3Zero x));
          check ("sum of derivatives = 0 for k=1,2,3 at " ^ Real.toString x,
            approx (1.0e~12, sumVec d1, 0.0)
            andalso approx (1.0e~11, sumVec d2, 0.0)
            andalso approx (1.0e~10, sumVec d3, 0.0));
          check ("4th derivative of cubic B-spline is 0",
            vecApprox (0.0, d4, RealVector.tabulate (6, fn _ => 0.0)));
          check ("1st/2nd/3rd derivs match FD at " ^ Real.toString x,
            vecApprox (1.0e~7, d1, fd1)
            andalso vecApprox (1.0e~6, d2, fd2)
            andalso vecApprox (1.0e~5, d3, fd3))
        end) fdPts;

      (* Error handling *)
      Expect.raises ("clampedKnotVector negative degree raises MathError.Domain", isDomainError,
        fn () => Spline.clampedKnotVector {interiorKnots = interior, degree = ~1, lo = 0.0, hi = 1.0});
      Expect.raises ("clampedKnotVector lo >= hi raises MathError.Domain", isDomainError,
        fn () => Spline.clampedKnotVector {interiorKnots = interior, degree = 3, lo = 1.0, hi = 1.0});
      Expect.raises ("clampedKnotVector unsorted interior raises MathError.Domain", isDomainError,
        fn () => Spline.clampedKnotVector {interiorKnots = RealVector.fromList [0.7, 0.3], degree = 3, lo = 0.0, hi = 1.0});
      Expect.raises ("bsplineBasisAndDerivs maxDeriv < 0 raises MathError.Domain", isDomainError,
        fn () => Spline.bsplineBasisAndDerivs {knots = ks3, degree = 3, maxDeriv = ~1, extrap = Spline.ExtrapZero});
      Expect.raises ("bsplineBasis NaN x raises MathError.Domain", isDomainError,
        fn () => eval3Zero (0.0 / 0.0))
    end

  fun naturalCubicBasisTests () =
    let
      val knots2 = RealVector.fromList [1.0, 5.0]
      val ns2NoInt = Spline.naturalCubicBasis {knots = knots2, includeIntercept = false}
      val ns2WithInt = Spline.naturalCubicBasis {knots = knots2, includeIntercept = true}

      val knots5 = RealVector.fromList [0.0, 1.0, 2.5, 4.0, 6.0]
      val ns5NoInt = Spline.naturalCubicBasis {knots = knots5, includeIntercept = false}
      val ns5WithInt = Spline.naturalCubicBasis {knots = knots5, includeIntercept = true}

      val hOut = 1.0e~2
      fun secondDiffH (h : real, f : real -> RealVector.vector, x : real) : RealVector.vector =
        let
          val fp = f (x + h)
          val f0 = f x
          val fm = f (x - h)
        in
          RealVector.tabulate (RealVector.length f0, fn j =>
            (RealVector.sub (fp, j) - 2.0 * RealVector.sub (f0, j) + RealVector.sub (fm, j)) / (h * h))
        end

      val n5 = ns5NoInt 2.0
      val n5Int = ns5WithInt 2.0
      (* At x0 = 0.0 without intercept, all basis functions vanish *)
      val atLeft = ns5NoInt 0.0
      (* Outside [0, 6]: linear extrapolation => second derivative = 0 everywhere outside and at boundary knots *)
      val d2OutL = secondDiffH (hOut, ns5NoInt, ~2.0)
      val d2OutR = secondDiffH (hOut, ns5NoInt, 8.5)
      val d2BndL = secondDiffH (1.0e~5, ns5NoInt, 0.0)
      val d2BndR = secondDiffH (1.0e~5, ns5NoInt, 6.0)
      (* Interior continuity of value and first/second derivatives at knot x = 2.5 *)
      val eps = 1.0e~5
      val vL = ns5NoInt (2.5 - eps)
      val vR = ns5NoInt (2.5 + eps)
      val d1L = RealVector.tabulate (4, fn j =>
        (RealVector.sub (ns5NoInt 2.5, j) - RealVector.sub (ns5NoInt (2.5 - eps), j)) / eps)
      val d1R = RealVector.tabulate (4, fn j =>
        (RealVector.sub (ns5NoInt (2.5 + eps), j) - RealVector.sub (ns5NoInt 2.5, j)) / eps)
      (* When includeIntercept = true, constant 1 lies in span: at x = 0.0, B_0(0)=1 and C^T*1=0,
         and sum_j |N_j(x)| > 0. Check that linear combination matching [1, 1, ..., 1] exists at knots *)
      val vAt0Int = ns5WithInt 0.0
      val vAt6Int = ns5WithInt 6.0
      val n20 = ns2NoInt 1.0
      val n23 = ns2NoInt 3.0
      val n25 = ns2NoInt 5.0
      val n27 = ns2NoInt 7.0
    in
      check ("naturalCubicBasis dimensions (K=2 and K=5)",
        RealVector.length (ns2NoInt 3.0) = 1
        andalso RealVector.length (ns2WithInt 3.0) = 2
        andalso RealVector.length n5 = 4
        andalso RealVector.length n5Int = 5);
      check ("naturalCubicBasis K=2 is pure linear through x=1",
        approx (1.0e~13, RealVector.sub (n20, 0), 0.0)
        andalso approx (1.0e~12, RealVector.sub (n25, 0), 2.0 * RealVector.sub (n23, 0))
        andalso approx (1.0e~12, RealVector.sub (n27, 0), 3.0 * RealVector.sub (n23, 0)));
      check ("naturalCubicBasis without intercept vanishes at left boundary knot",
        vecApprox (1.0e~14, atLeft, RealVector.tabulate (4, fn _ => 0.0)));
      check ("naturalCubicBasis with intercept non-zero at both endpoints",
        RealVector.foldl (fn (x, a) => a + x * x) 0.0 vAt0Int > 0.5
        andalso RealVector.foldl (fn (x, a) => a + x * x) 0.0 vAt6Int > 0.5);
      check ("naturalCubicBasis linear extrapolation => zero 2nd deriv outside [k0, kLast]",
        vecApprox (1.0e~6, d2OutL, RealVector.tabulate (4, fn _ => 0.0))
        andalso vecApprox (1.0e~6, d2OutR, RealVector.tabulate (4, fn _ => 0.0)));
      check ("naturalCubicBasis zero 2nd deriv at boundary knots",
        vecApprox (1.0e~5, d2BndL, RealVector.tabulate (4, fn _ => 0.0))
        andalso vecApprox (1.0e~5, d2BndR, RealVector.tabulate (4, fn _ => 0.0)));
      check ("naturalCubicBasis C^1 continuous at interior knot 2.5",
        vecApprox (1.0e~4, vL, vR) andalso vecApprox (1.0e~4, d1L, d1R));
      Expect.raises ("naturalCubicBasis < 2 knots raises MathError.Domain", isDomainError,
        fn () => Spline.naturalCubicBasis {knots = RealVector.fromList [1.0], includeIntercept = false});
      Expect.raises ("naturalCubicBasis non-increasing knots raises MathError.Domain", isDomainError,
        fn () => Spline.naturalCubicBasis {knots = RealVector.fromList [0.0, 2.0, 2.0], includeIntercept = false});
      Expect.raises ("naturalCubicBasis NaN x raises MathError.Domain", isDomainError,
        fn () => ns5NoInt (0.0 / 0.0))
    end

  fun splineAuditRegressions () =
    let
      (* 1. PCHIP with tiny 1e-200 values: sameSign must not underflow dPrev * dCur to 0 *)
      val xsTiny = RealVector.fromList [0.0, 1.0, 2.0, 3.0]
      val ysTiny = RealVector.fromList [0.0, 1.0e~200, 2.0e~200, 3.0e~200]
      val sTinyPchip = Spline.fit Spline.MonotonePchip (xsTiny, ysTiny)
      val d1Tiny = Spline.deriv (sTinyPchip, 1.0)
      val d0Tiny = Spline.deriv (sTinyPchip, 0.0)

      (* 2. naturalCubicBasis at extreme knot scales (1e-90 and 1e90): no Householder overflow/underflow *)
      val nsMicro = Spline.naturalCubicBasis {
        knots = RealVector.fromList [0.0, 0.5e~90, 1.0e~90],
        includeIntercept = false
      }
      val nsMacro = Spline.naturalCubicBasis {
        knots = RealVector.fromList [0.0, 0.5e90, 1.0e90],
        includeIntercept = false
      }
      val vMicro = nsMicro 0.25e~90
      val vMicroAt0 = nsMicro 0.0
      val vMacro = nsMacro 0.25e90
      val vMacroAt0 = nsMacro 0.0
      val vRef = Spline.naturalCubicBasis {
        knots = RealVector.fromList [0.0, 0.5, 1.0],
        includeIntercept = false
      } 0.25
    in
      check ("PCHIP tiny 1e-200 linear data keeps exact slope 1e-200",
        Real.abs (d1Tiny - 1.0e~200) <= 1.0e~212
        andalso Real.abs (d0Tiny - 1.0e~200) <= 1.0e~212);
      check ("naturalCubicBasis micro scale 1e-90 matches unit scale",
        RealVector.all Real.isFinite vMicro
        andalso vecApprox (1.0e~12, vMicroAt0, RealVector.fromList [0.0, 0.0])
        andalso vecApprox (1.0e~11, vMicro, vRef));
      check ("naturalCubicBasis macro scale 1e90 matches unit scale",
        RealVector.all Real.isFinite vMacro
        andalso vecApprox (1.0e~12, vMacroAt0, RealVector.fromList [0.0, 0.0])
        andalso vecApprox (1.0e~11, vMacro, vRef));
      Expect.raises ("Spline.fit secant overflow raises MathError.Domain", isDomainError,
        fn () => Spline.fit Spline.MonotonePchip
          (RealVector.fromList [0.0, 1.0e~300], RealVector.fromList [0.0, 1.0e100]))
    end

  val tests =
    Test.describe "math/float/spline"
      [Test.it "spline-cubic-exactness" splineCubicExactness,
       Test.it "spline-pchip-akima" splinePchipAndAkima,
       Test.it "bspline-basis-and-derivs" bsplineBasisAndDerivsTests,
       Test.it "natural-cubic-basis" naturalCubicBasisTests,
       Test.it "spline-audit-regressions" splineAuditRegressions]
end

structure MathLinAlgSplineTestsMain =
  Main (struct val name = "math/float/spline" val tests = MathLinAlgSplineTests.tests end)
val () = MathLinAlgSplineTestsMain.main ()
