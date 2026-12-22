# signature PADIC

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **PADIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/math/padic/padic\_sig.sml](../../../../../lib/math/padic/padic_sig.sml) |

## Synopsis

```sml
signature PADIC
structure Padic :> PADIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Padic`](../str/Padic.md) |  | [lib/math/padic/padic.sml](../../../../../lib/math/padic/padic.sml) |

Arbitrary-precision p-adic numbers `Q_p`, Teichmuller lifts, and p-adic
elementary and Morita Gamma functions.

**Equivalents** PARI/GP `O(p^e)`, `padicprec`, [`valuation`](#val-valuation), [`lift`](#val-lift), `liftint`,
[`teichmuller`](#val-teichmuller), [`exp`](#val-exp), [`log`](#val-log), `sqrt`, `sqrtn`, [`gamma`](#val-gamma), `lngamma`; FLINT
`padic.h`; SageMath `Qp`.

## Contents

[Types](#types) &middot;
[Field and element construction](#field-and-element-construction) &middot;
[Arithmetic](#arithmetic) &middot;
[p-adic roots, Teichmuller lifts, and transcendental functions](#p-adic-roots-teichmuller-lifts-and-transcendental-functions)

## Interface

<pre>
signature PADIC =
sig
  type <a href="#type-field">field</a>
  eqtype <a href="#type-t">t</a>
  val <a href="#val-makefield">makeField</a> : IntInf.int -&gt; field
  val <a href="#val-prime">prime</a> : field -&gt; IntInf.int
  val <a href="#val-zero">zero</a> : field * int -&gt; t
  val <a href="#val-fromint">fromInt</a> : field * IntInf.int * int -&gt; t
  val <a href="#val-fromrat">fromRat</a> : field * Rational.t * int -&gt; t
  val <a href="#val-valuation">valuation</a> : t -&gt; int
  val <a href="#val-relprec">relPrec</a> : t -&gt; int
  val <a href="#val-iszero">isZero</a> : t -&gt; bool
  val <a href="#val-lift">lift</a> : field * t -&gt; Rational.t
  val <a href="#val-changeprec">changePrec</a> : field * t * int -&gt; t
  val <a href="#val-add">add</a> : field * t * t -&gt; t
  val <a href="#val-sub">sub</a> : field * t * t -&gt; t
  val <a href="#val-neg">neg</a> : field * t -&gt; t
  val <a href="#val-mul">mul</a> : field * t * t -&gt; t
  val <a href="#val-inv">inv</a> : field * t -&gt; t
  val <a href="#val-divf">divF</a> : field * t * t -&gt; t
  val <a href="#val-pow">pow</a> : field * t * IntInf.int -&gt; t
  val <a href="#val-sqrtopt">sqrtOpt</a> : field * t -&gt; t option
  val <a href="#val-sqrtnopt">sqrtnOpt</a> : field * t * int -&gt; t option
  val <a href="#val-teichmuller">teichmuller</a> : field * t -&gt; t
  val <a href="#val-exp">exp</a> : field * t -&gt; t
  val <a href="#val-log">log</a> : field * t -&gt; t
  val <a href="#val-gamma">gamma</a> : field * t -&gt; t
  val <a href="#val-lngamma">lnGamma</a> : field * t -&gt; t
  val <a href="#val-tostring">toString</a> : field * t -&gt; string
  val <a href="#val-valuedfieldctx">valuedFieldCtx</a> : field * int -&gt; t RingCtx.valued_field_ctx
end
</pre>

## Types

### <a name="type-field"></a>`field`

```sml
type field
```

Handle for the p-adic field `Q_p` at prime `p`.

### <a name="type-t"></a>`t`

```sml
eqtype t
```

Truncated p-adic number `p^v * (u + O(p^e))` (`u in [1, p^e)` coprime to `p`) or zero `O(p^v)`.

## Field and element construction

### <a name="val-makefield"></a>`makeField`

```sml
val makeField : IntInf.int -> field
```

`makeField p` constructs the p-adic field handle `Q_p` for prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

### <a name="val-prime"></a>`prime`

```sml
val prime : field -> IntInf.int
```

`prime f` returns the prime `p` of `f`.

### <a name="val-zero"></a>`zero`

```sml
val zero : field * int -> t
```

`zero (f, valn)` constructs p-adic zero `O(p^valn)`.

**Equivalents** PARI/GP `O(p^valn)`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : field * IntInf.int * int -> t
```

`fromInt (f, n, relPrec)` embeds integer `n` into `Q_p` with `relPrec >= 1` significant p-adic digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `relPrec < 1`.

### <a name="val-fromrat"></a>`fromRat`

```sml
val fromRat : field * Rational.t * int -> t
```

`fromRat (f, r, relPrec)` embeds exact rational `r` into `Q_p` with `relPrec >= 1` significant digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `relPrec < 1`.

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : t -> int
```

`valuation x` returns `v_p(x)` (the exponent of `O(p^v)` for zero).

**Equivalents** PARI/GP [`valuation`](#val-valuation).

### <a name="val-relprec"></a>`relPrec`

```sml
val relPrec : t -> int
```

`relPrec x` returns the number of significant p-adic digits (`0` for `O(p^v)`).

**Equivalents** PARI/GP `padicprec`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : t -> bool
```

`isZero x` returns `true` iff `x` represents `O(p^v)`.

### <a name="val-lift"></a>`lift`

```sml
val lift : field * t -> Rational.t
```

`lift (f, x)` returns a rational approximation `r` agreeing with `x` to its precision.

**Equivalents** PARI/GP [`lift`](#val-lift), `liftint`.

### <a name="val-changeprec"></a>`changePrec`

```sml
val changePrec : field * t * int -> t
```

`changePrec (f, x, newRelPrec)` truncates or extends `x` to `newRelPrec` digits.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `newRelPrec < 0`.

## Arithmetic

### <a name="val-add"></a>`add`

```sml
val add : field * t * t -> t
```

`add (f, a, b)` computes `a + b` in `Q_p`.

### <a name="val-sub"></a>`sub`

```sml
val sub : field * t * t -> t
```

`sub (f, a, b)` computes `a - b` in `Q_p`.

### <a name="val-neg"></a>`neg`

```sml
val neg : field * t -> t
```

`neg (f, a)` computes `-a` in `Q_p`.

### <a name="val-mul"></a>`mul`

```sml
val mul : field * t * t -> t
```

`mul (f, a, b)` computes `a * b` in `Q_p`.

### <a name="val-inv"></a>`inv`

```sml
val inv : field * t -> t
```

`inv (f, a)` computes `a^-1` in `Q_p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a`.

### <a name="val-divf"></a>`divF`

```sml
val divF : field * t * t -> t
```

`divF (f, a, b)` computes `a / b` in `Q_p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero b`.

### <a name="val-pow"></a>`pow`

```sml
val pow : field * t * IntInf.int -> t
```

`pow (f, a, n)` computes `a^n` for signed integer `n`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a` and `n < 0`.

## p-adic roots, Teichmuller lifts, and transcendental functions

### <a name="val-sqrtopt"></a>`sqrtOpt`

```sml
val sqrtOpt : field * t -> t option
```

`sqrtOpt (f, a)` returns `SOME s` with `s^2 = a` in `Q_p`, or `NONE` if `a` is not a square in `Q_p`.

**Equivalents** PARI/GP `sqrt`; FLINT `padic_sqrt`.

### <a name="val-sqrtnopt"></a>`sqrtnOpt`

```sml
val sqrtnOpt : field * t * int -> t option
```

`sqrtnOpt (f, a, n)` returns `SOME r` with `r^n = a` in `Q_p`, or `NONE` if no `n`\-th root exists.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n = 0`.

**Equivalents** PARI/GP `sqrtn`.

### <a name="val-teichmuller"></a>`teichmuller`

```sml
val teichmuller : field * t -> t
```

`teichmuller (f, a)` computes the `(p-1)`\-st root of unity in `Z_p` congruent to unit `a` mod `p` (or `+/- 1` for `p = 2`).

**Equivalents** PARI/GP [`teichmuller`](#val-teichmuller); FLINT `padic_teichmuller`.

### <a name="val-exp"></a>`exp`

```sml
val exp : field * t -> t
```

`exp (f, a)` computes the p-adic exponential `exp_p(a)` on its convergence disk (`v_p(a) > 1/(p-1)`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if outside the convergence disk.

**Equivalents** PARI/GP [`exp`](#val-exp); FLINT `padic_exp`.

### <a name="val-log"></a>`log`

```sml
val log : field * t -> t
```

`log (f, a)` computes the Iwasawa p-adic logarithm `log_p(a)` (with `log_p(p) = 0`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `isZero a`.

**Equivalents** PARI/GP [`log`](#val-log); FLINT `padic_log`.

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : field * t -> t
```

`gamma (f, a)` computes Morita's p-adic Gamma function `Gamma_p(a)` for `a in Z_p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation a < 0`.

**Equivalents** PARI/GP [`gamma`](#val-gamma).

### <a name="val-lngamma"></a>`lnGamma`

```sml
val lnGamma : field * t -> t
```

`lnGamma (f, a)` computes `log_p(Gamma_p(a))` / Diamond's p-adic log-gamma function.

**Equivalents** PARI/GP `lngamma`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : field * t -> string
```

`toString (f, x)` formats `x` as `c_0 + c_1*p + ... + O(p^N)`.

### <a name="val-valuedfieldctx"></a>`valuedFieldCtx`

```sml
val valuedFieldCtx : field * int -> t RingCtx.valued_field_ctx
```

`valuedFieldCtx (f, defaultPrec)` exposes `Q_p` as a [`RingCtx.valued_field_ctx`](../../algebra/sig/RING_CTX.md#type-valued_field_ctx).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `defaultPrec < 1`.

---

<sub>Generated by runedoc from lib/math/padic/padic\_sig.sml; do not edit.</sub>
