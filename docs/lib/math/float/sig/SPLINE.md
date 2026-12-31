# signature SPLINE

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **SPLINE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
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

Unboxed [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector) zero-tensor API shared by `lib/stats`, `lib/ml`,
`lib/finance`, and `lib/math/interp`, unified on [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error).

**Equivalents** NAG Mark 31.1 `E01` (`e01ba`, `e01be`, `e01bf`, `e01bg`, `e01bh`),
`E02` (`e02bb`, `e02bc`, `e02bd`); SciPy `scipy.interpolate` (`CubicSpline`,
`PchipInterpolator`, `Akima1DInterpolator`, `BSpline.design_matrix`); R `splines::bs`, `splines::ns`.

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
    | <a href="#con-periodiccubic">PeriodicCubic</a>
    | <a href="#con-monotonepchip">MonotonePchip</a>
    | <a href="#con-akima">Akima</a>
  val <a href="#val-fit">fit</a> : kind -&gt; RealVector.vector * RealVector.vector -&gt; t
  val <a href="#val-domain">domain</a> : t -&gt; real * real
  val <a href="#val-eval">eval</a> : t * real -&gt; real
  val <a href="#val-deriv">deriv</a> : t * real -&gt; real
  val <a href="#val-secondderiv">secondDeriv</a> : t * real -&gt; real
  val <a href="#val-integrate">integrate</a> : t * real * real -&gt; real
  val <a href="#val-sample">sample</a> : t * int -&gt; (real * real) vector
  datatype <a href="#type-extrap_mode">extrap_mode</a> =
      <a href="#con-extrapzero">ExtrapZero</a>
    | <a href="#con-extrapclamp">ExtrapClamp</a>
    | <a href="#con-extraplinear">ExtrapLinear</a>
    | <a href="#con-extrapperiodic">ExtrapPeriodic</a>
  val <a href="#val-clampedknotvector">clampedKnotVector</a> : {
    <a href="#fld-clampedknotvector.interiorknots">interiorKnots</a> : RealVector.vector,
    <a href="#fld-clampedknotvector.degree">degree</a> : int,
    <a href="#fld-clampedknotvector.lo">lo</a> : real,
    <a href="#fld-clampedknotvector.hi">hi</a> : real
  } -&gt; RealVector.vector
  val <a href="#val-bsplinebasis">bsplineBasis</a> : {
    <a href="#fld-bsplinebasis.knots">knots</a> : RealVector.vector,
    <a href="#fld-bsplinebasis.degree">degree</a> : int,
    <a href="#fld-bsplinebasis.extrap">extrap</a> : extrap_mode
  } -&gt; real -&gt; RealVector.vector
  val <a href="#val-bsplinebasisandderivs">bsplineBasisAndDerivs</a> : {
    <a href="#fld-bsplinebasisandderivs.knots">knots</a> : RealVector.vector,
    <a href="#fld-bsplinebasisandderivs.degree">degree</a> : int,
    <a href="#fld-bsplinebasisandderivs.maxderiv">maxDeriv</a> : int,
    <a href="#fld-bsplinebasisandderivs.extrap">extrap</a> : extrap_mode
  } -&gt; real -&gt; RealVector.vector vector
  val <a href="#val-naturalcubicbasis">naturalCubicBasis</a> : {
    <a href="#fld-naturalcubicbasis.knots">knots</a> : RealVector.vector,
    <a href="#fld-naturalcubicbasis.includeintercept">includeIntercept</a> : bool
  } -&gt; real -&gt; RealVector.vector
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
  | PeriodicCubic
  | MonotonePchip
  | Akima
```

Spline boundary condition and slope-estimation strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-naturalcubic"></a>`NaturalCubic` |  | Zero second derivatives at both endpoints. |
| <a name="con-clampedcubic"></a>`ClampedCubic` | `real * real` | Prescribed endpoint slopes `(dy0, dyn)`. |
| <a name="con-notaknotcubic"></a>`NotAKnotCubic` |  | Continuous third derivatives at first and last interior knots. |
| <a name="con-periodiccubic"></a>`PeriodicCubic` |  | Periodic value, first, and second derivatives across endpoints. |
| <a name="con-monotonepchip"></a>`MonotonePchip` |  | Shape-preserving Fritsch-Carlson monotone piecewise cubic Hermite interpolant. |
| <a name="con-akima"></a>`Akima` |  | Akima local-slope piecewise cubic interpolant resistant to outliers. |

### <a name="val-fit"></a>`fit`

```sml
val fit : kind -> RealVector.vector * RealVector.vector -> t
```

`fit kind (xs, ys)` fits a piecewise cubic spline through strictly increasing knots `xs` and values `ys`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) or [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) on invalid knots.

**Equivalents** NAG `e01ba`, `e01be`; SciPy `CubicSpline`, `PchipInterpolator`, `Akima1DInterpolator`.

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

**Equivalents** NAG `e01bf`, `e02bb`.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : t * real -> real
```

`deriv (s, x)` evaluates the exact first derivative `s'(x)` at `x`.

**Equivalents** NAG `e01bg`, `e02bc`.

### <a name="val-secondderiv"></a>`secondDeriv`

```sml
val secondDeriv : t * real -> real
```

`secondDeriv (s, x)` evaluates the exact second derivative `s''(x)` at `x`.

### <a name="val-integrate"></a>`integrate`

```sml
val integrate : t * real * real -> real
```

`integrate (s, a, b)` computes the exact definite integral of `s` from `a` to `b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `a` or `b` is non-finite.

**Equivalents** NAG `e01bh`, `e02bd`; SciPy `CubicSpline.integrate`.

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
  interiorKnots : RealVector.vector,
  degree : int,
  lo : real,
  hi : real
} -> RealVector.vector
```

`clampedKnotVector {interiorKnots, degree, lo, hi}` builds a `(degree + 1)`\-clamped non-decreasing B-spline knot vector.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on negative degree, `lo >= hi`, or unsorted knots.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clampedknotvector.interiorknots"></a>`interiorKnots` | `RealVector.vector` |  |
| <a name="fld-clampedknotvector.degree"></a>`degree` | `int` |  |
| <a name="fld-clampedknotvector.lo"></a>`lo` | `real` |  |
| <a name="fld-clampedknotvector.hi"></a>`hi` | `real` |  |

### <a name="val-bsplinebasis"></a>`bsplineBasis`

```sml
val bsplineBasis : {
  knots : RealVector.vector,
  degree : int,
  extrap : extrap_mode
} -> real -> RealVector.vector
```

`bsplineBasis {knots, degree, extrap} x` evaluates all `nBasis = length knots - degree - 1` B-spline basis functions at `x` via Cox-de Boor recursion.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid knots, degree, or non-finite `x`.

**Equivalents** R `splines::bs`; SciPy `BSpline.design_matrix`; scikit-learn `SplineTransformer`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bsplinebasis.knots"></a>`knots` | `RealVector.vector` |  |
| <a name="fld-bsplinebasis.degree"></a>`degree` | `int` |  |
| <a name="fld-bsplinebasis.extrap"></a>`extrap` | `extrap_mode` |  |

### <a name="val-bsplinebasisandderivs"></a>`bsplineBasisAndDerivs`

```sml
val bsplineBasisAndDerivs : {
  knots : RealVector.vector,
  degree : int,
  maxDeriv : int,
  extrap : extrap_mode
} -> real -> RealVector.vector vector
```

`bsplineBasisAndDerivs {knots, degree, maxDeriv, extrap} x` evaluates B-spline basis values and derivatives up to order `maxDeriv` at `x`.

Returns a vector of length `maxDeriv + 1` where entry `d` holds the `d`\-th derivative vector across all basis functions.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) on invalid knots, degree, `maxDeriv < 0`, or non-finite `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bsplinebasisandderivs.knots"></a>`knots` | `RealVector.vector` |  |
| <a name="fld-bsplinebasisandderivs.degree"></a>`degree` | `int` |  |
| <a name="fld-bsplinebasisandderivs.maxderiv"></a>`maxDeriv` | `int` |  |
| <a name="fld-bsplinebasisandderivs.extrap"></a>`extrap` | `extrap_mode` |  |

### <a name="val-naturalcubicbasis"></a>`naturalCubicBasis`

```sml
val naturalCubicBasis : {
  knots : RealVector.vector,
  includeIntercept : bool
} -> real -> RealVector.vector
```

`naturalCubicBasis {knots, includeIntercept} x` evaluates the R `splines::ns` natural cubic regression spline basis at `x`.

Extrapolates linearly outside the boundary knots with zero second derivatives.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `knots` has fewer than 2 strictly increasing entries or `x` is non-finite.

**Equivalents** R `splines::ns`; Patsy `cr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-naturalcubicbasis.knots"></a>`knots` | `RealVector.vector` |  |
| <a name="fld-naturalcubicbasis.includeintercept"></a>`includeIntercept` | `bool` |  |

---

<sub>Generated by runedoc from lib/math/float/spline\_sig.sml; do not edit.</sub>
