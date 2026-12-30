(* NAG Mark 31.1 Chapter E02 curve and surface fitting compatibility facade.

   Implements: NAG_E02 *)
structure NagE02 :> NAG_E02 =
struct
  fun e02ad {xs, ys, weights, degree, domain} =
    ChebFit.fit1d {xs = xs, ys = ys, weights = weights, degree = degree, domain = domain, limits = NONE}
  fun nag_1d_cheb_fit args = e02ad args

  fun e02ae (p, x) = ChebFit.eval1d (p, x)
  fun nag_1d_cheb_eval args = e02ae args

  fun e02af args = ChebFit.interp1d args
  fun nag_1d_cheb_interp args = e02af args

  fun e02ag {xs, ys, weights, maxDegree, domain} =
    ChebFit.fit1dAllDegrees {
      xs = xs, ys = ys, weights = weights, maxDegree = maxDegree, domain = domain, limits = NONE
    }
  fun nag_1d_cheb_fit_degrees args = e02ag args

  fun e02ah p = ChebFit.deriv1d p
  fun nag_1d_cheb_deriv p = e02ah p

  fun e02aj (p, c) = ChebFit.antideriv1d (p, c)
  fun nag_1d_cheb_intg args = e02aj args

  fun e02ak (p, x) = ChebFit.eval1d (p, x)
  fun nag_1d_cheb_eval2 args = e02ak args

  fun e02al {f, a, b, degree, tol} =
    MinimaxFit.remez {f = f, a = a, b = b, degree = degree, tol = tol, maxIter = NONE, limits = NONE}
  fun nag_1d_minimax_polynomial args = e02al args

  fun e02ba {xs, ys, weights, interiorKnots, degree} =
    BSplineFit.fitCurveLS {
      xs = xs, ys = ys, weights = weights, interiorKnots = interiorKnots,
      degree = degree, lo = NONE, hi = NONE, extrap = NONE, limits = NONE
    }
  fun nag_1d_spline_fit_knots args = e02ba args

  fun e02bb (c, x) = BSplineFit.evalCurve (c, x)
  fun nag_1d_spline_eval args = e02bb args

  fun e02bc (c, maxOrder, x) = BSplineFit.derivCurveAll (c, maxOrder, x)
  fun nag_1d_spline_eval_deriv args = e02bc args

  fun e02bd (c, a, b) = BSplineFit.integrateCurve (c, a, b)
  fun nag_1d_spline_intg args = e02bd args

  fun e02be {xs, ys, weights, degree, smoothing} =
    BSplineFit.fitCurveSmooth {
      xs = xs, ys = ys, weights = weights, degree = degree, smoothing = smoothing,
      lo = NONE, hi = NONE, maxInteriorKnots = NONE, extrap = NONE, limits = NONE
    }
  fun nag_1d_spline_fit args = e02be args

  fun e02bf (c, xs) = BSplineFit.evalCurveBatch (c, xs)
  fun nag_1d_spline_eval_vec args = e02bf args

  fun e02bg (c, order, x) = BSplineFit.derivCurve (c, order, x)
  fun nag_1d_spline_eval_deriv_order args = e02bg args

  fun e02ca {xs, ys, zs, weights, degreeX, degreeY} =
    ChebFit.fit2d {
      xs = xs, ys = ys, zs = zs, weights = weights,
      degreeX = degreeX, degreeY = degreeY, xRange = NONE, yRange = NONE, limits = NONE
    }
  fun nag_2d_cheb_fit args = e02ca args

  fun e02cb (p, x, y) = ChebFit.eval2d (p, (x, y))
  fun nag_2d_cheb_eval args = e02cb args

  fun e02da {xs, ys, zs, weights, interiorKnotsX, interiorKnotsY, degreeX, degreeY} =
    BSplineFit.fitSurfaceLS {
      xs = xs, ys = ys, zs = zs, weights = weights,
      interiorKnotsX = interiorKnotsX, interiorKnotsY = interiorKnotsY,
      degreeX = degreeX, degreeY = degreeY,
      xRange = NONE, yRange = NONE, extrap = NONE, limits = NONE
    }
  fun nag_2d_spline_fit_knots args = e02da args

  fun e02db (s, x, y) = BSplineFit.evalSurface (s, x, y)
  fun nag_2d_spline_eval args = e02db args

  fun e02dc {xGrid, yGrid, zGrid, interiorKnotsX, interiorKnotsY, degreeX, degreeY} =
    BSplineFit.fitSurfaceGridLS {
      xGrid = xGrid, yGrid = yGrid, zGrid = zGrid,
      weightsX = NONE, weightsY = NONE,
      interiorKnotsX = interiorKnotsX, interiorKnotsY = interiorKnotsY,
      degreeX = degreeX, degreeY = degreeY, extrap = NONE, limits = NONE
    }
  fun nag_2d_spline_fit_grid args = e02dc args

  fun e02dd {xs, ys, zs, weights, degreeX, degreeY, smoothing} =
    BSplineFit.fitSurfaceSmooth {
      xs = xs, ys = ys, zs = zs, weights = weights,
      degreeX = degreeX, degreeY = degreeY, smoothing = smoothing,
      xRange = NONE, yRange = NONE, maxInteriorKnotsX = NONE, maxInteriorKnotsY = NONE,
      extrap = NONE, limits = NONE
    }
  fun nag_2d_spline_fit_scat args = e02dd args

  fun e02de (s, pts) = BSplineFit.evalSurfaceBatch (s, pts)
  fun nag_2d_spline_eval_vec args = e02de args

  fun e02df (s, xs, ys) = BSplineFit.evalSurfaceGrid (s, xs, ys)
  fun nag_2d_spline_eval_rect args = e02df args

  fun e02ga {design, rhs} = MinimaxFit.fitL1 {design = design, rhs = rhs, limits = NONE}
  fun nag_lin_l1_fit args = e02ga args

  fun e02gc {design, rhs} = MinimaxFit.fitLinf {design = design, rhs = rhs, limits = NONE}
  fun nag_lin_linf_fit args = e02gc args

  fun e02ra {coeffs, numDeg, denDeg} =
    RationalApprox.pade {coeffs = coeffs, numDeg = numDeg, denDeg = denDeg, tol = NONE, limits = NONE}
  fun nag_pade_approximant args = e02ra args

  fun e02rb (r, x) = RationalApprox.eval (r, x)
  fun nag_pade_eval args = e02rb args
end
