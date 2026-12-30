# signature MAGMA_RNG_SER

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_SER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_rng\_ser\_sig.sml](../../../../../lib/compat/magma/commalg/magma_rng_ser_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_SER
structure MagmaRngSer :> MAGMA_RNG_SER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngSer`](../str/MagmaRngSer.md) | Typed Magma V2.30 power, Laurent, and Puiseux series facade (`H51`: `RngSer`), dispatching directly to `PuiseuxSeries`. | [lib/compat/magma/commalg/magma\_rng\_ser.sml](../../../../../lib/compat/magma/commalg/magma_rng_ser.sml) |

Typed Magma V2.30 power, Laurent, and Puiseux series facade (`H51`: `RngSer`),
wrapping [`PowerSeries`](../../../math/poly/str/PowerSeries.md) and [`PuiseuxSeries`](../../../math/poly/str/PuiseuxSeries.md).

**Equivalents** Magma V2.30 Handbook Chapter H51 (`RngSerPow`, `RngSerLaur`,
`RngSerPuis`).

## Interface

<pre>
signature MAGMA_RNG_SER =
sig
  type 'a <a href="#type-rng_ser_laur">rng_ser_laur</a>
  type 'a <a href="#type-rng_ser_puis">rng_ser_puis</a>
  val <a href="#val-laurentseriesring">LaurentSeriesRing</a> : 'a RingCtx.field_ctx * int -&gt; 'a rng_ser_laur
  val <a href="#val-puiseuxseriesring">PuiseuxSeriesRing</a> : 'a RingCtx.field_ctx * int -&gt; 'a rng_ser_puis
  val <a href="#val-valuation">Valuation</a> : 'a PuiseuxSeries.pser -&gt; Rational.t
  val <a href="#val-exponentdenominator">ExponentDenominator</a> : 'a PuiseuxSeries.pser -&gt; int
  val <a href="#val-absoluteprecision">AbsolutePrecision</a> : 'a PuiseuxSeries.pser -&gt; Rational.t
  val <a href="#val-relativeprecision">RelativePrecision</a> : 'a PuiseuxSeries.pser -&gt; Rational.t
  val <a href="#val-coefficient">Coefficient</a> : 'a rng_ser_puis * 'a PuiseuxSeries.pser * Rational.t -&gt; 'a
  val <a href="#val-derivative">Derivative</a> : 'a rng_ser_puis * 'a PuiseuxSeries.pser -&gt; 'a PuiseuxSeries.pser
  val <a href="#val-integral">Integral</a> : 'a rng_ser_puis * 'a PuiseuxSeries.pser -&gt; 'a PuiseuxSeries.pser
  val <a href="#val-reversion">Reversion</a> :
      'a rng_ser_puis * ('a * int -&gt; 'a option) * 'a PuiseuxSeries.pser -&gt; 'a PuiseuxSeries.pser
  val <a href="#val-roots">Roots</a> :
      'k AlgClosure.closure * 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int
      -&gt; 'k AlgClosure.closure * ('k AlgClosure.elt PuiseuxSeries.pser * int) list
  val <a href="#val-factorization">Factorization</a> :
      'k AlgClosure.closure * 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int
      -&gt; 'k AlgClosure.closure
         * (('k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int) list * 'k AlgClosure.elt PuiseuxSeries.pser)
end
</pre>

### <a name="type-rng_ser_laur"></a>`rng_ser_laur`

```sml
type 'a rng_ser_laur
```

Laurent series ring handle `K((x))` with default precision.

### <a name="type-rng_ser_puis"></a>`rng_ser_puis`

```sml
type 'a rng_ser_puis
```

Puiseux series ring handle `K{{x}}` with default precision.

### <a name="val-laurentseriesring"></a>`LaurentSeriesRing`

```sml
val LaurentSeriesRing : 'a RingCtx.field_ctx * int -> 'a rng_ser_laur
```

`LaurentSeriesRing (fctx, defaultPrec)` constructs `K((x))` with default precision `defaultPrec`.

**Equivalents** Magma V2.30 [`LaurentSeriesRing`](#val-laurentseriesring).

### <a name="val-puiseuxseriesring"></a>`PuiseuxSeriesRing`

```sml
val PuiseuxSeriesRing : 'a RingCtx.field_ctx * int -> 'a rng_ser_puis
```

`PuiseuxSeriesRing (fctx, defaultPrec)` constructs `K{{x}}` with default precision `defaultPrec`.

**Equivalents** Magma V2.30 [`PuiseuxSeriesRing`](#val-puiseuxseriesring).

### <a name="val-valuation"></a>`Valuation`

```sml
val Valuation : 'a PuiseuxSeries.pser -> Rational.t
```

`Valuation s` returns the exact rational valuation of Puiseux series `s`.

**Equivalents** Magma V2.30 [`Valuation`](#val-valuation).

### <a name="val-exponentdenominator"></a>`ExponentDenominator`

```sml
val ExponentDenominator : 'a PuiseuxSeries.pser -> int
```

`ExponentDenominator s` returns the normalized fractional exponent denominator of `s`.

**Equivalents** Magma V2.30 [`ExponentDenominator`](#val-exponentdenominator).

### <a name="val-absoluteprecision"></a>`AbsolutePrecision`

```sml
val AbsolutePrecision : 'a PuiseuxSeries.pser -> Rational.t
```

`AbsolutePrecision s` returns the absolute rational truncation precision of `s`.

**Equivalents** Magma V2.30 [`AbsolutePrecision`](#val-absoluteprecision).

### <a name="val-relativeprecision"></a>`RelativePrecision`

```sml
val RelativePrecision : 'a PuiseuxSeries.pser -> Rational.t
```

`RelativePrecision s` returns the relative rational precision of `s`.

**Equivalents** Magma V2.30 [`RelativePrecision`](#val-relativeprecision).

### <a name="val-coefficient"></a>`Coefficient`

```sml
val Coefficient : 'a rng_ser_puis * 'a PuiseuxSeries.pser * Rational.t -> 'a
```

`Coefficient (R, s, q)` extracts the coefficient of `x^q` in `s`.

**Equivalents** Magma V2.30 [`Coefficient`](#val-coefficient).

### <a name="val-derivative"></a>`Derivative`

```sml
val Derivative : 'a rng_ser_puis * 'a PuiseuxSeries.pser -> 'a PuiseuxSeries.pser
```

`Derivative (R, s)` differentiates Puiseux series `s`.

**Equivalents** Magma V2.30 [`Derivative`](#val-derivative).

### <a name="val-integral"></a>`Integral`

```sml
val Integral : 'a rng_ser_puis * 'a PuiseuxSeries.pser -> 'a PuiseuxSeries.pser
```

`Integral (R, s)` formally integrates Puiseux series `s`.

**Equivalents** Magma V2.30 [`Integral`](#val-integral).

### <a name="val-reversion"></a>`Reversion`

```sml
val Reversion :
    'a rng_ser_puis * ('a * int -> 'a option) * 'a PuiseuxSeries.pser -> 'a PuiseuxSeries.pser
```

`Reversion (R, rootFn, s)` computes the compositional inverse of Puiseux series `s`.

**Equivalents** Magma V2.30 [`Reversion`](#val-reversion).

### <a name="val-roots"></a>`Roots`

```sml
val Roots :
    'k AlgClosure.closure * 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int
    -> 'k AlgClosure.closure * ('k AlgClosure.elt PuiseuxSeries.pser * int) list
```

`Roots (ac, poly, precTerms)` extracts all Puiseux series roots of `poly(y)` over [`AlgClosure`](../../../math/algebra/str/AlgClosure.md).

**Equivalents** Magma V2.30 [`Roots`](#val-roots) over `RngSerPuis`.

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization :
    'k AlgClosure.closure * 'k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int
    -> 'k AlgClosure.closure
       * (('k AlgClosure.elt PuiseuxSeries.pser PolyCtx.poly * int) list * 'k AlgClosure.elt PuiseuxSeries.pser)
```

`Factorization (ac, poly, precTerms)` factors `poly(y)` over [`AlgClosure`](../../../math/algebra/str/AlgClosure.md) Puiseux series.

**Equivalents** Magma V2.30 [`Factorization`](#val-factorization) over `RngSerPuis`.

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_rng\_ser\_sig.sml; do not edit.</sub>
