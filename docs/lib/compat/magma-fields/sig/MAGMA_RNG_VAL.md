# signature MAGMA_RNG_VAL

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_VAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_alg\_ext\_sig.sml](../../../../../lib/compat/magma/fields/magma_alg_ext_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_VAL
structure MagmaRngVal :> MAGMA_RNG_VAL where type rat_vr = ValRing.rat_vr and type rat_elt = ValRing.rat_elt and type 'k fun_vr = 'k ValRing.fun_vr
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngVal`](../str/MagmaRngVal.md) | Magma V2.30 typed Valuation Rings compatibility facade (`H54`). | [lib/compat/magma/fields/magma\_alg\_ext.sml](../../../../../lib/compat/magma/fields/magma_alg_ext.sml) |

Magma V2.30 Valuation Rings compatibility facade (`H54`).

**Equivalents** Magma V2.30 H54 `ValuationRing`, `Valuation`,
`UniformizingElement`, `EuclideanNorm`.

## Interface

<pre>
signature MAGMA_RNG_VAL =
sig
  type <a href="#type-rat_vr">rat_vr</a>
  eqtype <a href="#type-rat_elt">rat_elt</a>
  type 'k <a href="#type-fun_vr">fun_vr</a>
  type 'k <a href="#type-fun_elt">fun_elt</a> = 'k vector * 'k vector
  val <a href="#val-valuationringrat">ValuationRingRat</a> : IntInf.int -&gt; rat_vr
  val <a href="#val-ratprime">RatPrime</a> : rat_vr -&gt; IntInf.int
  val <a href="#val-ratuniformizer">RatUniformizer</a> : rat_vr -&gt; rat_elt
  val <a href="#val-ratembed">RatEmbed</a> : rat_vr * Rational.t -&gt; rat_elt
  val <a href="#val-rattorational">RatToRational</a> : rat_elt -&gt; Rational.t
  val <a href="#val-ratvaluation">RatValuation</a> : rat_vr * rat_elt -&gt; int option
  val <a href="#val-ratdivrem">RatDivRem</a> : rat_vr * rat_elt * rat_elt -&gt; rat_elt * rat_elt
  val <a href="#val-rateuclideancontext">RatEuclideanContext</a> : rat_vr -&gt; rat_elt RingCtx.euclidean_ctx
  val <a href="#val-valuationringfunatpoly">ValuationRingFunAtPoly</a> : 'k RingCtx.field_ctx * 'k vector -&gt; 'k fun_vr
  val <a href="#val-valuationringfunatinfinity">ValuationRingFunAtInfinity</a> : 'k RingCtx.field_ctx -&gt; 'k fun_vr
  val <a href="#val-fununiformizer">FunUniformizer</a> : 'k fun_vr -&gt; 'k fun_elt
  val <a href="#val-funvaluation">FunValuation</a> : 'k fun_vr * 'k fun_elt -&gt; int option
  val <a href="#val-funeuclideancontext">FunEuclideanContext</a> : 'k fun_vr -&gt; 'k fun_elt RingCtx.euclidean_ctx
end
</pre>

### <a name="type-rat_vr"></a>`rat_vr`

```sml
type rat_vr
```

Rational valuation ring `Z_(p)` ([`ValRing.rat_vr`](../../../math/algebra/sig/VAL_RING.md#type-rat_vr)).

### <a name="type-rat_elt"></a>`rat_elt`

```sml
eqtype rat_elt
```

Element of `Z_(p)` ([`ValRing.rat_elt`](../../../math/algebra/sig/VAL_RING.md#type-rat_elt)).

### <a name="type-fun_vr"></a>`fun_vr`

```sml
type 'k fun_vr
```

Function-field valuation ring ([`ValRing.fun_vr`](../../../math/algebra/sig/VAL_RING.md#type-fun_vr)).

### <a name="type-fun_elt"></a>`fun_elt`

```sml
type 'k fun_elt = 'k vector * 'k vector
```

Element of a function-field valuation ring ([`ValRing.fun_elt`](../../../math/algebra/sig/VAL_RING.md#type-fun_elt)).

### <a name="val-valuationringrat"></a>`ValuationRingRat`

```sml
val ValuationRingRat : IntInf.int -> rat_vr
```

`ValuationRingRat p` constructs `Z_(p)`.

### <a name="val-ratprime"></a>`RatPrime`

```sml
val RatPrime : rat_vr -> IntInf.int
```

`RatPrime vr` returns `p`.

### <a name="val-ratuniformizer"></a>`RatUniformizer`

```sml
val RatUniformizer : rat_vr -> rat_elt
```

`RatUniformizer vr` returns uniformizer `p` in `Z_(p)`.

### <a name="val-ratembed"></a>`RatEmbed`

```sml
val RatEmbed : rat_vr * Rational.t -> rat_elt
```

`RatEmbed (vr, q)` embeds `q in Q` with `v_p(q) >= 0` into `Z_(p)`.

### <a name="val-rattorational"></a>`RatToRational`

```sml
val RatToRational : rat_elt -> Rational.t
```

`RatToRational x` extracts the underlying exact rational of `x`.

### <a name="val-ratvaluation"></a>`RatValuation`

```sml
val RatValuation : rat_vr * rat_elt -> int option
```

`RatValuation (vr, x)` returns `SOME (v_p(x))` or `NONE` for `0`.

### <a name="val-ratdivrem"></a>`RatDivRem`

```sml
val RatDivRem : rat_vr * rat_elt * rat_elt -> rat_elt * rat_elt
```

`RatDivRem (vr, a, b)` computes Euclidean `(q, r)` in `Z_(p)`.

### <a name="val-rateuclideancontext"></a>`RatEuclideanContext`

```sml
val RatEuclideanContext : rat_vr -> rat_elt RingCtx.euclidean_ctx
```

`RatEuclideanContext vr` exposes `Z_(p)` as a [`RingCtx.euclidean_ctx`](../../../math/algebra/sig/RING_CTX.md#type-euclidean_ctx).

### <a name="val-valuationringfunatpoly"></a>`ValuationRingFunAtPoly`

```sml
val ValuationRingFunAtPoly : 'k RingCtx.field_ctx * 'k vector -> 'k fun_vr
```

`ValuationRingFunAtPoly (kCtx, irredPoly)` constructs `K[t]_(irredPoly)`.

### <a name="val-valuationringfunatinfinity"></a>`ValuationRingFunAtInfinity`

```sml
val ValuationRingFunAtInfinity : 'k RingCtx.field_ctx -> 'k fun_vr
```

`ValuationRingFunAtInfinity kCtx` constructs `K[t]_(oo)`.

### <a name="val-fununiformizer"></a>`FunUniformizer`

```sml
val FunUniformizer : 'k fun_vr -> 'k fun_elt
```

`FunUniformizer vr` returns the canonical uniformizer of `vr`.

### <a name="val-funvaluation"></a>`FunValuation`

```sml
val FunValuation : 'k fun_vr * 'k fun_elt -> int option
```

`FunValuation (vr, x)` returns `SOME v` or `NONE` for `0`.

### <a name="val-funeuclideancontext"></a>`FunEuclideanContext`

```sml
val FunEuclideanContext : 'k fun_vr -> 'k fun_elt RingCtx.euclidean_ctx
```

`FunEuclideanContext vr` exposes `vr` as a [`RingCtx.euclidean_ctx`](../../../math/algebra/sig/RING_CTX.md#type-euclidean_ctx).

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_alg\_ext\_sig.sml; do not edit.</sub>
