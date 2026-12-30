# signature MAGMA_RNG_LAZ

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_LAZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_rng\_laz\_sig.sml](../../../../../lib/compat/magma/commalg/magma_rng_laz_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_LAZ
structure MagmaRngLaz :> MAGMA_RNG_LAZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngLaz`](../str/MagmaRngLaz.md) | Typed Magma V2.30 lazy power series ring facade (`H52`: `RngLaz`), dispatching directly to pure immutable `LazySeries`. | [lib/compat/magma/commalg/magma\_rng\_laz.sml](../../../../../lib/compat/magma/commalg/magma_rng_laz.sml) |

Typed Magma V2.30 lazy power series ring facade (`H52`: `RngLaz`), wrapping
pure immutable [`LazySeries`](../../../math/poly/str/LazySeries.md) univariate and multivariate streams.

**Equivalents** Magma V2.30 Handbook Chapter H52 (`RngSerLaz`).

## Interface

<pre>
signature MAGMA_RNG_LAZ =
sig
  type 'a <a href="#type-rng_laz">rng_laz</a>
  val <a href="#val-lazypowerseriesring">LazyPowerSeriesRing</a> : 'a RingCtx.field_ctx * string vector -&gt; 'a rng_laz
  val <a href="#val-elt">Elt</a> : 'a rng_laz * (MPoly.mono -&gt; 'a) -&gt; 'a LazySeries.mser
  val <a href="#val-coefficient">Coefficient</a> : 'a rng_laz * 'a LazySeries.mser * MPoly.mono -&gt; 'a
  val <a href="#val-polynomialcoefficient">PolynomialCoefficient</a> : 'a rng_laz * 'a LazySeries.mser * int -&gt; 'a MPoly.mpoly
  val <a href="#val-truncate">Truncate</a> : 'a LazySeries.mser * int -&gt; 'a MPoly.mpoly
  val <a href="#val-derivative">Derivative</a> : 'a rng_laz * 'a LazySeries.mser * int -&gt; 'a LazySeries.mser
  val <a href="#val-integral">Integral</a> : 'a rng_laz * 'a LazySeries.mser * int -&gt; 'a LazySeries.mser
  val <a href="#val-evaluate">Evaluate</a> : 'a rng_laz * 'a LazySeries.mser * 'a LazySeries.mser vector -&gt; 'a LazySeries.mser
  val <a href="#val-reversion">Reversion</a> : 'a rng_laz * 'a LazySeries.mser vector -&gt; 'a LazySeries.mser vector
  val <a href="#val-recursiveseries">RecursiveSeries</a> : 'a rng_laz * ('a LazySeries.mser -&gt; 'a LazySeries.mser) -&gt; 'a LazySeries.mser
end
</pre>

### <a name="type-rng_laz"></a>`rng_laz`

```sml
type 'a rng_laz
```

Lazy multivariate power series ring handle `K[[x_0, ..., x_{n-1}]]`.

### <a name="val-lazypowerseriesring"></a>`LazyPowerSeriesRing`

```sml
val LazyPowerSeriesRing : 'a RingCtx.field_ctx * string vector -> 'a rng_laz
```

`LazyPowerSeriesRing (fctx, vars)` constructs the multivariate lazy power series ring over `fctx`.

**Equivalents** Magma V2.30 [`LazyPowerSeriesRing`](#val-lazypowerseriesring).

### <a name="val-elt"></a>`Elt`

```sml
val Elt : 'a rng_laz * (MPoly.mono -> 'a) -> 'a LazySeries.mser
```

`Elt (R, f)` constructs a multivariate lazy series from monomial coefficient function `f`.

**Equivalents** Magma V2.30 `elt<R | map>`.

### <a name="val-coefficient"></a>`Coefficient`

```sml
val Coefficient : 'a rng_laz * 'a LazySeries.mser * MPoly.mono -> 'a
```

`Coefficient (R, s, m)` returns the exact coefficient of monomial `m` in `s`.

**Equivalents** Magma V2.30 [`Coefficient`](#val-coefficient).

### <a name="val-polynomialcoefficient"></a>`PolynomialCoefficient`

```sml
val PolynomialCoefficient : 'a rng_laz * 'a LazySeries.mser * int -> 'a MPoly.mpoly
```

`PolynomialCoefficient (R, s, d)` returns the homogeneous polynomial component of total degree `d`.

**Equivalents** Magma V2.30 [`PolynomialCoefficient`](#val-polynomialcoefficient).

### <a name="val-truncate"></a>`Truncate`

```sml
val Truncate : 'a LazySeries.mser * int -> 'a MPoly.mpoly
```

`Truncate (s, d)` returns the exact polynomial truncation up to total degree `d`.

**Equivalents** Magma V2.30 [`Truncate`](#val-truncate).

### <a name="val-derivative"></a>`Derivative`

```sml
val Derivative : 'a rng_laz * 'a LazySeries.mser * int -> 'a LazySeries.mser
```

`Derivative (R, s, varIdx)` returns the partial derivative of `s` with respect to `x_{varIdx}`.

**Equivalents** Magma V2.30 [`Derivative`](#val-derivative).

### <a name="val-integral"></a>`Integral`

```sml
val Integral : 'a rng_laz * 'a LazySeries.mser * int -> 'a LazySeries.mser
```

`Integral (R, s, varIdx)` returns the formal partial integral of `s` with respect to `x_{varIdx}`.

**Equivalents** Magma V2.30 [`Integral`](#val-integral).

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : 'a rng_laz * 'a LazySeries.mser * 'a LazySeries.mser vector -> 'a LazySeries.mser
```

`Evaluate (R, f, gs)` composes `f` with zero-constant-term lazy series vector `gs`.

**Equivalents** Magma V2.30 [`Evaluate`](#val-evaluate).

### <a name="val-reversion"></a>`Reversion`

```sml
val Reversion : 'a rng_laz * 'a LazySeries.mser vector -> 'a LazySeries.mser vector
```

`Reversion (R, gs)` computes the compositional inverse of multivariate lazy series tuple `gs`.

**Equivalents** Magma V2.30 [`Reversion`](#val-reversion).

### <a name="val-recursiveseries"></a>`RecursiveSeries`

```sml
val RecursiveSeries : 'a rng_laz * ('a LazySeries.mser -> 'a LazySeries.mser) -> 'a LazySeries.mser
```

`RecursiveSeries (R, phi)` defines the unique causal fixed-point series `s = phi s`.

**Equivalents** Magma V2.30 `Assign` (pure functional equivalent).

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_rng\_laz\_sig.sml; do not edit.</sub>
