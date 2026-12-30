# signature BSPLINE_FIT

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BSPLINE_FIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/bspline\_fit\_sig.sml](../../../../../lib/math/interp/bspline_fit_sig.sml) |

## Synopsis

```sml
signature BSPLINE_FIT
structure BSplineFit :> BSPLINE_FIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BSplineFit`](../str/BSplineFit.md) | FITPACK-style 1D B-spline curve and 2D tensor-product B-spline surface fitting: fixed-knot weighted least squares via banded Givens QR with SVD fallback, Dierckx automatic-knot smoothing splines, exact evaluation, arbitrary-order partial derivatives, definite integrals, and shape-constrained B-spline fitting via Goldfarb-Idnani dual active-set QP. | [lib/math/interp/bspline\_fit.sml](../../../../../lib/math/interp/bspline_fit.sml) |

FITPACK-style 1D B-spline curve and 2D tensor-product B-spline surface
fitting: fixed-knot weighted least squares via banded Givens QR with SVD
fallback, Dierckx automatic-knot smoothing splines, exact evaluation,
arbitrary-order partial derivatives, definite integrals, and
shape-constrained B-spline fitting.

**Equivalents** NAG Mark 31.1 `E02` (`e02ba`, `e02bb`, `e02bc`, `e02bd`,
`e02be`, `e02bf`, `e02bg`, `e02da`, `e02db`, `e02dc`, `e02dd`, `e02de`,
`e02df`); SciPy `scipy.interpolate.splrep`, `splev`, `splint`, `bisplrep`,
`bisplev`.

## Contents

[1D B-spline curves](#1d-b-spline-curves) &middot;
[2D tensor-product B-spline surfaces](#2d-tensor-product-b-spline-surfaces)

## Interface

<pre>
signature BSPLINE_FIT =
sig
  type <a href="#type-curve">curve</a>
  type <a href="#type-surface">surface</a>
  datatype <a href="#type-shape_constraint">shape_constraint</a> =
      <a href="#con-nonnegative">NonNegative</a>
    | <a href="#con-monotoneincreasing">MonotoneIncreasing</a>
    | <a href="#con-monotonedecreasing">MonotoneDecreasing</a>
    | <a href="#con-convex">Convex</a>
    | <a href="#con-concave">Concave</a>
    | <a href="#con-clampleft">ClampLeft</a> of {<a href="#fld-clampleft.value">value</a> : real, <a href="#fld-clampleft.deriv">deriv</a> : real option}
    | <a href="#con-clampright">ClampRight</a> of {<a href="#fld-clampright.value">value</a> : real, <a href="#fld-clampright.deriv">deriv</a> : real option}
    | <a href="#con-bounds">Bounds</a> of {<a href="#fld-bounds.lower">lower</a> : real option, <a href="#fld-bounds.upper">upper</a> : real option}
  val <a href="#val-fromknotscoeffs">fromKnotsCoeffs</a> : {
    <a href="#fld-fromknotscoeffs.knots">knots</a> : RealVector.vector,
    <a href="#fld-fromknotscoeffs.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-fromknotscoeffs.degree">degree</a> : int,
    <a href="#fld-fromknotscoeffs.extrap">extrap</a> : Spline.extrap_mode
  } -&gt; curve
  val <a href="#val-fitcurvels">fitCurveLS</a> : {
    <a href="#fld-fitcurvels.xs">xs</a> : RealVector.vector,
    <a href="#fld-fitcurvels.ys">ys</a> : RealVector.vector,
    <a href="#fld-fitcurvels.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fitcurvels.interiorknots">interiorKnots</a> : RealVector.vector,
    <a href="#fld-fitcurvels.degree">degree</a> : int,
    <a href="#fld-fitcurvels.lo">lo</a> : real option,
    <a href="#fld-fitcurvels.hi">hi</a> : real option,
    <a href="#fld-fitcurvels.extrap">extrap</a> : Spline.extrap_mode option,
    <a href="#fld-fitcurvels.limits">limits</a> : InterpLimits.t option
  } -&gt; curve
  val <a href="#val-fitcurvesmooth">fitCurveSmooth</a> : {
    <a href="#fld-fitcurvesmooth.xs">xs</a> : RealVector.vector,
    <a href="#fld-fitcurvesmooth.ys">ys</a> : RealVector.vector,
    <a href="#fld-fitcurvesmooth.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fitcurvesmooth.degree">degree</a> : int,
    <a href="#fld-fitcurvesmooth.smoothing">smoothing</a> : real,
    <a href="#fld-fitcurvesmooth.lo">lo</a> : real option,
    <a href="#fld-fitcurvesmooth.hi">hi</a> : real option,
    <a href="#fld-fitcurvesmooth.maxinteriorknots">maxInteriorKnots</a> : int option,
    <a href="#fld-fitcurvesmooth.extrap">extrap</a> : Spline.extrap_mode option,
    <a href="#fld-fitcurvesmooth.limits">limits</a> : InterpLimits.t option
  } -&gt; curve
  val <a href="#val-fitcurveconstrained">fitCurveConstrained</a> : {
    <a href="#fld-fitcurveconstrained.xs">xs</a> : RealVector.vector,
    <a href="#fld-fitcurveconstrained.ys">ys</a> : RealVector.vector,
    <a href="#fld-fitcurveconstrained.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fitcurveconstrained.interiorknots">interiorKnots</a> : RealVector.vector,
    <a href="#fld-fitcurveconstrained.degree">degree</a> : int,
    <a href="#fld-fitcurveconstrained.lo">lo</a> : real option,
    <a href="#fld-fitcurveconstrained.hi">hi</a> : real option,
    <a href="#fld-fitcurveconstrained.constraints">constraints</a> : shape_constraint list,
    <a href="#fld-fitcurveconstrained.extrap">extrap</a> : Spline.extrap_mode option,
    <a href="#fld-fitcurveconstrained.limits">limits</a> : InterpLimits.t option
  } -&gt; curve
  val <a href="#val-curveknots">curveKnots</a> : curve -&gt; RealVector.vector
  val <a href="#val-curvecoeffs">curveCoeffs</a> : curve -&gt; RealVector.vector
  val <a href="#val-curvedegree">curveDegree</a> : curve -&gt; int
  val <a href="#val-curvedomain">curveDomain</a> : curve -&gt; real * real
  val <a href="#val-curveresidual">curveResidual</a> : curve -&gt; real
  val <a href="#val-evalcurve">evalCurve</a> : curve * real -&gt; real
  val <a href="#val-evalcurvebatch">evalCurveBatch</a> : curve * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-derivcurve">derivCurve</a> : curve * int * real -&gt; real
  val <a href="#val-derivcurveall">derivCurveAll</a> : curve * int * real -&gt; RealVector.vector
  val <a href="#val-integratecurve">integrateCurve</a> : curve * real * real -&gt; real
  val <a href="#val-surfacefromknotscoeffs">surfaceFromKnotsCoeffs</a> : {
    <a href="#fld-surfacefromknotscoeffs.knotsx">knotsX</a> : RealVector.vector,
    <a href="#fld-surfacefromknotscoeffs.knotsy">knotsY</a> : RealVector.vector,
    <a href="#fld-surfacefromknotscoeffs.coeffs">coeffs</a> : Tensor.f64,
    <a href="#fld-surfacefromknotscoeffs.degreex">degreeX</a> : int,
    <a href="#fld-surfacefromknotscoeffs.degreey">degreeY</a> : int,
    <a href="#fld-surfacefromknotscoeffs.extrap">extrap</a> : Spline.extrap_mode
  } -&gt; surface
  val <a href="#val-fitsurfacels">fitSurfaceLS</a> : {
    <a href="#fld-fitsurfacels.xs">xs</a> : RealVector.vector,
    <a href="#fld-fitsurfacels.ys">ys</a> : RealVector.vector,
    <a href="#fld-fitsurfacels.zs">zs</a> : RealVector.vector,
    <a href="#fld-fitsurfacels.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fitsurfacels.interiorknotsx">interiorKnotsX</a> : RealVector.vector,
    <a href="#fld-fitsurfacels.interiorknotsy">interiorKnotsY</a> : RealVector.vector,
    <a href="#fld-fitsurfacels.degreex">degreeX</a> : int,
    <a href="#fld-fitsurfacels.degreey">degreeY</a> : int,
    <a href="#fld-fitsurfacels.xrange">xRange</a> : (real * real) option,
    <a href="#fld-fitsurfacels.yrange">yRange</a> : (real * real) option,
    <a href="#fld-fitsurfacels.extrap">extrap</a> : Spline.extrap_mode option,
    <a href="#fld-fitsurfacels.limits">limits</a> : InterpLimits.t option
  } -&gt; surface
  val <a href="#val-fitsurfacegridls">fitSurfaceGridLS</a> : {
    <a href="#fld-fitsurfacegridls.xgrid">xGrid</a> : RealVector.vector,
    <a href="#fld-fitsurfacegridls.ygrid">yGrid</a> : RealVector.vector,
    <a href="#fld-fitsurfacegridls.zgrid">zGrid</a> : Tensor.f64,
    <a href="#fld-fitsurfacegridls.weightsx">weightsX</a> : RealVector.vector option,
    <a href="#fld-fitsurfacegridls.weightsy">weightsY</a> : RealVector.vector option,
    <a href="#fld-fitsurfacegridls.interiorknotsx">interiorKnotsX</a> : RealVector.vector,
    <a href="#fld-fitsurfacegridls.interiorknotsy">interiorKnotsY</a> : RealVector.vector,
    <a href="#fld-fitsurfacegridls.degreex">degreeX</a> : int,
    <a href="#fld-fitsurfacegridls.degreey">degreeY</a> : int,
    <a href="#fld-fitsurfacegridls.extrap">extrap</a> : Spline.extrap_mode option,
    <a href="#fld-fitsurfacegridls.limits">limits</a> : InterpLimits.t option
  } -&gt; surface
  val <a href="#val-fitsurfacesmooth">fitSurfaceSmooth</a> : {
    <a href="#fld-fitsurfacesmooth.xs">xs</a> : RealVector.vector,
    <a href="#fld-fitsurfacesmooth.ys">ys</a> : RealVector.vector,
    <a href="#fld-fitsurfacesmooth.zs">zs</a> : RealVector.vector,
    <a href="#fld-fitsurfacesmooth.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fitsurfacesmooth.degreex">degreeX</a> : int,
    <a href="#fld-fitsurfacesmooth.degreey">degreeY</a> : int,
    <a href="#fld-fitsurfacesmooth.smoothing">smoothing</a> : real,
    <a href="#fld-fitsurfacesmooth.xrange">xRange</a> : (real * real) option,
    <a href="#fld-fitsurfacesmooth.yrange">yRange</a> : (real * real) option,
    <a href="#fld-fitsurfacesmooth.maxinteriorknotsx">maxInteriorKnotsX</a> : int option,
    <a href="#fld-fitsurfacesmooth.maxinteriorknotsy">maxInteriorKnotsY</a> : int option,
    <a href="#fld-fitsurfacesmooth.extrap">extrap</a> : Spline.extrap_mode option,
    <a href="#fld-fitsurfacesmooth.limits">limits</a> : InterpLimits.t option
  } -&gt; surface
  val <a href="#val-surfaceknotsx">surfaceKnotsX</a> : surface -&gt; RealVector.vector
  val <a href="#val-surfaceknotsy">surfaceKnotsY</a> : surface -&gt; RealVector.vector
  val <a href="#val-surfacecoeffs">surfaceCoeffs</a> : surface -&gt; Tensor.f64
  val <a href="#val-surfacedegrees">surfaceDegrees</a> : surface -&gt; int * int
  val <a href="#val-surfacedomain">surfaceDomain</a> : surface -&gt; (real * real) * (real * real)
  val <a href="#val-surfaceresidual">surfaceResidual</a> : surface -&gt; real
  val <a href="#val-evalsurface">evalSurface</a> : surface * real * real -&gt; real
  val <a href="#val-evalsurfacebatch">evalSurfaceBatch</a> : surface * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-evalsurfacegrid">evalSurfaceGrid</a> : surface * RealVector.vector * RealVector.vector -&gt; Tensor.f64
  val <a href="#val-derivsurface">derivSurface</a> : surface * {<a href="#fld-derivsurface.dx">dx</a> : int, <a href="#fld-derivsurface.dy">dy</a> : int} * (real * real) -&gt; real
  val <a href="#val-gradsurface">gradSurface</a> : surface * (real * real) -&gt; real * real
  val <a href="#val-integratesurface">integrateSurface</a> : surface * {<a href="#fld-integratesurface.xlo">xLo</a> : real, <a href="#fld-integratesurface.xhi">xHi</a> : real, <a href="#fld-integratesurface.ylo">yLo</a> : real, <a href="#fld-integratesurface.yhi">yHi</a> : real} -&gt; real
end
</pre>

### <a name="type-curve"></a>`curve`

```sml
type curve
```

Immutable 1D B-spline curve handle.

### <a name="type-surface"></a>`surface`

```sml
type surface
```

Immutable 2D tensor-product B-spline surface handle.

### <a name="type-shape_constraint"></a>`shape_constraint`

```sml
datatype shape_constraint =
    NonNegative
  | MonotoneIncreasing
  | MonotoneDecreasing
  | Convex
  | Concave
  | ClampLeft of {value : real, deriv : real option}
  | ClampRight of {value : real, deriv : real option}
  | Bounds of {lower : real option, upper : real option}
```

Linear or shape constraint applied to 1D B-spline coefficients in [`fitCurveConstrained`](#val-fitcurveconstrained).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nonnegative"></a>`NonNegative` |  | Enforce `s(x) >= 0` everywhere via `c_j >= 0`. |
| <a name="con-monotoneincreasing"></a>`MonotoneIncreasing` |  | Enforce `s'(x) >= 0` everywhere via `c_{j+1} >= c_j`. |
| <a name="con-monotonedecreasing"></a>`MonotoneDecreasing` |  | Enforce `s'(x) <= 0` everywhere via `c_{j+1} <= c_j`. |
| <a name="con-convex"></a>`Convex` |  | Enforce `s''(x) >= 0` everywhere for degree `>= 2`. |
| <a name="con-concave"></a>`Concave` |  | Enforce `s''(x) <= 0` everywhere for degree `>= 2`. |
| <a name="con-clampleft"></a>`ClampLeft` | `{value : real, deriv : real option}` | Fix left endpoint value and optional slope. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clampleft.value"></a>`value` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clampleft.deriv"></a>`deriv` | `real option` |  |
| <a name="con-clampright"></a>`ClampRight` | `{value : real, deriv : real option}` | Fix right endpoint value and optional slope. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clampright.value"></a>`value` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-clampright.deriv"></a>`deriv` | `real option` |  |
| <a name="con-bounds"></a>`Bounds` | `{lower : real option, upper : real option}` | Enforce constant lower and/or upper control bounds. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bounds.lower"></a>`lower` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bounds.upper"></a>`upper` | `real option` |  |

## 1D B-spline curves

### <a name="val-fromknotscoeffs"></a>`fromKnotsCoeffs`

```sml
val fromKnotsCoeffs : {
  knots : RealVector.vector,
  coeffs : RealVector.vector,
  degree : int,
  extrap : Spline.extrap_mode
} -> curve
```

`fromKnotsCoeffs cfg` wraps an existing validated knot vector and coefficient vector as a [`curve`](#type-curve).

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid knots, degree, or coefficient length mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromknotscoeffs.knots"></a>`knots` | `RealVector.vector` |  |
| <a name="fld-fromknotscoeffs.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-fromknotscoeffs.degree"></a>`degree` | `int` |  |
| <a name="fld-fromknotscoeffs.extrap"></a>`extrap` | `Spline.extrap_mode` |  |

### <a name="val-fitcurvels"></a>`fitCurveLS`

```sml
val fitCurveLS : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnots : RealVector.vector,
  degree : int,
  lo : real option,
  hi : real option,
  extrap : Spline.extrap_mode option,
  limits : InterpLimits.t option
} -> curve
```

`fitCurveLS cfg` fits a fixed-knot weighted least-squares 1D B-spline curve via banded Givens QR with SVD fallback.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on mismatched lengths, non-positive weights, invalid degree/knots, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e02ba`; SciPy `LSQUnivariateSpline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcurvels.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fitcurvels.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fitcurvels.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fitcurvels.interiorknots"></a>`interiorKnots` | `RealVector.vector` |  |
| <a name="fld-fitcurvels.degree"></a>`degree` | `int` |  |
| <a name="fld-fitcurvels.lo"></a>`lo` | `real option` |  |
| <a name="fld-fitcurvels.hi"></a>`hi` | `real option` |  |
| <a name="fld-fitcurvels.extrap"></a>`extrap` | `Spline.extrap_mode option` |  |
| <a name="fld-fitcurvels.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fitcurvesmooth"></a>`fitCurveSmooth`

```sml
val fitCurveSmooth : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  smoothing : real,
  lo : real option,
  hi : real option,
  maxInteriorKnots : int option,
  extrap : Spline.extrap_mode option,
  limits : InterpLimits.t option
} -> curve
```

`fitCurveSmooth cfg` computes a Dierckx FITPACK automatic-knot smoothing 1D B-spline with weighted residual at most `smoothing`.

Selects interior knots adaptively and solves for the smoothing parameter by rational interpolation.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on negative `smoothing`, invalid inputs, insufficient data, non-convergence, or exceeded limits.

**Equivalents** NAG `e02be`; SciPy `splrep`, `UnivariateSpline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcurvesmooth.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fitcurvesmooth.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fitcurvesmooth.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fitcurvesmooth.degree"></a>`degree` | `int` |  |
| <a name="fld-fitcurvesmooth.smoothing"></a>`smoothing` | `real` |  |
| <a name="fld-fitcurvesmooth.lo"></a>`lo` | `real option` |  |
| <a name="fld-fitcurvesmooth.hi"></a>`hi` | `real option` |  |
| <a name="fld-fitcurvesmooth.maxinteriorknots"></a>`maxInteriorKnots` | `int option` |  |
| <a name="fld-fitcurvesmooth.extrap"></a>`extrap` | `Spline.extrap_mode option` |  |
| <a name="fld-fitcurvesmooth.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fitcurveconstrained"></a>`fitCurveConstrained`

```sml
val fitCurveConstrained : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnots : RealVector.vector,
  degree : int,
  lo : real option,
  hi : real option,
  constraints : shape_constraint list,
  extrap : Spline.extrap_mode option,
  limits : InterpLimits.t option
} -> curve
```

`fitCurveConstrained cfg` fits a weighted least-squares 1D B-spline curve subject to `constraints` via active-set QP.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on infeasible constraints, invalid inputs, non-convergence, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitcurveconstrained.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fitcurveconstrained.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fitcurveconstrained.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fitcurveconstrained.interiorknots"></a>`interiorKnots` | `RealVector.vector` |  |
| <a name="fld-fitcurveconstrained.degree"></a>`degree` | `int` |  |
| <a name="fld-fitcurveconstrained.lo"></a>`lo` | `real option` |  |
| <a name="fld-fitcurveconstrained.hi"></a>`hi` | `real option` |  |
| <a name="fld-fitcurveconstrained.constraints"></a>`constraints` | `shape_constraint list` |  |
| <a name="fld-fitcurveconstrained.extrap"></a>`extrap` | `Spline.extrap_mode option` |  |
| <a name="fld-fitcurveconstrained.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-curveknots"></a>`curveKnots`

```sml
val curveKnots : curve -> RealVector.vector
```

`curveKnots c` returns the full clamped knot vector of `c`.

### <a name="val-curvecoeffs"></a>`curveCoeffs`

```sml
val curveCoeffs : curve -> RealVector.vector
```

`curveCoeffs c` returns the B-spline control coefficients of `c`.

### <a name="val-curvedegree"></a>`curveDegree`

```sml
val curveDegree : curve -> int
```

`curveDegree c` returns the polynomial degree `k` of `c`.

### <a name="val-curvedomain"></a>`curveDomain`

```sml
val curveDomain : curve -> real * real
```

`curveDomain c` returns the boundary knot interval `(tLo, tHi)` of `c`.

### <a name="val-curveresidual"></a>`curveResidual`

```sml
val curveResidual : curve -> real
```

`curveResidual c` returns the weighted squared residual sum of `c` at fit time (`0.0` for [`fromKnotsCoeffs`](#val-fromknotscoeffs)).

### <a name="val-evalcurve"></a>`evalCurve`

```sml
val evalCurve : curve * real -> real
```

`evalCurve (c, x)` evaluates 1D B-spline `c` at `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` is non-finite.

**Equivalents** NAG `e02bb`; SciPy `splev`.

### <a name="val-evalcurvebatch"></a>`evalCurveBatch`

```sml
val evalCurveBatch : curve * Tensor.f64 -> Tensor.f64
```

`evalCurveBatch (c, xs)` evaluates `c` at every element of `f64` tensor `xs`, preserving shape.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if any element of `xs` is non-finite.

**Equivalents** NAG `e02bf`.

### <a name="val-derivcurve"></a>`derivCurve`

```sml
val derivCurve : curve * int * real -> real
```

`derivCurve (c, order, x)` evaluates the `order`\-th derivative of `c` at `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `order < 0` or `x` is non-finite.

**Equivalents** NAG `e02bg`.

### <a name="val-derivcurveall"></a>`derivCurveAll`

```sml
val derivCurveAll : curve * int * real -> RealVector.vector
```

`derivCurveAll (c, maxOrder, x)` evaluates derivatives of orders `0 .. maxOrder` of `c` at `x`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `maxOrder < 0` or `x` is non-finite.

**Equivalents** NAG `e02bc`.

### <a name="val-integratecurve"></a>`integrateCurve`

```sml
val integrateCurve : curve * real * real -> real
```

`integrateCurve (c, a, b)` computes the exact definite integral of `c` over `[a, b]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `a` or `b` is non-finite.

**Equivalents** NAG `e02bd`; SciPy `splint`.

## 2D tensor-product B-spline surfaces

### <a name="val-surfacefromknotscoeffs"></a>`surfaceFromKnotsCoeffs`

```sml
val surfaceFromKnotsCoeffs : {
  knotsX : RealVector.vector,
  knotsY : RealVector.vector,
  coeffs : Tensor.f64,
  degreeX : int,
  degreeY : int,
  extrap : Spline.extrap_mode
} -> surface
```

`surfaceFromKnotsCoeffs cfg` wraps validated 2D knot vectors and `[nx, ny]` coefficient matrix as a [`surface`](#type-surface).

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid knots, degrees, or coefficient shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-surfacefromknotscoeffs.knotsx"></a>`knotsX` | `RealVector.vector` |  |
| <a name="fld-surfacefromknotscoeffs.knotsy"></a>`knotsY` | `RealVector.vector` |  |
| <a name="fld-surfacefromknotscoeffs.coeffs"></a>`coeffs` | `Tensor.f64` |  |
| <a name="fld-surfacefromknotscoeffs.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-surfacefromknotscoeffs.degreey"></a>`degreeY` | `int` |  |
| <a name="fld-surfacefromknotscoeffs.extrap"></a>`extrap` | `Spline.extrap_mode` |  |

### <a name="val-fitsurfacels"></a>`fitSurfaceLS`

```sml
val fitSurfaceLS : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnotsX : RealVector.vector,
  interiorKnotsY : RealVector.vector,
  degreeX : int,
  degreeY : int,
  xRange : (real * real) option,
  yRange : (real * real) option,
  extrap : Spline.extrap_mode option,
  limits : InterpLimits.t option
} -> surface
```

`fitSurfaceLS cfg` fits a fixed-knot weighted least-squares 2D B-spline surface to scattered `(xs, ys, zs)` data.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on mismatched lengths, invalid knots/degrees, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e02da`; SciPy `LSQBivariateSpline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsurfacels.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fitsurfacels.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fitsurfacels.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-fitsurfacels.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fitsurfacels.interiorknotsx"></a>`interiorKnotsX` | `RealVector.vector` |  |
| <a name="fld-fitsurfacels.interiorknotsy"></a>`interiorKnotsY` | `RealVector.vector` |  |
| <a name="fld-fitsurfacels.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-fitsurfacels.degreey"></a>`degreeY` | `int` |  |
| <a name="fld-fitsurfacels.xrange"></a>`xRange` | `(real * real) option` |  |
| <a name="fld-fitsurfacels.yrange"></a>`yRange` | `(real * real) option` |  |
| <a name="fld-fitsurfacels.extrap"></a>`extrap` | `Spline.extrap_mode option` |  |
| <a name="fld-fitsurfacels.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fitsurfacegridls"></a>`fitSurfaceGridLS`

```sml
val fitSurfaceGridLS : {
  xGrid : RealVector.vector,
  yGrid : RealVector.vector,
  zGrid : Tensor.f64,
  weightsX : RealVector.vector option,
  weightsY : RealVector.vector option,
  interiorKnotsX : RealVector.vector,
  interiorKnotsY : RealVector.vector,
  degreeX : int,
  degreeY : int,
  extrap : Spline.extrap_mode option,
  limits : InterpLimits.t option
} -> surface
```

`fitSurfaceGridLS cfg` fits a fixed-knot weighted least-squares 2D B-spline surface on rectangular grid `xGrid x yGrid`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, unsorted grids, invalid knots/degrees, or exceeded limits.

**Equivalents** NAG `e02dc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsurfacegridls.xgrid"></a>`xGrid` | `RealVector.vector` |  |
| <a name="fld-fitsurfacegridls.ygrid"></a>`yGrid` | `RealVector.vector` |  |
| <a name="fld-fitsurfacegridls.zgrid"></a>`zGrid` | `Tensor.f64` |  |
| <a name="fld-fitsurfacegridls.weightsx"></a>`weightsX` | `RealVector.vector option` |  |
| <a name="fld-fitsurfacegridls.weightsy"></a>`weightsY` | `RealVector.vector option` |  |
| <a name="fld-fitsurfacegridls.interiorknotsx"></a>`interiorKnotsX` | `RealVector.vector` |  |
| <a name="fld-fitsurfacegridls.interiorknotsy"></a>`interiorKnotsY` | `RealVector.vector` |  |
| <a name="fld-fitsurfacegridls.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-fitsurfacegridls.degreey"></a>`degreeY` | `int` |  |
| <a name="fld-fitsurfacegridls.extrap"></a>`extrap` | `Spline.extrap_mode option` |  |
| <a name="fld-fitsurfacegridls.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fitsurfacesmooth"></a>`fitSurfaceSmooth`

```sml
val fitSurfaceSmooth : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  degreeX : int,
  degreeY : int,
  smoothing : real,
  xRange : (real * real) option,
  yRange : (real * real) option,
  maxInteriorKnotsX : int option,
  maxInteriorKnotsY : int option,
  extrap : Spline.extrap_mode option,
  limits : InterpLimits.t option
} -> surface
```

`fitSurfaceSmooth cfg` computes a Dierckx FITPACK automatic-knot smoothing 2D B-spline surface with weighted residual at most `smoothing`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on negative `smoothing`, invalid inputs, insufficient data, or exceeded limits.

**Equivalents** NAG `e02dd`; SciPy `bisplrep`, `SmoothBivariateSpline`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitsurfacesmooth.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fitsurfacesmooth.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fitsurfacesmooth.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-fitsurfacesmooth.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fitsurfacesmooth.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-fitsurfacesmooth.degreey"></a>`degreeY` | `int` |  |
| <a name="fld-fitsurfacesmooth.smoothing"></a>`smoothing` | `real` |  |
| <a name="fld-fitsurfacesmooth.xrange"></a>`xRange` | `(real * real) option` |  |
| <a name="fld-fitsurfacesmooth.yrange"></a>`yRange` | `(real * real) option` |  |
| <a name="fld-fitsurfacesmooth.maxinteriorknotsx"></a>`maxInteriorKnotsX` | `int option` |  |
| <a name="fld-fitsurfacesmooth.maxinteriorknotsy"></a>`maxInteriorKnotsY` | `int option` |  |
| <a name="fld-fitsurfacesmooth.extrap"></a>`extrap` | `Spline.extrap_mode option` |  |
| <a name="fld-fitsurfacesmooth.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-surfaceknotsx"></a>`surfaceKnotsX`

```sml
val surfaceKnotsX : surface -> RealVector.vector
```

`surfaceKnotsX s` returns the X-axis full knot vector of `s`.

### <a name="val-surfaceknotsy"></a>`surfaceKnotsY`

```sml
val surfaceKnotsY : surface -> RealVector.vector
```

`surfaceKnotsY s` returns the Y-axis full knot vector of `s`.

### <a name="val-surfacecoeffs"></a>`surfaceCoeffs`

```sml
val surfaceCoeffs : surface -> Tensor.f64
```

`surfaceCoeffs s` returns the `[nx, ny]` B-spline coefficient tensor of `s`.

### <a name="val-surfacedegrees"></a>`surfaceDegrees`

```sml
val surfaceDegrees : surface -> int * int
```

`surfaceDegrees s` returns `(degreeX, degreeY)` of `s`.

### <a name="val-surfacedomain"></a>`surfaceDomain`

```sml
val surfaceDomain : surface -> (real * real) * (real * real)
```

`surfaceDomain s` returns `((xLo, xHi), (yLo, yHi))` of `s`.

### <a name="val-surfaceresidual"></a>`surfaceResidual`

```sml
val surfaceResidual : surface -> real
```

`surfaceResidual s` returns the weighted squared residual sum of `s` at fit time.

### <a name="val-evalsurface"></a>`evalSurface`

```sml
val evalSurface : surface * real * real -> real
```

`evalSurface (s, x, y)` evaluates 2D B-spline surface `s` at `(x, y)`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` or `y` is non-finite.

**Equivalents** NAG `e02db`; SciPy `bisplev`.

### <a name="val-evalsurfacebatch"></a>`evalSurfaceBatch`

```sml
val evalSurfaceBatch : surface * Tensor.f64 -> Tensor.f64
```

`evalSurfaceBatch (s, points)` evaluates `s` over `[..., 2]` tensor `points`, returning shape `[...]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch or non-finite inputs.

**Equivalents** NAG `e02de`.

### <a name="val-evalsurfacegrid"></a>`evalSurfaceGrid`

```sml
val evalSurfaceGrid : surface * RealVector.vector * RealVector.vector -> Tensor.f64
```

`evalSurfaceGrid (s, xs, ys)` evaluates `s` on the separable grid `xs x ys`, returning shape `[length xs, length ys]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on non-finite grid coordinates.

**Equivalents** NAG `e02df`.

### <a name="val-derivsurface"></a>`derivSurface`

```sml
val derivSurface : surface * {dx : int, dy : int} * (real * real) -> real
```

`derivSurface (s, {dx, dy}, (x, y))` evaluates the mixed partial derivative `d^(dx+dy) s / (dx^dx dy^dy)` at `(x, y)`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `dx < 0`, `dy < 0`, or `(x, y)` is non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-derivsurface.dx"></a>`dx` | `int` |  |
| <a name="fld-derivsurface.dy"></a>`dy` | `int` |  |

### <a name="val-gradsurface"></a>`gradSurface`

```sml
val gradSurface : surface * (real * real) -> real * real
```

`gradSurface (s, (x, y))` returns the analytical gradient `(ds/dx, ds/dy)` at `(x, y)`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `x` or `y` is non-finite.

### <a name="val-integratesurface"></a>`integrateSurface`

```sml
val integrateSurface : surface * {xLo : real, xHi : real, yLo : real, yHi : real} -> real
```

`integrateSurface (s, {xLo, xHi, yLo, yHi})` computes the exact double integral of `s` over `[xLo, xHi] x [yLo, yHi]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on non-finite bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-integratesurface.xlo"></a>`xLo` | `real` |  |
| <a name="fld-integratesurface.xhi"></a>`xHi` | `real` |  |
| <a name="fld-integratesurface.ylo"></a>`yLo` | `real` |  |
| <a name="fld-integratesurface.yhi"></a>`yHi` | `real` |  |

---

<sub>Generated by runedoc from lib/math/interp/bspline\_fit\_sig.sml; do not edit.</sub>
