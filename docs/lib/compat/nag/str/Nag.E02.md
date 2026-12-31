# structure Nag.E02

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.E02**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | `e02ad` | `{degree : int, domain : (real * real) option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real}` |
| val | `e02ae` | `ChebFit.poly1d * real -> real` |
| val | `e02af` | `{a : real, b : real, degree : int, f : real -> real} -> ChebFit.poly1d` |
| val | `e02ag` | `{domain : (real * real) option, maxDegree : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real} vector` |
| val | `e02ah` | `ChebFit.poly1d -> ChebFit.poly1d` |
| val | `e02aj` | `ChebFit.poly1d * real -> ChebFit.poly1d` |
| val | `e02ak` | `ChebFit.poly1d * real -> real` |
| val | `e02al` | `{a : real, b : real, degree : int, f : real -> real, tol : real option} -> {converged : bool, iterations : int, levelError : real, maxError : real, poly : ChebFit.poly1d, referenceErrors : RealVector.vector, referenceNodes : RealVector.vector}` |
| val | `e02ba` | `{degree : int, interiorKnots : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | `e02bb` | `BSplineFit.curve * real -> real` |
| val | `e02bc` | `BSplineFit.curve * int * real -> RealVector.vector` |
| val | `e02bd` | `BSplineFit.curve * real * real -> real` |
| val | `e02be` | `{degree : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | `e02bf` | `BSplineFit.curve * real Tensor.t -> real Tensor.t` |
| val | `e02bg` | `BSplineFit.curve * int * real -> real` |
| val | `e02ca` | `{degreeX : int, degreeY : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> {poly : ChebFit.poly2d, residualSumSq : real, rmsResidual : real}` |
| val | `e02cb` | `ChebFit.poly2d * real * real -> real` |
| val | `e02da` | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | `e02db` | `BSplineFit.surface * real * real -> real` |
| val | `e02dc` | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, xGrid : RealVector.vector, yGrid : RealVector.vector, zGrid : real Tensor.t} -> BSplineFit.surface` |
| val | `e02dd` | `{degreeX : int, degreeY : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | `e02de` | `BSplineFit.surface * real Tensor.t -> real Tensor.t` |
| val | `e02df` | `BSplineFit.surface * RealVector.vector * RealVector.vector -> real Tensor.t` |
| val | `e02ga` | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, l1Norm : real, rank : int, residuals : RealVector.vector}` |
| val | `e02gc` | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, maxError : real, rank : int, residuals : RealVector.vector}` |
| val | `e02ra` | `{coeffs : RealVector.vector, denDeg : int, numDeg : int} -> RationalApprox.t` |
| val | `e02rb` | `RationalApprox.t * real -> real` |
| val | `nag_1d_cheb_deriv` | `ChebFit.poly1d -> ChebFit.poly1d` |
| val | `nag_1d_cheb_eval` | `ChebFit.poly1d * real -> real` |
| val | `nag_1d_cheb_eval2` | `ChebFit.poly1d * real -> real` |
| val | `nag_1d_cheb_fit` | `{degree : int, domain : (real * real) option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real}` |
| val | `nag_1d_cheb_fit_degrees` | `{domain : (real * real) option, maxDegree : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real} vector` |
| val | `nag_1d_cheb_interp` | `{a : real, b : real, degree : int, f : real -> real} -> ChebFit.poly1d` |
| val | `nag_1d_cheb_intg` | `ChebFit.poly1d * real -> ChebFit.poly1d` |
| val | `nag_1d_minimax_polynomial` | `{a : real, b : real, degree : int, f : real -> real, tol : real option} -> {converged : bool, iterations : int, levelError : real, maxError : real, poly : ChebFit.poly1d, referenceErrors : RealVector.vector, referenceNodes : RealVector.vector}` |
| val | `nag_1d_spline_eval` | `BSplineFit.curve * real -> real` |
| val | `nag_1d_spline_eval_deriv` | `BSplineFit.curve * int * real -> RealVector.vector` |
| val | `nag_1d_spline_eval_deriv_order` | `BSplineFit.curve * int * real -> real` |
| val | `nag_1d_spline_eval_vec` | `BSplineFit.curve * real Tensor.t -> real Tensor.t` |
| val | `nag_1d_spline_fit` | `{degree : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | `nag_1d_spline_fit_knots` | `{degree : int, interiorKnots : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | `nag_1d_spline_intg` | `BSplineFit.curve * real * real -> real` |
| val | `nag_2d_cheb_eval` | `ChebFit.poly2d * real * real -> real` |
| val | `nag_2d_cheb_fit` | `{degreeX : int, degreeY : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> {poly : ChebFit.poly2d, residualSumSq : real, rmsResidual : real}` |
| val | `nag_2d_spline_eval` | `BSplineFit.surface * real * real -> real` |
| val | `nag_2d_spline_eval_rect` | `BSplineFit.surface * RealVector.vector * RealVector.vector -> real Tensor.t` |
| val | `nag_2d_spline_eval_vec` | `BSplineFit.surface * real Tensor.t -> real Tensor.t` |
| val | `nag_2d_spline_fit_grid` | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, xGrid : RealVector.vector, yGrid : RealVector.vector, zGrid : real Tensor.t} -> BSplineFit.surface` |
| val | `nag_2d_spline_fit_knots` | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | `nag_2d_spline_fit_scat` | `{degreeX : int, degreeY : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | `nag_lin_l1_fit` | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, l1Norm : real, rank : int, residuals : RealVector.vector}` |
| val | `nag_lin_linf_fit` | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, maxError : real, rank : int, residuals : RealVector.vector}` |
| val | `nag_pade_approximant` | `{coeffs : RealVector.vector, denDeg : int, numDeg : int} -> RationalApprox.t` |
| val | `nag_pade_eval` | `RationalApprox.t * real -> real` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
