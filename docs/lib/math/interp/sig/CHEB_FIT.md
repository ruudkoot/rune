# signature CHEB_FIT

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CHEB_FIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/cheb\_fit\_sig.sml](../../../../../lib/math/interp/cheb_fit_sig.sml) |

## Synopsis

```sml
signature CHEB_FIT
structure ChebFit :> CHEB_FIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChebFit`](../str/ChebFit.md) | 1D and 2D Chebyshev series representation, Clenshaw evaluation, Forsythe orthogonal polynomial weighted least-squares fitting, exact Chebyshev differentiation and integration recurrences, and monomial basis conversion. | [lib/math/interp/cheb\_fit.sml](../../../../../lib/math/interp/cheb_fit.sml) |

1D and 2D Chebyshev series representation, Clenshaw evaluation, Forsythe
orthogonal polynomial weighted least-squares fitting, exact Chebyshev
differentiation and integration recurrences, and monomial basis conversion.

Series use the standard mathematical convention `p(x) = sum_{j=0}^d c_j T_j(u)`
with normalized coordinate `u = (2*x - (a + b)) / (b - a)` on `[a, b]`.

**Equivalents** NAG Mark 31.1 `E02` (`e02ad`, `e02ae`, `e02af`, `e02ag`,
`e02ah`, `e02aj`, `e02ak`, `e02ca`, `e02cb`); NumPy
`numpy.polynomial.chebyshev`.

## Contents

[1D Chebyshev series](#1d-chebyshev-series) &middot;
[2D Chebyshev series](#2d-chebyshev-series)

## Interface

<pre>
signature CHEB_FIT =
sig
  type <a href="#type-poly1d">poly1d</a>
  type <a href="#type-poly2d">poly2d</a>
  type <a href="#type-fit1d_result">fit1d_result</a> = {
    <a href="#fld-fit1d_result.poly">poly</a> : poly1d,
    <a href="#fld-fit1d_result.residualsumsq">residualSumSq</a> : real,
    <a href="#fld-fit1d_result.rmsresidual">rmsResidual</a> : real
  }
  type <a href="#type-fit2d_result">fit2d_result</a> = {
    <a href="#fld-fit2d_result.poly">poly</a> : poly2d,
    <a href="#fld-fit2d_result.residualsumsq">residualSumSq</a> : real,
    <a href="#fld-fit2d_result.rmsresidual">rmsResidual</a> : real
  }
  val <a href="#val-fromcoeffs1d">fromCoeffs1d</a> : {
    <a href="#fld-fromcoeffs1d.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-fromcoeffs1d.a">a</a> : real,
    <a href="#fld-fromcoeffs1d.b">b</a> : real
  } -&gt; poly1d
  val <a href="#val-coeffs1d">coeffs1d</a> : poly1d -&gt; RealVector.vector
  val <a href="#val-domain1d">domain1d</a> : poly1d -&gt; real * real
  val <a href="#val-degree1d">degree1d</a> : poly1d -&gt; int
  val <a href="#val-eval1d">eval1d</a> : poly1d * real -&gt; real
  val <a href="#val-eval1dbatch">eval1dBatch</a> : poly1d * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fit1d">fit1d</a> : {
    <a href="#fld-fit1d.xs">xs</a> : RealVector.vector,
    <a href="#fld-fit1d.ys">ys</a> : RealVector.vector,
    <a href="#fld-fit1d.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fit1d.degree">degree</a> : int,
    <a href="#fld-fit1d.domain">domain</a> : (real * real) option,
    <a href="#fld-fit1d.limits">limits</a> : InterpLimits.t option
  } -&gt; fit1d_result
  val <a href="#val-fit1dalldegrees">fit1dAllDegrees</a> : {
    <a href="#fld-fit1dalldegrees.xs">xs</a> : RealVector.vector,
    <a href="#fld-fit1dalldegrees.ys">ys</a> : RealVector.vector,
    <a href="#fld-fit1dalldegrees.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fit1dalldegrees.maxdegree">maxDegree</a> : int,
    <a href="#fld-fit1dalldegrees.domain">domain</a> : (real * real) option,
    <a href="#fld-fit1dalldegrees.limits">limits</a> : InterpLimits.t option
  } -&gt; fit1d_result vector
  val <a href="#val-interp1d">interp1d</a> : {
    <a href="#fld-interp1d.f">f</a> : real -&gt; real,
    <a href="#fld-interp1d.a">a</a> : real,
    <a href="#fld-interp1d.b">b</a> : real,
    <a href="#fld-interp1d.degree">degree</a> : int
  } -&gt; poly1d
  val <a href="#val-deriv1d">deriv1d</a> : poly1d -&gt; poly1d
  val <a href="#val-antideriv1d">antideriv1d</a> : poly1d * real -&gt; poly1d
  val <a href="#val-integrate1d">integrate1d</a> : poly1d * real * real -&gt; real
  val <a href="#val-toshiftedmonomial">toShiftedMonomial</a> : poly1d -&gt; RealVector.vector
  val <a href="#val-tomonomial">toMonomial</a> : poly1d -&gt; RealVector.vector
  val <a href="#val-frommonomial">fromMonomial</a> : {
    <a href="#fld-frommonomial.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-frommonomial.a">a</a> : real,
    <a href="#fld-frommonomial.b">b</a> : real
  } -&gt; poly1d
  val <a href="#val-fromcoeffs2d">fromCoeffs2d</a> : {
    <a href="#fld-fromcoeffs2d.coeffs">coeffs</a> : Tensor.f64,
    <a href="#fld-fromcoeffs2d.xrange">xRange</a> : real * real,
    <a href="#fld-fromcoeffs2d.yrange">yRange</a> : real * real
  } -&gt; poly2d
  val <a href="#val-coeffs2d">coeffs2d</a> : poly2d -&gt; Tensor.f64
  val <a href="#val-domain2d">domain2d</a> : poly2d -&gt; (real * real) * (real * real)
  val <a href="#val-degrees2d">degrees2d</a> : poly2d -&gt; int * int
  val <a href="#val-eval2d">eval2d</a> : poly2d * (real * real) -&gt; real
  val <a href="#val-eval2dbatch">eval2dBatch</a> : poly2d * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-fit2d">fit2d</a> : {
    <a href="#fld-fit2d.xs">xs</a> : RealVector.vector,
    <a href="#fld-fit2d.ys">ys</a> : RealVector.vector,
    <a href="#fld-fit2d.zs">zs</a> : RealVector.vector,
    <a href="#fld-fit2d.weights">weights</a> : RealVector.vector option,
    <a href="#fld-fit2d.degreex">degreeX</a> : int,
    <a href="#fld-fit2d.degreey">degreeY</a> : int,
    <a href="#fld-fit2d.xrange">xRange</a> : (real * real) option,
    <a href="#fld-fit2d.yrange">yRange</a> : (real * real) option,
    <a href="#fld-fit2d.limits">limits</a> : InterpLimits.t option
  } -&gt; fit2d_result
  val <a href="#val-deriv2d">deriv2d</a> : poly2d * {<a href="#fld-deriv2d.dx">dx</a> : int, <a href="#fld-deriv2d.dy">dy</a> : int} -&gt; poly2d
  val <a href="#val-grad2d">grad2d</a> : poly2d * (real * real) -&gt; real * real
  val <a href="#val-integrate2d">integrate2d</a> : poly2d * {<a href="#fld-integrate2d.xlo">xLo</a> : real, <a href="#fld-integrate2d.xhi">xHi</a> : real, <a href="#fld-integrate2d.ylo">yLo</a> : real, <a href="#fld-integrate2d.yhi">yHi</a> : real} -&gt; real
end
</pre>

### <a name="type-poly1d"></a>`poly1d`

```sml
type poly1d
```

Immutable 1D Chebyshev series on `[a, b]`.

### <a name="type-poly2d"></a>`poly2d`

```sml
type poly2d
```

Immutable 2D tensor-product Chebyshev series on `[aX, bX] x [aY, bY]`.

### <a name="type-fit1d_result"></a>`fit1d_result`

```sml
type fit1d_result = {
  poly : poly1d,
  residualSumSq : real,
  rmsResidual : real
}
```

Summary returned by 1D Chebyshev least-squares fitting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit1d_result.poly"></a>`poly` | `poly1d` |  |
| <a name="fld-fit1d_result.residualsumsq"></a>`residualSumSq` | `real` |  |
| <a name="fld-fit1d_result.rmsresidual"></a>`rmsResidual` | `real` |  |

### <a name="type-fit2d_result"></a>`fit2d_result`

```sml
type fit2d_result = {
  poly : poly2d,
  residualSumSq : real,
  rmsResidual : real
}
```

Summary returned by 2D Chebyshev least-squares fitting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit2d_result.poly"></a>`poly` | `poly2d` |  |
| <a name="fld-fit2d_result.residualsumsq"></a>`residualSumSq` | `real` |  |
| <a name="fld-fit2d_result.rmsresidual"></a>`rmsResidual` | `real` |  |

## 1D Chebyshev series

### <a name="val-fromcoeffs1d"></a>`fromCoeffs1d`

```sml
val fromCoeffs1d : {
  coeffs : RealVector.vector,
  a : real,
  b : real
} -> poly1d
```

`fromCoeffs1d {coeffs, a, b}` constructs a 1D Chebyshev series from standard coefficients `c_0 .. c_d` on `[a, b]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on empty `coeffs`, `a >= b`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcoeffs1d.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-fromcoeffs1d.a"></a>`a` | `real` |  |
| <a name="fld-fromcoeffs1d.b"></a>`b` | `real` |  |

### <a name="val-coeffs1d"></a>`coeffs1d`

```sml
val coeffs1d : poly1d -> RealVector.vector
```

`coeffs1d p` returns the Chebyshev coefficient vector `[c_0, ..., c_d]` of `p`.

### <a name="val-domain1d"></a>`domain1d`

```sml
val domain1d : poly1d -> real * real
```

`domain1d p` returns the normalization interval `(a, b)` of `p`.

### <a name="val-degree1d"></a>`degree1d`

```sml
val degree1d : poly1d -> int
```

`degree1d p` returns the degree `d` of `p`.

### <a name="val-eval1d"></a>`eval1d`

```sml
val eval1d : poly1d * real -> real
```

`eval1d (p, x)` evaluates 1D Chebyshev series `p` at `x` via Clenshaw's recurrence.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` is non-finite.

**Equivalents** NAG `e02ae`, `e02ak`; NumPy `chebval`.

### <a name="val-eval1dbatch"></a>`eval1dBatch`

```sml
val eval1dBatch : poly1d * Tensor.f64 -> Tensor.f64
```

`eval1dBatch (p, xs)` evaluates `p` across every element of `f64` tensor `xs`, preserving shape.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if any input is non-finite.

### <a name="val-fit1d"></a>`fit1d`

```sml
val fit1d : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  domain : (real * real) option,
  limits : InterpLimits.t option
} -> fit1d_result
```

`fit1d cfg` fits a degree-`degree` weighted least-squares Chebyshev series via Forsythe three-term orthogonal polynomials.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid degree, mismatched lengths, non-positive weights, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e02ad`; NumPy `chebfit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit1d.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fit1d.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fit1d.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fit1d.degree"></a>`degree` | `int` |  |
| <a name="fld-fit1d.domain"></a>`domain` | `(real * real) option` |  |
| <a name="fld-fit1d.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fit1dalldegrees"></a>`fit1dAllDegrees`

```sml
val fit1dAllDegrees : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  maxDegree : int,
  domain : (real * real) option,
  limits : InterpLimits.t option
} -> fit1d_result vector
```

`fit1dAllDegrees cfg` returns Forsythe weighted least-squares fits for every degree `0 .. maxDegree`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid degree, mismatched lengths, non-positive weights, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e02ad`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit1dalldegrees.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fit1dalldegrees.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fit1dalldegrees.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fit1dalldegrees.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-fit1dalldegrees.domain"></a>`domain` | `(real * real) option` |  |
| <a name="fld-fit1dalldegrees.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-interp1d"></a>`interp1d`

```sml
val interp1d : {
  f : real -> real,
  a : real,
  b : real,
  degree : int
} -> poly1d
```

`interp1d {f, a, b, degree}` builds the degree-`degree` Chebyshev-Lobatto interpolant of `f` on `[a, b]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on `degree < 0`, `a >= b`, or non-finite values.

**Equivalents** NAG `e02af`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-interp1d.f"></a>`f` | `real -> real` |  |
| <a name="fld-interp1d.a"></a>`a` | `real` |  |
| <a name="fld-interp1d.b"></a>`b` | `real` |  |
| <a name="fld-interp1d.degree"></a>`degree` | `int` |  |

### <a name="val-deriv1d"></a>`deriv1d`

```sml
val deriv1d : poly1d -> poly1d
```

`deriv1d p` returns the exact derivative Chebyshev series `p'` on the same domain.

**Equivalents** NAG `e02ah`; NumPy `chebder`.

### <a name="val-antideriv1d"></a>`antideriv1d`

```sml
val antideriv1d : poly1d * real -> poly1d
```

`antideriv1d (p, constAtA)` returns the exact antiderivative Chebyshev series `P` with `P(a) = constAtA`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `constAtA` is non-finite.

**Equivalents** NAG `e02aj`; NumPy `chebint`.

### <a name="val-integrate1d"></a>`integrate1d`

```sml
val integrate1d : poly1d * real * real -> real
```

`integrate1d (p, x0, x1)` computes the exact definite integral of `p` from `x0` to `x1`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x0` or `x1` is non-finite.

### <a name="val-toshiftedmonomial"></a>`toShiftedMonomial`

```sml
val toShiftedMonomial : poly1d -> RealVector.vector
```

`toShiftedMonomial p` converts `p` into power-basis coefficients in normalized coordinate `u in [-1, 1]`.

**Equivalents** NumPy `cheb2poly`.

### <a name="val-tomonomial"></a>`toMonomial`

```sml
val toMonomial : poly1d -> RealVector.vector
```

`toMonomial p` converts `p` into standard power-basis coefficients `[a_0, ..., a_d]` in `x`.

### <a name="val-frommonomial"></a>`fromMonomial`

```sml
val fromMonomial : {
  coeffs : RealVector.vector,
  a : real,
  b : real
} -> poly1d
```

`fromMonomial {coeffs, a, b}` converts standard power-basis coefficients in `x` into a Chebyshev series on `[a, b]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on empty `coeffs`, `a >= b`, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frommonomial.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-frommonomial.a"></a>`a` | `real` |  |
| <a name="fld-frommonomial.b"></a>`b` | `real` |  |

## 2D Chebyshev series

### <a name="val-fromcoeffs2d"></a>`fromCoeffs2d`

```sml
val fromCoeffs2d : {
  coeffs : Tensor.f64,
  xRange : real * real,
  yRange : real * real
} -> poly2d
```

`fromCoeffs2d cfg` constructs a 2D tensor-product Chebyshev series from `[dx+1, dy+1]` matrix `coeffs`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid shape, domains, or non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcoeffs2d.coeffs"></a>`coeffs` | `Tensor.f64` |  |
| <a name="fld-fromcoeffs2d.xrange"></a>`xRange` | `real * real` |  |
| <a name="fld-fromcoeffs2d.yrange"></a>`yRange` | `real * real` |  |

### <a name="val-coeffs2d"></a>`coeffs2d`

```sml
val coeffs2d : poly2d -> Tensor.f64
```

`coeffs2d p` returns the `[dx+1, dy+1]` Chebyshev coefficient matrix of `p`.

### <a name="val-domain2d"></a>`domain2d`

```sml
val domain2d : poly2d -> (real * real) * (real * real)
```

`domain2d p` returns `((aX, bX), (aY, bY))` of `p`.

### <a name="val-degrees2d"></a>`degrees2d`

```sml
val degrees2d : poly2d -> int * int
```

`degrees2d p` returns `(degreeX, degreeY)` of `p`.

### <a name="val-eval2d"></a>`eval2d`

```sml
val eval2d : poly2d * (real * real) -> real
```

`eval2d (p, (x, y))` evaluates 2D Chebyshev series `p` at `(x, y)` via nested Clenshaw recurrences.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) with [`InterpError.NonFiniteInput`](../sig/INTERP_ERROR.md#con-nonfiniteinput) if `x` or `y` is non-finite.

**Equivalents** NAG `e02cb`; NumPy `chebval2d`.

### <a name="val-eval2dbatch"></a>`eval2dBatch`

```sml
val eval2dBatch : poly2d * Tensor.f64 -> Tensor.f64
```

`eval2dBatch (p, points)` evaluates `p` over `[..., 2]` tensor `points`, returning shape `[...]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on trailing shape mismatch or non-finite inputs.

### <a name="val-fit2d"></a>`fit2d`

```sml
val fit2d : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  degreeX : int,
  degreeY : int,
  xRange : (real * real) option,
  yRange : (real * real) option,
  limits : InterpLimits.t option
} -> fit2d_result
```

`fit2d cfg` fits a weighted least-squares 2D Chebyshev series to scattered `(xs, ys, zs)` samples.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid degrees, mismatched lengths, non-positive weights, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e02ca`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fit2d.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fit2d.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fit2d.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-fit2d.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-fit2d.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-fit2d.degreey"></a>`degreeY` | `int` |  |
| <a name="fld-fit2d.xrange"></a>`xRange` | `(real * real) option` |  |
| <a name="fld-fit2d.yrange"></a>`yRange` | `(real * real) option` |  |
| <a name="fld-fit2d.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-deriv2d"></a>`deriv2d`

```sml
val deriv2d : poly2d * {dx : int, dy : int} -> poly2d
```

`deriv2d (p, {dx, dy})` computes the exact mixed partial derivative Chebyshev series of order `(dx, dy)`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `dx < 0` or `dy < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deriv2d.dx"></a>`dx` | `int` |  |
| <a name="fld-deriv2d.dy"></a>`dy` | `int` |  |

### <a name="val-grad2d"></a>`grad2d`

```sml
val grad2d : poly2d * (real * real) -> real * real
```

`grad2d (p, (x, y))` computes the exact gradient `(dp/dx, dp/dy)` of `p` at `(x, y)`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) if `x` or `y` is non-finite.

### <a name="val-integrate2d"></a>`integrate2d`

```sml
val integrate2d : poly2d * {xLo : real, xHi : real, yLo : real, yHi : real} -> real
```

`integrate2d (p, {xLo, xHi, yLo, yHi})` computes the exact double integral of `p` over `[xLo, xHi] x [yLo, yHi]`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on non-finite bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-integrate2d.xlo"></a>`xLo` | `real` |  |
| <a name="fld-integrate2d.xhi"></a>`xHi` | `real` |  |
| <a name="fld-integrate2d.ylo"></a>`yLo` | `real` |  |
| <a name="fld-integrate2d.yhi"></a>`yHi` | `real` |  |

---

<sub>Generated by runedoc from lib/math/interp/cheb\_fit\_sig.sml; do not edit.</sub>
