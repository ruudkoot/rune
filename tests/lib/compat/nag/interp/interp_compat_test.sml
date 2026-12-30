(* libraries: test/unit random math/float tensor math/interp compat/nag/interp *)
(* End-to-end acceptance suite exercising all NAG Mark 31.1 Chapter E01
   (Interpolation) and Chapter E02 (Curve and Surface Fitting) compatibility
   routines and long-name aliases in `lib/compat/nag/interp`. *)
structure NagInterpCompatTest =
struct
  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun testNagE01 () : unit =
    let
      (* e01ae / nag_1d_hermite_interp *)
      val hNodes = Vector.fromList [
        {x = 0.0, derivs = RealVector.fromList [1.0, 0.0]},
        {x = 1.0, derivs = RealVector.fromList [2.0, 2.0]}
      ]
      val h1 = NagE01.e01ae {nodes = hNodes}
      val h2 = NagE01.nag_1d_hermite_interp {nodes = hNodes}
      val () = check ("E01 e01ae matches alias and reproduces 1 + x^2",
        approx (1.0e~12, Interp1d.eval (h1, 0.5), 1.25)
        andalso approx (1.0e~14, Interp1d.eval (h1, 0.5), Interp1d.eval (h2, 0.5)))

      (* e01ba / e01be / e01bf / e01bg / e01bh *)
      val xs = RealVector.fromList [0.0, 0.5, 1.0, 1.5, 2.0]
      val ys = RealVector.map (fn x => x * x) xs
      val sCub = NagE01.e01ba (xs, ys)
      val sCubAlias = NagE01.nag_1d_spline_interpolant (xs, ys)
      val sMono = NagE01.e01be (xs, ys)
      val sMonoAlias = NagE01.nag_1d_monotonic_interpolant (xs, ys)
      val qs = RealVector.fromList [0.25, 1.25]
      val v1 = NagE01.e01bf (sCub, qs)
      val v2 = NagE01.nag_1d_monotonic_eval (sCubAlias, qs)
      val () = check ("E01 e01ba/e01bf matches alias",
        approx (1.0e~12, RealVector.sub (v1, 0), 0.0625)
        andalso approx (1.0e~14, RealVector.sub (v1, 1), RealVector.sub (v2, 1)))
      val {values = mv, derivs = md} = NagE01.e01bg (sMono, qs)
      val {values = mv2, ...} = NagE01.nag_1d_monotonic_deriv (sMonoAlias, qs)
      val () = check ("E01 e01be/e01bg monotone derivative > 0",
        RealVector.sub (md, 0) > 0.0 andalso approx (1.0e~14, RealVector.sub (mv, 0), RealVector.sub (mv2, 0)))
      val int1 = NagE01.e01bh (sCub, 0.0, 2.0)
      val int2 = NagE01.nag_1d_monotonic_intg (sCubAlias, 0.0, 2.0)
      val () = check ("E01 e01bh exact integral of x^2 on [0, 2] = 8/3",
        approx (1.0e~12, int1, 8.0 / 3.0) andalso approx (1.0e~14, int1, int2))

      (* e01da / nag_2d_spline_interpolant *)
      val gx = RealVector.fromList [0.0, 1.0, 2.0, 3.0]
      val gy = RealVector.fromList [0.0, 1.0, 2.0, 3.0]
      val gz = Tensor.tabulate TensorDtype.f64 ([4, 4], fn [i, j] =>
        let val x = RealVector.sub (gx, i) val y = RealVector.sub (gy, j)
        in 1.0 + x * y + x * x end | _ => 0.0)
      val g1 = NagE01.e01da {xs = gx, ys = gy, zs = gz}
      val g2 = NagE01.nag_2d_spline_interpolant {xs = gx, ys = gy, zs = gz}
      val () = check ("E01 e01da bicubic exact reproduction",
        approx (1.0e~11, InterpGrid.eval (g1, RealVector.fromList [1.5, 2.2]), 1.0 + 1.5 * 2.2 + 2.25)
        andalso approx (1.0e~14, InterpGrid.eval (g1, RealVector.fromList [1.5, 2.2]),
                        InterpGrid.eval (g2, RealVector.fromList [1.5, 2.2])))

      (* e01sa/sb, e01sg/sh (9 points in general position, not lying on a single conic) *)
      val sx = RealVector.fromList [0.0, 1.0, 0.0, 1.0, 0.5, 0.25, 0.75, 0.2, 0.8]
      val sy = RealVector.fromList [0.0, 0.0, 1.0, 1.0, 0.5, 0.75, 0.25, 0.35, 0.65]
      val sf = RealVector.tabulate (9, fn i =>
        let val x = RealVector.sub (sx, i) val y = RealVector.sub (sy, i)
        in 2.0 + x - 0.5 * y + 0.3 * x * x + 0.4 * y * y end)
      val ct1 = NagE01.e01sa {xs = sx, ys = sy, fs = sf}
      val ct2 = NagE01.nag_2d_scat_interpolant {xs = sx, ys = sy, fs = sf}
      val () = check ("E01 e01sa/e01sb Clough-Tocher matches alias",
        approx (1.0e~10, NagE01.e01sb (ct1, 0.4, 0.6), 2.0 + 0.4 - 0.3 + 0.3 * 0.16 + 0.4 * 0.36)
        andalso approx (1.0e~14, NagE01.e01sb (ct1, 0.4, 0.6), NagE01.nag_2d_scat_eval (ct2, 0.4, 0.6)))

      val sh2 = NagE01.e01sg {xs = sx, ys = sy, fs = sf, nq = SOME 8, nw = SOME 8}
      val sh2A = NagE01.nag_2d_shep_interp {xs = sx, ys = sy, fs = sf, nq = SOME 8, nw = SOME 8}
      val rSh2 = NagE01.e01sh (sh2, 0.4, 0.6)
      val rSh2A = NagE01.nag_2d_shep_eval (sh2A, 0.4, 0.6)
      val () = check ("E01 e01sg/e01sh 2D Shepard exact quadratic & grad",
        approx (1.0e~10, #value rSh2, 2.0 + 0.4 - 0.3 + 0.3 * 0.16 + 0.4 * 0.36)
        andalso approx (1.0e~10, #qx rSh2, 1.0 + 0.6 * 0.4)
        andalso approx (1.0e~14, #qy rSh2, #qy rSh2A))

      (* e01tg/th (3D Shepard), e01zg/zh (nD Shepard), e01zm (RBF) *)
      val rng = Random.fromSeed 0wxE013D
      val (pts3, _) = Tensor.randUniform {low = 0.0, high = 1.0} [25, 3] rng
      val x3 = RealVector.tabulate (25, fn i => Tensor.get (pts3, [i, 0]))
      val y3 = RealVector.tabulate (25, fn i => Tensor.get (pts3, [i, 1]))
      val z3 = RealVector.tabulate (25, fn i => Tensor.get (pts3, [i, 2]))
      val f3 = RealVector.tabulate (25, fn i =>
        1.0 + 2.0 * RealVector.sub (x3, i) - RealVector.sub (y3, i) + 0.5 * RealVector.sub (z3, i))
      val sh3 = NagE01.e01tg {xs = x3, ys = y3, zs = z3, fs = f3, nq = NONE, nw = NONE}
      val sh3A = NagE01.nag_3d_shep_interp {xs = x3, ys = y3, zs = z3, fs = f3, nq = NONE, nw = NONE}
      val rSh3 = NagE01.e01th (sh3, 0.5, 0.4, 0.6)
      val rSh3A = NagE01.nag_3d_shep_eval (sh3A, 0.5, 0.4, 0.6)
      val () = check ("E01 e01tg/e01th 3D Shepard exact linear + grad",
        approx (1.0e~10, #value rSh3, 1.0 + 1.0 - 0.4 + 0.3)
        andalso approx (1.0e~10, #qz rSh3, 0.5)
        andalso approx (1.0e~14, #value rSh3, #value rSh3A))

      val shN = NagE01.e01zg {points = pts3, values = f3, nq = NONE, nw = NONE}
      val shNA = NagE01.nag_nd_shep_interp {points = pts3, values = f3, nq = NONE, nw = NONE}
      val rShN = NagE01.e01zh (shN, RealVector.fromList [0.5, 0.4, 0.6])
      val rShNA = NagE01.nag_nd_shep_eval (shNA, RealVector.fromList [0.5, 0.4, 0.6])
      val () = check ("E01 e01zg/e01zh nD Shepard matches alias",
        approx (1.0e~10, #value rShN, 1.9) andalso approx (1.0e~14, #value rShN, #value rShNA))

      val rbf1 = NagE01.e01zm {
        points = pts3, values = f3, kernel = InterpScattered.ThinPlateSpline,
        polyDegree = SOME 1, smoothing = 0.0
      }
      val rbf2 = NagE01.nag_nd_rbf_interp {
        points = pts3, values = f3, kernel = InterpScattered.ThinPlateSpline,
        polyDegree = SOME 1, smoothing = 0.0
      }
      val () = check ("E01 e01zm RBF exact linear reproduction",
        approx (1.0e~10, InterpScattered.eval (rbf1, RealVector.fromList [0.5, 0.4, 0.6]), 1.9)
        andalso approx (1.0e~14, InterpScattered.eval (rbf1, RealVector.fromList [0.5, 0.4, 0.6]),
                        InterpScattered.eval (rbf2, RealVector.fromList [0.5, 0.4, 0.6])))
    in () end

  fun testNagE02 () : unit =
    let
      (* e02ad - e02al: 1D Chebyshev & Remez *)
      val xs = RealVector.tabulate (15, fn i => ~1.0 + 2.0 * Real.fromInt i / 14.0)
      val ys = RealVector.map (fn x => 1.0 + 2.0 * x - 0.5 * x * x) xs
      val cFit = NagE02.e02ad {xs = xs, ys = ys, weights = NONE, degree = 2, domain = SOME (~1.0, 1.0)}
      val cFitA = NagE02.nag_1d_cheb_fit {xs = xs, ys = ys, weights = NONE, degree = 2, domain = SOME (~1.0, 1.0)}
      val () = check ("E02 e02ad/e02ae/e02ak match aliases",
        approx (1.0e~12, NagE02.e02ae (#poly cFit, 0.3), 1.0 + 0.6 - 0.045)
        andalso approx (1.0e~14, NagE02.nag_1d_cheb_eval (#poly cFitA, 0.3), NagE02.e02ak (#poly cFit, 0.3))
        andalso approx (1.0e~14, NagE02.nag_1d_cheb_eval2 (#poly cFit, 0.3), NagE02.e02ae (#poly cFit, 0.3)))
      val cInt = NagE02.e02af {f = Math.sin, a = 0.0, b = 1.0, degree = 10}
      val cIntA = NagE02.nag_1d_cheb_interp {f = Math.sin, a = 0.0, b = 1.0, degree = 10}
      val () = check ("E02 e02af matches alias",
        approx (1.0e~11, NagE02.e02ae (cInt, 0.4), Math.sin 0.4)
        andalso approx (1.0e~14, NagE02.e02ae (cInt, 0.4), NagE02.e02ae (cIntA, 0.4)))
      val ladder = NagE02.e02ag {xs = xs, ys = ys, weights = NONE, maxDegree = 3, domain = SOME (~1.0, 1.0)}
      val ladderA = NagE02.nag_1d_cheb_fit_degrees {xs = xs, ys = ys, weights = NONE, maxDegree = 3, domain = SOME (~1.0, 1.0)}
      val () = check ("E02 e02ag ladder length = 4", Vector.length ladder = 4 andalso Vector.length ladderA = 4)
      val dc = NagE02.e02ah (#poly cFit)
      val dcA = NagE02.nag_1d_cheb_deriv (#poly cFit)
      val () = check ("E02 e02ah derivative exact",
        approx (1.0e~12, NagE02.e02ae (dc, 0.4), 2.0 - 0.4)
        andalso approx (1.0e~14, NagE02.e02ae (dc, 0.4), NagE02.e02ae (dcA, 0.4)))
      val ic = NagE02.e02aj (#poly cFit, 0.0)
      val icA = NagE02.nag_1d_cheb_intg (#poly cFit, 0.0)
      val () = check ("E02 e02aj integral exact",
        approx (1.0e~11, NagE02.e02ae (ic, 1.0), 2.0 - (1.0 / 3.0))
        andalso approx (1.0e~14, NagE02.e02ae (ic, 1.0), NagE02.e02ae (icA, 1.0)))

      val rem = NagE02.e02al {f = Math.exp, a = ~1.0, b = 1.0, degree = 3, tol = SOME 1.0e~10}
      val remA = NagE02.nag_1d_minimax_polynomial {f = Math.exp, a = ~1.0, b = 1.0, degree = 3, tol = SOME 1.0e~10}
      val () = check ("E02 e02al Remez converged & matches alias",
        #converged rem andalso approx (1.0e~13, #maxError rem, #maxError remA))

      (* e02ba - e02bg: 1D FITPACK B-splines *)
      val xB = RealVector.tabulate (21, fn i => Real.fromInt i * 0.1)
      val yB = RealVector.map (fn x => x * x * x - x) xB
      val cLs = NagE02.e02ba {xs = xB, ys = yB, weights = NONE, interiorKnots = RealVector.fromList [0.7, 1.3], degree = 3}
      val cLsA = NagE02.nag_1d_spline_fit_knots {xs = xB, ys = yB, weights = NONE, interiorKnots = RealVector.fromList [0.7, 1.3], degree = 3}
      val () = check ("E02 e02ba/e02bb/e02bc/e02bd/e02bf/e02bg",
        approx (1.0e~11, NagE02.e02bb (cLs, 1.1), 1.1 * 1.1 * 1.1 - 1.1)
        andalso approx (1.0e~14, NagE02.e02bb (cLs, 1.1), NagE02.nag_1d_spline_eval (cLsA, 1.1))
        andalso approx (1.0e~10, RealVector.sub (NagE02.e02bc (cLs, 2, 1.1), 1), 3.0 * 1.21 - 1.0)
        andalso approx (1.0e~10, RealVector.sub (NagE02.nag_1d_spline_eval_deriv (cLs, 2, 1.1), 2), 6.6)
        andalso approx (1.0e~11, NagE02.e02bd (cLs, 0.0, 2.0), 4.0 - 2.0)
        andalso approx (1.0e~14, NagE02.nag_1d_spline_intg (cLs, 0.0, 2.0), 2.0)
        andalso approx (1.0e~11, Tensor.get (NagE02.e02bf (cLs, Tensor.fromList TensorDtype.f64 ([2], [0.5, 1.5])), [1]), 1.5 * 1.5 * 1.5 - 1.5)
        andalso approx (1.0e~14, Tensor.get (NagE02.nag_1d_spline_eval_vec (cLs, Tensor.fromList TensorDtype.f64 ([1], [1.1])), [0]), NagE02.e02bb (cLs, 1.1))
        andalso approx (1.0e~10, NagE02.e02bg (cLs, 1, 1.1), 3.0 * 1.21 - 1.0)
        andalso approx (1.0e~14, NagE02.nag_1d_spline_eval_deriv_order (cLs, 1, 1.1), NagE02.e02bg (cLs, 1, 1.1)))
      val cSm = NagE02.e02be {xs = xB, ys = yB, weights = NONE, degree = 3, smoothing = 0.001}
      val cSmA = NagE02.nag_1d_spline_fit {xs = xB, ys = yB, weights = NONE, degree = 3, smoothing = 0.001}
      val () = check ("E02 e02be matches alias",
        approx (1.0e~12, NagE02.e02bb (cSm, 1.0), NagE02.e02bb (cSmA, 1.0)))

      (* e02ca/cb, e02da - e02df: 2D Chebyshev & B-spline surfaces *)
      val sx2 = RealVector.tabulate (25, fn k => Real.fromInt (k div 5) * 0.5)
      val sy2 = RealVector.tabulate (25, fn k => Real.fromInt (k mod 5) * 0.5)
      val sz2 = RealVector.tabulate (25, fn k =>
        let val x = RealVector.sub (sx2, k) val y = RealVector.sub (sy2, k)
        in 1.0 + x + 2.0 * y + 0.5 * x * y end)
      val ch2 = NagE02.e02ca {xs = sx2, ys = sy2, zs = sz2, weights = NONE, degreeX = 2, degreeY = 2}
      val ch2A = NagE02.nag_2d_cheb_fit {xs = sx2, ys = sy2, zs = sz2, weights = NONE, degreeX = 2, degreeY = 2}
      val () = check ("E02 e02ca/e02cb 2D Chebyshev exact",
        approx (1.0e~11, NagE02.e02cb (#poly ch2, 0.7, 1.2), 1.0 + 0.7 + 2.4 + 0.5 * 0.84)
        andalso approx (1.0e~14, NagE02.e02cb (#poly ch2, 0.7, 1.2), NagE02.nag_2d_cheb_eval (#poly ch2A, 0.7, 1.2)))

      val sLs = NagE02.e02da {
        xs = sx2, ys = sy2, zs = sz2, weights = NONE,
        interiorKnotsX = RealVector.fromList [1.0], interiorKnotsY = RealVector.fromList [1.0],
        degreeX = 2, degreeY = 2
      }
      val sLsA = NagE02.nag_2d_spline_fit_knots {
        xs = sx2, ys = sy2, zs = sz2, weights = NONE,
        interiorKnotsX = RealVector.fromList [1.0], interiorKnotsY = RealVector.fromList [1.0],
        degreeX = 2, degreeY = 2
      }
      val () = check ("E02 e02da/e02db/e02de/e02df",
        approx (1.0e~11, NagE02.e02db (sLs, 0.7, 1.2), 1.0 + 0.7 + 2.4 + 0.5 * 0.84)
        andalso approx (1.0e~14, NagE02.nag_2d_spline_eval (sLsA, 0.7, 1.2), NagE02.e02db (sLs, 0.7, 1.2))
        andalso approx (1.0e~11, Tensor.get (NagE02.e02de (sLs, Tensor.fromList TensorDtype.f64 ([1, 2], [0.7, 1.2])), [0]),
                        NagE02.e02db (sLs, 0.7, 1.2))
        andalso approx (1.0e~14, Tensor.get (NagE02.nag_2d_spline_eval_vec (sLs, Tensor.fromList TensorDtype.f64 ([1, 2], [0.7, 1.2])), [0]),
                        NagE02.e02db (sLs, 0.7, 1.2))
        andalso approx (1.0e~11, Tensor.get (NagE02.e02df (sLs, RealVector.fromList [0.7], RealVector.fromList [1.2]), [0, 0]),
                        NagE02.e02db (sLs, 0.7, 1.2))
        andalso Tensor.shape (NagE02.nag_2d_spline_eval_rect (sLs, RealVector.fromList [0.5, 1.5], RealVector.fromList [0.5, 1.0, 1.5])) = [2, 3])

      val gx = RealVector.fromList [0.0, 0.5, 1.0, 1.5, 2.0]
      val gz = Tensor.tabulate TensorDtype.f64 ([5, 5], fn [i, j] =>
        let val x = RealVector.sub (gx, i) val y = RealVector.sub (gx, j)
        in 1.0 + x + 2.0 * y + 0.5 * x * y end | _ => 0.0)
      val sGrid = NagE02.e02dc {
        xGrid = gx, yGrid = gx, zGrid = gz,
        interiorKnotsX = RealVector.fromList [1.0], interiorKnotsY = RealVector.fromList [1.0],
        degreeX = 2, degreeY = 2
      }
      val sGridA = NagE02.nag_2d_spline_fit_grid {
        xGrid = gx, yGrid = gx, zGrid = gz,
        interiorKnotsX = RealVector.fromList [1.0], interiorKnotsY = RealVector.fromList [1.0],
        degreeX = 2, degreeY = 2
      }
      val () = check ("E02 e02dc matches alias",
        approx (1.0e~11, NagE02.e02db (sGrid, 0.8, 1.3), NagE02.e02db (sGridA, 0.8, 1.3)))

      val sSm = NagE02.e02dd {xs = sx2, ys = sy2, zs = sz2, weights = NONE, degreeX = 2, degreeY = 2, smoothing = 0.01}
      val sSmA = NagE02.nag_2d_spline_fit_scat {xs = sx2, ys = sy2, zs = sz2, weights = NONE, degreeX = 2, degreeY = 2, smoothing = 0.01}
      val () = check ("E02 e02dd matches alias",
        approx (1.0e~11, NagE02.e02db (sSm, 0.8, 1.3), NagE02.e02db (sSmA, 0.8, 1.3)))

      (* e02ga / e02gc / e02ra / e02rb *)
      val des = Tensor.fromList TensorDtype.f64 ([5, 2], [1.0, 0.0, 1.0, 1.0, 1.0, 2.0, 1.0, 3.0, 1.0, 4.0])
      val rhs = RealVector.fromList [1.0, 3.0, 5.0, 15.0, 9.0]
      val r1 = NagE02.e02ga {design = des, rhs = rhs}
      val r1A = NagE02.nag_lin_l1_fit {design = des, rhs = rhs}
      val () = check ("E02 e02ga L1 outlier immunity",
        approx (1.0e~10, #l1Norm r1, 8.0) andalso approx (1.0e~14, #l1Norm r1, #l1Norm r1A))
      val ri = NagE02.e02gc {design = des, rhs = rhs}
      val riA = NagE02.nag_lin_linf_fit {design = des, rhs = rhs}
      val () = check ("E02 e02gc Linf matches alias",
        approx (1.0e~10, #maxError ri, 4.0) andalso approx (1.0e~14, #maxError ri, #maxError riA))

      val expC = RealVector.fromList [1.0, 1.0, 0.5, 1.0/6.0, 1.0/24.0, 1.0/120.0, 1.0/720.0]
      val pad = NagE02.e02ra {coeffs = expC, numDeg = 3, denDeg = 3}
      val padA = NagE02.nag_pade_approximant {coeffs = expC, numDeg = 3, denDeg = 3}
      val () = check ("E02 e02ra/e02rb Pade exp(0.5)",
        approx (1.0e~6, NagE02.e02rb (pad, 0.5), Math.exp 0.5)
        andalso approx (1.0e~14, NagE02.e02rb (pad, 0.5), NagE02.nag_pade_eval (padA, 0.5)))
    in () end

  val tests =
    Test.describe "compat/nag/interp"
      [Test.it "nag-e01-interpolation" testNagE01,
       Test.it "nag-e02-curve-surface-fitting" testNagE02]
end

structure NagInterpCompatTestMain =
  Main (struct val name = "compat/nag/interp" val tests = NagInterpCompatTest.tests end)
val () = NagInterpCompatTestMain.main ()
