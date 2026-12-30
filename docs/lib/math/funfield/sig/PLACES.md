# signature PLACES

[Function Fields](../README.md) &rsaquo; Mathematics &rsaquo; **PLACES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/math/funfield/places\_sig.sml](../../../../../lib/math/funfield/places_sig.sml) |

## Synopsis

```sml
signature PLACES
structure Places :> PLACES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Places`](../str/Places.md) |  | [lib/math/funfield/places.sml](../../../../../lib/math/funfield/places.sml) |

Finite and infinite places of algebraic function fields `F = K(x)[y]/(f)`,
ramification and inertia invariants, exact valuations, uniformizers, residue
class fields `kappa(P)`, evaluation, exact Hensel-lifted local power and
Puiseux series embeddings `F -> kappa(P)((t))`, zeros, poles, and degree-`d`
place enumeration over finite fields.

**Equivalents** Magma V2.30 H46 [`Places`](../str/Places.md), `InfinitePlaces`, `Decomposition`,
`Degree`, `RamificationIndex`, `InertiaDegree`, `IsInfinite`, `Valuation`,
`UniformizingElement`, `ResidueClassField`, `Evaluate`, `Expand`, `Zeros`,
`Poles`.

## Contents

[Types](#types) &middot;
[Place construction, decomposition, and enumeration](#place-construction-decomposition-and-enumeration) &middot;
[Place invariants and ordering](#place-invariants-and-ordering) &middot;
[Valuations, residue class fields, evaluation, and local series](#valuations-residue-class-fields-evaluation-and-local-series)

## Interface

<pre>
signature PLACES =
sig
  type 'a <a href="#type-place">place</a>
  type 'a <a href="#type-res_elt">res_elt</a>
  val <a href="#val-infiniteplaces">infinitePlaces</a> : 'a AlgFunField.field -&gt; 'a place list
  val <a href="#val-placesabove">placesAbove</a> : 'a AlgFunField.field * 'a PolyCtx.poly -&gt; 'a place list
  val <a href="#val-placesabovelinear">placesAboveLinear</a> : 'a AlgFunField.field * 'a -&gt; 'a place list
  val <a href="#val-decomposition">decomposition</a> : 'a AlgFunField.field * 'a PolyCtx.poly option -&gt; ('a place * int) list
  val <a href="#val-placesofdegree">placesOfDegree</a> : 'a AlgFunField.field * int -&gt; 'a place list
  val <a href="#val-rationalplaces">rationalPlaces</a> : 'a AlgFunField.field -&gt; 'a place list
  val <a href="#val-zeros">zeros</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; ('a place * int) list
  val <a href="#val-poles">poles</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; ('a place * int) list
  val <a href="#val-supportofelement">supportOfElement</a> : 'a AlgFunField.field * 'a AlgFunField.elt -&gt; ('a place * int) list
  val <a href="#val-field">field</a> : 'a place -&gt; 'a AlgFunField.field
  val <a href="#val-order">order</a> : 'a place -&gt; 'a FunOrder.order
  val <a href="#val-primeideal">primeIdeal</a> : 'a place -&gt; 'a FunOrder.ideal
  val <a href="#val-isinfinite">isInfinite</a> : 'a place -&gt; bool
  val <a href="#val-isfinite">isFinite</a> : 'a place -&gt; bool
  val <a href="#val-basepoly">basePoly</a> : 'a place -&gt; 'a PolyCtx.poly
  val <a href="#val-degree">degree</a> : 'a place -&gt; int
  val <a href="#val-degreeoverbase">degreeOverBase</a> : 'a place -&gt; int
  val <a href="#val-ramificationindex">ramificationIndex</a> : 'a place -&gt; int
  val <a href="#val-inertiadegree">inertiaDegree</a> : 'a place -&gt; int
  val <a href="#val-uniformizer">uniformizer</a> : 'a place -&gt; 'a AlgFunField.elt
  val <a href="#val-equal">equal</a> : 'a place * 'a place -&gt; bool
  val <a href="#val-compare">compare</a> : 'a place * 'a place -&gt; order
  val <a href="#val-tostring">toString</a> : 'a place -&gt; string
  val <a href="#val-valuation">valuation</a> : 'a place * 'a AlgFunField.elt -&gt; int
  val <a href="#val-valuationopt">valuationOpt</a> : 'a place * 'a AlgFunField.elt -&gt; int option
  val <a href="#val-residuefieldctx">residueFieldCtx</a> : 'a place -&gt; 'a res_elt RingCtx.field_ctx
  val <a href="#val-residuedegree">residueDegree</a> : 'a place -&gt; int
  val <a href="#val-residuefrombase">residueFromBase</a> : 'a place * 'a -&gt; 'a res_elt
  val <a href="#val-residuetobaseopt">residueToBaseOpt</a> : 'a place * 'a res_elt -&gt; 'a option
  val <a href="#val-residuetocoords">residueToCoords</a> : 'a place * 'a res_elt -&gt; 'a vector
  val <a href="#val-residuefromcoords">residueFromCoords</a> : 'a place * 'a vector -&gt; 'a res_elt
  val <a href="#val-residuetrace">residueTrace</a> : 'a place * 'a res_elt -&gt; 'a
  val <a href="#val-residuenorm">residueNorm</a> : 'a place * 'a res_elt -&gt; 'a
  val <a href="#val-residuelift">residueLift</a> : 'a place * 'a res_elt -&gt; 'a AlgFunField.elt
  val <a href="#val-residueminpoly">residueMinPoly</a> : 'a place * 'a res_elt -&gt; 'a PolyCtx.poly
  val <a href="#val-evaluateopt">evaluateOpt</a> : 'a place * 'a AlgFunField.elt -&gt; 'a res_elt option
  val <a href="#val-evaluate">evaluate</a> : 'a place * 'a AlgFunField.elt -&gt; 'a res_elt
  val <a href="#val-expandatplace">expandAtPlace</a> : 'a place * 'a AlgFunField.elt * int -&gt; 'a res_elt PowerSeries.ser
  val <a href="#val-expandatplacepuiseux">expandAtPlacePuiseux</a> : 'a place * 'a AlgFunField.elt * int -&gt; 'a res_elt PuiseuxSeries.pser
end
</pre>

## Types

### <a name="type-place"></a>`place`

```sml
type 'a place
```

Finite or infinite place `P` of an algebraic function field `F`.

### <a name="type-res_elt"></a>`res_elt`

```sml
type 'a res_elt
```

Element of the residue class field `kappa(P) = O_P / m_P`.

## Place construction, decomposition, and enumeration

### <a name="val-infiniteplaces"></a>`infinitePlaces`

```sml
val infinitePlaces : 'a AlgFunField.field -> 'a place list
```

`infinitePlaces f` returns all infinite places of `f` lying above `1/x = 0`.

**Equivalents** Magma V2.30 H46 `InfinitePlaces`.

### <a name="val-placesabove"></a>`placesAbove`

```sml
val placesAbove : 'a AlgFunField.field * 'a PolyCtx.poly -> 'a place list
```

`placesAbove (f, p)` returns all finite places of `f` lying above monic irreducible `p(x) in K[x]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `NotIrreducible` if `p` is constant or reducible.

**Equivalents** Magma V2.30 H46 `Decomposition`.

### <a name="val-placesabovelinear"></a>`placesAboveLinear`

```sml
val placesAboveLinear : 'a AlgFunField.field * 'a -> 'a place list
```

`placesAboveLinear (f, c)` returns all finite places of `f` lying above `x - c`.

### <a name="val-decomposition"></a>`decomposition`

```sml
val decomposition : 'a AlgFunField.field * 'a PolyCtx.poly option -> ('a place * int) list
```

`decomposition (f, polyOpt)` decomposes the base place (`NONE` for infinity, `SOME p` for finite `p(x)`) into `[(P, e_P)]`.

**Equivalents** Magma V2.30 H46 `Decomposition`.

### <a name="val-placesofdegree"></a>`placesOfDegree`

```sml
val placesOfDegree : 'a AlgFunField.field * int -> 'a place list
```

`placesOfDegree (f, d)` returns all places of degree `d >= 1` over the exact constant field of global function field `f / F_q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `Unsupported`, or `Budget` on non-positive `d`, non-global `f`, or budget overflow.

**Equivalents** Magma V2.30 H46 `Places(F, d)`.

### <a name="val-rationalplaces"></a>`rationalPlaces`

```sml
val rationalPlaces : 'a AlgFunField.field -> 'a place list
```

`rationalPlaces f` returns all places of degree `1` over the exact constant field of global function field `f / F_q`.

### <a name="val-zeros"></a>`zeros`

```sml
val zeros : 'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list
```

`zeros (f, a)` returns all places `P` with `v_P(a) > 0` paired with `v_P(a)` for nonzero `a in F`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

**Equivalents** Magma V2.30 H46 `Zeros`.

### <a name="val-poles"></a>`poles`

```sml
val poles : 'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list
```

`poles (f, a)` returns all places `P` with `v_P(a) < 0` paired with `-v_P(a)` for nonzero `a in F`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

**Equivalents** Magma V2.30 H46 `Poles`.

### <a name="val-supportofelement"></a>`supportOfElement`

```sml
val supportOfElement : 'a AlgFunField.field * 'a AlgFunField.elt -> ('a place * int) list
```

`supportOfElement (f, a)` returns all places `P` with `v_P(a) <> 0` paired with `v_P(a)` for nonzero `a in F`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

## Place invariants and ordering

### <a name="val-field"></a>`field`

```sml
val field : 'a place -> 'a AlgFunField.field
```

`field p` returns the parent algebraic function field of `p`.

### <a name="val-order"></a>`order`

```sml
val order : 'a place -> 'a FunOrder.order
```

`order p` returns the finite or infinite maximal order containing `primeIdeal p`.

### <a name="val-primeideal"></a>`primeIdeal`

```sml
val primeIdeal : 'a place -> 'a FunOrder.ideal
```

`primeIdeal p` returns the prime ideal of `order p` corresponding to `p`.

### <a name="val-isinfinite"></a>`isInfinite`

```sml
val isInfinite : 'a place -> bool
```

`isInfinite p` returns `true` iff `p` lies over `x = oo`.

**Equivalents** Magma V2.30 H46 `IsInfinite`.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : 'a place -> bool
```

`isFinite p` returns `true` iff `p` lies over a finite irreducible `p(x) in K[x]`.

**Equivalents** Magma V2.30 H46 `IsFinite`.

### <a name="val-basepoly"></a>`basePoly`

```sml
val basePoly : 'a place -> 'a PolyCtx.poly
```

`basePoly p` returns the monic irreducible `p(x) in K[x]` below `p` (or `u` when infinite).

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a place -> int
```

`degree p` returns the place degree `[kappa(P) : K_tilde]` over the exact constant field.

**Equivalents** Magma V2.30 H46 `Degree`.

### <a name="val-degreeoverbase"></a>`degreeOverBase`

```sml
val degreeOverBase : 'a place -> int
```

`degreeOverBase p` returns the residue degree `[kappa(P) : K]` over the defining base field `K`.

### <a name="val-ramificationindex"></a>`ramificationIndex`

```sml
val ramificationIndex : 'a place -> int
```

`ramificationIndex p` returns `e(P | p_base)`.

**Equivalents** Magma V2.30 H46 `RamificationIndex`.

### <a name="val-inertiadegree"></a>`inertiaDegree`

```sml
val inertiaDegree : 'a place -> int
```

`inertiaDegree p` returns `f(P | p_base)`.

**Equivalents** Magma V2.30 H46 `InertiaDegree`.

### <a name="val-uniformizer"></a>`uniformizer`

```sml
val uniformizer : 'a place -> 'a AlgFunField.elt
```

`uniformizer p` returns a local uniformizing element `pi in F` with `v_P(pi) = 1`.

**Equivalents** Magma V2.30 H46 `UniformizingElement`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a place * 'a place -> bool
```

`equal (p1, p2)` tests exact equality of places `p1` and `p2`.

### <a name="val-compare"></a>`compare`

```sml
val compare : 'a place * 'a place -> order
```

`compare (p1, p2)` returns a canonical total ordering on places of the same field.

### <a name="val-tostring"></a>`toString`

```sml
val toString : 'a place -> string
```

`toString p` formats `p` in concise ASCII notation.

## Valuations, residue class fields, evaluation, and local series

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : 'a place * 'a AlgFunField.elt -> int
```

`valuation (p, a)` returns the exact discrete valuation `v_P(a)` for nonzero `a in F`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `a = 0`.

**Equivalents** Magma V2.30 H46 `Valuation`.

### <a name="val-valuationopt"></a>`valuationOpt`

```sml
val valuationOpt : 'a place * 'a AlgFunField.elt -> int option
```

`valuationOpt (p, a)` returns `SOME (v_P(a))` for nonzero `a` and `NONE` for `a = 0`.

### <a name="val-residuefieldctx"></a>`residueFieldCtx`

```sml
val residueFieldCtx : 'a place -> 'a res_elt RingCtx.field_ctx
```

`residueFieldCtx p` exposes the residue class field `kappa(P)` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

**Equivalents** Magma V2.30 H46 `ResidueClassField`.

### <a name="val-residuedegree"></a>`residueDegree`

```sml
val residueDegree : 'a place -> int
```

`residueDegree p` returns `[kappa(P) : K]`.

### <a name="val-residuefrombase"></a>`residueFromBase`

```sml
val residueFromBase : 'a place * 'a -> 'a res_elt
```

`residueFromBase (p, c)` embeds base field scalar `c in K` into `kappa(P)`.

### <a name="val-residuetobaseopt"></a>`residueToBaseOpt`

```sml
val residueToBaseOpt : 'a place * 'a res_elt -> 'a option
```

`residueToBaseOpt (p, r)` returns `SOME c` if `r` lies in the image of `K` inside `kappa(P)`, else `NONE`.

### <a name="val-residuetocoords"></a>`residueToCoords`

```sml
val residueToCoords : 'a place * 'a res_elt -> 'a vector
```

`residueToCoords (p, r)` returns the canonical `K`\-basis coordinate vector of `r` in `kappa(P)`.

### <a name="val-residuefromcoords"></a>`residueFromCoords`

```sml
val residueFromCoords : 'a place * 'a vector -> 'a res_elt
```

`residueFromCoords (p, cs)` builds a residue element from `K`\-basis coordinates `cs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if length of `cs` differs from `residueDegree p`.

### <a name="val-residuetrace"></a>`residueTrace`

```sml
val residueTrace : 'a place * 'a res_elt -> 'a
```

`residueTrace (p, r)` computes the exact residue trace `Tr_{kappa(P)/K}(r)` in `K`.

### <a name="val-residuenorm"></a>`residueNorm`

```sml
val residueNorm : 'a place * 'a res_elt -> 'a
```

`residueNorm (p, r)` computes the exact residue norm `N_{kappa(P)/K}(r)` in `K`.

### <a name="val-residuelift"></a>`residueLift`

```sml
val residueLift : 'a place * 'a res_elt -> 'a AlgFunField.elt
```

`residueLift (p, r)` lifts `r in kappa(P)` to a representative element in `order p`.

### <a name="val-residueminpoly"></a>`residueMinPoly`

```sml
val residueMinPoly : 'a place * 'a res_elt -> 'a PolyCtx.poly
```

`residueMinPoly (p, r)` computes the monic minimal polynomial of `r` over `K`.

### <a name="val-evaluateopt"></a>`evaluateOpt`

```sml
val evaluateOpt : 'a place * 'a AlgFunField.elt -> 'a res_elt option
```

`evaluateOpt (p, a)` reduces `a` modulo `p`, returning `NONE` if `v_P(a) < 0`.

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : 'a place * 'a AlgFunField.elt -> 'a res_elt
```

`evaluate (p, a)` computes `a mod P` in `kappa(P)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `v_P(a) < 0`.

**Equivalents** Magma V2.30 H46 `Evaluate`.

### <a name="val-expandatplace"></a>`expandAtPlace`

```sml
val expandAtPlace : 'a place * 'a AlgFunField.elt * int -> 'a res_elt PowerSeries.ser
```

`expandAtPlace (p, a, prec)` computes the exact local Laurent series embedding `a in kappa(P)((t))` with respect to `uniformizer p` to relative precision `prec`.

Uses Hensel lifting of the coefficient field embedding `kappa(P) -> F_P` so the map is an exact field homomorphism for places of arbitrary degree.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `prec < 0` or exceeds budget.

**Equivalents** Magma V2.30 H46 `Expand`.

### <a name="val-expandatplacepuiseux"></a>`expandAtPlacePuiseux`

```sml
val expandAtPlacePuiseux : 'a place * 'a AlgFunField.elt * int -> 'a res_elt PuiseuxSeries.pser
```

`expandAtPlacePuiseux (p, a, prec)` embeds `a` at `p` as a [`PuiseuxSeries.pser`](../../poly/sig/PUISEUX_SERIES_CTX.md#type-pser) in `kappa(P){{t_base}}` with exponent denominator `ramificationIndex p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `prec < 0` or exceeds budget.

---

<sub>Generated by runedoc from lib/math/funfield/places\_sig.sml; do not edit.</sub>
