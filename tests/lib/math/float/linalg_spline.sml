(* libraries: test/unit unicode tensor *)
(* Unit tests for LinAlg (LU, Cholesky, Householder QR, 2x2 SVD, general
   symmetric Jacobi eigensolver, PSD lower factor, Thomas tridiagonal solver)
   and Spline (NaturalCubic, ClampedCubic, NotAKnotCubic, MonotonePchip, Akima). *)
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
      val eig = LinAlg.symEigen sym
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
      check ("symEigen 3x3 sorted",
        Vector.sub (evs, 0) <= Vector.sub (evs, 1) andalso Vector.sub (evs, 1) <= Vector.sub (evs, 2));
      check ("symEigen 3x3 exact eigenvalues [2, 2, 8]",
        vecApprox (1.0e~12, evs, Vector.fromList [2.0, 2.0, 8.0]));
      check ("symEigen 3x3 V^T V = I",
        matApprox (1.0e~13, LinAlg.matMul (LinAlg.transpose vecs, vecs), LinAlg.identity 3));
      check ("symEigen 3x3 A V = V D",
        matApprox (1.0e~12, LinAlg.matMul (sym, vecs), LinAlg.matMul (vecs, diagMat)))
    end

  fun linalgNewFactorsAndSolvers () =
    let
      (* 1. General n x n symEigen: 0x0, 1x1, 5x5 dense symmetric, negative & repeated eigenvalues *)
      val eig0 = LinAlg.symEigen (LinAlg.identity 0)
      val eig1 = LinAlg.symEigen (LinAlg.fromRows (Vector.fromList [Vector.fromList [~4.25]]))
      val sym5 = LinAlg.tabulate (5, 5, fn (i, j) =>
        let val d = Int.abs (i - j)
        in if d = 0 then Real.fromInt (i + 1) - 2.5
           else 1.0 / Real.fromInt (d + 1)
        end)
      val eig5 = LinAlg.symEigen sym5
      val vals5 = #values eig5
      val vecs5 = #vectors eig5
      val diag5 = LinAlg.tabulate (5, 5, fn (i, j) => if i = j then Vector.sub (vals5, i) else 0.0)
      val sorted5 =
        List.all (fn i => Vector.sub (vals5, i) <= Vector.sub (vals5, i + 1) + 1.0e~15) [0, 1, 2, 3]
      val trace5 =
        Vector.foldl (op +) 0.0 vals5
      val expectedTrace5 =
        List.foldl (fn (i, acc) => acc + LinAlg.sub (sym5, i, i)) 0.0 [0, 1, 2, 3, 4]

      (* 2. choleskyFactor: SPD lower-triangular L * L^T = A *)
      val spd = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [4.0, 12.0, ~16.0],
        Vector.fromList [12.0, 37.0, ~43.0],
        Vector.fromList [~16.0, ~43.0, 98.0]
      ])
      val lChol = LinAlg.choleskyFactor spd
      val lUpperZero =
        List.all (fn i =>
          List.all (fn j => j <= i orelse approx (0.0, LinAlg.sub (lChol, i, j), 0.0)) [0, 1, 2])
          [0, 1, 2]
      val nonSpd = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, 2.0],
        Vector.fromList [2.0, 1.0]
      ])

      (* 3. qrFactor: rectangular 5x3, square 4x4, and rank-deficient 4x3 *)
      val rect = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, ~1.0, 4.0],
        Vector.fromList [1.0, 4.0, ~2.0],
        Vector.fromList [1.0, 4.0, 2.0],
        Vector.fromList [1.0, ~1.0, 0.0],
        Vector.fromList [2.0, 1.0, ~1.0]
      ])
      val {q = qRect, r = rRect} = LinAlg.qrFactor rect
      val rUpperOk =
        List.all (fn i =>
          List.all (fn j => j >= i orelse approx (0.0, LinAlg.sub (rRect, i, j), 0.0)) [0, 1, 2])
          [0, 1, 2]
      val rankDef = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, 2.0, 3.0],
        Vector.fromList [2.0, 4.0, 5.0],
        Vector.fromList [3.0, 6.0, 7.0],
        Vector.fromList [4.0, 8.0, 9.0]
      ])
      val {q = qDef, r = rDef} = LinAlg.qrFactor rankDef

      (* 4. psdLowerFactor: SPD, rank-deficient PSD correlation matrix, and indefinite clamping *)
      val lPsdSpd = LinAlg.psdLowerFactor spd
      val psdCorr = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, 1.0, 0.5],
        Vector.fromList [1.0, 1.0, 0.5],
        Vector.fromList [0.5, 0.5, 1.0]
      ])
      val lPsdCorr = LinAlg.psdLowerFactor psdCorr
      val lPsdCorrLower =
        List.all (fn i =>
          List.all (fn j => j <= i orelse approx (0.0, LinAlg.sub (lPsdCorr, i, j), 0.0)) [0, 1, 2])
          [0, 1, 2]
      val lPsd1 = LinAlg.psdLowerFactor (LinAlg.fromRows (Vector.fromList [Vector.fromList [9.0]]))
      val lPsdClamp = LinAlg.psdLowerFactor nonSpd
      val clampProd = LinAlg.matMul (lPsdClamp, LinAlg.transpose lPsdClamp)
      val clampEigs = #values (LinAlg.symEigen clampProd)

      (* 5. solveTridiagonal: 0, 1, 2, 10, and singular *)
      val tri0 = LinAlg.solveTridiagonal {
        lower = Vector.fromList [], diag = Vector.fromList [],
        upper = Vector.fromList [], rhs = Vector.fromList []
      }
      val tri1 = LinAlg.solveTridiagonal {
        lower = Vector.fromList [], diag = Vector.fromList [4.0],
        upper = Vector.fromList [], rhs = Vector.fromList [10.0]
      }
      val nTri = 10
      val loTri = Vector.tabulate (nTri - 1, fn i => ~1.0 - 0.1 * Real.fromInt i)
      val dgTri = Vector.tabulate (nTri, fn i => 4.0 + 0.2 * Real.fromInt i)
      val upTri = Vector.tabulate (nTri - 1, fn i => ~0.5 - 0.05 * Real.fromInt i)
      val xTriTrue = Vector.tabulate (nTri, fn i => Real.fromInt (i + 1) - 5.5)
      val rhsTri = Vector.tabulate (nTri, fn i =>
        (if i > 0 then Vector.sub (loTri, i - 1) * Vector.sub (xTriTrue, i - 1) else 0.0)
        + Vector.sub (dgTri, i) * Vector.sub (xTriTrue, i)
        + (if i < nTri - 1 then Vector.sub (upTri, i) * Vector.sub (xTriTrue, i + 1) else 0.0))
      val xTriSol = LinAlg.solveTridiagonal {
        lower = loTri, diag = dgTri, upper = upTri, rhs = rhsTri
      }
    in
      check ("symEigen 0x0", Vector.length (#values eig0) = 0 andalso LinAlg.rows (#vectors eig0) = 0);
      check ("symEigen 1x1",
        vecApprox (1.0e~15, #values eig1, Vector.fromList [~4.25])
        andalso matApprox (1.0e~15, #vectors eig1, LinAlg.identity 1));
      check ("symEigen 5x5 sorted ascending", sorted5);
      check ("symEigen 5x5 trace preserved", approx (1.0e~12, trace5, expectedTrace5));
      check ("symEigen 5x5 V^T V = I",
        matApprox (1.0e~12, LinAlg.matMul (LinAlg.transpose vecs5, vecs5), LinAlg.identity 5));
      check ("symEigen 5x5 A V = V D",
        matApprox (1.0e~12, LinAlg.matMul (sym5, vecs5), LinAlg.matMul (vecs5, diag5)));
      Expect.raises ("symEigen non-square raises", fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.symEigen rect);
      check ("choleskyFactor lower triangular", lUpperZero);
      check ("choleskyFactor L L^T = A",
        matApprox (1.0e~12, LinAlg.matMul (lChol, LinAlg.transpose lChol), spd));
      Expect.raises ("choleskyFactor non-SPD raises", fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.choleskyFactor nonSpd);
      check ("qrFactor rectangular R upper triangular", rUpperOk);
      check ("qrFactor rectangular Q^T Q = I",
        matApprox (1.0e~12, LinAlg.matMul (LinAlg.transpose qRect, qRect), LinAlg.identity 3));
      check ("qrFactor rectangular Q R = A",
        matApprox (1.0e~12, LinAlg.matMul (qRect, rRect), rect));
      check ("qrFactor rank-deficient Q^T Q = I",
        matApprox (1.0e~12, LinAlg.matMul (LinAlg.transpose qDef, qDef), LinAlg.identity 3));
      check ("qrFactor rank-deficient Q R = A",
        matApprox (1.0e~12, LinAlg.matMul (qDef, rDef), rankDef));
      Expect.raises ("qrFactor m < n raises", fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.qrFactor (LinAlg.transpose rect));
      check ("psdLowerFactor SPD L L^T = A",
        matApprox (1.0e~12, LinAlg.matMul (lPsdSpd, LinAlg.transpose lPsdSpd), spd));
      check ("psdLowerFactor rank-deficient lower triangular", lPsdCorrLower);
      check ("psdLowerFactor rank-deficient L L^T = A",
        matApprox (1.0e~12, LinAlg.matMul (lPsdCorr, LinAlg.transpose lPsdCorr), psdCorr));
      check ("psdLowerFactor 1x1 sqrt", approx (1.0e~14, LinAlg.sub (lPsd1, 0, 0), 3.0));
      check ("psdLowerFactor clamps negative eigenvalues >= 0",
        Vector.all (fn ev => ev >= ~1.0e~12) clampEigs);
      check ("solveTridiagonal empty", Vector.length tri0 = 0);
      check ("solveTridiagonal 1x1", vecApprox (1.0e~14, tri1, Vector.fromList [2.5]));
      check ("solveTridiagonal 10x10 exact", vecApprox (1.0e~12, xTriSol, xTriTrue));
      Expect.raises ("solveTridiagonal singular raises", fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.solveTridiagonal {
          lower = Vector.fromList [1.0], diag = Vector.fromList [0.0, 2.0],
          upper = Vector.fromList [1.0], rhs = Vector.fromList [1.0, 1.0]
        });
      Expect.raises ("solveTridiagonal length mismatch raises", fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.solveTridiagonal {
          lower = Vector.fromList [1.0, 2.0], diag = Vector.fromList [2.0, 2.0],
          upper = Vector.fromList [1.0], rhs = Vector.fromList [1.0, 1.0]
        })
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

  fun linalgTensorInteropAndContracts () =
    let
      val m = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.5, ~2.5, 3.0],
        Vector.fromList [4.0, 5.5, ~6.5]
      ])
      val t = LinAlg.toTensor m
      val rv = Tensor.toRealVector t
      val mBack = LinAlg.fromTensor t

      (* Strided non-contiguous rank-2 tensor via transpose/slice *)
      val tTrans = Tensor.transpose2d t
      val mTrans = LinAlg.fromTensor tTrans
      val mEmpty = LinAlg.identity 0
      val tEmpty = LinAlg.toTensor mEmpty
      val mEmptyBack = LinAlg.fromTensor tEmpty

      val scalarT = Tensor.scalar TensorDtype.f64 42.0
      val vecT = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0])
      val cubeT = Tensor.zeros TensorDtype.f64 [2, 2, 2]

      (* Explicit 0x0 LU solve success and 1e-15*normA singularity check *)
      val xEmpty = LinAlg.solveLu (LinAlg.identity 0, Vector.fromList [])
      val nearSing = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [1.0, 2.0],
        Vector.fromList [2.0, 4.0 + 1.0e~16]
      ])

      (* Asymmetric matrices where lower/upper triangle alone would look SPD/symmetric *)
      val asymChol = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [4.0, 1.0],
        Vector.fromList [0.0, 4.0]
      ])
      val asymEig = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [2.0, 1.0e~7],
        Vector.fromList [0.0, 3.0]
      ])
      val nanMat = LinAlg.fromRows (Vector.fromList [
        Vector.fromList [0.0 / 0.0, 0.0],
        Vector.fromList [0.0, 1.0]
      ])
    in
      check ("toTensor rank is 2", Tensor.rank t = 2);
      check ("toTensor shape is [2, 3]", Tensor.shape t = [2, 3]);
      check ("toTensor dtypeId is F64", Tensor.dtypeId t = TensorDtype.F64);
      check ("toTensor unboxed RealVector length", RealVector.length rv = 6);
      check ("toTensor unboxed RealVector values",
        approx (0.0, RealVector.sub (rv, 0), 1.5)
        andalso approx (0.0, RealVector.sub (rv, 5), ~6.5));
      check ("fromTensor round-trip", matApprox (0.0, mBack, m));
      check ("fromTensor strided transpose round-trip",
        matApprox (0.0, mTrans, LinAlg.transpose m));
      check ("fromTensor 0x0 round-trip",
        LinAlg.rows mEmptyBack = 0 andalso LinAlg.cols mEmptyBack = 0);
      Expect.raises ("fromTensor 0-D raises DimensionMismatch",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.fromTensor scalarT);
      Expect.raises ("fromTensor 1-D raises DimensionMismatch",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.fromTensor vecT);
      Expect.raises ("fromTensor 3-D raises DimensionMismatch",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.fromTensor cubeT);
      Expect.raises ("sub negative row raises Subscript",
        fn Subscript => true | _ => false,
        fn () => LinAlg.sub (m, ~1, 0));
      Expect.raises ("sub negative col raises Subscript",
        fn Subscript => true | _ => false,
        fn () => LinAlg.sub (m, 0, ~1));
      Expect.raises ("sub out-of-bounds raises Subscript",
        fn Subscript => true | _ => false,
        fn () => LinAlg.sub (m, 2, 0));
      check ("solveLu 0x0 succeeds", Vector.length xEmpty = 0);
      Expect.raises ("solveLu near-singular 1e-15*normA raises SingularMatrix",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.solveLu (nearSing, Vector.fromList [1.0, 2.0]));
      Expect.raises ("solveLu NaN raises SingularMatrix",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.solveLu (nanMat, Vector.fromList [1.0, 1.0]));
      Expect.raises ("choleskyFactor asymmetric raises SingularMatrix",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.choleskyFactor asymChol);
      Expect.raises ("solveCholesky asymmetric raises SingularMatrix",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.solveCholesky (asymChol, Vector.fromList [1.0, 1.0]));
      Expect.raises ("symEigen asymmetric raises SingularMatrix",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.symEigen asymEig);
      Expect.raises ("psdLowerFactor asymmetric raises SingularMatrix",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.psdLowerFactor asymEig)
    end

  fun linalgDetAndSvd3x3 () =
    let
      fun mat3 (r0, r1, r2) =
        LinAlg.fromRows (Vector.fromList [
          Vector.fromList r0, Vector.fromList r1, Vector.fromList r2
        ])

      fun checkSvd3 (label : string, a : LinAlg.mat) =
        let
          val {u, s = (s1, s2, s3), vt} = LinAlg.svd3x3 a
          val sMat = LinAlg.fromRows (Vector.fromList [
            Vector.fromList [s1, 0.0, 0.0],
            Vector.fromList [0.0, s2, 0.0],
            Vector.fromList [0.0, 0.0, s3]
          ])
          val recon = LinAlg.matMul (LinAlg.matMul (u, sMat), vt)
          fun maxAbsEntry (m : LinAlg.mat) =
            List.foldl (fn (i, mx) =>
              List.foldl (fn (j, mxx) => Real.max (mxx, Real.abs (LinAlg.sub (m, i, j)))) mx [0, 1, 2])
              0.0 [0, 1, 2]
          val scale = Real.max (1.0, maxAbsEntry a)
        in
          check (label ^ " s1 >= s2 >= s3 >= 0",
            s1 >= s2 andalso s2 >= s3 andalso s3 >= 0.0);
          check (label ^ " U^T U = I",
            matApprox (1.0e~12, LinAlg.matMul (LinAlg.transpose u, u), LinAlg.identity 3));
          check (label ^ " V^T V = I",
            matApprox (1.0e~12, LinAlg.matMul (vt, LinAlg.transpose vt), LinAlg.identity 3));
          check (label ^ " U S Vt = A",
            matApprox (1.0e~12 * scale, recon, a))
        end

      val aGen = mat3 ([3.0, 1.0, ~2.0], [~1.0, 4.0, 2.5], [2.0, ~3.0, 5.0])
      val aDiag = mat3 ([0.5, 0.0, 0.0], [0.0, ~4.0, 0.0], [0.0, 0.0, 2.0])
      val aZero = mat3 ([0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0])
      val aRank2 = mat3 ([1.0, 2.0, 3.0], [0.0, 1.0, ~1.0], [1.0, 4.0, 1.0])
      val aRank1 = mat3 ([2.0, ~4.0, 6.0], [~1.0, 2.0, ~3.0], [3.0, ~6.0, 9.0])
      val aHuge = mat3 ([1.0e100, ~2.0e100, 0.5e100], [3.0e100, 1.0e100, ~1.0e100], [0.0, 4.0e100, 2.0e100])
      val aTiny = mat3 ([1.0e~100, ~2.0e~100, 0.5e~100], [3.0e~100, 1.0e~100, ~1.0e~100], [0.0, 4.0e~100, 2.0e~100])

      (* Orthogonal matrix for repeated singular values test *)
      val qMat = #q (LinAlg.qrFactor (mat3 ([1.0, 2.0, ~1.0], [~1.0, 1.0, 3.0], [2.0, 0.0, 1.0])))
      val aMult = LinAlg.matMul (qMat,
        LinAlg.matMul (mat3 ([5.0, 0.0, 0.0], [0.0, 5.0, 0.0], [0.0, 0.0, 1.0]), LinAlg.transpose qMat))

      val svdDiag = LinAlg.svd3x3 aDiag
      val svdRank2 = LinAlg.svd3x3 aRank2
      val svdRank1 = LinAlg.svd3x3 aRank1
      val svdMult = LinAlg.svd3x3 aMult
      val svdTiny = LinAlg.svd3x3 aTiny

      (* det3x3 tests *)
      val dId = LinAlg.det3x3 ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))
      val dPerm = LinAlg.det3x3 ((0.0, 1.0, 0.0), (1.0, 0.0, 0.0), (0.0, 0.0, 1.0))
      val dGen = LinAlg.det3x3 ((6.0, 1.0, 1.0), (4.0, ~2.0, 5.0), (2.0, 8.0, 7.0))
      val dRank2 = LinAlg.det3x3 ((1.0, 2.0, 3.0), (0.0, 1.0, ~1.0), (1.0, 4.0, 1.0))
      val dDiag = LinAlg.det3x3 ((0.5, 0.0, 0.0), (0.0, ~4.0, 0.0), (0.0, 0.0, 2.0))
    in
      check ("det3x3 identity = 1", approx (1.0e~14, dId, 1.0));
      check ("det3x3 swap = -1", approx (1.0e~14, dPerm, ~1.0));
      check ("det3x3 general = -306", approx (1.0e~11, dGen, ~306.0));
      check ("det3x3 rank2 = 0", approx (1.0e~14, dRank2, 0.0));
      check ("det3x3 diag = -4", approx (1.0e~14, dDiag, ~4.0));

      checkSvd3 ("svd3x3 general", aGen);
      checkSvd3 ("svd3x3 diag", aDiag);
      checkSvd3 ("svd3x3 zero", aZero);
      checkSvd3 ("svd3x3 rank2", aRank2);
      checkSvd3 ("svd3x3 rank1", aRank1);
      checkSvd3 ("svd3x3 repeated", aMult);
      checkSvd3 ("svd3x3 huge", aHuge);
      checkSvd3 ("svd3x3 tiny", aTiny);

      check ("svd3x3 diag values [4, 2, 0.5]",
        approx (1.0e~13, #1 (#s svdDiag), 4.0)
        andalso approx (1.0e~13, #2 (#s svdDiag), 2.0)
        andalso approx (1.0e~13, #3 (#s svdDiag), 0.5));
      check ("svd3x3 rank2 has zero s3",
        #1 (#s svdRank2) > 1.0 andalso #2 (#s svdRank2) > 0.1 andalso #3 (#s svdRank2) < 1.0e~12);
      check ("svd3x3 rank1 has zero s2, s3",
        approx (1.0e~12, #1 (#s svdRank1), Math.sqrt (14.0 * 14.0))
        andalso #2 (#s svdRank1) < 1.0e~12 andalso #3 (#s svdRank1) < 1.0e~12);
      check ("svd3x3 repeated [5, 5, 1]",
        approx (1.0e~12, #1 (#s svdMult), 5.0)
        andalso approx (1.0e~12, #2 (#s svdMult), 5.0)
        andalso approx (1.0e~12, #3 (#s svdMult), 1.0));
      check ("svd3x3 tiny positive s1", #1 (#s svdTiny) > 1.0e~100);

      Expect.raises ("svd3x3 2x3 raises DimensionMismatch",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.svd3x3 (LinAlg.tabulate (2, 3, fn _ => 1.0)));
      Expect.raises ("svd3x3 4x4 raises DimensionMismatch",
        fn LinAlg.DimensionMismatch _ => true | _ => false,
        fn () => LinAlg.svd3x3 (LinAlg.identity 4));
      Expect.raises ("svd3x3 NaN raises SingularMatrix",
        fn LinAlg.SingularMatrix _ => true | _ => false,
        fn () => LinAlg.svd3x3 (mat3 ([1.0, 0.0, 0.0], [0.0, 0.0 / 0.0, 0.0], [0.0, 0.0, 1.0])))
    end

  val tests =
    Test.describe "math/float/linalg_spline"
      [Test.it "linalg-lu-cholesky" linalgLuAndCholesky,
       Test.it "linalg-qr-svd-eigen" linalgQrSvdEigen,
       Test.it "linalg-new-factors-solvers" linalgNewFactorsAndSolvers,
       Test.it "linalg-det-svd3x3" linalgDetAndSvd3x3,
       Test.it "spline-cubic-exactness" splineCubicExactness,
       Test.it "spline-pchip-akima" splinePchipAndAkima,
       Test.it "linalg-tensor-interop" linalgTensorInteropAndContracts]
end

structure MathLinAlgSplineTestsMain =
  Main (struct val name = "math/float/linalg_spline" val tests = MathLinAlgSplineTests.tests end)
val () = MathLinAlgSplineTestsMain.main ()
