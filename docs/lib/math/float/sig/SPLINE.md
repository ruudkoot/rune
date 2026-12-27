# signature SPLINE

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **SPLINE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/math/float/spline\_sig.sml](../../../../../lib/math/float/spline_sig.sml) |

## Synopsis

```sml
signature SPLINE
structure Spline :> SPLINE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Spline`](../str/Spline.md) |  | [lib/math/float/spline.sml](../../../../../lib/math/float/spline.sml) |

Piecewise cubic interpolants and Cox-de Boor B-spline / natural cubic regression bases.

Provides natural, clamped, not-a-knot, Fritsch-Carlson monotone PCHIP, and
Akima cubic splines alongside B-spline and natural cubic regression bases
shared by `lib/stats` (`StatsFormula`, `Gam`) and `lib/ml` (`MlPreproc`),
unified on [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error).

**Equivalents** SciPy `scipy.interpolate` (`CubicSpline`, `PchipInterpolator`,
`Akima1DInterpolator`, `BSpline.design_matrix`); R `splines::bs`, `splines::ns`.

## Contents

[Interpolating splines](#interpolating-splines) &middot;
[B-spline and natural cubic regression bases](#b-spline-and-natural-cubic-regression-bases)

## Interface

<pre>
signature SPLINE =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-naturalcubic">NaturalCubic</a>
    | <a href="#con-clampedcubic">ClampedCubic</a> of real * real
    | <a href="#con-notaknotcubic">NotAKnotCubic</a>
    | <a href="#con-monotonepchip">MonotonePchip</a>
    | <a href="#con-akima">Akima</a>
  val <a href="#val-fit">fit</a> : kind -&gt; real vector * real vector -&gt; t
  val <a href="#val-domain">domain</a> : t -&gt; real * real
  val <a href="#val-eval">eval</a> : t * real -&gt; real
  val <a href="#val-deriv">deriv</a> : t * real -&gt; real
  val <a href="#val-secondderiv">secondDeriv</a> : t * real -&gt; real
  val <a href="#val-sample">sample</a> : t * int -&gt; (real * real) vector
  datatype <a href="#type-extrap_mode">extrap_mode</a> =
      <a href="#con-extrapzero">ExtrapZero</a>
    | <a href="#con-extrapclamp">ExtrapClamp</a>
    | <a href="#con-extraplinear">ExtrapLinear</a>
    | <a href="#con-extrapperiodic">ExtrapPeriodic</a>
  val <a href="#val-clampedknotvector">clampedKnotVector</a> : {
    <a href="#fld-clampedknotvector.interiorknots">interiorKnots</a> : real vector,
    <a href="#fld-clampedknotvector.degree">degree</a> : int,
    <a href="#fld-clampedknotvector.lo">lo</a> : real,
    <a href="#fld-clampedknotvector.hi">hi</a> : real
  } -&gt; real vector
  val <a href="#val-bsplinebasis">bsplineBasis</a> : {
    <a href="#fld-bsplinebasis.knots">knots</a> : real vector,
    <a href="#fld-bsplinebasis.degree">degree</a> : int,
    <a href="#fld-bsplinebasis.extrap">extrap</a> : extrap_mode
  } -&gt; real -&gt; real vector
  val <a href="#val-bsplinebasisandderivs">bsplineBasisAndDerivs</a> : {
    <a href="#fld-bsplinebasisandderivs.knots">knots</a> : real vector,
    <a href="#fld-bsplinebasisandderivs.degree">degree</a> : int,
    <a href="#fld-bsplinebasisandderivs.maxderiv">maxDeriv</a> : int,
    <a href="#fld-bsplinebasisandderivs.extrap">extrap</a> : extrap_mode
  } -&gt; real -&gt; real vector vector
  val <a href="#val-naturalcubicbasis">naturalCubicBasis</a> : {
    <a href="#fld-naturalcubicbasis.knots">knots</a> : real vector,
    <a href="#fld-naturalcubicbasis.includeintercept">includeIntercept</a> : bool
  } -&gt; real -&gt; real vector
end
</pre>

## Interpolating splines

### <a name="type-t"></a>`t`

```sml
type t
```

A fitted one-dimensional piecewise cubic spline interpolant.

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    NaturalCubic
  | ClampedCubic of real * real
  | NotAKnotCubic
  | MonotonePchip
  | Akima
```

Spline boundary condition and slope-estimation strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-naturalcubic"></a>`NaturalCubic` |  | Zero second derivatives at both endpoints. |
| <a name="con-clampedcubic"></a>`ClampedCubic` | `real * real` | Prescribed endpoint slopes `(dy0, dyn)`. |
| <a name="con-notaknotcubic"></a>`NotAKnotCubic` |  | Continuous third derivatives at first and last interior knots. |
| <a name="con-monotonepchip"></a>`MonotonePchip` |  | Shape-preserving Fritsch-Carlson monotone piecewise cubic Hermite interpolant. |
| <a name="con-akima"></a>`Akima` |  | Akima local-slope piecewise cubic interpolant resistant to outliers. |

### <a name="val-fit"></a>`fit`

```sml
val fit : kind -> real vector * real vector -> t
```

`fit kind (xs, ys)` fits a piecewise cubic spline through strictly increasing knots `xs` and values `ys`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on invalid knots.

**Example** `Real.abs (eval (fit NaturalCubic (Vector.fromList [0.0, 1.0, 2.0], Vector.fromList [0.0, 1.0, 4.0]), 1.0) - 1.0) < 1.0e~14`

### <a name="val-domain"></a>`domain`

```sml
val domain : t -> real * real
```

`domain s` returns the endpoint knot interval `(xMin, xMax)` of `s`.

### <a name="val-eval"></a>`eval`

```sml
val eval : t * real -> real
```

`eval (s, x)` evaluates `s` at `x` (extrapolating smoothly via the boundary cubic outside `domain s`).

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : t * real -> real
```

`deriv (s, x)` evaluates the exact first derivative `s'(x)` at `x`.

### <a name="val-secondderiv"></a>`secondDeriv`

```sml
val secondDeriv : t * real -> real
```

`secondDeriv (s, x)` evaluates the exact second derivative `s''(x)` at `x`.

### <a name="val-sample"></a>`sample`

```sml
val sample : t * int -> (real * real) vector
```

`sample (s, n)` evaluates `s` at `n` evenly spaced points across `domain s`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `n < 1`.

## B-spline and natural cubic regression bases

### <a name="type-extrap_mode"></a>`extrap_mode`

```sml
datatype extrap_mode =
    ExtrapZero
  | ExtrapClamp
  | ExtrapLinear
  | ExtrapPeriodic
```

Extrapolation policy outside boundary knots `[t_k, t_{m-k-1}]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-extrapzero"></a>`ExtrapZero` |  | Evaluate basis functions to `0.0` outside boundary knots. |
| <a name="con-extrapclamp"></a>`ExtrapClamp` |  | Clamp `x` to boundary knot interval before evaluation. |
| <a name="con-extraplinear"></a>`ExtrapLinear` |  | Linear Taylor extrapolation using boundary values and first derivatives. |
| <a name="con-extrapperiodic"></a>`ExtrapPeriodic` |  | Wrap `x` periodically modulo boundary knot span. |

### <a name="val-clampedknotvector"></a>`clampedKnotVector`

```sml
val clampedKnotVector : {
  interiorKnots : real vector,
  degree : int,
  lo : real,
  hi : real
} -> real vector
```

`clampedKnotVector {interiorKnots, degree, lo, hi}` builds a `(degree + 1)`\-clamped non-decreasing B-spline knot vector.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on negative degree, `lo >= hi`, or unsorted knots.

**Example** `Vector.length (clampedKnotVector {interiorKnots = Vector.fromList [0.5], degree = 3, lo = 0.0, hi = 1.0}) = 9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clampedknotvector.interiorknots"></a>`interiorKnots` | `real vector` |  |
| <a name="fld-clampedknotvector.degree"></a>`degree` | `int` |  |
| <a name="fld-clampedknotvector.lo"></a>`lo` | `real` |  |
| <a name="fld-clampedknotvector.hi"></a>`hi` | `real` |  |

### <a name="val-bsplinebasis"></a>`bsplineBasis`

```sml
val bsplineBasis : {
  knots : real vector,
  degree : int,
  extrap : extrap_mode
} -> real -> real vector
```

`bsplineBasis {knots, degree, extrap} x` evaluates all `nBasis = length knots - degree - 1` B-spline basis functions at `x` via Cox-de Boor recursion.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid knots, degree, or non-finite `x`.

**Example** `let val ks = clampedKnotVector {interiorKnots = Vector.fromList [0.5], degree = 3, lo = 0.0, hi = 1.0} val b = bsplineBasis {knots = ks, degree = 3, extrap = ExtrapZero} 0.3 in Real.abs (Vector.foldl op+ 0.0 b - 1.0) < 1.0e~14 end`

**Equivalents** R `splines::bs`; SciPy `BSpline.design_matrix`; scikit-learn `SplineTransformer`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bsplinebasis.knots"></a>`knots` | `real vector` |  |
| <a name="fld-bsplinebasis.degree"></a>`degree` | `int` |  |
| <a name="fld-bsplinebasis.extrap"></a>`extrap` | `extrap_mode` |  |

### <a name="val-bsplinebasisandderivs"></a>`bsplineBasisAndDerivs`

```sml
val bsplineBasisAndDerivs : {
  knots : real vector,
  degree : int,
  maxDeriv : int,
  extrap : extrap_mode
} -> real -> real vector vector
```

`bsplineBasisAndDerivs {knots, degree, maxDeriv, extrap} x` evaluates B-spline basis values and derivatives up to order `maxDeriv` at `x`.

Returns a vector of length `maxDeriv + 1` where entry `d` holds the `d`\-th derivative vector across all basis functions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid knots, degree, `maxDeriv < 0`, or non-finite `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bsplinebasisandderivs.knots"></a>`knots` | `real vector` |  |
| <a name="fld-bsplinebasisandderivs.degree"></a>`degree` | `int` |  |
| <a name="fld-bsplinebasisandderivs.maxderiv"></a>`maxDeriv` | `int` |  |
| <a name="fld-bsplinebasisandderivs.extrap"></a>`extrap` | `extrap_mode` |  |

### <a name="val-naturalcubicbasis"></a>`naturalCubicBasis`

```sml
val naturalCubicBasis : {
  knots : real vector,
  includeIntercept : bool
} -> real -> real vector
```

`naturalCubicBasis {knots, includeIntercept} x` evaluates the R `splines::ns` natural cubic regression spline basis at `x`.

Extrapolates linearly outside the boundary knots with zero second derivatives.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `knots` has fewer than 2 strictly increasing entries or `x` is non-finite.

**Example** `Vector.length (naturalCubicBasis {knots = Vector.fromList [0.0, 0.5, 1.0], includeIntercept = false} 0.25) = 2`

**Equivalents** R `splines::ns`; Patsy `cr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-naturalcubicbasis.knots"></a>`knots` | `real vector` |  |
| <a name="fld-naturalcubicbasis.includeintercept"></a>`includeIntercept` | `bool` |  |

---

<sub>Generated by runedoc from lib/math/float/spline\_sig.sml; do not edit.</sub>
