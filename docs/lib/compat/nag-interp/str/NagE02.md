# structure NagE02

[NAG Compatibility: Interpolation &amp; Curve/Surface Fitting (E01-E02)](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagE02**

|  |  |
| --- | --- |
| Signature | [`NAG_E02`](../sig/NAG_E02.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/compat/nag/interp/nag\_e02.sml](../../../../../lib/compat/nag/interp/nag_e02.sml) |

## Synopsis

```sml
structure NagE02 :> NAG_E02
```

NAG Mark 31.1 Chapter E02 curve and surface fitting compatibility facade.

## Members

What each means is on [`NAG_E02`](../sig/NAG_E02.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`e02ad`](../sig/NAG_E02.md#val-e02ad) | `{degree : int, domain : (real * real) option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real}` |
| val | [`e02ae`](../sig/NAG_E02.md#val-e02ae) | `ChebFit.poly1d * real -> real` |
| val | [`e02af`](../sig/NAG_E02.md#val-e02af) | `{a : real, b : real, degree : int, f : real -> real} -> ChebFit.poly1d` |
| val | [`e02ag`](../sig/NAG_E02.md#val-e02ag) | `{domain : (real * real) option, maxDegree : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real} vector` |
| val | [`e02ah`](../sig/NAG_E02.md#val-e02ah) | `ChebFit.poly1d -> ChebFit.poly1d` |
| val | [`e02aj`](../sig/NAG_E02.md#val-e02aj) | `ChebFit.poly1d * real -> ChebFit.poly1d` |
| val | [`e02ak`](../sig/NAG_E02.md#val-e02ak) | `ChebFit.poly1d * real -> real` |
| val | [`e02al`](../sig/NAG_E02.md#val-e02al) | `{a : real, b : real, degree : int, f : real -> real, tol : real option} -> {converged : bool, iterations : int, levelError : real, maxError : real, poly : ChebFit.poly1d, referenceErrors : RealVector.vector, referenceNodes : RealVector.vector}` |
| val | [`e02ba`](../sig/NAG_E02.md#val-e02ba) | `{degree : int, interiorKnots : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | [`e02bb`](../sig/NAG_E02.md#val-e02bb) | `BSplineFit.curve * real -> real` |
| val | [`e02bc`](../sig/NAG_E02.md#val-e02bc) | `BSplineFit.curve * int * real -> RealVector.vector` |
| val | [`e02bd`](../sig/NAG_E02.md#val-e02bd) | `BSplineFit.curve * real * real -> real` |
| val | [`e02be`](../sig/NAG_E02.md#val-e02be) | `{degree : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | [`e02bf`](../sig/NAG_E02.md#val-e02bf) | `BSplineFit.curve * real Tensor.t -> real Tensor.t` |
| val | [`e02bg`](../sig/NAG_E02.md#val-e02bg) | `BSplineFit.curve * int * real -> real` |
| val | [`e02ca`](../sig/NAG_E02.md#val-e02ca) | `{degreeX : int, degreeY : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> {poly : ChebFit.poly2d, residualSumSq : real, rmsResidual : real}` |
| val | [`e02cb`](../sig/NAG_E02.md#val-e02cb) | `ChebFit.poly2d * real * real -> real` |
| val | [`e02da`](../sig/NAG_E02.md#val-e02da) | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | [`e02db`](../sig/NAG_E02.md#val-e02db) | `BSplineFit.surface * real * real -> real` |
| val | [`e02dc`](../sig/NAG_E02.md#val-e02dc) | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, xGrid : RealVector.vector, yGrid : RealVector.vector, zGrid : real Tensor.t} -> BSplineFit.surface` |
| val | [`e02dd`](../sig/NAG_E02.md#val-e02dd) | `{degreeX : int, degreeY : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | [`e02de`](../sig/NAG_E02.md#val-e02de) | `BSplineFit.surface * real Tensor.t -> real Tensor.t` |
| val | [`e02df`](../sig/NAG_E02.md#val-e02df) | `BSplineFit.surface * RealVector.vector * RealVector.vector -> real Tensor.t` |
| val | [`e02ga`](../sig/NAG_E02.md#val-e02ga) | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, l1Norm : real, rank : int, residuals : RealVector.vector}` |
| val | [`e02gc`](../sig/NAG_E02.md#val-e02gc) | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, maxError : real, rank : int, residuals : RealVector.vector}` |
| val | [`e02ra`](../sig/NAG_E02.md#val-e02ra) | `{coeffs : RealVector.vector, denDeg : int, numDeg : int} -> RationalApprox.t` |
| val | [`e02rb`](../sig/NAG_E02.md#val-e02rb) | `RationalApprox.t * real -> real` |
| val | [`nag_1d_cheb_deriv`](../sig/NAG_E02.md#val-nag_1d_cheb_deriv) | `ChebFit.poly1d -> ChebFit.poly1d` |
| val | [`nag_1d_cheb_eval`](../sig/NAG_E02.md#val-nag_1d_cheb_eval) | `ChebFit.poly1d * real -> real` |
| val | [`nag_1d_cheb_eval2`](../sig/NAG_E02.md#val-nag_1d_cheb_eval2) | `ChebFit.poly1d * real -> real` |
| val | [`nag_1d_cheb_fit`](../sig/NAG_E02.md#val-nag_1d_cheb_fit) | `{degree : int, domain : (real * real) option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real}` |
| val | [`nag_1d_cheb_fit_degrees`](../sig/NAG_E02.md#val-nag_1d_cheb_fit_degrees) | `{domain : (real * real) option, maxDegree : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> {poly : ChebFit.poly1d, residualSumSq : real, rmsResidual : real} vector` |
| val | [`nag_1d_cheb_interp`](../sig/NAG_E02.md#val-nag_1d_cheb_interp) | `{a : real, b : real, degree : int, f : real -> real} -> ChebFit.poly1d` |
| val | [`nag_1d_cheb_intg`](../sig/NAG_E02.md#val-nag_1d_cheb_intg) | `ChebFit.poly1d * real -> ChebFit.poly1d` |
| val | [`nag_1d_minimax_polynomial`](../sig/NAG_E02.md#val-nag_1d_minimax_polynomial) | `{a : real, b : real, degree : int, f : real -> real, tol : real option} -> {converged : bool, iterations : int, levelError : real, maxError : real, poly : ChebFit.poly1d, referenceErrors : RealVector.vector, referenceNodes : RealVector.vector}` |
| val | [`nag_1d_spline_eval`](../sig/NAG_E02.md#val-nag_1d_spline_eval) | `BSplineFit.curve * real -> real` |
| val | [`nag_1d_spline_eval_deriv`](../sig/NAG_E02.md#val-nag_1d_spline_eval_deriv) | `BSplineFit.curve * int * real -> RealVector.vector` |
| val | [`nag_1d_spline_eval_deriv_order`](../sig/NAG_E02.md#val-nag_1d_spline_eval_deriv_order) | `BSplineFit.curve * int * real -> real` |
| val | [`nag_1d_spline_eval_vec`](../sig/NAG_E02.md#val-nag_1d_spline_eval_vec) | `BSplineFit.curve * real Tensor.t -> real Tensor.t` |
| val | [`nag_1d_spline_fit`](../sig/NAG_E02.md#val-nag_1d_spline_fit) | `{degree : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | [`nag_1d_spline_fit_knots`](../sig/NAG_E02.md#val-nag_1d_spline_fit_knots) | `{degree : int, interiorKnots : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> BSplineFit.curve` |
| val | [`nag_1d_spline_intg`](../sig/NAG_E02.md#val-nag_1d_spline_intg) | `BSplineFit.curve * real * real -> real` |
| val | [`nag_2d_cheb_eval`](../sig/NAG_E02.md#val-nag_2d_cheb_eval) | `ChebFit.poly2d * real * real -> real` |
| val | [`nag_2d_cheb_fit`](../sig/NAG_E02.md#val-nag_2d_cheb_fit) | `{degreeX : int, degreeY : int, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> {poly : ChebFit.poly2d, residualSumSq : real, rmsResidual : real}` |
| val | [`nag_2d_spline_eval`](../sig/NAG_E02.md#val-nag_2d_spline_eval) | `BSplineFit.surface * real * real -> real` |
| val | [`nag_2d_spline_eval_rect`](../sig/NAG_E02.md#val-nag_2d_spline_eval_rect) | `BSplineFit.surface * RealVector.vector * RealVector.vector -> real Tensor.t` |
| val | [`nag_2d_spline_eval_vec`](../sig/NAG_E02.md#val-nag_2d_spline_eval_vec) | `BSplineFit.surface * real Tensor.t -> real Tensor.t` |
| val | [`nag_2d_spline_fit_grid`](../sig/NAG_E02.md#val-nag_2d_spline_fit_grid) | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, xGrid : RealVector.vector, yGrid : RealVector.vector, zGrid : real Tensor.t} -> BSplineFit.surface` |
| val | [`nag_2d_spline_fit_knots`](../sig/NAG_E02.md#val-nag_2d_spline_fit_knots) | `{degreeX : int, degreeY : int, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | [`nag_2d_spline_fit_scat`](../sig/NAG_E02.md#val-nag_2d_spline_fit_scat) | `{degreeX : int, degreeY : int, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector, zs : RealVector.vector} -> BSplineFit.surface` |
| val | [`nag_lin_l1_fit`](../sig/NAG_E02.md#val-nag_lin_l1_fit) | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, l1Norm : real, rank : int, residuals : RealVector.vector}` |
| val | [`nag_lin_linf_fit`](../sig/NAG_E02.md#val-nag_lin_linf_fit) | `{design : real Tensor.t, rhs : RealVector.vector} -> {coeffs : RealVector.vector, iterations : int, maxError : real, rank : int, residuals : RealVector.vector}` |
| val | [`nag_pade_approximant`](../sig/NAG_E02.md#val-nag_pade_approximant) | `{coeffs : RealVector.vector, denDeg : int, numDeg : int} -> RationalApprox.t` |
| val | [`nag_pade_eval`](../sig/NAG_E02.md#val-nag_pade_eval) | `RationalApprox.t * real -> real` |

---

<sub>Generated by runedoc from lib/compat/nag/interp/nag\_e02.sml; do not edit.</sub>
