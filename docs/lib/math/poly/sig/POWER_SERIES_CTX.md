# signature POWER_SERIES_CTX

[Polynomials](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **POWER_SERIES_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/power\_series\_sig.sml](../../../../../lib/math/poly/power_series_sig.sml) |

## Synopsis

```sml
signature POWER_SERIES_CTX
structure PowerSeries :> POWER_SERIES_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PowerSeries`](../str/PowerSeries.md) |  | [lib/math/poly/power\_series.sml](../../../../../lib/math/poly/power_series.sml) |

Formal power and Laurent series `K((x))` over any [`RingCtx`](../../algebra/str/RingCtx.md) or `FieldCtx`.

Supports reversion (`serreverse`), Hadamard convolution (`serconvol`),
Borel-Laplace transform (`serlaplace`), Taylor expansion, [`exp`](#val-exp)/[`log`](#val-log)/[`sqrt`](#val-sqrt),
and algebraic/differential dependence detection (`seralgdep`/`serdiffdep`).

**Equivalents** PARI/GP `Ser`, `O`, `serprec`, `serchop`, `serreverse`,
`serconvol`, `serlaplace`, `seralgdep`, `serdiffdep`, [`taylor`](#val-taylor), [`truncate`](#val-truncate);
SageMath `LaurentSeriesRing`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic, calculus, and series transforms](#arithmetic-calculus-and-series-transforms) &middot;
[Algebraic and differential relations](#algebraic-and-differential-relations)

## Interface

<pre>
signature POWER_SERIES_CTX =
sig
  type 'a <a href="#type-ser">ser</a>
  val <a href="#val-zero">zero</a> : int -&gt; 'a ser
  val <a href="#val-frompoly">fromPoly</a> : 'a RingCtx.ring_ctx -&gt; 'a PolyCtx.poly * int -&gt; 'a ser
  val <a href="#val-fromcoeffs">fromCoeffs</a> : 'a RingCtx.ring_ctx -&gt; {<a href="#fld-fromcoeffs.valuation">valuation</a> : int, <a href="#fld-fromcoeffs.coeffs">coeffs</a> : 'a vector} -&gt; 'a ser
  val <a href="#val-valuation">valuation</a> : 'a ser -&gt; int
  val <a href="#val-relprec">relPrec</a> : 'a ser -&gt; int
  val <a href="#val-coeff">coeff</a> : 'a RingCtx.ring_ctx -&gt; 'a ser * int -&gt; 'a
  val <a href="#val-truncate">truncate</a> : 'a RingCtx.ring_ctx -&gt; 'a ser -&gt; 'a PolyCtx.poly
  val <a href="#val-chop">chop</a> : 'a RingCtx.ring_ctx -&gt; 'a ser * int -&gt; 'a ser
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a ser * 'a ser -&gt; 'a ser
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a ser * 'a ser -&gt; 'a ser
  val <a href="#val-neg">neg</a> : 'a RingCtx.ring_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a ser * 'a ser -&gt; 'a ser
  val <a href="#val-inv">inv</a> : 'a RingCtx.field_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-divf">divF</a> : 'a RingCtx.field_ctx -&gt; 'a ser * 'a ser -&gt; 'a ser
  val <a href="#val-deriv">deriv</a> : 'a RingCtx.ring_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-intformal">intFormal</a> : 'a RingCtx.field_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-compose">compose</a> : 'a RingCtx.field_ctx -&gt; 'a ser * 'a ser -&gt; 'a ser
  val <a href="#val-reverse">reverse</a> : 'a RingCtx.field_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-convol">convol</a> : 'a RingCtx.ring_ctx -&gt; 'a ser * 'a ser -&gt; 'a ser
  val <a href="#val-laplace">laplace</a> : 'a RingCtx.ring_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-taylor">taylor</a> : 'a RingCtx.field_ctx -&gt; 'a RatFunc.rfrac * int -&gt; 'a ser
  val <a href="#val-exp">exp</a> : 'a RingCtx.field_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-log">log</a> : 'a RingCtx.field_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-sqrt">sqrt</a> : 'a RingCtx.field_ctx -&gt; 'a ser -&gt; 'a ser
  val <a href="#val-algdep">algDep</a> : 'a RingCtx.field_ctx -&gt; {<a href="#fld-algdep.series">series</a> : 'a ser, <a href="#fld-algdep.polydeg">polyDeg</a> : int, <a href="#fld-algdep.coeffdeg">coeffDeg</a> : int} -&gt; 'a PolyCtx.poly vector option
  val <a href="#val-diffdep">diffDep</a> : 'a RingCtx.field_ctx -&gt; {<a href="#fld-diffdep.series">series</a> : 'a ser, <a href="#fld-diffdep.order">order</a> : int, <a href="#fld-diffdep.coeffdeg">coeffDeg</a> : int} -&gt; 'a PolyCtx.poly vector option
  val <a href="#val-valuedfieldctx">valuedFieldCtx</a> : 'a RingCtx.field_ctx -&gt; 'a ser RingCtx.valued_field_ctx
end
</pre>

### <a name="type-ser"></a>`ser`

```sml
type 'a ser
```

Truncated formal Laurent series `x^valn * sum_{k=0}^{n-1} c_k x^k + O(x^{valn + n})`.

## Construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : int -> 'a ser
```

`zero valn` returns `O(x^valn)` (zero series with precision `valn`).

**Equivalents** PARI/GP `O(x^valn)`.

### <a name="val-frompoly"></a>`fromPoly`

```sml
val fromPoly : 'a RingCtx.ring_ctx -> 'a PolyCtx.poly * int -> 'a ser
```

`fromPoly ctx (p, prec)` converts polynomial `p` to a series truncated to `prec` significant terms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `prec < 0`.

**Equivalents** PARI/GP `Ser`.

### <a name="val-fromcoeffs"></a>`fromCoeffs`

```sml
val fromCoeffs : 'a RingCtx.ring_ctx -> {valuation : int, coeffs : 'a vector} -> 'a ser
```

`fromCoeffs ctx {valuation, coeffs}` constructs a normalized Laurent series from explicit valuation and coefficients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromcoeffs.valuation"></a>`valuation` | `int` |  |
| <a name="fld-fromcoeffs.coeffs"></a>`coeffs` | `'a vector` |  |

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : 'a ser -> int
```

`valuation s` returns the valuation `v` of `s`.

**Equivalents** PARI/GP [`valuation`](#val-valuation).

### <a name="val-relprec"></a>`relPrec`

```sml
val relPrec : 'a ser -> int
```

`relPrec s` returns the relative precision (number of significant terms `n`).

**Equivalents** PARI/GP `serprec`.

### <a name="val-coeff"></a>`coeff`

```sml
val coeff : 'a RingCtx.ring_ctx -> 'a ser * int -> 'a
```

`coeff ctx (s, k)` returns the coefficient of `x^k` (`#zero ctx` if `k < valuation s`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `k >= valuation s + relPrec s`.

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : 'a RingCtx.ring_ctx -> 'a ser -> 'a PolyCtx.poly
```

`truncate ctx s` drops the `O(x^N)` remainder and returns the polynomial part (requiring `valuation s >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation s < 0`.

**Equivalents** PARI/GP [`truncate`](#val-truncate).

### <a name="val-chop"></a>`chop`

```sml
val chop : 'a RingCtx.ring_ctx -> 'a ser * int -> 'a ser
```

`chop ctx (s, minDeg)` removes all terms of degree `< minDeg` from `s`.

**Equivalents** PARI/GP `serchop`.

## Arithmetic, calculus, and series transforms

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser
```

`add ctx (a, b)` returns `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser
```

`sub ctx (a, b)` returns `a - b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser
```

`neg ctx a` returns `-a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser
```

`mul ctx (a, b)` returns `a * b`.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a RingCtx.field_ctx -> 'a ser -> 'a ser
```

`inv ctx a` returns `1 / a` in `K((x))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a` is `O(x^v)`.

### <a name="val-divf"></a>`divF`

```sml
val divF : 'a RingCtx.field_ctx -> 'a ser * 'a ser -> 'a ser
```

`divF ctx (a, b)` returns `a / b` in `K((x))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `b` is `O(x^v)`.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser
```

`deriv ctx s` computes the formal derivative `ds/dx`.

**Equivalents** PARI/GP [`deriv`](#val-deriv).

### <a name="val-intformal"></a>`intFormal`

```sml
val intFormal : 'a RingCtx.field_ctx -> 'a ser -> 'a ser
```

`intFormal ctx s` computes the formal antiderivative (requiring no `x^(-1)` term).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `s` has a nonzero `x^(-1)` term or `DivByZero` in positive characteristic.

**Equivalents** PARI/GP `intformal`.

### <a name="val-compose"></a>`compose`

```sml
val compose : 'a RingCtx.field_ctx -> 'a ser * 'a ser -> 'a ser
```

`compose ctx (f, g)` computes `f(g(x))` (requiring `valuation g >= 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation g < 1` or `DivByZero` if `valuation f < 0` and `g` is `O(x^v)`.

### <a name="val-reverse"></a>`reverse`

```sml
val reverse : 'a RingCtx.field_ctx -> 'a ser -> 'a ser
```

`reverse ctx s` computes the compositional inverse `s^(-1)(x)` (requiring `valuation s = 1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation s <> 1` or `Precision` if `s` is `O(x)`.

**Equivalents** PARI/GP `serreverse`.

### <a name="val-convol"></a>`convol`

```sml
val convol : 'a RingCtx.ring_ctx -> 'a ser * 'a ser -> 'a ser
```

`convol ctx (a, b)` computes the Hadamard product `sum a_k * b_k * x^k`.

**Equivalents** PARI/GP `serconvol`.

### <a name="val-laplace"></a>`laplace`

```sml
val laplace : 'a RingCtx.ring_ctx -> 'a ser -> 'a ser
```

`laplace ctx s` computes the formal Borel-Laplace transform `sum k! * a_k * x^k` (`valuation s >= 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation s < 0`.

**Equivalents** PARI/GP `serlaplace`.

### <a name="val-taylor"></a>`taylor`

```sml
val taylor : 'a RingCtx.field_ctx -> 'a RatFunc.rfrac * int -> 'a ser
```

`taylor ctx (rfrac, prec)` expands rational function `rfrac` as a power/Laurent series of relative precision `prec`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `prec < 0`.

**Equivalents** PARI/GP [`taylor`](#val-taylor).

### <a name="val-exp"></a>`exp`

```sml
val exp : 'a RingCtx.field_ctx -> 'a ser -> 'a ser
```

`exp ctx s` computes `exp(s)` in characteristic 0 (`valuation s >= 1`, or `s_0 = 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation s < 1`, or `DivByZero` in positive characteristic.

### <a name="val-log"></a>`log`

```sml
val log : 'a RingCtx.field_ctx -> 'a ser -> 'a ser
```

`log ctx s` computes `log(s)` in characteristic 0 (`valuation s = 0`, constant term `1`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation s <> 0` or constant term is not `1`, or `DivByZero` in positive characteristic.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : 'a RingCtx.field_ctx -> 'a ser -> 'a ser
```

`sqrt ctx s` computes `sqrt(s)` in characteristic `<> 2` (even valuation).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if characteristic is `2`, valuation is odd, or leading coefficient is not a square.

## Algebraic and differential relations

### <a name="val-algdep"></a>`algDep`

```sml
val algDep : 'a RingCtx.field_ctx -> {series : 'a ser, polyDeg : int, coeffDeg : int} -> 'a PolyCtx.poly vector option
```

`algDep ctx {series, polyDeg, coeffDeg}` searches for a nonzero bivariate polynomial `P(x, y)` annihilating `series(x)`.

Requires `deg_y P <= polyDeg` and `deg_x P <= coeffDeg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if degrees are negative or `Precision` if `series` has too few terms.

**Equivalents** PARI/GP `seralgdep`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-algdep.series"></a>`series` | `'a ser` |  |
| <a name="fld-algdep.polydeg"></a>`polyDeg` | `int` |  |
| <a name="fld-algdep.coeffdeg"></a>`coeffDeg` | `int` |  |

### <a name="val-diffdep"></a>`diffDep`

```sml
val diffDep : 'a RingCtx.field_ctx -> {series : 'a ser, order : int, coeffDeg : int} -> 'a PolyCtx.poly vector option
```

`diffDep ctx {series, order, coeffDeg}` searches for a linear ODE `sum_{k=0}^order P_k(x) * s^(k)(x) = 0` with `deg P_k <= coeffDeg`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `order < 0` or `coeffDeg < 0` or `Precision` if `series` has too few terms.

**Equivalents** PARI/GP `serdiffdep`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diffdep.series"></a>`series` | `'a ser` |  |
| <a name="fld-diffdep.order"></a>`order` | `int` |  |
| <a name="fld-diffdep.coeffdeg"></a>`coeffDeg` | `int` |  |

### <a name="val-valuedfieldctx"></a>`valuedFieldCtx`

```sml
val valuedFieldCtx : 'a RingCtx.field_ctx -> 'a ser RingCtx.valued_field_ctx
```

`valuedFieldCtx ctx` exposes `K((x))` as a [`RingCtx.valued_field_ctx`](../../algebra/sig/RING_CTX.md#type-valued_field_ctx).

---

<sub>Generated by runedoc from lib/math/poly/power\_series\_sig.sml; do not edit.</sub>
