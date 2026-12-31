# signature DOT_ACC

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **DOT_ACC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/math/float/dot\_acc\_sig.sml](../../../../../lib/math/float/dot_acc_sig.sml) |

## Synopsis

```sml
signature DOT_ACC
structure DotAcc :> DOT_ACC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotAcc`](../str/DotAcc.md) |  | [lib/math/float/dot\_acc.sml](../../../../../lib/math/float/dot_acc.sml) |

Compensated and exact-rounding extended-precision summation and inner products.

Implements Ogita-Rump-Oishi (2005) K-fold error-free transformations
(`TwoSum`, `TwoProd` via Dekker splitting) and Shewchuk adaptive exact
accumulation over unboxed [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector) and `Complex.t vector` with
zero `lib/tensor` or `lib/math/realinf` dependencies.

**Equivalents** NAG Mark 31.1 `X03` (`x03aa`, `x03ab`); XBLAS `BLAS_ddot_x`;
Python `math.fsum` / `math.sumprod`.

## Contents

[Error-free scalar building blocks](#error-free-scalar-building-blocks) &middot;
[Real summation and inner products (\`X03\`)](#real-summation-and-inner-products-x03) &middot;
[Complex summation and inner products (\`X03\`)](#complex-summation-and-inner-products-x03)

## Interface

<pre>
signature DOT_ACC =
sig
  val <a href="#val-twosum">twoSum</a> : real * real -&gt; real * real
  val <a href="#val-twoprod">twoProd</a> : real * real -&gt; real * real
  val <a href="#val-sum2">sum2</a> : RealVector.vector -&gt; real
  val <a href="#val-sumk">sumK</a> : int * RealVector.vector -&gt; real
  val <a href="#val-sumexact">sumExact</a> : RealVector.vector -&gt; real
  val <a href="#val-dot2">dot2</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-dotadd2">dotAdd2</a> : real * RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-dotk">dotK</a> : int * RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-dotexact">dotExact</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-complexsum2">complexSum2</a> : Complex.t vector -&gt; Complex.t
  val <a href="#val-complexdot2">complexDot2</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
  val <a href="#val-complexdotconj2">complexDotConj2</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
  val <a href="#val-complexdotexact">complexDotExact</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
end
</pre>

## Error-free scalar building blocks

### <a name="val-twosum"></a>`twoSum`

```sml
val twoSum : real * real -> real * real
```

`twoSum (a, b)` returns `(s, e)` with `s = fl(a + b)` and exact error `a + b = s + e`.

### <a name="val-twoprod"></a>`twoProd`

```sml
val twoProd : real * real -> real * real
```

`twoProd (a, b)` returns `(p, e)` with `p = fl(a * b)` and exact error `a * b = p + e` via Dekker splitting.

## Real summation and inner products (\`X03\`)

### <a name="val-sum2"></a>`sum2`

```sml
val sum2 : RealVector.vector -> real
```

`sum2 xs` computes the sum of `xs` with double-double (2-fold) error compensation.

**Equivalents** Ogita-Rump-Oishi `Sum2`.

### <a name="val-sumk"></a>`sumK`

```sml
val sumK : int * RealVector.vector -> real
```

`sumK (k, xs)` computes the sum of `xs` with `k`\-fold error compensation (`k >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `k < 1`.

**Equivalents** Ogita-Rump-Oishi `SumK`.

### <a name="val-sumexact"></a>`sumExact`

```sml
val sumExact : RealVector.vector -> real
```

`sumExact xs` computes the correctly rounded sum of all finite elements of `xs` via Shewchuk expansion arithmetic.

**Equivalents** Python `math.fsum`; Shewchuk (1997) `Grow-Expansion`.

### <a name="val-dot2"></a>`dot2`

```sml
val dot2 : RealVector.vector * RealVector.vector -> real
```

`dot2 (xs, ys)` computes `sum_i xs[i] * ys[i]` with double-double (2-fold) error compensation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ.

**Equivalents** NAG `x03aa` (`nag_real_inner_prod`); Ogita-Rump-Oishi `Dot2`.

### <a name="val-dotadd2"></a>`dotAdd2`

```sml
val dotAdd2 : real * RealVector.vector * RealVector.vector -> real
```

`dotAdd2 (init, xs, ys)` computes `init + sum_i xs[i] * ys[i]` with 2-fold error compensation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if `xs` and `ys` lengths differ.

**Equivalents** NAG `x03aa` (`nag_real_inner_prod` with initial accumulator).

### <a name="val-dotk"></a>`dotK`

```sml
val dotK : int * RealVector.vector * RealVector.vector -> real
```

`dotK (k, xs, ys)` computes `sum_i xs[i] * ys[i]` with `k`\-fold error compensation (`k >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if `k < 1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ.

### <a name="val-dotexact"></a>`dotExact`

```sml
val dotExact : RealVector.vector * RealVector.vector -> real
```

`dotExact (xs, ys)` computes the correctly rounded inner product of `xs` and `ys` via Dekker [`twoProd`](#val-twoprod) and Shewchuk expansion summation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ.

**Equivalents** Python `math.sumprod`; NAG `x03aa` exact-rounding mode.

## Complex summation and inner products (\`X03\`)

### <a name="val-complexsum2"></a>`complexSum2`

```sml
val complexSum2 : Complex.t vector -> Complex.t
```

`complexSum2 zs` computes the complex sum of `zs` using 2-fold compensation on real and imaginary parts.

### <a name="val-complexdot2"></a>`complexDot2`

```sml
val complexDot2 : Complex.t vector * Complex.t vector -> Complex.t
```

`complexDot2 (zs, ws)` computes the unconjugated complex inner product `sum_i zs[i] * ws[i]` with 2-fold compensation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ.

**Equivalents** NAG `x03ab` (`nag_complex_inner_prod`).

### <a name="val-complexdotconj2"></a>`complexDotConj2`

```sml
val complexDotConj2 : Complex.t vector * Complex.t vector -> Complex.t
```

`complexDotConj2 (zs, ws)` computes the Hermitian inner product `sum_i conj(zs[i]) * ws[i]` with 2-fold compensation.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ.

### <a name="val-complexdotexact"></a>`complexDotExact`

```sml
val complexDotExact : Complex.t vector * Complex.t vector -> Complex.t
```

`complexDotExact (zs, ws)` computes the correctly rounded unconjugated complex inner product of `zs` and `ws`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.DimensionMismatch`](../../algebra/sig/MATH_ERROR.md#con-dimensionmismatch) if lengths differ.

**Equivalents** NAG `x03ab` exact-rounding mode.

---

<sub>Generated by runedoc from lib/math/float/dot\_acc\_sig.sml; do not edit.</sub>
