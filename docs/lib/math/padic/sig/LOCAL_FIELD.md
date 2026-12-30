# signature LOCAL_FIELD

[p-adic Numbers and Local Fields](../README.md) &rsaquo; Mathematics &rsaquo; **LOCAL_FIELD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 50 of 50 entries documented |
| Tests | not listed |
| Source | [lib/math/padic/local\_field\_sig.sml](../../../../../lib/math/padic/local_field_sig.sml) |

## Synopsis

```sml
signature LOCAL_FIELD
structure LocalField :> LOCAL_FIELD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LocalField`](../str/LocalField.md) |  | [lib/math/padic/local\_field.sml](../../../../../lib/math/padic/local_field.sml) |

General finite extensions `L / Q_p` defined by arbitrary irreducible
polynomials, decomposed into maximal unramified plus totally ramified
Eisenstein towers via Round-2 `p`\-maximal orders and Hensel lifting, with
ramification filtrations (lower/upper numbering, Herbrand `phi`/`psi`),
automorphism groups, subfields, Krasner isomorphism testing, and number
field completions.

**Equivalents** Magma V2.30 H50 [`LocalField`](../str/LocalField.md), `RamificationDegree`,
`InertiaDegree`, `Discriminant`, `Different`, `UniformizingElement`,
`ResidueClassField`, `IntegralBasis`, `AutomorphismGroup`,
`RamificationFiltration`, `InertiaGroup`, `Subfields`, `IsIsomorphic`,
`Completion`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Element conversions and arithmetic](#element-conversions-and-arithmetic) &middot;
[Automorphisms, ramification filtration, subfields, isomorphism, and completions](#automorphisms-ramification-filtration-subfields-isomorphism-and-completions)

## Interface

<pre>
signature LOCAL_FIELD =
sig
  type <a href="#type-field">field</a>
  type <a href="#type-elt">elt</a> = PadicExt.elt
  type <a href="#type-auto">auto</a>
  type <a href="#type-auto_group">auto_group</a> = {
    <a href="#fld-auto_group.order">order</a> : int,
    <a href="#fld-auto_group.isgalois">isGalois</a> : bool,
    <a href="#fld-auto_group.elements">elements</a> : auto vector,
    <a href="#fld-auto_group.multable">mulTable</a> : int vector vector,
    <a href="#fld-auto_group.permgens">permGens</a> : Perm.t list,
    <a href="#fld-auto_group.permelements">permElements</a> : Perm.t vector
  }
  type <a href="#type-ram_step">ram_step</a> = {
    <a href="#fld-ram_step.lowerindex">lowerIndex</a> : int,
    <a href="#fld-ram_step.upperindex">upperIndex</a> : Rational.t,
    <a href="#fld-ram_step.subgroupindices">subgroupIndices</a> : int list,
    <a href="#fld-ram_step.order">order</a> : int
  }
  type <a href="#type-ram_filtration">ram_filtration</a> = {
    <a href="#fld-ram_filtration.isgalois">isGalois</a> : bool,
    <a href="#fld-ram_filtration.ramindex">ramIndex</a> : int,
    <a href="#fld-ram_filtration.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-ram_filtration.inertiaindices">inertiaIndices</a> : int list,
    <a href="#fld-ram_filtration.wildinertiaindices">wildInertiaIndices</a> : int list,
    <a href="#fld-ram_filtration.lowerjumps">lowerJumps</a> : int list,
    <a href="#fld-ram_filtration.upperjumps">upperJumps</a> : Rational.t list,
    <a href="#fld-ram_filtration.steps">steps</a> : ram_step list,
    <a href="#fld-ram_filtration.conductorexpopt">conductorExpOpt</a> : int option
  }
  type <a href="#type-subfield_info">subfield_info</a> = {
    <a href="#fld-subfield_info.subfield">subfield</a> : field,
    <a href="#fld-subfield_info.degree">degree</a> : int,
    <a href="#fld-subfield_info.definingpoly">definingPoly</a> : RatPoly.t,
    <a href="#fld-subfield_info.primitiveelt">primitiveElt</a> : elt,
    <a href="#fld-subfield_info.embedding">embedding</a> : (elt, elt) MathMap.hom
  }
  type <a href="#type-completion_info">completion_info</a> = {
    <a href="#fld-completion_info.localfield">localField</a> : field,
    <a href="#fld-completion_info.factor">factor</a> : Padic.t PolyCtx.poly,
    <a href="#fld-completion_info.ramindex">ramIndex</a> : int,
    <a href="#fld-completion_info.inertiadeg">inertiaDeg</a> : int,
    <a href="#fld-completion_info.embed">embed</a> : RatPoly.t -&gt; elt
  }
  val <a href="#val-fromintpoly">fromIntPoly</a> : IntInf.int * IntPoly.t * PadicExt.prec_mode -&gt; field
  val <a href="#val-fromratpoly">fromRatPoly</a> : IntInf.int * RatPoly.t * PadicExt.prec_mode -&gt; field
  val <a href="#val-frompadicpoly">fromPadicPoly</a> : Padic.field * Padic.t PolyCtx.poly * PadicExt.prec_mode -&gt; field
  val <a href="#val-fromtower">fromTower</a> : PadicExt.ext -&gt; field
  val <a href="#val-prime">prime</a> : field -&gt; IntInf.int
  val <a href="#val-degree">degree</a> : field -&gt; int
  val <a href="#val-ramindex">ramIndex</a> : field -&gt; int
  val <a href="#val-inertiadeg">inertiaDeg</a> : field -&gt; int
  val <a href="#val-discval">discVal</a> : field -&gt; int
  val <a href="#val-differentval">differentVal</a> : field -&gt; int
  val <a href="#val-definingpoly">definingPoly</a> : field -&gt; RatPoly.t
  val <a href="#val-tower">tower</a> : field -&gt; PadicExt.ext
  val <a href="#val-residuefield">residueField</a> : field -&gt; FiniteField.field
  val <a href="#val-uniformizer">uniformizer</a> : field -&gt; elt
  val <a href="#val-gen">gen</a> : field -&gt; elt
  val <a href="#val-integralbasis">integralBasis</a> : field -&gt; RatPoly.t vector
  val <a href="#val-integralbasiselts">integralBasisElts</a> : field -&gt; elt vector
  val <a href="#val-fromratpolyelt">fromRatPolyElt</a> : field * RatPoly.t -&gt; elt
  val <a href="#val-frompadic">fromPadic</a> : field * Padic.t -&gt; elt
  val <a href="#val-valuation">valuation</a> : elt -&gt; int
  val <a href="#val-add">add</a> : field * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : field * elt * elt -&gt; elt
  val <a href="#val-mul">mul</a> : field * elt * elt -&gt; elt
  val <a href="#val-inv">inv</a> : field * elt -&gt; elt
  val <a href="#val-norm">norm</a> : field * elt -&gt; Padic.t
  val <a href="#val-trace">trace</a> : field * elt -&gt; Padic.t
  val <a href="#val-minpoly">minPoly</a> : field * elt -&gt; Padic.t PolyCtx.poly
  val <a href="#val-fieldctx">fieldCtx</a> : field -&gt; elt RingCtx.field_ctx
  val <a href="#val-valuedfieldctx">valuedFieldCtx</a> : field -&gt; elt RingCtx.valued_field_ctx
  val <a href="#val-autoapply">autoApply</a> : auto * elt -&gt; elt
  val <a href="#val-autogenimage">autoGenImage</a> : auto -&gt; elt
  val <a href="#val-autotohom">autoToHom</a> : field * auto -&gt; (elt, elt) MathMap.hom
  val <a href="#val-automorphismgroup">automorphismGroup</a> : field -&gt; auto_group
  val <a href="#val-ramificationindexof">ramificationIndexOf</a> : field * auto -&gt; int option
  val <a href="#val-ramificationfiltration">ramificationFiltration</a> : field -&gt; ram_filtration
  val <a href="#val-herbrandphi">herbrandPhi</a> : field * Rational.t -&gt; Rational.t
  val <a href="#val-herbrandpsi">herbrandPsi</a> : field * Rational.t -&gt; Rational.t
  val <a href="#val-uppersubgroup">upperSubgroup</a> : field * Rational.t -&gt; int list
  val <a href="#val-subfields">subfields</a> : field -&gt; subfield_info list
  val <a href="#val-isisomorphic">isIsomorphic</a> : field * field -&gt; bool
  val <a href="#val-isomorphismopt">isomorphismOpt</a> : field * field -&gt; (elt, elt) MathMap.iso option
  val <a href="#val-completionsatprime">completionsAtPrime</a> : IntPoly.t * IntInf.int * PadicExt.prec_mode -&gt; completion_info list
end
</pre>

## Types

### <a name="type-field"></a>`field`

```sml
type field
```

Handle for a general finite extension `L = Q_p[x]/(f(x))` with canonical two-step tower `Q_p <= K_ur <= L`.

### <a name="type-elt"></a>`elt`

```sml
type elt = PadicExt.elt
```

Element of `L`, represented directly in its canonical [`PadicExt`](../str/PadicExt.md) tower.

### <a name="type-auto"></a>`auto`

```sml
type auto
```

A `Q_p`\-automorphism `sigma in Aut(L / Q_p)`.

### <a name="type-auto_group"></a>`auto_group`

```sml
type auto_group = {
  order : int,
  isGalois : bool,
  elements : auto vector,
  mulTable : int vector vector,
  permGens : Perm.t list,
  permElements : Perm.t vector
}
```

Full automorphism group `Aut(L / Q_p)` with composition table and right-action [`Perm.t`](../../algebra/sig/PERM.md#type-t) representation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-auto_group.order"></a>`order` | `int` | Group order `\|Aut(L / Q_p)\|`. |
| <a name="fld-auto_group.isgalois"></a>`isGalois` | `bool` | `true` iff `\|Aut(L / Q_p)\| = [L : Q_p]`. |
| <a name="fld-auto_group.elements"></a>`elements` | `auto vector` | All automorphisms `[sigma_0, ..., sigma_{m-1}]` with `sigma_0 = id`. |
| <a name="fld-auto_group.multable"></a>`mulTable` | `int vector vector` | Right-action composition table `mulTable[i][j] = index(sigma_j o sigma_i)`. |
| <a name="fld-auto_group.permgens"></a>`permGens` | `Perm.t list` | Right-action permutation generators of `Aut(L / Q_p)` on `{1, ..., m}`. |
| <a name="fld-auto_group.permelements"></a>`permElements` | `Perm.t vector` | Regular right-action permutation for each automorphism in `elements`. |

### <a name="type-ram_step"></a>`ram_step`

```sml
type ram_step = {
  lowerIndex : int,
  upperIndex : Rational.t,
  subgroupIndices : int list,
  order : int
}
```

One step of the lower and upper ramification filtration of `Aut(L / Q_p)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ram_step.lowerindex"></a>`lowerIndex` | `int` | Lower numbering index `i >= ~1`. |
| <a name="fld-ram_step.upperindex"></a>`upperIndex` | `Rational.t` | Corresponding Herbrand upper index `v = phi(i)`. |
| <a name="fld-ram_step.subgroupindices"></a>`subgroupIndices` | `int list` | Sorted 0-based indices into `#elements (automorphismGroup L)` forming `G_i`. |
| <a name="fld-ram_step.order"></a>`order` | `int` | Subgroup order `\|G_i\|`. |

### <a name="type-ram_filtration"></a>`ram_filtration`

```sml
type ram_filtration = {
  isGalois : bool,
  ramIndex : int,
  inertiaDeg : int,
  inertiaIndices : int list,
  wildInertiaIndices : int list,
  lowerJumps : int list,
  upperJumps : Rational.t list,
  steps : ram_step list,
  conductorExpOpt : int option
}
```

Complete lower and upper ramification filtration of `Aut(L / Q_p)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ram_filtration.isgalois"></a>`isGalois` | `bool` | `true` iff `L / Q_p` is Galois. |
| <a name="fld-ram_filtration.ramindex"></a>`ramIndex` | `int` | Ramification index `e`. |
| <a name="fld-ram_filtration.inertiadeg"></a>`inertiaDeg` | `int` | Inertia degree `f`. |
| <a name="fld-ram_filtration.inertiaindices"></a>`inertiaIndices` | `int list` | 0-based indices of inertia subgroup `G_0`. |
| <a name="fld-ram_filtration.wildinertiaindices"></a>`wildInertiaIndices` | `int list` | 0-based indices of wild inertia subgroup `G_1`. |
| <a name="fld-ram_filtration.lowerjumps"></a>`lowerJumps` | `int list` | Strictly ascending lower ramification jumps `i >= 0` where `G_i > G_{i+1}`. |
| <a name="fld-ram_filtration.upperjumps"></a>`upperJumps` | `Rational.t list` | Corresponding Herbrand upper ramification jumps `phi(i)`. |
| <a name="fld-ram_filtration.steps"></a>`steps` | `ram_step list` | Filtration steps from `i = ~1` through the first trivial step. |
| <a name="fld-ram_filtration.conductorexpopt"></a>`conductorExpOpt` | `int option` | `SOME c` for abelian extensions (`p^c` is the conductor), else `NONE`. |

### <a name="type-subfield_info"></a>`subfield_info`

```sml
type subfield_info = {
  subfield : field,
  degree : int,
  definingPoly : RatPoly.t,
  primitiveElt : elt,
  embedding : (elt, elt) MathMap.hom
}
```

Descriptor for an intermediate subfield `Q_p <= M <= L`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subfield_info.subfield"></a>`subfield` | `field` | Local field handle for intermediate subfield `M`. |
| <a name="fld-subfield_info.degree"></a>`degree` | `int` | Absolute degree `[M : Q_p]`. |
| <a name="fld-subfield_info.definingpoly"></a>`definingPoly` | `RatPoly.t` | Monic defining polynomial of `M` over `Q_p`. |
| <a name="fld-subfield_info.primitiveelt"></a>`primitiveElt` | `elt` | Image in `L` of the canonical generator of `M`. |
| <a name="fld-subfield_info.embedding"></a>`embedding` | `(elt, elt) MathMap.hom` | Field embedding `M -> L`. |

### <a name="type-completion_info"></a>`completion_info`

```sml
type completion_info = {
  localField : field,
  factor : Padic.t PolyCtx.poly,
  ramIndex : int,
  inertiaDeg : int,
  embed : RatPoly.t -> elt
}
```

Descriptor for one local completion `K_P` of a number field `Q[x]/(F(x))` at prime `p`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-completion_info.localfield"></a>`localField` | `field` | Local completion `K_P` as a [`LocalField.field`](#type-field). |
| <a name="fld-completion_info.factor"></a>`factor` | `Padic.t PolyCtx.poly` | Corresponding monic irreducible factor of `F` over `Q_p[x]`. |
| <a name="fld-completion_info.ramindex"></a>`ramIndex` | `int` | Local ramification index `e_P`. |
| <a name="fld-completion_info.inertiadeg"></a>`inertiaDeg` | `int` | Local inertia degree `f_P`. |
| <a name="fld-completion_info.embed"></a>`embed` | `RatPoly.t -> elt` | Embedding sending `g(theta) in Q[x]/(F)` into `K_P`. |

## Construction and inspection

### <a name="val-fromintpoly"></a>`fromIntPoly`

```sml
val fromIntPoly : IntInf.int * IntPoly.t * PadicExt.prec_mode -> field
```

`fromIntPoly (p, poly, mode)` constructs `L = Q_p[x]/(poly)` from an integer polynomial irreducible over `Q_p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `NotIrreducible`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Precision`.

**Equivalents** Magma V2.30 H50 [`LocalField`](../str/LocalField.md).

### <a name="val-fromratpoly"></a>`fromRatPoly`

```sml
val fromRatPoly : IntInf.int * RatPoly.t * PadicExt.prec_mode -> field
```

`fromRatPoly (p, poly, mode)` constructs `L = Q_p[x]/(poly)` from a rational polynomial irreducible over `Q_p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, `NotIrreducible`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Precision`.

**Equivalents** Magma V2.30 H50 [`LocalField`](../str/LocalField.md).

### <a name="val-frompadicpoly"></a>`fromPadicPoly`

```sml
val fromPadicPoly : Padic.field * Padic.t PolyCtx.poly * PadicExt.prec_mode -> field
```

`fromPadicPoly (qp, poly, mode)` constructs `L = Q_p[x]/(poly)` from a `Q_p`\-polynomial irreducible over `Q_p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotIrreducible`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Precision`.

**Equivalents** Magma V2.30 H50 [`LocalField`](../str/LocalField.md).

### <a name="val-fromtower"></a>`fromTower`

```sml
val fromTower : PadicExt.ext -> field
```

`fromTower ext` wraps an existing two-step [`PadicExt.ext`](../sig/PADIC_EXT.md#type-ext) tower as a [`LocalField.field`](#type-field).

### <a name="val-prime"></a>`prime`

```sml
val prime : field -> IntInf.int
```

`prime k` returns the prime `p` of `k`.

### <a name="val-degree"></a>`degree`

```sml
val degree : field -> int
```

`degree k` returns the absolute degree `[k : Q_p] = e * f`.

### <a name="val-ramindex"></a>`ramIndex`

```sml
val ramIndex : field -> int
```

`ramIndex k` returns the ramification index `e = [k : K_ur]`.

**Equivalents** Magma V2.30 H50 `RamificationDegree`.

### <a name="val-inertiadeg"></a>`inertiaDeg`

```sml
val inertiaDeg : field -> int
```

`inertiaDeg k` returns the inertia degree `f = [K_ur : Q_p]`.

**Equivalents** Magma V2.30 H50 `InertiaDegree`.

### <a name="val-discval"></a>`discVal`

```sml
val discVal : field -> int
```

`discVal k` returns the exact `p`\-adic valuation `v_p(Disc(k / Q_p))` of the field discriminant.

**Equivalents** Magma V2.30 H50 `Discriminant`.

### <a name="val-differentval"></a>`differentVal`

```sml
val differentVal : field -> int
```

`differentVal k` returns the exact uniformizer valuation `v_k(D_{k / Q_p})` of the different ideal.

**Equivalents** Magma V2.30 H50 `Different`.

### <a name="val-definingpoly"></a>`definingPoly`

```sml
val definingPoly : field -> RatPoly.t
```

`definingPoly k` returns the monic rational defining polynomial of `k` over `Q_p`.

### <a name="val-tower"></a>`tower`

```sml
val tower : field -> PadicExt.ext
```

`tower k` returns the canonical two-step [`PadicExt.ext`](../sig/PADIC_EXT.md#type-ext) decomposition `Q_p <= K_ur <= k`.

### <a name="val-residuefield"></a>`residueField`

```sml
val residueField : field -> FiniteField.field
```

`residueField k` returns the residue finite field `F_{p^f}` of `k`.

**Equivalents** Magma V2.30 H50 `ResidueClassField`.

### <a name="val-uniformizer"></a>`uniformizer`

```sml
val uniformizer : field -> elt
```

`uniformizer k` returns the canonical uniformizer `pi` of `k`.

**Equivalents** Magma V2.30 H50 `UniformizingElement`.

### <a name="val-gen"></a>`gen`

```sml
val gen : field -> elt
```

`gen k` returns the image in `k` of the root `alpha` of `definingPoly k`.

### <a name="val-integralbasis"></a>`integralBasis`

```sml
val integralBasis : field -> RatPoly.t vector
```

`integralBasis k` returns a `Z_p`\-basis of `O_k` expressed as polynomials in `gen k` over `Q`.

**Equivalents** Magma V2.30 H50 `IntegralBasis`.

### <a name="val-integralbasiselts"></a>`integralBasisElts`

```sml
val integralBasisElts : field -> elt vector
```

`integralBasisElts k` returns the `Z_p`\-basis of `O_k` as elements of `k`.

## Element conversions and arithmetic

### <a name="val-fromratpolyelt"></a>`fromRatPolyElt`

```sml
val fromRatPolyElt : field * RatPoly.t -> elt
```

`fromRatPolyElt (k, poly)` evaluates `poly(gen k)` in `k`.

### <a name="val-frompadic"></a>`fromPadic`

```sml
val fromPadic : field * Padic.t -> elt
```

`fromPadic (k, x)` embeds `x in Q_p` into `k`.

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : elt -> int
```

`valuation x` returns the uniformizer valuation `v_k(x)`.

### <a name="val-add"></a>`add`

```sml
val add : field * elt * elt -> elt
```

`add (k, a, b)` computes `a + b` in `k`.

### <a name="val-sub"></a>`sub`

```sml
val sub : field * elt * elt -> elt
```

`sub (k, a, b)` computes `a - b` in `k`.

### <a name="val-mul"></a>`mul`

```sml
val mul : field * elt * elt -> elt
```

`mul (k, a, b)` computes `a * b` in `k`.

### <a name="val-inv"></a>`inv`

```sml
val inv : field * elt -> elt
```

`inv (k, a)` computes `a^-1` in `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DivByZero` if `PadicExt.isZero a`.

### <a name="val-norm"></a>`norm`

```sml
val norm : field * elt -> Padic.t
```

`norm (k, x)` returns `N_{k / Q_p}(x)` in `Q_p`.

### <a name="val-trace"></a>`trace`

```sml
val trace : field * elt -> Padic.t
```

`trace (k, x)` returns `Tr_{k / Q_p}(x)` in `Q_p`.

### <a name="val-minpoly"></a>`minPoly`

```sml
val minPoly : field * elt -> Padic.t PolyCtx.poly
```

`minPoly (k, x)` returns the monic minimal polynomial of `x` over `Q_p`.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : field -> elt RingCtx.field_ctx
```

`fieldCtx k` exposes `k` as a first-class [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-valuedfieldctx"></a>`valuedFieldCtx`

```sml
val valuedFieldCtx : field -> elt RingCtx.valued_field_ctx
```

`valuedFieldCtx k` exposes `k` as a first-class [`RingCtx.valued_field_ctx`](../../algebra/sig/RING_CTX.md#type-valued_field_ctx).

## Automorphisms, ramification filtration, subfields, isomorphism, and completions

### <a name="val-autoapply"></a>`autoApply`

```sml
val autoApply : auto * elt -> elt
```

`autoApply (sigma, x)` evaluates `Q_p`\-automorphism `sigma` at `x`.

### <a name="val-autogenimage"></a>`autoGenImage`

```sml
val autoGenImage : auto -> elt
```

`autoGenImage sigma` returns `sigma(gen k)`.

### <a name="val-autotohom"></a>`autoToHom`

```sml
val autoToHom : field * auto -> (elt, elt) MathMap.hom
```

`autoToHom (k, sigma)` exposes `sigma` as a first-class [`MathMap.hom`](../../algebra/sig/MATH_MAP.md#type-hom).

### <a name="val-automorphismgroup"></a>`automorphismGroup`

```sml
val automorphismGroup : field -> auto_group
```

`automorphismGroup k` computes all `Q_p`\-automorphisms of `k` via Hensel root finding with composition table and [`Perm.t`](../../algebra/sig/PERM.md#type-t) generators.

**Equivalents** Magma V2.30 H50 `AutomorphismGroup`.

### <a name="val-ramificationindexof"></a>`ramificationIndexOf`

```sml
val ramificationIndexOf : field * auto -> int option
```

`ramificationIndexOf (k, sigma)` returns `SOME (i_G(sigma))` for non-identity `sigma`, or `NONE` for identity (`+oo`).

### <a name="val-ramificationfiltration"></a>`ramificationFiltration`

```sml
val ramificationFiltration : field -> ram_filtration
```

`ramificationFiltration k` computes the lower and upper ramification filtrations, inertia/wild inertia subgroups, jumps, and abelian conductor.

**Equivalents** Magma V2.30 H50 `RamificationFiltration`, `InertiaGroup`.

### <a name="val-herbrandphi"></a>`herbrandPhi`

```sml
val herbrandPhi : field * Rational.t -> Rational.t
```

`herbrandPhi (k, u)` evaluates the Herbrand function `phi_{k/Q_p}(u)` at rational `u >= ~1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `u < ~1`.

### <a name="val-herbrandpsi"></a>`herbrandPsi`

```sml
val herbrandPsi : field * Rational.t -> Rational.t
```

`herbrandPsi (k, v)` evaluates the inverse Herbrand function `psi_{k/Q_p}(v)` at rational `v >= ~1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v < ~1`.

### <a name="val-uppersubgroup"></a>`upperSubgroup`

```sml
val upperSubgroup : field * Rational.t -> int list
```

`upperSubgroup (k, v)` returns the sorted 0-based indices of the upper ramification subgroup `G^v = G_{psi(v)}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `v < ~1`.

### <a name="val-subfields"></a>`subfields`

```sml
val subfields : field -> subfield_info list
```

`subfields k` computes all intermediate subfields `Q_p <= M <= k` with defining polynomials and embeddings.

**Equivalents** Magma V2.30 H50 `Subfields`.

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : field * field -> bool
```

`isIsomorphic (k1, k2)` tests whether `k1` and `k2` are `Q_p`\-isomorphic using Krasner's lemma and Panayi root finding.

**Equivalents** Magma V2.30 H50 `IsIsomorphic`.

### <a name="val-isomorphismopt"></a>`isomorphismOpt`

```sml
val isomorphismOpt : field * field -> (elt, elt) MathMap.iso option
```

`isomorphismOpt (k1, k2)` returns `SOME iso` if `k1` and `k2` are `Q_p`\-isomorphic, or `NONE`.

**Equivalents** Magma V2.30 H50 `IsIsomorphic`.

### <a name="val-completionsatprime"></a>`completionsAtPrime`

```sml
val completionsAtPrime : IntPoly.t * IntInf.int * PadicExt.prec_mode -> completion_info list
```

`completionsAtPrime (poly, p, mode)` computes all local completions `K_P` of number field `Q[x]/(poly)` at prime `p`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime`, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), or `Precision`.

**Equivalents** Magma V2.30 H50 `Completion`.

---

<sub>Generated by runedoc from lib/math/padic/local\_field\_sig.sml; do not edit.</sub>
