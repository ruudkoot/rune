(* NAG Mark 31.1 Chapter `E02` curve and surface fitting compatibility facade
   covering 1D/2D Chebyshev series, Remez minimax polynomials, 1D/2D fixed-knot
   and automatic-knot FITPACK B-splines, discrete L1/L-infinity linear fitting,
   and Robust Pade rational approximants.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `E02` (`e02ad`, `e02ae`, `e02af`, `e02ag`,
   `e02ah`, `e02aj`, `e02ak`, `e02al`, `e02ba`, `e02bb`, `e02bc`, `e02bd`,
   `e02be`, `e02bf`, `e02bg`, `e02ca`, `e02cb`, `e02da`, `e02db`, `e02dc`,
   `e02dd`, `e02de`, `e02df`, `e02ga`, `e02gc`, `e02ra`, `e02rb`);
   `BSplineFit`, `ChebFit`, `MinimaxFit`, `RationalApprox`. *)
signature NAG_E02 =
sig
  (* ---- 1D Chebyshev Series and Minimax Fitting ---- *)

  (* `e02ad {xs, ys, weights, degree, domain}` computes a weighted least-squares 1D Chebyshev polynomial fit.

     Equivalents: NAG `e02ad` (`nag_1d_cheb_fit`); `ChebFit.fit1d`. *)
  val e02ad : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    domain : (real * real) option
  } -> ChebFit.fit1d_result

  (* `nag_1d_cheb_fit args` computes a weighted LS 1D Chebyshev fit (`e02ad`). *)
  val nag_1d_cheb_fit : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    domain : (real * real) option
  } -> ChebFit.fit1d_result

  (* `e02ae (p, x)` evaluates 1D Chebyshev series `p` at `x` via Clenshaw's algorithm.

     Equivalents: NAG `e02ae` (`nag_1d_cheb_eval`); `ChebFit.eval1d`. *)
  val e02ae : ChebFit.poly1d * real -> real

  (* `nag_1d_cheb_eval (p, x)` evaluates 1D Chebyshev series `p` at `x` (`e02ae`). *)
  val nag_1d_cheb_eval : ChebFit.poly1d * real -> real

  (* `e02af {f, a, b, degree}` computes the degree-`degree` Chebyshev-Lobatto interpolant of `f` on `[a, b]`.

     Equivalents: NAG `e02af` (`nag_1d_cheb_interp`); `ChebFit.interp1d`. *)
  val e02af : {f : real -> real, a : real, b : real, degree : int} -> ChebFit.poly1d

  (* `nag_1d_cheb_interp args` computes the Chebyshev-Lobatto interpolant (`e02af`). *)
  val nag_1d_cheb_interp : {f : real -> real, a : real, b : real, degree : int} -> ChebFit.poly1d

  (* `e02ag {xs, ys, weights, maxDegree, domain}` returns weighted LS 1D Chebyshev fits across all degrees `0 .. maxDegree`.

     Equivalents: NAG `e02ag` (`nag_1d_cheb_fit_degrees`); `ChebFit.fit1dAllDegrees`. *)
  val e02ag : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    maxDegree : int,
    domain : (real * real) option
  } -> ChebFit.fit1d_result vector

  (* `nag_1d_cheb_fit_degrees args` computes weighted LS Chebyshev fits across degrees `0 .. maxDegree` (`e02ag`). *)
  val nag_1d_cheb_fit_degrees : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    maxDegree : int,
    domain : (real * real) option
  } -> ChebFit.fit1d_result vector

  (* `e02ah p` computes the exact derivative 1D Chebyshev series `p'`.

     Equivalents: NAG `e02ah` (`nag_1d_cheb_deriv`); `ChebFit.deriv1d`. *)
  val e02ah : ChebFit.poly1d -> ChebFit.poly1d

  (* `nag_1d_cheb_deriv p` differentiates 1D Chebyshev series `p` (`e02ah`). *)
  val nag_1d_cheb_deriv : ChebFit.poly1d -> ChebFit.poly1d

  (* `e02aj (p, constAtA)` computes the exact indefinite integral of 1D Chebyshev series `p` with value `constAtA` at the left endpoint.

     Equivalents: NAG `e02aj` (`nag_1d_cheb_intg`); `ChebFit.antideriv1d`. *)
  val e02aj : ChebFit.poly1d * real -> ChebFit.poly1d

  (* `nag_1d_cheb_intg (p, constAtA)` integrates 1D Chebyshev series `p` (`e02aj`). *)
  val nag_1d_cheb_intg : ChebFit.poly1d * real -> ChebFit.poly1d

  (* `e02ak (p, x)` evaluates normalized 1D Chebyshev series `p` at `x` in `[a, b]`.

     Equivalents: NAG `e02ak` (`nag_1d_cheb_eval2`); `ChebFit.eval1d`. *)
  val e02ak : ChebFit.poly1d * real -> real

  (* `nag_1d_cheb_eval2 (p, x)` evaluates 1D Chebyshev series `p` at `x` (`e02ak`). *)
  val nag_1d_cheb_eval2 : ChebFit.poly1d * real -> real

  (* `e02al {f, a, b, degree, tol}` computes the continuous minimax polynomial of degree `degree` on `[a, b]` via Remez exchange.

     Equivalents: NAG `e02al` (`nag_1d_minimax_polynomial`); `MinimaxFit.remez`. *)
  val e02al : {f : real -> real, a : real, b : real, degree : int, tol : real option} -> MinimaxFit.remez_result

  (* `nag_1d_minimax_polynomial args` computes the continuous Remez minimax polynomial (`e02al`). *)
  val nag_1d_minimax_polynomial : {f : real -> real, a : real, b : real, degree : int, tol : real option} -> MinimaxFit.remez_result

  (* ---- 1D FITPACK B-Spline Curve Fitting ---- *)

  (* `e02ba {xs, ys, weights, interiorKnots, degree}` fits a fixed-knot weighted LS 1D B-spline curve.

     Equivalents: NAG `e02ba` (`nag_1d_spline_fit_knots`); `BSplineFit.fitCurveLS`. *)
  val e02ba : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnots : RealVector.vector,
    degree : int
  } -> BSplineFit.curve

  (* `nag_1d_spline_fit_knots args` fits a fixed-knot weighted LS 1D B-spline curve (`e02ba`). *)
  val nag_1d_spline_fit_knots : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnots : RealVector.vector,
    degree : int
  } -> BSplineFit.curve

  (* `e02bb (c, x)` evaluates 1D B-spline curve `c` at `x`.

     Equivalents: NAG `e02bb` (`nag_1d_spline_eval`); `BSplineFit.evalCurve`. *)
  val e02bb : BSplineFit.curve * real -> real

  (* `nag_1d_spline_eval (c, x)` evaluates 1D B-spline curve `c` at `x` (`e02bb`). *)
  val nag_1d_spline_eval : BSplineFit.curve * real -> real

  (* `e02bc (c, maxOrder, x)` evaluates derivatives of orders `0 .. maxOrder` of 1D B-spline `c` at `x`.

     Equivalents: NAG `e02bc` (`nag_1d_spline_eval_deriv`); `BSplineFit.derivCurveAll`. *)
  val e02bc : BSplineFit.curve * int * real -> RealVector.vector

  (* `nag_1d_spline_eval_deriv (c, maxOrder, x)` evaluates derivatives of `c` at `x` (`e02bc`). *)
  val nag_1d_spline_eval_deriv : BSplineFit.curve * int * real -> RealVector.vector

  (* `e02bd (c, a, b)` computes the exact definite integral of 1D B-spline `c` over `[a, b]`.

     Equivalents: NAG `e02bd` (`nag_1d_spline_intg`); `BSplineFit.integrateCurve`. *)
  val e02bd : BSplineFit.curve * real * real -> real

  (* `nag_1d_spline_intg (c, a, b)` computes the definite integral of 1D B-spline `c` (`e02bd`). *)
  val nag_1d_spline_intg : BSplineFit.curve * real * real -> real

  (* `e02be {xs, ys, weights, degree, smoothing}` computes an automatic-knot FITPACK smoothing 1D B-spline.

     Equivalents: NAG `e02be` (`nag_1d_spline_fit`); `BSplineFit.fitCurveSmooth`. *)
  val e02be : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    smoothing : real
  } -> BSplineFit.curve

  (* `nag_1d_spline_fit args` computes an automatic-knot FITPACK smoothing 1D B-spline (`e02be`). *)
  val nag_1d_spline_fit : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    weights : RealVector.vector option,
    degree : int,
    smoothing : real
  } -> BSplineFit.curve

  (* `e02bf (c, xs)` batch-evaluates 1D B-spline `c` over `f64` tensor `xs`.

     Equivalents: NAG `e02bf` (`nag_1d_spline_eval_vec`); `BSplineFit.evalCurveBatch`. *)
  val e02bf : BSplineFit.curve * Tensor.f64 -> Tensor.f64

  (* `nag_1d_spline_eval_vec (c, xs)` batch-evaluates 1D B-spline `c` (`e02bf`). *)
  val nag_1d_spline_eval_vec : BSplineFit.curve * Tensor.f64 -> Tensor.f64

  (* `e02bg (c, order, x)` evaluates the `order`-th derivative of 1D B-spline `c` at `x`.

     Equivalents: NAG `e02bg` (`nag_1d_spline_eval_deriv_order`); `BSplineFit.derivCurve`. *)
  val e02bg : BSplineFit.curve * int * real -> real

  (* `nag_1d_spline_eval_deriv_order (c, order, x)` evaluates the `order`-th derivative of `c` (`e02bg`). *)
  val nag_1d_spline_eval_deriv_order : BSplineFit.curve * int * real -> real

  (* ---- 2D Chebyshev and FITPACK B-Spline Surface Fitting ---- *)

  (* `e02ca {xs, ys, zs, weights, degreeX, degreeY}` computes a weighted LS 2D Chebyshev polynomial surface fit.

     Equivalents: NAG `e02ca` (`nag_2d_cheb_fit`); `ChebFit.fit2d`. *)
  val e02ca : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    degreeX : int,
    degreeY : int
  } -> ChebFit.fit2d_result

  (* `nag_2d_cheb_fit args` computes a weighted LS 2D Chebyshev surface fit (`e02ca`). *)
  val nag_2d_cheb_fit : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    degreeX : int,
    degreeY : int
  } -> ChebFit.fit2d_result

  (* `e02cb (p, x, y)` evaluates 2D Chebyshev series `p` at `(x, y)`.

     Equivalents: NAG `e02cb` (`nag_2d_cheb_eval`); `ChebFit.eval2d`. *)
  val e02cb : ChebFit.poly2d * real * real -> real

  (* `nag_2d_cheb_eval (p, x, y)` evaluates 2D Chebyshev series `p` at `(x, y)` (`e02cb`). *)
  val nag_2d_cheb_eval : ChebFit.poly2d * real * real -> real

  (* `e02da args` fits a fixed-knot weighted LS 2D tensor-product B-spline surface to scattered data.

     Equivalents: NAG `e02da` (`nag_2d_spline_fit_knots`); `BSplineFit.fitSurfaceLS`. *)
  val e02da : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnotsX : RealVector.vector,
    interiorKnotsY : RealVector.vector,
    degreeX : int,
    degreeY : int
  } -> BSplineFit.surface

  (* `nag_2d_spline_fit_knots args` fits a fixed-knot 2D B-spline surface (`e02da`). *)
  val nag_2d_spline_fit_knots : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    interiorKnotsX : RealVector.vector,
    interiorKnotsY : RealVector.vector,
    degreeX : int,
    degreeY : int
  } -> BSplineFit.surface

  (* `e02db (s, x, y)` evaluates 2D B-spline surface `s` at `(x, y)`.

     Equivalents: NAG `e02db` (`nag_2d_spline_eval`); `BSplineFit.evalSurface`. *)
  val e02db : BSplineFit.surface * real * real -> real

  (* `nag_2d_spline_eval (s, x, y)` evaluates 2D B-spline surface `s` at `(x, y)` (`e02db`). *)
  val nag_2d_spline_eval : BSplineFit.surface * real * real -> real

  (* `e02dc args` fits a fixed-knot weighted LS 2D B-spline surface on rectangular grid `xGrid x yGrid`.

     Equivalents: NAG `e02dc` (`nag_2d_spline_fit_grid`); `BSplineFit.fitSurfaceGridLS`. *)
  val e02dc : {
    xGrid : RealVector.vector,
    yGrid : RealVector.vector,
    zGrid : Tensor.f64,
    interiorKnotsX : RealVector.vector,
    interiorKnotsY : RealVector.vector,
    degreeX : int,
    degreeY : int
  } -> BSplineFit.surface

  (* `nag_2d_spline_fit_grid args` fits a fixed-knot 2D B-spline surface on a rectangular grid (`e02dc`). *)
  val nag_2d_spline_fit_grid : {
    xGrid : RealVector.vector,
    yGrid : RealVector.vector,
    zGrid : Tensor.f64,
    interiorKnotsX : RealVector.vector,
    interiorKnotsY : RealVector.vector,
    degreeX : int,
    degreeY : int
  } -> BSplineFit.surface

  (* `e02dd args` computes an automatic-knot FITPACK smoothing 2D B-spline surface.

     Equivalents: NAG `e02dd` (`nag_2d_spline_fit_scat`); `BSplineFit.fitSurfaceSmooth`. *)
  val e02dd : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    degreeX : int,
    degreeY : int,
    smoothing : real
  } -> BSplineFit.surface

  (* `nag_2d_spline_fit_scat args` computes an automatic-knot FITPACK smoothing 2D B-spline surface (`e02dd`). *)
  val nag_2d_spline_fit_scat : {
    xs : RealVector.vector,
    ys : RealVector.vector,
    zs : RealVector.vector,
    weights : RealVector.vector option,
    degreeX : int,
    degreeY : int,
    smoothing : real
  } -> BSplineFit.surface

  (* `e02de (s, points)` batch-evaluates 2D B-spline surface `s` over `[..., 2]` tensor `points`.

     Equivalents: NAG `e02de` (`nag_2d_spline_eval_vec`); `BSplineFit.evalSurfaceBatch`. *)
  val e02de : BSplineFit.surface * Tensor.f64 -> Tensor.f64

  (* `nag_2d_spline_eval_vec (s, points)` batch-evaluates 2D B-spline surface `s` (`e02de`). *)
  val nag_2d_spline_eval_vec : BSplineFit.surface * Tensor.f64 -> Tensor.f64

  (* `e02df (s, xs, ys)` evaluates 2D B-spline surface `s` on the separable grid `xs x ys`.

     Equivalents: NAG `e02df` (`nag_2d_spline_eval_rect`); `BSplineFit.evalSurfaceGrid`. *)
  val e02df : BSplineFit.surface * RealVector.vector * RealVector.vector -> Tensor.f64

  (* `nag_2d_spline_eval_rect (s, xs, ys)` evaluates 2D B-spline surface `s` on grid `xs x ys` (`e02df`). *)
  val nag_2d_spline_eval_rect : BSplineFit.surface * RealVector.vector * RealVector.vector -> Tensor.f64

  (* ---- Discrete L1/L-infinity Linear Fitting & Pade Approximation ---- *)

  (* `e02ga {design, rhs}` solves the overdetermined discrete L1 linear fit `min ||design @ x - rhs||_1`.

     Equivalents: NAG `e02ga` (`nag_lin_l1_fit`); `MinimaxFit.fitL1`. *)
  val e02ga : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.l1_result

  (* `nag_lin_l1_fit args` solves the discrete L1 linear fit (`e02ga`). *)
  val nag_lin_l1_fit : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.l1_result

  (* `e02gc {design, rhs}` solves the overdetermined discrete L-infinity linear fit `min ||design @ x - rhs||_inf`.

     Equivalents: NAG `e02gc` (`nag_lin_linf_fit`); `MinimaxFit.fitLinf`. *)
  val e02gc : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.linf_result

  (* `nag_lin_linf_fit args` solves the discrete L-infinity linear fit (`e02gc`). *)
  val nag_lin_linf_fit : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.linf_result

  (* `e02ra {coeffs, numDeg, denDeg}` computes the SVD-stabilized Robust Pade approximant of type `(numDeg, denDeg)`.

     Equivalents: NAG `e02ra` (`nag_pade_approximant`); `RationalApprox.pade`. *)
  val e02ra : {coeffs : RealVector.vector, numDeg : int, denDeg : int} -> RationalApprox.t

  (* `nag_pade_approximant args` computes the Robust Pade approximant (`e02ra`). *)
  val nag_pade_approximant : {coeffs : RealVector.vector, numDeg : int, denDeg : int} -> RationalApprox.t

  (* `e02rb (r, x)` evaluates Pade or rational approximant `r` at `x`.

     Equivalents: NAG `e02rb` (`nag_pade_eval`); `RationalApprox.eval`. *)
  val e02rb : RationalApprox.t * real -> real

  (* `nag_pade_eval (r, x)` evaluates Pade or rational approximant `r` at `x` (`e02rb`). *)
  val nag_pade_eval : RationalApprox.t * real -> real
end
