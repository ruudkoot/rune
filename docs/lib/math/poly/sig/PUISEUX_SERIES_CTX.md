# signature PUISEUX_SERIES_CTX

[Polynomials](../README.md) &rsaquo; Mathematics &rsaquo; **PUISEUX_SERIES_CTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/math/poly/puiseux\_series\_sig.sml](../../../../../lib/math/poly/puiseux_series_sig.sml) |

## Synopsis

```sml
signature PUISEUX_SERIES_CTX
structure PuiseuxSeries :> PUISEUX_SERIES_CTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PuiseuxSeries`](../str/PuiseuxSeries.md) |  | [lib/math/poly/puiseux\_series.sml](../../../../../lib/math/poly/puiseux_series.sml) |

Truncated formal Puiseux series `sum c_k x^{(v+k)/e} + O(x^{(v+n)/e})` with
normalized fractional exponents over any [`RingCtx`](../../algebra/str/RingCtx.md) or `FieldCtx`, supporting
exact rational valuation, arithmetic, inversion, `n`\-th roots, rational
powers, formal calculus, composition, reversion, and Newton-Puiseux root
extraction and factorization over [`AlgClosure`](../../algebra/str/AlgClosure.md).

**Equivalents** Magma `PuiseuxSeriesRing`, `Valuation`, `ExponentDenominator`,
`Reversion`, `Roots`, `Factorization`; SageMath `PuiseuxSeriesRing`.

## Contents

[Construction and inspection](#construction-and-inspection) &middot;
[Arithmetic, calculus, roots, composition, and reversion](#arithmetic-calculus-roots-composition-and-reversion) &middot;
[Newton-Puiseux root extraction and factorization over \`AlgClosure\`](#newton-puiseux-root-extraction-and-factorization-over-algclosure)

## Interface

<pre>
signature PUISEUX_SERIES_CTX =
sig
  type 'a <a href="#type-pser">pser</a>
  val <a href="#val-zero">zero</a> : Rational.t -&gt; 'a pser
  val <a href="#val-const">const</a> : 'a RingCtx.ring_ctx -&gt; 'a * Rational.t -&gt; 'a pser
  val <a href="#val-frompowerseries">fromPowerSeries</a> : 'a RingCtx.ring_ctx -&gt; 'a PowerSeries.ser -&gt; 'a pser
  val <a href="#val-topowerseriesopt">toPowerSeriesOpt</a> : 'a RingCtx.ring_ctx -&gt; 'a pser -&gt; 'a PowerSeries.ser option
  val <a href="#val-frompoly">fromPoly</a> : 'a RingCtx.ring_ctx -&gt; 'a PolyCtx.poly * int -&gt; 'a pser
  val <a href="#val-fromterms">fromTerms</a> : 'a RingCtx.ring_ctx -&gt; {<a href="#fld-fromterms.terms">terms</a> : ('a * Rational.t) list, <a href="#fld-fromterms.prec">prec</a> : Rational.t} -&gt; 'a pser
  val <a href="#val-ramification">ramification</a> : 'a pser -&gt; int
  val <a href="#val-valuation">valuation</a> : 'a pser -&gt; Rational.t
  val <a href="#val-absprec">absPrec</a> : 'a pser -&gt; Rational.t
  val <a href="#val-relprec">relPrec</a> : 'a pser -&gt; Rational.t
  val <a href="#val-iszero">isZero</a> : 'a pser -&gt; bool
  val <a href="#val-coeff">coeff</a> : 'a RingCtx.ring_ctx -&gt; 'a pser * Rational.t -&gt; 'a
  val <a href="#val-toterms">toTerms</a> : 'a RingCtx.ring_ctx -&gt; 'a pser -&gt; ('a * Rational.t) list
  val <a href="#val-changeprec">changePrec</a> : 'a RingCtx.ring_ctx -&gt; 'a pser * Rational.t -&gt; 'a pser
  val <a href="#val-equal">equal</a> : 'a RingCtx.ring_ctx -&gt; 'a pser * 'a pser -&gt; bool
  val <a href="#val-tostring">toString</a> : 'a RingCtx.ring_ctx -&gt; string * 'a pser -&gt; string
  val <a href="#val-add">add</a> : 'a RingCtx.ring_ctx -&gt; 'a pser * 'a pser -&gt; 'a pser
  val <a href="#val-sub">sub</a> : 'a RingCtx.ring_ctx -&gt; 'a pser * 'a pser -&gt; 'a pser
  val <a href="#val-neg">neg</a> : 'a RingCtx.ring_ctx -&gt; 'a pser -&gt; 'a pser
  val <a href="#val-scale">scale</a> : 'a RingCtx.ring_ctx -&gt; 'a * 'a pser -&gt; 'a pser
  val <a href="#val-mul">mul</a> : 'a RingCtx.ring_ctx -&gt; 'a pser * 'a pser -&gt; 'a pser
  val <a href="#val-inv">inv</a> : 'a RingCtx.field_ctx -&gt; 'a pser -&gt; 'a pser
  val <a href="#val-divf">divF</a> : 'a RingCtx.field_ctx -&gt; 'a pser * 'a pser -&gt; 'a pser
  val <a href="#val-powint">powInt</a> : 'a RingCtx.field_ctx -&gt; 'a pser * int -&gt; 'a pser
  val <a href="#val-nthroot">nthRoot</a> : 'a RingCtx.field_ctx -&gt; ('a * int -&gt; 'a option) -&gt; 'a pser * int -&gt; 'a pser
  val <a href="#val-powrat">powRat</a> : 'a RingCtx.field_ctx -&gt; ('a * int -&gt; 'a option) -&gt; 'a pser * Rational.t -&gt; 'a pser
  val <a href="#val-deriv">deriv</a> : 'a RingCtx.field_ctx -&gt; 'a pser -&gt; 'a pser
  val <a href="#val-intformal">intFormal</a> : 'a RingCtx.field_ctx -&gt; 'a pser -&gt; 'a pser
  val <a href="#val-compose">compose</a> : 'a RingCtx.field_ctx -&gt; 'a pser * 'a pser -&gt; 'a pser
  val <a href="#val-composewithroot">composeWithRoot</a> : 'a RingCtx.field_ctx -&gt; ('a * int -&gt; 'a option) -&gt; 'a pser * 'a pser -&gt; 'a pser
  val <a href="#val-reversion">reversion</a> : 'a RingCtx.field_ctx -&gt; ('a * int -&gt; 'a option) -&gt; 'a pser -&gt; 'a pser
  val <a href="#val-puiseuxroots">puiseuxRoots</a> :
      'k AlgClosure.closure * 'k AlgClosure.elt pser PolyCtx.poly * int
      -&gt; 'k AlgClosure.closure * ('k AlgClosure.elt pser * int) list
  val <a href="#val-factor">factor</a> :
      'k AlgClosure.closure * 'k AlgClosure.elt pser PolyCtx.poly * int
      -&gt; 'k AlgClosure.closure * ('k AlgClosure.elt pser * ('k AlgClosure.elt pser PolyCtx.poly * int) list)
  val <a href="#val-fieldctx">fieldCtx</a> : 'a RingCtx.field_ctx -&gt; 'a pser RingCtx.field_ctx
end
</pre>

### <a name="type-pser"></a>`pser`

```sml
type 'a pser
```

Normalized truncated Puiseux series `sum c_k x^{(v+k)/e} + O(x^{(v+n)/e})`.

## Construction and inspection

### <a name="val-zero"></a>`zero`

```sml
val zero : Rational.t -> 'a pser
```

`zero prec` returns the zero Puiseux series `O(x^prec)` with exact rational precision `prec`.

### <a name="val-const"></a>`const`

```sml
val const : 'a RingCtx.ring_ctx -> 'a * Rational.t -> 'a pser
```

`const ctx (c, prec)` returns constant `c + O(x^prec)` (requiring `prec >= 0` when `c <> 0`).

### <a name="val-frompowerseries"></a>`fromPowerSeries`

```sml
val fromPowerSeries : 'a RingCtx.ring_ctx -> 'a PowerSeries.ser -> 'a pser
```

`fromPowerSeries ctx s` embeds a Laurent/power series `s in K((x))` with ramification `1`.

### <a name="val-topowerseriesopt"></a>`toPowerSeriesOpt`

```sml
val toPowerSeriesOpt : 'a RingCtx.ring_ctx -> 'a pser -> 'a PowerSeries.ser option
```

`toPowerSeriesOpt ctx s` converts `s` back to [`PowerSeries.ser`](../sig/POWER_SERIES_CTX.md#type-ser) if `ramification s = 1`, else `NONE`.

### <a name="val-frompoly"></a>`fromPoly`

```sml
val fromPoly : 'a RingCtx.ring_ctx -> 'a PolyCtx.poly * int -> 'a pser
```

`fromPoly ctx (p, prec)` converts polynomial `p` to a Puiseux series truncated to `prec` significant integer-exponent terms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `prec < 0`.

### <a name="val-fromterms"></a>`fromTerms`

```sml
val fromTerms : 'a RingCtx.ring_ctx -> {terms : ('a * Rational.t) list, prec : Rational.t} -> 'a pser
```

`fromTerms ctx {terms, prec}` constructs a normalized Puiseux series from `(coeff, exponent)` pairs truncated at `O(x^prec)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromterms.terms"></a>`terms` | `('a * Rational.t) list` |  |
| <a name="fld-fromterms.prec"></a>`prec` | `Rational.t` |  |

### <a name="val-ramification"></a>`ramification`

```sml
val ramification : 'a pser -> int
```

`ramification s` returns the normalized positive exponent denominator `e >= 1`.

**Equivalents** Magma `ExponentDenominator`.

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : 'a pser -> Rational.t
```

`valuation s` returns the exact rational valuation `v / e` of `s`.

**Equivalents** Magma `Valuation`.

### <a name="val-absprec"></a>`absPrec`

```sml
val absPrec : 'a pser -> Rational.t
```

`absPrec s` returns the exact rational truncation precision `(v + n) / e` of `s`.

### <a name="val-relprec"></a>`relPrec`

```sml
val relPrec : 'a pser -> Rational.t
```

`relPrec s` returns the exact rational relative precision `n / e` of `s`.

### <a name="val-iszero"></a>`isZero`

```sml
val isZero : 'a pser -> bool
```

`isZero s` returns `true` iff `s` has no nonzero terms below `absPrec s`.

### <a name="val-coeff"></a>`coeff`

```sml
val coeff : 'a RingCtx.ring_ctx -> 'a pser * Rational.t -> 'a
```

`coeff ctx (s, exp)` returns the coefficient of `x^exp` (`#zero ctx` if `exp < valuation s`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `exp >= absPrec s`.

### <a name="val-toterms"></a>`toTerms`

```sml
val toTerms : 'a RingCtx.ring_ctx -> 'a pser -> ('a * Rational.t) list
```

`toTerms ctx s` returns all nonzero `(coeff, exponent)` pairs of `s` in ascending exponent order.

### <a name="val-changeprec"></a>`changePrec`

```sml
val changePrec : 'a RingCtx.ring_ctx -> 'a pser * Rational.t -> 'a pser
```

`changePrec ctx (s, newPrec)` truncates `s` to `O(x^newPrec)` (requiring `newPrec <= absPrec s`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `newPrec > absPrec s`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> bool
```

`equal ctx (a, b)` tests equality of `a` and `b` up to `min (absPrec a, absPrec b)`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a RingCtx.ring_ctx -> string * 'a pser -> string
```

`toString ctx (varName, s)` formats `s` in canonical ASCII Puiseux notation.

## Arithmetic, calculus, roots, composition, and reversion

### <a name="val-add"></a>`add`

```sml
val add : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> 'a pser
```

`add ctx (a, b)` returns `a + b`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> 'a pser
```

`sub ctx (a, b)` returns `a - b`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a RingCtx.ring_ctx -> 'a pser -> 'a pser
```

`neg ctx a` returns `-a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a RingCtx.ring_ctx -> 'a * 'a pser -> 'a pser
```

`scale ctx (c, a)` returns `c * a`.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a RingCtx.ring_ctx -> 'a pser * 'a pser -> 'a pser
```

`mul ctx (a, b)` returns `a * b`.

### <a name="val-inv"></a>`inv`

```sml
val inv : 'a RingCtx.field_ctx -> 'a pser -> 'a pser
```

`inv ctx a` returns `1 / a` in `K{{x}}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero a`.

### <a name="val-divf"></a>`divF`

```sml
val divF : 'a RingCtx.field_ctx -> 'a pser * 'a pser -> 'a pser
```

`divF ctx (a, b)` returns `a / b` in `K{{x}}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `isZero b`.

### <a name="val-powint"></a>`powInt`

```sml
val powInt : 'a RingCtx.field_ctx -> 'a pser * int -> 'a pser
```

`powInt ctx (a, k)` computes integer power `a^k` in `K{{x}}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `k < 0` and `isZero a`.

### <a name="val-nthroot"></a>`nthRoot`

```sml
val nthRoot : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser * int -> 'a pser
```

`nthRoot ctx rootFn (a, n)` computes `a^(1/n)` using `rootFn (lc, n)` for the leading coefficient root.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DivByZero` if `n < 1`, `isZero a`, char divides `n`, or `rootFn` returns `NONE`.

### <a name="val-powrat"></a>`powRat`

```sml
val powRat : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser * Rational.t -> 'a pser
```

`powRat ctx rootFn (a, q)` computes exact rational power `a^q` using `rootFn` for denominator roots.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DivByZero` on invalid root or zero base with negative exponent.

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : 'a RingCtx.field_ctx -> 'a pser -> 'a pser
```

`deriv ctx s` computes the formal derivative `ds/dx` in `K{{x}}`.

### <a name="val-intformal"></a>`intFormal`

```sml
val intFormal : 'a RingCtx.field_ctx -> 'a pser -> 'a pser
```

`intFormal ctx s` computes the formal antiderivative (requiring no `x^(-1)` term).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DivByZero` if `s` has an `x^(-1)` term or characteristic divides an exponent.

### <a name="val-compose"></a>`compose`

```sml
val compose : 'a RingCtx.field_ctx -> 'a pser * 'a pser -> 'a pser
```

`compose ctx (f, g)` computes `f(g(x))` for `valuation g > 0` when `ramification f = 1` or leading coefficient of `g` is `1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation g <= 0` or fractional root of leading coefficient is needed.

### <a name="val-composewithroot"></a>`composeWithRoot`

```sml
val composeWithRoot : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser * 'a pser -> 'a pser
```

`composeWithRoot ctx rootFn (f, g)` computes `f(g(x))` for any `valuation g > 0` using `rootFn` for fractional leading-coefficient roots.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valuation g <= 0` or root extraction fails.

### <a name="val-reversion"></a>`reversion`

```sml
val reversion : 'a RingCtx.field_ctx -> ('a * int -> 'a option) -> 'a pser -> 'a pser
```

`reversion ctx rootFn s` computes the compositional inverse `s^(-1)(x)` for `valuation s > 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Precision` if `valuation s <= 0`, `isZero s`, or leading root fails.

**Equivalents** Magma `Reversion`.

## Newton-Puiseux root extraction and factorization over \`AlgClosure\`

### <a name="val-puiseuxroots"></a>`puiseuxRoots`

```sml
val puiseuxRoots :
    'k AlgClosure.closure * 'k AlgClosure.elt pser PolyCtx.poly * int
    -> 'k AlgClosure.closure * ('k AlgClosure.elt pser * int) list
```

`puiseuxRoots (ac, poly, precTerms)` extracts all Puiseux series roots of `poly(y)` over [`AlgClosure`](../../algebra/str/AlgClosure.md) up to `precTerms` significant terms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` if `poly` is zero, `precTerms < 1`, or wild positive-characteristic ramification occurs.

**Equivalents** Magma `Roots` over `RngSerPuis`.

### <a name="val-factor"></a>`factor`

```sml
val factor :
    'k AlgClosure.closure * 'k AlgClosure.elt pser PolyCtx.poly * int
    -> 'k AlgClosure.closure * ('k AlgClosure.elt pser * ('k AlgClosure.elt pser PolyCtx.poly * int) list)
```

`factor (ac, poly, precTerms)` factors `poly(y)` over [`AlgClosure`](../../algebra/str/AlgClosure.md) Puiseux series into `(ac', (leadCoeff, [(y - r_i, mult)]))`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Unsupported` on invalid inputs.

**Equivalents** Magma `Factorization` over `RngSerPuis`.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : 'a RingCtx.field_ctx -> 'a pser RingCtx.field_ctx
```

`fieldCtx ctx` exposes `K{{x}}` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

---

<sub>Generated by runedoc from lib/math/poly/puiseux\_series\_sig.sml; do not edit.</sub>
