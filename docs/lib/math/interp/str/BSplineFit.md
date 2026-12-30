# structure BSplineFit

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **BSplineFit**

|  |  |
| --- | --- |
| Signature | [`BSPLINE_FIT`](../sig/BSPLINE_FIT.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/math/interp/bspline\_fit.sml](../../../../../lib/math/interp/bspline_fit.sml) |

## Synopsis

```sml
structure BSplineFit :> BSPLINE_FIT
```

FITPACK-style 1D B-spline curve and 2D tensor-product B-spline surface
fitting: fixed-knot weighted least squares via banded Givens QR with SVD
fallback, Dierckx automatic-knot smoothing splines, exact evaluation,
arbitrary-order partial derivatives, definite integrals, and
shape-constrained B-spline fitting via Goldfarb-Idnani dual active-set QP.

## Members

What each means is on [`BSPLINE_FIT`](../sig/BSPLINE_FIT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`curve`](../sig/BSPLINE_FIT.md#type-curve) | *a type of its own* |
| datatype | [`shape_constraint`](../sig/BSPLINE_FIT.md#type-shape_constraint) | `NonNegative` &#124; `MonotoneIncreasing` &#124; `MonotoneDecreasing` &#124; `Convex` &#124; `Concave` &#124; `ClampLeft` &#124; `ClampRight` &#124; `Bounds` |
| type | [`surface`](../sig/BSPLINE_FIT.md#type-surface) | *a type of its own* |
| val | [`curveCoeffs`](../sig/BSPLINE_FIT.md#val-curvecoeffs) | `curve -> RealVector.vector` |
| val | [`curveDegree`](../sig/BSPLINE_FIT.md#val-curvedegree) | `curve -> int` |
| val | [`curveDomain`](../sig/BSPLINE_FIT.md#val-curvedomain) | `curve -> real * real` |
| val | [`curveKnots`](../sig/BSPLINE_FIT.md#val-curveknots) | `curve -> RealVector.vector` |
| val | [`curveResidual`](../sig/BSPLINE_FIT.md#val-curveresidual) | `curve -> real` |
| val | [`derivCurve`](../sig/BSPLINE_FIT.md#val-derivcurve) | `curve * int * real -> real` |
| val | [`derivCurveAll`](../sig/BSPLINE_FIT.md#val-derivcurveall) | `curve * int * real -> RealVector.vector` |
| val | [`derivSurface`](../sig/BSPLINE_FIT.md#val-derivsurface) | `surface * {dx : int, dy : int} * (real * real) -> real` |
| val | [`evalCurve`](../sig/BSPLINE_FIT.md#val-evalcurve) | `curve * real -> real` |
| val | [`evalCurveBatch`](../sig/BSPLINE_FIT.md#val-evalcurvebatch) | `curve * real Tensor.t -> real Tensor.t` |
| val | [`evalSurface`](../sig/BSPLINE_FIT.md#val-evalsurface) | `surface * real * real -> real` |
| val | [`evalSurfaceBatch`](../sig/BSPLINE_FIT.md#val-evalsurfacebatch) | `surface * real Tensor.t -> real Tensor.t` |
| val | [`evalSurfaceGrid`](../sig/BSPLINE_FIT.md#val-evalsurfacegrid) | `surface * RealVector.vector * RealVector.vector -> real Tensor.t` |
| val | [`fitCurveConstrained`](../sig/BSPLINE_FIT.md#val-fitcurveconstrained) | `{constraints : shape_constraint list, degree : int, extrap : Spline.extrap_mode option, hi : real option, interiorKnots : RealVector.vector, limits : {maxCells : IntInf.int, maxDegree : int, maxDim : int, maxIter : int, maxKnots : int, maxNodes : int} option, lo : real option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> curve` |
| val | [`fitCurveLS`](../sig/BSPLINE_FIT.md#val-fitcurvels) | `{degree : int, extrap : Spline.extrap_mode option, hi : real option, interiorKnots : RealVector.vector, limits : {maxCells : IntInf.int, maxDegree : int, maxDim : int, maxIter : int, maxKnots : int, maxNodes : int} option, lo : real option, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> curve` |
| val | [`fitCurveSmooth`](../sig/BSPLINE_FIT.md#val-fitcurvesmooth) | `{degree : int, extrap : Spline.extrap_mode option, hi : real option, limits : {maxCells : IntInf.int, maxDegree : int, maxDim : int, maxIter : int, maxKnots : int, maxNodes : int} option, lo : real option, maxInteriorKnots : int option, smoothing : real, weights : RealVector.vector option, xs : RealVector.vector, ys : RealVector.vector} -> curve` |
| val | [`fitSurfaceGridLS`](../sig/BSPLINE_FIT.md#val-fitsurfacegridls) | `{degreeX : int, degreeY : int, extrap : Spline.extrap_mode option, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, limits : {maxCells : IntInf.int, maxDegree : int, maxDim : int, maxIter : int, maxKnots : int, maxNodes : int} option, weightsX : RealVector.vector option, weightsY : RealVector.vector option, xGrid : RealVector.vector, yGrid : RealVector.vector, zGrid : real Tensor.t} -> surface` |
| val | [`fitSurfaceLS`](../sig/BSPLINE_FIT.md#val-fitsurfacels) | `{degreeX : int, degreeY : int, extrap : Spline.extrap_mode option, interiorKnotsX : RealVector.vector, interiorKnotsY : RealVector.vector, limits : {maxCells : IntInf.int, maxDegree : int, maxDim : int, maxIter : int, maxKnots : int, maxNodes : int} option, weights : RealVector.vector option, xRange : (real * real) option, xs : RealVector.vector, yRange : (real * real) option, ys : RealVector.vector, zs : RealVector.vector} -> surface` |
| val | [`fitSurfaceSmooth`](../sig/BSPLINE_FIT.md#val-fitsurfacesmooth) | `{degreeX : int, degreeY : int, extrap : Spline.extrap_mode option, limits : {maxCells : IntInf.int, maxDegree : int, maxDim : int, maxIter : int, maxKnots : int, maxNodes : int} option, maxInteriorKnotsX : int option, maxInteriorKnotsY : int option, smoothing : real, weights : RealVector.vector option, xRange : (real * real) option, xs : RealVector.vector, yRange : (real * real) option, ys : RealVector.vector, zs : RealVector.vector} -> surface` |
| val | [`fromKnotsCoeffs`](../sig/BSPLINE_FIT.md#val-fromknotscoeffs) | `{coeffs : RealVector.vector, degree : int, extrap : Spline.extrap_mode, knots : RealVector.vector} -> curve` |
| val | [`gradSurface`](../sig/BSPLINE_FIT.md#val-gradsurface) | `surface * (real * real) -> real * real` |
| val | [`integrateCurve`](../sig/BSPLINE_FIT.md#val-integratecurve) | `curve * real * real -> real` |
| val | [`integrateSurface`](../sig/BSPLINE_FIT.md#val-integratesurface) | `surface * {xHi : real, xLo : real, yHi : real, yLo : real} -> real` |
| val | [`surfaceCoeffs`](../sig/BSPLINE_FIT.md#val-surfacecoeffs) | `surface -> real Tensor.t` |
| val | [`surfaceDegrees`](../sig/BSPLINE_FIT.md#val-surfacedegrees) | `surface -> int * int` |
| val | [`surfaceDomain`](../sig/BSPLINE_FIT.md#val-surfacedomain) | `surface -> (real * real) * (real * real)` |
| val | [`surfaceFromKnotsCoeffs`](../sig/BSPLINE_FIT.md#val-surfacefromknotscoeffs) | `{coeffs : real Tensor.t, degreeX : int, degreeY : int, extrap : Spline.extrap_mode, knotsX : RealVector.vector, knotsY : RealVector.vector} -> surface` |
| val | [`surfaceKnotsX`](../sig/BSPLINE_FIT.md#val-surfaceknotsx) | `surface -> RealVector.vector` |
| val | [`surfaceKnotsY`](../sig/BSPLINE_FIT.md#val-surfaceknotsy) | `surface -> RealVector.vector` |
| val | [`surfaceResidual`](../sig/BSPLINE_FIT.md#val-surfaceresidual) | `surface -> real` |

---

<sub>Generated by runedoc from lib/math/interp/bspline\_fit.sml; do not edit.</sub>
