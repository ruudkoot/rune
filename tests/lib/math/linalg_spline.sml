(* libraries: test/unit unicode *)
(* Unit tests for LinAlg (LU, Cholesky, Householder QR, 2x2 SVD, symmetric 3x3
   Jacobi eigensolver) and Spline (NaturalCubic, ClampedCubic, NotAKnotCubic,
   MonotonePchip, Akima). *)
structure MathLinAlgSplineTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, u : real vector, v : real vector) =
    Vector.length u = Vector.length v
    andalso List.all (fn i => approx (eps, Vector.sub (u, i), Vector.sub (v, i)))
                     (List.tabulate (Vector.length u, fn i => i))

  fun matApprox (eps, a : LinAlg.mat, b : LinAlg.mat) =
    LinAlg.rows a = LinAlg.rows b andalso LinAlg.cols a = LinAlg.cols b
    andalso List.all (fn i =>
      List.all (fn j => approx (eps, LinAlg.sub (a, i, j), LinAlg.sub (b, i, j)))
               (List.tabulate (LinAlg.cols a, fn j => j)))
      (List.tabulate (LinAlg.rows a, fn i => i))

  fun linalgLuAndCholesky () =
    let
      (* Zero diagonal requires partial pivoting *)
      val aPivot = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [0.0, 2.0, 1.0],
        Vector.fromList [1.0, ~2.0, ~3.0],
        Vector.fromList [~1.0, 1.0, 2.0]
      ])
      val bPivot = Vector.fromList [~8.0, 0.0, 3.0]
      val xPivot = LinAlg.solveLu (aPivot, bPivot)

      (* 5x5 Hilbert matrix *)
      val hilb = LinAlg.tabulate (5, 5, fn (i, j) => 1.0 / Real.fromInt (i + j + 1))
      val xTrue = Vector.fromList [1.0, ~2.0, 3.0, ~4.0, 5.0]
      val bHilb = LinAlg.matVec (hilb, xTrue)
      val xHilb = LinAlg.solveLu (hilb, bHilb)

      (* SPD matrix A = L * L^T *)
      val spd = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [4.0, 12.0, ~16.0],
        Vector.fromList [12.0, 37.0, ~43.0],
        Vector.fromList [~16.0, ~43.0, 98.0]
      ])
      val bSpd = LinAlg.matVec (spd, Vector.fromList [2.0, ~1.0, 0.5])
      val xSpd = LinAlg.solveCholesky (spd, bSpd)

      val singular = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, 2.0],
        Vector.fromList [2.0, 4.0]
      ])
      val nonSpd = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, 2.0],
        Vector.fromList [2.0, 1.0]
      ])
    in
      check ("LU pivot residual", vecApprox (1.0e~12, LinAlg.matVec (aPivot, xPivot), bPivot));
      check ("LU Hilbert 5x5", vecApprox (1.0e~9, xHilb, xTrue));
      check ("Cholesky SPD exact", vecApprox (1.0e~12, xSpd, Vector.fromList [2.0, ~1.0, 0.5]));
      check ("transpose involution", matApprox (0.0, LinAlg.transpose (LinAlg.transpose aPivot), aPivot));
      check ("matMul identity", matApprox (1.0e~14, LinAlg.matMul (aPivot, LinAlg.identity 3), aPivot));
      Expect.raises ("LU singular raises", fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.solveLu (singular, Vector.fromList [1.0, 2.0]));
      Expect.raises ("Cholesky non-SPD raises", fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.solveCholesky (nonSpd, Vector.fromList [1.0, 2.0]));
      Expect.raises ("fromRows ragged raises", fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.fromRows (Vector.fromList [Vector.fromList [1.0], Vector.fromList [1.0, 2.0]]))
    end

  fun linalgQrSvdEigen () =
    let
      (* Overdetermined least squares *)
      val xMat = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, 1.0],
        Vector.fromList [1.0, 2.0],
        Vector.fromList [1.0, 3.0],
        Vector.fromList [1.0, 4.0],
        Vector.fromList [1.0, 5.0]
      ])
      val yVec = Vector.fromList [2.1, 3.9, 6.2, 7.8, 10.1]
      val qr = LinAlg.leastSquaresQr (xMat, yVec)
      val atR = LinAlg.matVec (LinAlg.transpose xMat, #residuals qr)
      val rtr = LinAlg.matMul (LinAlg.transpose (#rMatrix qr), #rMatrix qr)
      val ata = LinAlg.matMul (LinAlg.transpose xMat, xMat)

      (* 2x2 SVD tests *)
      fun checkSvd (label, a, b, c, d) =
        let
          val {u = (u00, u01, u10, u11), s1, s2, vt = (v00, v01, v10, v11)} =
            LinAlg.svd2x2 (a, b, c, d)
          val uMat = LinAlg.fromRows (Vector.fromList [
            Vector.fromList [u00, u01], Vector.fromList [u10, u11]])
          val sMat = LinAlg.fromRows (Vector.fromList [
            Vector.fromList [s1, 0.0], Vector.fromList [0.0, s2]])
          val vtMat = LinAlg.fromRows (Vector.fromList [
            Vector.fromList [v00, v01], Vector.fromList [v10, v11]])
          val orig = LinAlg.fromRows (Vector.fromList [
            Vector.fromList [a, b], Vector.fromList [c, d]])
          val recM = LinAlg.matMul (LinAlg.matMul (uMat, sMat), vtMat)
          val scale = Real.max (1.0, Real.abs a + Real.abs b + Real.abs c + Real.abs d)
        in
          check (label ^ " s1 >= s2 >= 0", s1 >= s2 andalso s2 >= 0.0);
          check (label ^ " U^T U = I", matApprox (1.0e~13, LinAlg.matMul (LinAlg.transpose uMat, uMat), LinAlg.identity 2));
          check (label ^ " Vt Vt^T = I", matApprox (1.0e~13, LinAlg.matMul (vtMat, LinAlg.transpose vtMat), LinAlg.identity 2));
          check (label ^ " U S Vt = M", matApprox (1.0e~13 * scale, recM, orig))
        end

      (* Symmetric 3x3 eigensolver *)
      val sym = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [6.0, ~2.0, 2.0],
        Vector.fromList [~2.0, 3.0, ~1.0],
        Vector.fromList [2.0, ~1.0, 3.0]
      ])
      val eig = LinAlg.symEigen3x3 sym
      val evs = #values eig
      val vecs = #vectors eig
      val diagMat = LinAlg.tabulate (3, 3, fn (i, j) => if i = j then Vector.sub (evs, i) else 0.0)
    in
      check ("QR A^T r = 0", vecApprox (1.0e~12, atR, Vector.fromList [0.0, 0.0]));
      check ("QR R^T R = A^T A", matApprox (1.0e~12, rtr, ata));
      check ("QR rss > 0", #rss qr > 0.0 andalso #rss qr < 0.2);
      checkSvd ("svd general", 3.0, 1.0, ~2.0, 4.0);
      checkSvd ("svd reflection", 2.0, 0.0, 0.0, ~5.0);
      checkSvd ("svd singular", 1.0, 2.0, 2.0, 4.0);
      checkSvd ("svd huge", 1.0e100, ~2.0e100, 3.0e100, 4.0e100);
      check ("symEigen3x3 sorted",
        Vector.sub (evs, 0) <= Vector.sub (evs, 1) andalso Vector.sub (evs, 1) <= Vector.sub (evs, 2));
      check ("symEigen3x3 exact eigenvalues [2, 2, 8]",
        vecApprox (1.0e~12, evs, Vector.fromList [2.0, 2.0, 8.0]));
      check ("symEigen3x3 V^T V = I",
        matApprox (1.0e~13, LinAlg.matMul (LinAlg.transpose vecs, vecs), LinAlg.identity 3));
      check ("symEigen3x3 A V = V D",
        matApprox (1.0e~12, LinAlg.matMul (sym, vecs), LinAlg.matMul (vecs, diagMat)))
    end

  fun splineCubicExactness () =
    let
      (* Cubic polynomial p(x) = 2 - 3x + 0.5x^2 - 0.25x^3 *)
      fun poly x = 2.0 - 3.0 * x + 0.5 * x * x - 0.25 * x * x * x
      fun polyD1 x = ~3.0 + x - 0.75 * x * x
      fun polyD2 x = 1.0 - 1.5 * x
      val xs = Vector.fromList [~2.0, ~0.5, 0.2, 1.5, 3.0, 4.2]
      val ys = Vector.map poly xs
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
      val xs = Vector.fromList [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
      val ys = Vector.fromList [0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0]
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
      Expect.raises ("Spline non-increasing xs raises", fn Spline.SplineError _ => true | _ => false,
        fn () => Spline.fit Spline.NaturalCubic (Vector.fromList [0.0, 2.0, 1.0], Vector.fromList [0.0, 1.0, 2.0]));
      Expect.raises ("Spline sample < 1 raises", fn Spline.SplineError _ => true | _ => false,
        fn () => Spline.sample (sPchip, 0))
    end

  val tests =
    Test.describe "math/linalg_spline"
      [Test.it "linalg-lu-cholesky" linalgLuAndCholesky,
       Test.it "linalg-qr-svd-eigen" linalgQrSvdEigen,
       Test.it "spline-cubic-exactness" splineCubicExactness,
       Test.it "spline-pchip-akima" splinePchipAndAkima]
end

structure MathLinAlgSplineTestsMain =
  Main (struct val name = "math/linalg_spline" val tests = MathLinAlgSplineTests.tests end)
val () = MathLinAlgSplineTestsMain.main ()
