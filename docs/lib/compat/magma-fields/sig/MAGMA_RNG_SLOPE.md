# signature MAGMA_RNG_SLOPE

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_SLOPE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_loc\_sig.sml](../../../../../lib/compat/magma/fields/magma_rng_loc_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_SLOPE
structure MagmaRngSlope :> MAGMA_RNG_SLOPE where type ring = SlopeRing.ring and type elt = SlopeRing.elt
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngSlope`](../str/MagmaRngSlope.md) | Magma V2.30 typed Series Rings over p-Adic Rings compatibility facade (`H57`). | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../../lib/compat/magma/fields/magma_rng_loc.sml) |

Magma V2.30 Series Rings over p-Adic Rings compatibility facade (`H57`).

**Equivalents** Magma V2.30 H57 [`SlopeRing`](#val-slopering), [`Valuation`](#val-valuation), [`WeierstrassDegree`](#val-weierstrassdegree),
[`NewtonPolygon`](#val-newtonpolygon), [`WeierstrassPreparation`](#val-weierstrasspreparation), [`WeierstrassDivision`](#val-weierstrassdivision),
[`Factorization`](#val-factorization), [`Roots`](#val-roots).

## Interface

<pre>
signature MAGMA_RNG_SLOPE =
sig
  type <a href="#type-ring">ring</a>
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-weierstrass_prep">weierstrass_prep</a> = SlopeRing.weierstrass_prep
  type <a href="#type-weierstrass_div">weierstrass_div</a> = SlopeRing.weierstrass_div
  type <a href="#type-slope_factor">slope_factor</a> = SlopeRing.slope_factor
  val <a href="#val-slopering">SlopeRing</a> : IntInf.int * Rational.t * int -&gt; ring
  val <a href="#val-prime">Prime</a> : ring -&gt; IntInf.int
  val <a href="#val-slope">Slope</a> : ring -&gt; Rational.t
  val <a href="#val-fromintpoly">FromIntPoly</a> : ring * IntPoly.t * int -&gt; elt
  val <a href="#val-fromratpoly">FromRatPoly</a> : ring * RatPoly.t * int -&gt; elt
  val <a href="#val-frompadicpoly">FromPadicPoly</a> : ring * Padic.t PolyCtx.poly * Rational.t -&gt; elt
  val <a href="#val-valuation">Valuation</a> : ring * elt -&gt; Rational.t option
  val <a href="#val-weierstrassdegree">WeierstrassDegree</a> : ring * elt -&gt; int
  val <a href="#val-isunit">IsUnit</a> : ring * elt -&gt; bool
  val <a href="#val-add">Add</a> : ring * elt * elt -&gt; elt
  val <a href="#val-mul">Mul</a> : ring * elt * elt -&gt; elt
  val <a href="#val-evaluate">Evaluate</a> : ring * elt * Padic.t -&gt; Padic.t
  val <a href="#val-newtonpolygon">NewtonPolygon</a> : ring * elt -&gt; NewtonPoly.polygon
  val <a href="#val-slopesindisc">SlopesInDisc</a> : ring * elt -&gt; (Rational.t * int) list
  val <a href="#val-weierstrasspreparation">WeierstrassPreparation</a> : ring * elt -&gt; weierstrass_prep
  val <a href="#val-weierstrassdivision">WeierstrassDivision</a> : ring * elt * elt -&gt; weierstrass_div
  val <a href="#val-factorization">Factorization</a> : ring * elt -&gt; slope_factor
  val <a href="#val-roots">Roots</a> : ring * elt -&gt; Padic.t list
  val <a href="#val-ringcontext">RingContext</a> : ring -&gt; elt RingCtx.ring_ctx
end
</pre>

### <a name="type-ring"></a>`ring`

```sml
type ring
```

Slope ring handle ([`SlopeRing.ring`](../../../math/padic/sig/SLOPE_RING.md#type-ring)).

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Series element ([`SlopeRing.elt`](../../../math/padic/sig/SLOPE_RING.md#type-elt)).

### <a name="type-weierstrass_prep"></a>`weierstrass_prep`

```sml
type weierstrass_prep = SlopeRing.weierstrass_prep
```

Weierstrass preparation result ([`SlopeRing.weierstrass_prep`](../../../math/padic/sig/SLOPE_RING.md#type-weierstrass_prep)).

### <a name="type-weierstrass_div"></a>`weierstrass_div`

```sml
type weierstrass_div = SlopeRing.weierstrass_div
```

Weierstrass division result ([`SlopeRing.weierstrass_div`](../../../math/padic/sig/SLOPE_RING.md#type-weierstrass_div)).

### <a name="type-slope_factor"></a>`slope_factor`

```sml
type slope_factor = SlopeRing.slope_factor
```

Slope factorization result ([`SlopeRing.slope_factor`](../../../math/padic/sig/SLOPE_RING.md#type-slope_factor)).

### <a name="val-slopering"></a>`SlopeRing`

```sml
val SlopeRing : IntInf.int * Rational.t * int -> ring
```

`SlopeRing (p, slope, prec)` constructs `S^slope` over `Q_p`.

### <a name="val-prime"></a>`Prime`

```sml
val Prime : ring -> IntInf.int
```

`Prime r` returns `p`.

### <a name="val-slope"></a>`Slope`

```sml
val Slope : ring -> Rational.t
```

`Slope r` returns the disc slope `nu`.

### <a name="val-fromintpoly"></a>`FromIntPoly`

```sml
val FromIntPoly : ring * IntPoly.t * int -> elt
```

`FromIntPoly (r, poly, relPrec)` embeds `poly in Z[x]` into `r`.

### <a name="val-fromratpoly"></a>`FromRatPoly`

```sml
val FromRatPoly : ring * RatPoly.t * int -> elt
```

`FromRatPoly (r, poly, relPrec)` embeds `poly in Q[x]` into `r`.

### <a name="val-frompadicpoly"></a>`FromPadicPoly`

```sml
val FromPadicPoly : ring * Padic.t PolyCtx.poly * Rational.t -> elt
```

`FromPadicPoly (r, poly, absPrec)` embeds `poly in Q_p[x]` into `r`.

### <a name="val-valuation"></a>`Valuation`

```sml
val Valuation : ring * elt -> Rational.t option
```

`Valuation (r, f)` returns `SOME (v_nu(f))` or `NONE`.

### <a name="val-weierstrassdegree"></a>`WeierstrassDegree`

```sml
val WeierstrassDegree : ring * elt -> int
```

`WeierstrassDegree (r, f)` returns the Weierstrass degree of `f`.

### <a name="val-isunit"></a>`IsUnit`

```sml
val IsUnit : ring * elt -> bool
```

`IsUnit (r, f)` tests invertibility of `f` in `r`.

### <a name="val-add"></a>`Add`

```sml
val Add : ring * elt * elt -> elt
```

`Add (r, a, b)` returns `a + b`.

### <a name="val-mul"></a>`Mul`

```sml
val Mul : ring * elt * elt -> elt
```

`Mul (r, a, b)` returns `a * b`.

### <a name="val-evaluate"></a>`Evaluate`

```sml
val Evaluate : ring * elt * Padic.t -> Padic.t
```

`Evaluate (r, f, x)` evaluates `f(x)` for `v_p(x) >= Slope r`.

### <a name="val-newtonpolygon"></a>`NewtonPolygon`

```sml
val NewtonPolygon : ring * elt -> NewtonPoly.polygon
```

`NewtonPolygon (r, f)` returns the `p`\-adic Newton polygon of `f`.

### <a name="val-slopesindisc"></a>`SlopesInDisc`

```sml
val SlopesInDisc : ring * elt -> (Rational.t * int) list
```

`SlopesInDisc (r, f)` returns all Newton slopes `<= ~nu` with multiplicities.

### <a name="val-weierstrasspreparation"></a>`WeierstrassPreparation`

```sml
val WeierstrassPreparation : ring * elt -> weierstrass_prep
```

`WeierstrassPreparation (r, f)` factors `f = unit * distPoly`.

### <a name="val-weierstrassdivision"></a>`WeierstrassDivision`

```sml
val WeierstrassDivision : ring * elt * elt -> weierstrass_div
```

`WeierstrassDivision (r, g, f)` computes `{quot, rem}` with `g = quot * f + rem`.

### <a name="val-factorization"></a>`Factorization`

```sml
val Factorization : ring * elt -> slope_factor
```

`Factorization (r, f)` computes the Hensel factorization of `f` in `r`.

### <a name="val-roots"></a>`Roots`

```sml
val Roots : ring * elt -> Padic.t list
```

`Roots (r, f)` returns all `Q_p`\-roots of `f` in the convergence disc.

### <a name="val-ringcontext"></a>`RingContext`

```sml
val RingContext : ring -> elt RingCtx.ring_ctx
```

`RingContext r` exposes `r` as a [`RingCtx.ring_ctx`](../../../math/algebra/sig/RING_CTX.md#type-ring_ctx).

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_loc\_sig.sml; do not edit.</sub>
