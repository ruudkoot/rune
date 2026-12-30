# signature MAGMA_RNG_POW_ALG

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_POW_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_rng\_pow\_alg\_sig.sml](../../../../../lib/compat/magma/commalg/magma_rng_pow_alg_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_POW_ALG
structure MagmaRngPowAlg :> MAGMA_RNG_POW_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngPowAlg`](../str/MagmaRngPowAlg.md) | Typed Magma V2.30 algebraic power series ring facade (`H53`: `RngPowAlg`), dispatching directly to `AlgSeries`. | [lib/compat/magma/commalg/magma\_rng\_pow\_alg.sml](../../../../../lib/compat/magma/commalg/magma_rng_pow_alg.sml) |

Typed Magma V2.30 algebraic power series ring facade (`H53`: `RngPowAlg`),
wrapping [`AlgSeries`](../../../math/poly/str/AlgSeries.md) exact implicit-polynomial + Hensel-lifted power series.

**Equivalents** Magma V2.30 Handbook Chapter H53 (`RngPowAlg`).

## Interface

<pre>
signature MAGMA_RNG_POW_ALG =
sig
  type 'a <a href="#type-rng_pow_alg">rng_pow_alg</a>
  val <a href="#val-algebraicpowerseriesdomain">AlgebraicPowerSeriesDomain</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a rng_pow_alg
  val <a href="#val-algebraicpowerseries">AlgebraicPowerSeries</a> :
      'a rng_pow_alg * {<a href="#fld-algebraicpowerseries.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-algebraicpowerseries.initapprox">initApprox</a> : 'a MPoly.mpoly, <a href="#fld-algebraicpowerseries.initprec">initPrec</a> : int}
      -&gt; 'a AlgSeries.aser
  val <a href="#val-polytoseries">PolyToSeries</a> : 'a rng_pow_alg * 'a MPoly.mpoly -&gt; 'a AlgSeries.aser
  val <a href="#val-definingpolynomial">DefiningPolynomial</a> : 'a AlgSeries.aser -&gt; 'a MPoly.mpoly
  val <a href="#val-expand">Expand</a> : 'a rng_pow_alg * 'a AlgSeries.aser * int -&gt; 'a MPoly.mpoly
  val <a href="#val-isequal">IsEqual</a> : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -&gt; bool
  val <a href="#val-add">Add</a> : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -&gt; 'a AlgSeries.aser
  val <a href="#val-mul">Mul</a> : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -&gt; 'a AlgSeries.aser
  val <a href="#val-evaluate">Evaluate</a> : 'a rng_pow_alg * 'a AlgSeries.aser * 'a MPoly.mpoly vector -&gt; 'a AlgSeries.aser
end
</pre>

### <a name="type-rng_pow_alg"></a>`rng_pow_alg`

```sml
type 'a rng_pow_alg
```

Algebraic power series domain handle over `K[[x_0, ..., x_{n-1}]]_alg`.

### <a name="val-algebraicpowerseriesdomain"></a>`AlgebraicPowerSeriesDomain`

```sml
val AlgebraicPowerSeriesDomain : 'a RingCtx.field_ctx * string vector -> 'a rng_pow_alg
```

`AlgebraicPowerSeriesDomain (fctx, vars)` constructs the algebraic power series domain handle.

**Equivalents** Magma V2.30 [`AlgebraicPowerSeries`](#val-algebraicpowerseries).

### <a name="val-algebraicpowerseries"></a>`AlgebraicPowerSeries`

```sml
val AlgebraicPowerSeries :
    'a rng_pow_alg * {poly : 'a MPoly.mpoly, initApprox : 'a MPoly.mpoly, initPrec : int}
    -> 'a AlgSeries.aser
```

`AlgebraicPowerSeries (D, {poly, initApprox, initPrec})` constructs an exact algebraic power series from implicit `poly(x, y) = 0`.

**Equivalents** Magma V2.30 [`AlgebraicPowerSeries`](#val-algebraicpowerseries).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-algebraicpowerseries.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-algebraicpowerseries.initapprox"></a>`initApprox` | `'a MPoly.mpoly` |  |
| <a name="fld-algebraicpowerseries.initprec"></a>`initPrec` | `int` |  |

### <a name="val-polytoseries"></a>`PolyToSeries`

```sml
val PolyToSeries : 'a rng_pow_alg * 'a MPoly.mpoly -> 'a AlgSeries.aser
```

`PolyToSeries (D, p)` converts polynomial `p` to an exact algebraic power series.

**Equivalents** Magma V2.30 [`PolyToSeries`](#val-polytoseries).

### <a name="val-definingpolynomial"></a>`DefiningPolynomial`

```sml
val DefiningPolynomial : 'a AlgSeries.aser -> 'a MPoly.mpoly
```

`DefiningPolynomial s` returns the square-free implicit defining polynomial `F(x, y)` of `s`.

**Equivalents** Magma V2.30 [`DefiningPolynomial`](#val-definingpolynomial).

### <a name="val-expand"></a>`Expand`

```sml
val Expand : 'a rng_pow_alg * 'a AlgSeries.aser * int -> 'a MPoly.mpoly
```

`Expand (D, s, deg)` expands `s` to exact total degree `deg`.

**Equivalents** Magma V2.30 [`Expand`](#val-expand).

### <a name="val-isequal"></a>`IsEqual`

```sml
val IsEqual : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -> bool
```

`IsEqual (D, a, b)` decides exact equality `a = b` of two algebraic power series.

**Equivalents** Magma V2.30 [`IsEqual`](#val-isequal).

### <a name="val-add"></a>`Add`

```sml
val Add : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -> 'a AlgSeries.aser
```

`Add (D, a, b)` computes the exact algebraic sum `a + b`.

**Equivalents** Magma V2.30 `+` on `RngPowAlgElt`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : 'a rng_pow_alg * 'a AlgSeries.aser * 'a AlgSeries.aser -> 'a AlgSeries.aser
```

`Mul (D, a, b)` computes the exact algebraic product `a * b`.

**Equivalents** Magma V2.30 `*` on `RngPowAlgElt`.

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : 'a rng_pow_alg * 'a AlgSeries.aser * 'a MPoly.mpoly vector -> 'a AlgSeries.aser
```

`Evaluate (D, s, replacements)` substitutes zero-constant-term polynomials into `s`.

**Equivalents** Magma V2.30 [`Evaluate`](#val-evaluate).

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_rng\_pow\_alg\_sig.sml; do not edit.</sub>
