# signature NAG_X03

[NAG Compatibility: Base Utilities](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_X03**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/base/nag\_x03\_sig.sml](../../../../../lib/compat/nag/base/nag_x03_sig.sml) |

## Synopsis

```sml
signature NAG_X03
structure NagX03 :> NAG_X03
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagX03`](../str/NagX03.md) | NAG Mark 31.1 Chapter X03 extended-precision inner products compatibility facade. | [lib/compat/nag/base/nag\_x03.sml](../../../../../lib/compat/nag/base/nag_x03.sml) |

NAG Mark 31.1 Chapter `X03` extended-precision inner products compatibility
facade.

Shallow delegation over [`DotAcc`](../../../math/float/str/DotAcc.md) exposing canonical NAG `X03` short names,
long-name aliases, and exact-rounding Shewchuk accumulation modes.

**Equivalents** NAG Mark 31.1 `X03` ([`x03aa`](#val-x03aa), [`x03ab`](#val-x03ab)); [`DotAcc`](../../../math/float/str/DotAcc.md); Python
`math.fsum` / `math.sumprod`.

## Contents

[Real inner products (\`x03aa\`)](#real-inner-products-x03aa) &middot;
[Complex inner products (\`x03ab\`)](#complex-inner-products-x03ab)

## Interface

<pre>
signature NAG_X03 =
sig
  val <a href="#val-x03aa">x03aa</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-nag_real_inner_prod">nag_real_inner_prod</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-x03aaadd">x03aaAdd</a> : real * RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-nag_real_inner_prod_add">nag_real_inner_prod_add</a> : real * RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-x03aaexact">x03aaExact</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-nag_real_inner_prod_exact">nag_real_inner_prod_exact</a> : RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-x03aak">x03aaK</a> : int * RealVector.vector * RealVector.vector -&gt; real
  val <a href="#val-nag_real_sum_exact">nag_real_sum_exact</a> : RealVector.vector -&gt; real
  val <a href="#val-x03ab">x03ab</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
  val <a href="#val-nag_complex_inner_prod">nag_complex_inner_prod</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
  val <a href="#val-x03abconj">x03abConj</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
  val <a href="#val-nag_complex_inner_prod_conj">nag_complex_inner_prod_conj</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
  val <a href="#val-x03abexact">x03abExact</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
  val <a href="#val-nag_complex_inner_prod_exact">nag_complex_inner_prod_exact</a> : Complex.t vector * Complex.t vector -&gt; Complex.t
end
</pre>

## Real inner products (\`x03aa\`)

### <a name="val-x03aa"></a>`x03aa`

```sml
val x03aa : RealVector.vector * RealVector.vector -> real
```

`x03aa (xs, ys)` computes the double-double compensated real inner product of `xs` and `ys`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `xs` and `ys` have different lengths.

**Equivalents** NAG [`x03aa`](#val-x03aa) ([`nag_real_inner_prod`](#val-nag_real_inner_prod)); [`DotAcc.dot2`](../../../math/float/sig/DOT_ACC.md#val-dot2).

### <a name="val-nag_real_inner_prod"></a>`nag_real_inner_prod`

```sml
val nag_real_inner_prod : RealVector.vector * RealVector.vector -> real
```

`nag_real_inner_prod (xs, ys)` computes the compensated real inner product of `xs` and `ys` ([`x03aa`](#val-x03aa)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `xs` and `ys` have different lengths.

**Equivalents** NAG [`x03aa`](#val-x03aa) ([`nag_real_inner_prod`](#val-nag_real_inner_prod)).

### <a name="val-x03aaadd"></a>`x03aaAdd`

```sml
val x03aaAdd : real * RealVector.vector * RealVector.vector -> real
```

`x03aaAdd (init, xs, ys)` computes `init + sum_i xs[i] * ys[i]` with 2-fold compensation.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `xs` and `ys` have different lengths.

**Equivalents** NAG [`x03aa`](#val-x03aa) with initial accumulator; [`DotAcc.dotAdd2`](../../../math/float/sig/DOT_ACC.md#val-dotadd2).

### <a name="val-nag_real_inner_prod_add"></a>`nag_real_inner_prod_add`

```sml
val nag_real_inner_prod_add : real * RealVector.vector * RealVector.vector -> real
```

`nag_real_inner_prod_add (init, xs, ys)` computes `init + sum_i xs[i] * ys[i]` ([`x03aaAdd`](#val-x03aaadd)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `xs` and `ys` have different lengths.

**Equivalents** NAG [`x03aa`](#val-x03aa) ([`nag_real_inner_prod`](#val-nag_real_inner_prod) with initial accumulator).

### <a name="val-x03aaexact"></a>`x03aaExact`

```sml
val x03aaExact : RealVector.vector * RealVector.vector -> real
```

`x03aaExact (xs, ys)` computes the correctly rounded real inner product via exact expansion arithmetic.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `xs` and `ys` have different lengths.

**Equivalents** NAG [`x03aa`](#val-x03aa) exact mode; [`DotAcc.dotExact`](../../../math/float/sig/DOT_ACC.md#val-dotexact); Python `math.sumprod`.

### <a name="val-nag_real_inner_prod_exact"></a>`nag_real_inner_prod_exact`

```sml
val nag_real_inner_prod_exact : RealVector.vector * RealVector.vector -> real
```

`nag_real_inner_prod_exact (xs, ys)` computes the correctly rounded real inner product ([`x03aaExact`](#val-x03aaexact)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `xs` and `ys` have different lengths.

**Equivalents** NAG [`x03aa`](#val-x03aa) exact mode; [`DotAcc.dotExact`](../../../math/float/sig/DOT_ACC.md#val-dotexact).

### <a name="val-x03aak"></a>`x03aaK`

```sml
val x03aaK : int * RealVector.vector * RealVector.vector -> real
```

`x03aaK (k, xs, ys)` computes the `k`\-fold compensated real inner product (`k >= 1`).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `k < 1` or lengths differ.

**Equivalents** [`DotAcc.dotK`](../../../math/float/sig/DOT_ACC.md#val-dotk).

### <a name="val-nag_real_sum_exact"></a>`nag_real_sum_exact`

```sml
val nag_real_sum_exact : RealVector.vector -> real
```

`nag_real_sum_exact xs` computes the correctly rounded sum of finite elements in `xs`.

**Equivalents** [`DotAcc.sumExact`](../../../math/float/sig/DOT_ACC.md#val-sumexact); Python `math.fsum`.

## Complex inner products (\`x03ab\`)

### <a name="val-x03ab"></a>`x03ab`

```sml
val x03ab : Complex.t vector * Complex.t vector -> Complex.t
```

`x03ab (zs, ws)` computes the compensated unconjugated complex inner product `sum_i zs[i] * ws[i]`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `zs` and `ws` have different lengths.

**Equivalents** NAG [`x03ab`](#val-x03ab) ([`nag_complex_inner_prod`](#val-nag_complex_inner_prod)); [`DotAcc.complexDot2`](../../../math/float/sig/DOT_ACC.md#val-complexdot2).

### <a name="val-nag_complex_inner_prod"></a>`nag_complex_inner_prod`

```sml
val nag_complex_inner_prod : Complex.t vector * Complex.t vector -> Complex.t
```

`nag_complex_inner_prod (zs, ws)` computes the compensated complex inner product ([`x03ab`](#val-x03ab)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `zs` and `ws` have different lengths.

**Equivalents** NAG [`x03ab`](#val-x03ab) ([`nag_complex_inner_prod`](#val-nag_complex_inner_prod)).

### <a name="val-x03abconj"></a>`x03abConj`

```sml
val x03abConj : Complex.t vector * Complex.t vector -> Complex.t
```

`x03abConj (zs, ws)` computes the compensated Hermitian inner product `sum_i conj(zs[i]) * ws[i]`.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `zs` and `ws` have different lengths.

**Equivalents** [`DotAcc.complexDotConj2`](../../../math/float/sig/DOT_ACC.md#val-complexdotconj2).

### <a name="val-nag_complex_inner_prod_conj"></a>`nag_complex_inner_prod_conj`

```sml
val nag_complex_inner_prod_conj : Complex.t vector * Complex.t vector -> Complex.t
```

`nag_complex_inner_prod_conj (zs, ws)` computes the compensated Hermitian inner product ([`x03abConj`](#val-x03abconj)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `zs` and `ws` have different lengths.

**Equivalents** [`DotAcc.complexDotConj2`](../../../math/float/sig/DOT_ACC.md#val-complexdotconj2).

### <a name="val-x03abexact"></a>`x03abExact`

```sml
val x03abExact : Complex.t vector * Complex.t vector -> Complex.t
```

`x03abExact (zs, ws)` computes the correctly rounded unconjugated complex inner product.

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `zs` and `ws` have different lengths.

**Equivalents** NAG [`x03ab`](#val-x03ab) exact mode; [`DotAcc.complexDotExact`](../../../math/float/sig/DOT_ACC.md#val-complexdotexact).

### <a name="val-nag_complex_inner_prod_exact"></a>`nag_complex_inner_prod_exact`

```sml
val nag_complex_inner_prod_exact : Complex.t vector * Complex.t vector -> Complex.t
```

`nag_complex_inner_prod_exact (zs, ws)` computes the correctly rounded complex inner product ([`x03abExact`](#val-x03abexact)).

**Raises** [`MathError.Error`](../../../math/algebra/sig/MATH_ERROR.md#exn-error) if `zs` and `ws` have different lengths.

**Equivalents** NAG [`x03ab`](#val-x03ab) exact mode; [`DotAcc.complexDotExact`](../../../math/float/sig/DOT_ACC.md#val-complexdotexact).

---

<sub>Generated by runedoc from lib/compat/nag/base/nag\_x03\_sig.sml; do not edit.</sub>
