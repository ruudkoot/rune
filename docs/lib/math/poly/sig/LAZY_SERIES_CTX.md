# signature LAZY_SERIES_CTX

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **LAZY_SERIES_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/lazy\_series\_sig.sml](../../../../../lib/math/poly/lazy_series_sig.sml) |

## Synopsis

```sml
signature LAZY_SERIES_CTX
structure LazySeries :> LAZY_SERIES_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LazySeries`](../str/LazySeries.md) |  | [lib/math/poly/lazy\_series.sml](../../../../../lib/math/poly/lazy_series.sml) |

Pure immutable thunk-backed univariate and multivariate lazy formal power
series streams over any [`RingCtx`](../../algebra/str/RingCtx.md) or `FieldCtx` with zero hidden mutable
caches.

Supports on-demand exact coefficient and total-degree truncation extraction,
ring and field arithmetic, formal differentiation and integration,
composition, univariate and multivariate compositional reversion,
transcendental operations (`exp`, `log`, `sqrt`), and causal recursive
fixed-point definitions ([`uFix`](#val-ufix), [`mFix`](#val-mfix)).

**Equivalents** Magma `LazyPowerSeriesRing`, `Evaluate`, `Coefficients`,
`Derivative`, `Integral`, `Reversion`; SymPy formal power series.

## Contents

[Univariate lazy power series](#univariate-lazy-power-series) &middot;
[Multivariate lazy power series](#multivariate-lazy-power-series)

## Interface

<pre>
signature LAZY_SERIES_CTX =
sig
  type 'a <a href="#type-user">user</a>
  type 'a <a href="#type-mser">mser</a>
  val <a href="#val-uzero">uZero</a> : 'a RingCtx.ring_ctx -&gt; 'a user
  val <a href="#val-uone">uOne</a> : 'a RingCtx.ring_ctx -&gt; 'a user
  val <a href="#val-uconst">uConst</a> : 'a RingCtx.ring_ctx -&gt; 'a -&gt; 'a user
  val <a href="#val-uvar">uVar</a> : 'a RingCtx.ring_ctx -&gt; 'a user
  val <a href="#val-ufrompoly">uFromPoly</a> : 'a RingCtx.ring_ctx -&gt; 'a PolyCtx.poly -&gt; 'a user
  val <a href="#val-ufromfn">uFromFn</a> : (int -&gt; 'a) -&gt; 'a user
  val <a href="#val-ucoeff">uCoeff</a> : 'a user * int -&gt; 'a
  val <a href="#val-utruncate">uTruncate</a> : 'a RingCtx.ring_ctx -&gt; 'a user * int -&gt; 'a PolyCtx.poly
  val <a href="#val-utopowerseries">uToPowerSeries</a> : 'a RingCtx.ring_ctx -&gt; 'a user * int -&gt; 'a PowerSeries.ser
  val <a href="#val-uadd">uAdd</a> : 'a RingCtx.ring_ctx -&gt; 'a user * 'a user -&gt; 'a user
  val <a href="#val-usub">uSub</a> : 'a RingCtx.ring_ctx -&gt; 'a user * 'a user -&gt; 'a user
  val <a href="#val-uneg">uNeg</a> : 'a RingCtx.ring_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-uscale">uScale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a user -&gt; 'a user
  val <a href="#val-umul">uMul</a> : 'a RingCtx.ring_ctx -&gt; 'a user * 'a user -&gt; 'a user
  val <a href="#val-upow">uPow</a> : 'a RingCtx.ring_ctx -&gt; 'a user * int -&gt; 'a user
  val <a href="#val-uinv">uInv</a> : 'a RingCtx.field_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-udiv">uDiv</a> : 'a RingCtx.field_ctx -&gt; 'a user * 'a user -&gt; 'a user
  val <a href="#val-uderiv">uDeriv</a> : 'a RingCtx.ring_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-uintegral">uIntegral</a> : 'a RingCtx.field_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-ucompose">uCompose</a> : 'a RingCtx.field_ctx -&gt; 'a user * 'a user -&gt; 'a user
  val <a href="#val-ureversion">uReversion</a> : 'a RingCtx.field_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-uexp">uExp</a> : 'a RingCtx.field_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-ulog">uLog</a> : 'a RingCtx.field_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-usqrt">uSqrt</a> : 'a RingCtx.field_ctx -&gt; 'a user -&gt; 'a user
  val <a href="#val-ufix">uFix</a> : 'a RingCtx.ring_ctx -&gt; ('a user -&gt; 'a user) -&gt; 'a user
  val <a href="#val-mzero">mZero</a> : MPoly.ring_spec -&gt; 'a mser
  val <a href="#val-mone">mOne</a> : 'a RingCtx.ring_ctx -&gt; MPoly.ring_spec -&gt; 'a mser
  val <a href="#val-mconst">mConst</a> : 'a RingCtx.ring_ctx -&gt; MPoly.ring_spec * 'a -&gt; 'a mser
  val <a href="#val-mvar">mVar</a> : 'a RingCtx.ring_ctx -&gt; MPoly.ring_spec * int -&gt; 'a mser
  val <a href="#val-mfrommpoly">mFromMPoly</a> : 'a RingCtx.ring_ctx -&gt; 'a MPoly.mpoly -&gt; 'a mser
  val <a href="#val-mfromfn">mFromFn</a> : 'a RingCtx.ring_ctx -&gt; MPoly.ring_spec * (MPoly.mono -&gt; 'a) -&gt; 'a mser
  val <a href="#val-mspec">mSpec</a> : 'a mser -&gt; MPoly.ring_spec
  val <a href="#val-mcoeff">mCoeff</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * MPoly.mono -&gt; 'a
  val <a href="#val-mtruncate">mTruncate</a> : 'a mser * int -&gt; 'a MPoly.mpoly
  val <a href="#val-mhomogeneouspart">mHomogeneousPart</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * int -&gt; 'a MPoly.mpoly
  val <a href="#val-madd">mAdd</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * 'a mser -&gt; 'a mser
  val <a href="#val-msub">mSub</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * 'a mser -&gt; 'a mser
  val <a href="#val-mneg">mNeg</a> : 'a RingCtx.ring_ctx -&gt; 'a mser -&gt; 'a mser
  val <a href="#val-mscale">mScale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a mser -&gt; 'a mser
  val <a href="#val-mmul">mMul</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * 'a mser -&gt; 'a mser
  val <a href="#val-mpow">mPow</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * int -&gt; 'a mser
  val <a href="#val-minv">mInv</a> : 'a RingCtx.field_ctx -&gt; 'a mser -&gt; 'a mser
  val <a href="#val-mdiv">mDiv</a> : 'a RingCtx.field_ctx -&gt; 'a mser * 'a mser -&gt; 'a mser
  val <a href="#val-mderiv">mDeriv</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * int -&gt; 'a mser
  val <a href="#val-mintegral">mIntegral</a> : 'a RingCtx.field_ctx -&gt; 'a mser * int -&gt; 'a mser
  val <a href="#val-mcompose">mCompose</a> : 'a RingCtx.ring_ctx -&gt; 'a mser * 'a mser vector -&gt; 'a mser
  val <a href="#val-mreversion">mReversion</a> : 'a RingCtx.field_ctx -&gt; 'a mser vector -&gt; 'a mser vector
  val <a href="#val-mfix">mFix</a> : 'a RingCtx.ring_ctx -&gt; MPoly.ring_spec * ('a mser -&gt; 'a mser) -&gt; 'a mser
end
</pre>

### <a name="type-user"></a>`user`

```sml
type 'a user
```

Pure immutable univariate lazy power series `sum_{k>=0} c_k x^k`.

### <a name="type-mser"></a>`mser`

```sml
type 'a mser
```

Pure immutable multivariate lazy power series in `R[[x_0, ..., x_{n-1}]]`.

## Univariate lazy power series

### <a name="val-uzero"></a>`uZero`

```sml
val uZero : 'a RingCtx.ring_ctx -> 'a user
```

`uZero ctx` returns the zero univariate lazy series.

### <a name="val-uone"></a>`uOne`

```sml
val uOne : 'a RingCtx.ring_ctx -> 'a user
```

`uOne ctx` returns the unit univariate lazy series `1`.

### <a name="val-uconst"></a>`uConst`

```sml
val uConst : 'a RingCtx.ring_ctx -> 'a -> 'a user
```

`uConst ctx c` returns the constant lazy series `c`.

### <a name="val-uvar"></a>`uVar`

```sml
val uVar : 'a RingCtx.ring_ctx -> 'a user
```

`uVar ctx` returns the indeterminate lazy series `x`.

### <a name="val-ufrompoly"></a>`uFromPoly`

```sml
val uFromPoly : 'a RingCtx.ring_ctx -> 'a PolyCtx.poly -> 'a user
```

`uFromPoly ctx p` lifts polynomial `p` into a lazy series.

### <a name="val-ufromfn"></a>`uFromFn`

```sml
val uFromFn : (int -> 'a) -> 'a user
```

`uFromFn f` constructs a lazy series whose `k`\-th coefficient is `f k` (`k >= 0`).

### <a name="val-ucoeff"></a>`uCoeff`

```sml
val uCoeff : 'a user * int -> 'a
```

`uCoeff (s, k)` computes the exact coefficient of `x^k` (`k >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `k < 0`.

### <a name="val-utruncate"></a>`uTruncate`

```sml
val uTruncate : 'a RingCtx.ring_ctx -> 'a user * int -> 'a PolyCtx.poly
```

`uTruncate ctx (s, deg)` returns the exact polynomial truncation up to degree `deg` (`deg >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0`.

### <a name="val-utopowerseries"></a>`uToPowerSeries`

```sml
val uToPowerSeries : 'a RingCtx.ring_ctx -> 'a user * int -> 'a PowerSeries.ser
```

`uToPowerSeries ctx (s, prec)` extracts `s + O(x^prec)` as a [`PowerSeries.ser`](../sig/POWER_SERIES_CTX.md#type-ser).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `prec < 0`.

### <a name="val-uadd"></a>`uAdd`

```sml
val uAdd : 'a RingCtx.ring_ctx -> 'a user * 'a user -> 'a user
```

`uAdd ctx (a, b)` returns the lazy sum `a + b`.

### <a name="val-usub"></a>`uSub`

```sml
val uSub : 'a RingCtx.ring_ctx -> 'a user * 'a user -> 'a user
```

`uSub ctx (a, b)` returns the lazy difference `a - b`.

### <a name="val-uneg"></a>`uNeg`

```sml
val uNeg : 'a RingCtx.ring_ctx -> 'a user -> 'a user
```

`uNeg ctx a` returns `-a`.

### <a name="val-uscale"></a>`uScale`

```sml
val uScale : 'a RingCtx.ring_ctx -> 'a * 'a user -> 'a user
```

`uScale ctx (c, a)` returns `c * a`.

### <a name="val-umul"></a>`uMul`

```sml
val uMul : 'a RingCtx.ring_ctx -> 'a user * 'a user -> 'a user
```

`uMul ctx (a, b)` returns the lazy Cauchy product `a * b`.

### <a name="val-upow"></a>`uPow`

```sml
val uPow : 'a RingCtx.ring_ctx -> 'a user * int -> 'a user
```

`uPow ctx (a, n)` returns `a^n` for `n >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-uinv"></a>`uInv`

```sml
val uInv : 'a RingCtx.field_ctx -> 'a user -> 'a user
```

`uInv fctx a` returns `1 / a` (requiring nonzero constant term).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` on evaluation if constant term is zero.

### <a name="val-udiv"></a>`uDiv`

```sml
val uDiv : 'a RingCtx.field_ctx -> 'a user * 'a user -> 'a user
```

`uDiv fctx (a, b)` returns `a / b` (requiring nonzero constant term of `b`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` on evaluation if constant term of `b` is zero.

### <a name="val-uderiv"></a>`uDeriv`

```sml
val uDeriv : 'a RingCtx.ring_ctx -> 'a user -> 'a user
```

`uDeriv ctx a` returns the formal derivative `da/dx`.

### <a name="val-uintegral"></a>`uIntegral`

```sml
val uIntegral : 'a RingCtx.field_ctx -> 'a user -> 'a user
```

`uIntegral fctx a` returns the formal antiderivative `integral_0^x a(t) dt`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` on evaluation if characteristic divides a denominator.

### <a name="val-ucompose"></a>`uCompose`

```sml
val uCompose : 'a RingCtx.field_ctx -> 'a user * 'a user -> 'a user
```

`uCompose fctx (f, g)` returns `f(g(x))` (requiring zero constant term of `g`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on evaluation if `g(0) <> 0`.

### <a name="val-ureversion"></a>`uReversion`

```sml
val uReversion : 'a RingCtx.field_ctx -> 'a user -> 'a user
```

`uReversion fctx s` returns the compositional inverse `s^(-1)(x)` (requiring `s(0) = 0` and `s'(0) <> 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on evaluation if `s(0) <> 0` or `s'(0) = 0`.

### <a name="val-uexp"></a>`uExp`

```sml
val uExp : 'a RingCtx.field_ctx -> 'a user -> 'a user
```

`uExp fctx s` returns `exp(s)` (requiring `s(0) = 0` in characteristic 0).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DivByZero` on evaluation if invalid.

### <a name="val-ulog"></a>`uLog`

```sml
val uLog : 'a RingCtx.field_ctx -> 'a user -> 'a user
```

`uLog fctx s` returns `log(s)` (requiring `s(0) = 1` in characteristic 0).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DivByZero` on evaluation if invalid.

### <a name="val-usqrt"></a>`uSqrt`

```sml
val uSqrt : 'a RingCtx.field_ctx -> 'a user -> 'a user
```

`uSqrt fctx s` returns `sqrt(s)` (requiring `s(0) = 1` and characteristic `<> 2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on evaluation if invalid.

### <a name="val-ufix"></a>`uFix`

```sml
val uFix : 'a RingCtx.ring_ctx -> ('a user -> 'a user) -> 'a user
```

`uFix ctx phi` defines the unique causal fixed-point lazy series `s = phi s` with zero mutable caches.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on evaluation if `phi` is not causal.

## Multivariate lazy power series

### <a name="val-mzero"></a>`mZero`

```sml
val mZero : MPoly.ring_spec -> 'a mser
```

`mZero spec` returns the zero multivariate lazy series in `spec`.

### <a name="val-mone"></a>`mOne`

```sml
val mOne : 'a RingCtx.ring_ctx -> MPoly.ring_spec -> 'a mser
```

`mOne ctx spec` returns the unit multivariate lazy series `1` in `spec`.

### <a name="val-mconst"></a>`mConst`

```sml
val mConst : 'a RingCtx.ring_ctx -> MPoly.ring_spec * 'a -> 'a mser
```

`mConst ctx (spec, c)` returns constant lazy series `c` in `spec`.

### <a name="val-mvar"></a>`mVar`

```sml
val mVar : 'a RingCtx.ring_ctx -> MPoly.ring_spec * int -> 'a mser
```

`mVar ctx (spec, idx)` returns the `idx`\-th indeterminate lazy series `x_idx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `idx` is out of bounds.

### <a name="val-mfrommpoly"></a>`mFromMPoly`

```sml
val mFromMPoly : 'a RingCtx.ring_ctx -> 'a MPoly.mpoly -> 'a mser
```

`mFromMPoly ctx p` lifts multivariate polynomial `p` into a lazy series.

### <a name="val-mfromfn"></a>`mFromFn`

```sml
val mFromFn : 'a RingCtx.ring_ctx -> MPoly.ring_spec * (MPoly.mono -> 'a) -> 'a mser
```

`mFromFn ctx (spec, f)` constructs a multivariate lazy series from monomial coefficient function `f`.

### <a name="val-mspec"></a>`mSpec`

```sml
val mSpec : 'a mser -> MPoly.ring_spec
```

`mSpec s` returns the variable descriptor of `s`.

### <a name="val-mcoeff"></a>`mCoeff`

```sml
val mCoeff : 'a RingCtx.ring_ctx -> 'a mser * MPoly.mono -> 'a
```

`mCoeff ctx (s, m)` extracts the exact coefficient of monomial `m` in `s`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m` is invalid.

### <a name="val-mtruncate"></a>`mTruncate`

```sml
val mTruncate : 'a mser * int -> 'a MPoly.mpoly
```

`mTruncate (s, totalDeg)` extracts the exact polynomial sum of all terms of total degree `<= totalDeg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `totalDeg < 0`.

### <a name="val-mhomogeneouspart"></a>`mHomogeneousPart`

```sml
val mHomogeneousPart : 'a RingCtx.ring_ctx -> 'a mser * int -> 'a MPoly.mpoly
```

`mHomogeneousPart ctx (s, deg)` extracts the exact homogeneous component of total degree `deg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg < 0`.

### <a name="val-madd"></a>`mAdd`

```sml
val mAdd : 'a RingCtx.ring_ctx -> 'a mser * 'a mser -> 'a mser
```

`mAdd ctx (a, b)` returns `a + b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if specs differ.

### <a name="val-msub"></a>`mSub`

```sml
val mSub : 'a RingCtx.ring_ctx -> 'a mser * 'a mser -> 'a mser
```

`mSub ctx (a, b)` returns `a - b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if specs differ.

### <a name="val-mneg"></a>`mNeg`

```sml
val mNeg : 'a RingCtx.ring_ctx -> 'a mser -> 'a mser
```

`mNeg ctx a` returns `-a`.

### <a name="val-mscale"></a>`mScale`

```sml
val mScale : 'a RingCtx.ring_ctx -> 'a * 'a mser -> 'a mser
```

`mScale ctx (c, a)` returns `c * a`.

### <a name="val-mmul"></a>`mMul`

```sml
val mMul : 'a RingCtx.ring_ctx -> 'a mser * 'a mser -> 'a mser
```

`mMul ctx (a, b)` returns the lazy multivariate product `a * b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if specs differ.

### <a name="val-mpow"></a>`mPow`

```sml
val mPow : 'a RingCtx.ring_ctx -> 'a mser * int -> 'a mser
```

`mPow ctx (a, n)` returns `a^n` for `n >= 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n < 0`.

### <a name="val-minv"></a>`mInv`

```sml
val mInv : 'a RingCtx.field_ctx -> 'a mser -> 'a mser
```

`mInv fctx a` returns `1 / a` via quadratic Newton inversion (requiring nonzero constant term).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` on evaluation if constant term is zero.

### <a name="val-mdiv"></a>`mDiv`

```sml
val mDiv : 'a RingCtx.field_ctx -> 'a mser * 'a mser -> 'a mser
```

`mDiv fctx (a, b)` returns `a / b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` or `DivByZero` on evaluation.

### <a name="val-mderiv"></a>`mDeriv`

```sml
val mDeriv : 'a RingCtx.ring_ctx -> 'a mser * int -> 'a mser
```

`mDeriv ctx (s, varIdx)` returns the formal partial derivative `ds / dx_{varIdx}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `varIdx` is out of bounds.

### <a name="val-mintegral"></a>`mIntegral`

```sml
val mIntegral : 'a RingCtx.field_ctx -> 'a mser * int -> 'a mser
```

`mIntegral fctx (s, varIdx)` returns the formal partial integral with respect to `x_{varIdx}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DivByZero` on invalid index or characteristic.

### <a name="val-mcompose"></a>`mCompose`

```sml
val mCompose : 'a RingCtx.ring_ctx -> 'a mser * 'a mser vector -> 'a mser
```

`mCompose ctx (f, gs)` substitutes multivariate series `gs` (each having zero constant term) into `f`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, `RingMismatch`, or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on invalid inputs.

### <a name="val-mreversion"></a>`mReversion`

```sml
val mReversion : 'a RingCtx.field_ctx -> 'a mser vector -> 'a mser vector
```

`mReversion fctx gs` computes the multivariate formal compositional inverse of `gs` (requiring zero constant terms and invertible Jacobian at `0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch`, `RingMismatch`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Singular` on invalid inputs.

### <a name="val-mfix"></a>`mFix`

```sml
val mFix : 'a RingCtx.ring_ctx -> MPoly.ring_spec * ('a mser -> 'a mser) -> 'a mser
```

`mFix ctx (spec, phi)` defines the unique causal multivariate fixed-point lazy series `s = phi s` with zero mutable caches.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) on evaluation if `phi` is not causal.

---

<sub>Generated by runedoc from lib/math/poly/lazy\_series\_sig.sml; do not edit.</sub>
