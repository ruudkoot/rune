# signature ABELIAN_GROUP

[Core Algebra and Algebraic Domains](../README.md) &rsaquo; Mathematics &rsaquo; **ABELIAN_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/math/algebra/abelian\_group\_sig.sml](../../../../../lib/math/algebra/abelian_group_sig.sml) |

## Synopsis

```sml
signature ABELIAN_GROUP
structure AbelianGroup :> ABELIAN_GROUP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AbelianGroup`](../str/AbelianGroup.md) |  | [lib/math/algebra/abelian\_group.sml](../../../../../lib/math/algebra/abelian_group.sml) |

Finitely generated abelian groups `Z^r (+) Z/d_1 Z (+) ... (+) Z/d_k Z`
following Rune's global Magma/GAP convention: torsion invariants in
ascending divisibility order `d_1 | d_2 | ... | d_k` (`d_i > 1`), row-HNF
subgroups, element arithmetic, presentations, homomorphisms, subgroup
lattices, and character duality.

**Equivalents** Magma [`AbelianGroup`](../str/AbelianGroup.md), `FreeAbelianGroup`, `Invariants`,
`TorsionSubgroup`, `Subgroups`, `Hom`; PARI/GP `subgrouplist`, `charconj`,
`chardiv`, `chareval`, `chargalois`, `charker`, `charmul`, `charorder`,
`charpow`; SageMath `AdditiveAbelianGroup`.

## Contents

[Types](#types) &middot;
[Construction and structure](#construction-and-structure) &middot;
[Element arithmetic](#element-arithmetic) &middot;
[Subgroups, quotients, and homomorphisms](#subgroups-quotients-and-homomorphisms) &middot;
[Character group operations (finite groups)](#character-group-operations-finite-groups)

## Interface

<pre>
signature ABELIAN_GROUP =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.freerank">freeRank</a> : int,
    <a href="#fld-t.invariants">invariants</a> : IntInf.int list
  }
  eqtype <a href="#type-elt">elt</a>
  type <a href="#type-char_elem">char_elem</a> = IntInf.int list
  type <a href="#type-subgroup">subgroup</a> = {
    <a href="#fld-subgroup.index">index</a> : IntInf.int option,
    <a href="#fld-subgroup.hnfrows">hnfRows</a> : IntInf.int vector vector
  }
  val <a href="#val-freeabelian">freeAbelian</a> : int -&gt; t
  val <a href="#val-frominvariants">fromInvariants</a> : int * IntInf.int list -&gt; t
  val <a href="#val-fromrelations">fromRelations</a> : int * IntInf.int vector vector -&gt; {
    <a href="#fld-fromrelations.group">group</a> : t,
    <a href="#fld-fromrelations.project">project</a> : IntInf.int vector -&gt; elt,
    <a href="#fld-fromrelations.lift">lift</a> : elt -&gt; IntInf.int vector
  }
  val <a href="#val-isfinite">isFinite</a> : t -&gt; bool
  val <a href="#val-freerank">freeRank</a> : t -&gt; int
  val <a href="#val-invariants">invariants</a> : t -&gt; IntInf.int list
  val <a href="#val-primaryinvariants">primaryInvariants</a> : t -&gt; IntInf.int list
  val <a href="#val-orderopt">orderOpt</a> : t -&gt; IntInf.int option
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-torsionsubgroup">torsionSubgroup</a> : t -&gt; t
  val <a href="#val-directsum">directSum</a> : t * t -&gt; t
  val <a href="#val-zero">zero</a> : t -&gt; elt
  val <a href="#val-fromcoords">fromCoords</a> : t * IntInf.int vector -&gt; elt
  val <a href="#val-tocoords">toCoords</a> : elt -&gt; IntInf.int vector
  val <a href="#val-add">add</a> : t * elt * elt -&gt; elt
  val <a href="#val-sub">sub</a> : t * elt * elt -&gt; elt
  val <a href="#val-neg">neg</a> : t * elt -&gt; elt
  val <a href="#val-scale">scale</a> : t * IntInf.int * elt -&gt; elt
  val <a href="#val-elemorderopt">elemOrderOpt</a> : t * elt -&gt; IntInf.int option
  val <a href="#val-groupctx">groupCtx</a> : t -&gt; elt RingCtx.group_ctx
  val <a href="#val-subgroup">subgroup</a> : t * elt list -&gt; {<a href="#fld-subgroup.sub">sub</a> : t, <a href="#fld-subgroup.inclusion">inclusion</a> : (elt, elt) MathMap.hom}
  val <a href="#val-quotient">quotient</a> : t * elt list -&gt; {<a href="#fld-quotient.quot">quot</a> : t, <a href="#fld-quotient.projection">projection</a> : (elt, elt) MathMap.hom}
  val <a href="#val-homfromimages">homFromImages</a> : t * t * elt list -&gt; (elt, elt) MathMap.hom
  val <a href="#val-subgrouplist">subgroupList</a> : {<a href="#fld-subgrouplist.bound">bound</a> : IntInf.int option, <a href="#fld-subgrouplist.exactindex">exactIndex</a> : bool} -&gt; t -&gt; subgroup list
  val <a href="#val-charmul">charMul</a> : t * char_elem * char_elem -&gt; char_elem
  val <a href="#val-chardiv">charDiv</a> : t * char_elem * char_elem -&gt; char_elem
  val <a href="#val-charconj">charConj</a> : t * char_elem -&gt; char_elem
  val <a href="#val-charpow">charPow</a> : t * char_elem * IntInf.int -&gt; char_elem
  val <a href="#val-charorder">charOrder</a> : t * char_elem -&gt; IntInf.int
  val <a href="#val-charker">charKer</a> : t * char_elem -&gt; subgroup
  val <a href="#val-charevalrational">charEvalRational</a> : t * char_elem * IntInf.int list -&gt; Rational.t
  val <a href="#val-chargalois">charGalois</a> : t * char_elem -&gt; char_elem list
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  freeRank : int,
  invariants : IntInf.int list
}
```

Finitely generated abelian group `Z^freeRank (+) (+) Z/d_i Z` with `1 < d_1 | ... | d_k`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.freerank"></a>`freeRank` | `int` |  |
| <a name="fld-t.invariants"></a>`invariants` | `IntInf.int list` |  |

### <a name="type-elt"></a>`elt`

```sml
eqtype elt
```

Element of [`t`](#type-t) stored in canonical coordinates `(freeCoords, torsionCoords)`.

### <a name="type-char_elem"></a>`char_elem`

```sml
type char_elem = IntInf.int list
```

Finite abelian group character represented by exponents modulo ascending [`invariants`](#val-invariants).

### <a name="type-subgroup"></a>`subgroup`

```sml
type subgroup = {
  index : IntInf.int option,
  hnfRows : IntInf.int vector vector
}
```

Row-HNF subgroup descriptor (rows generating a subgroup of `Z^m` containing the relation lattice).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup.index"></a>`index` | `IntInf.int option` |  |
| <a name="fld-subgroup.hnfrows"></a>`hnfRows` | `IntInf.int vector vector` |  |

## Construction and structure

### <a name="val-freeabelian"></a>`freeAbelian`

```sml
val freeAbelian : int -> t
```

`freeAbelian r` constructs the free abelian group `Z^r` (`r >= 0`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `r < 0`.

**Equivalents** Magma `FreeAbelianGroup`.

### <a name="val-frominvariants"></a>`fromInvariants`

```sml
val fromInvariants : int * IntInf.int list -> t
```

`fromInvariants (freeRank, invs)` normalizes positive cyclic moduli `invs` into ascending divisibility chain `d_1 | ... | d_k` (`d_i > 1`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `freeRank < 0` or any entry is `<= 0`.

**Equivalents** Magma [`AbelianGroup`](../str/AbelianGroup.md).

### <a name="val-fromrelations"></a>`fromRelations`

```sml
val fromRelations : int * IntInf.int vector vector -> {
  group : t,
  project : IntInf.int vector -> elt,
  lift : elt -> IntInf.int vector
}
```

`fromRelations (numGens, relRows)` computes the canonical Smith decomposition of `Z^numGens / <relRows>` together with projection and lift maps.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid dimensions.

**Equivalents** Magma [`AbelianGroup`](../str/AbelianGroup.md) from relations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrelations.group"></a>`group` | `t` |  |
| <a name="fld-fromrelations.project"></a>`project` | `IntInf.int vector -> elt` |  |
| <a name="fld-fromrelations.lift"></a>`lift` | `elt -> IntInf.int vector` |  |

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : t -> bool
```

`isFinite g` returns `true` iff `#freeRank g = 0`.

### <a name="val-freerank"></a>`freeRank`

```sml
val freeRank : t -> int
```

`freeRank g` returns the torsion-free rank `r`.

### <a name="val-invariants"></a>`invariants`

```sml
val invariants : t -> IntInf.int list
```

`invariants g` returns ascending torsion invariant factors `[d_1, ..., d_k]` with `d_1 | ... | d_k`.

**Equivalents** Magma `Invariants`, `ElementaryDivisors`.

### <a name="val-primaryinvariants"></a>`primaryInvariants`

```sml
val primaryInvariants : t -> IntInf.int list
```

`primaryInvariants g` returns sorted prime-power elementary divisors `[p_1^{e_1}, ...]`.

**Equivalents** Magma `PrimaryAbelianInvariants`.

### <a name="val-orderopt"></a>`orderOpt`

```sml
val orderOpt : t -> IntInf.int option
```

`orderOpt g` returns `SOME |g|` if finite, or `NONE` if infinite.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order g` returns `|g|` for finite `g`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

### <a name="val-torsionsubgroup"></a>`torsionSubgroup`

```sml
val torsionSubgroup : t -> t
```

`torsionSubgroup g` returns the finite torsion subgroup of `g`.

**Equivalents** Magma `TorsionSubgroup`.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : t * t -> t
```

`directSum (g1, g2)` returns the canonical direct sum `g1 (+) g2`.

## Element arithmetic

### <a name="val-zero"></a>`zero`

```sml
val zero : t -> elt
```

`zero g` returns the identity element of `g`.

### <a name="val-fromcoords"></a>`fromCoords`

```sml
val fromCoords : t * IntInf.int vector -> elt
```

`fromCoords (g, coords)` reduces generator coordinate vector `coords` into canonical form in `g`.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if length differs from `freeRank + length invariants`.

### <a name="val-tocoords"></a>`toCoords`

```sml
val toCoords : elt -> IntInf.int vector
```

`toCoords x` returns canonical coordinate vector of `x`.

### <a name="val-add"></a>`add`

```sml
val add : t * elt * elt -> elt
```

`add (g, a, b)` computes `a + b` in `g`.

### <a name="val-sub"></a>`sub`

```sml
val sub : t * elt * elt -> elt
```

`sub (g, a, b)` computes `a - b` in `g`.

### <a name="val-neg"></a>`neg`

```sml
val neg : t * elt -> elt
```

`neg (g, a)` computes `-a` in `g`.

### <a name="val-scale"></a>`scale`

```sml
val scale : t * IntInf.int * elt -> elt
```

`scale (g, k, a)` computes `k * a` in `g`.

### <a name="val-elemorderopt"></a>`elemOrderOpt`

```sml
val elemOrderOpt : t * elt -> IntInf.int option
```

`elemOrderOpt (g, a)` returns `SOME ord` if `a` has finite order, or `NONE` if infinite order.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : t -> elt RingCtx.group_ctx
```

`groupCtx g` exposes `g` as a first-class additive [`RingCtx.group_ctx`](../sig/RING_CTX.md#type-group_ctx).

## Subgroups, quotients, and homomorphisms

### <a name="val-subgroup"></a>`subgroup`

```sml
val subgroup : t * elt list -> {sub : t, inclusion : (elt, elt) MathMap.hom}
```

`subgroup (g, gens)` computes the subgroup generated by `gens` with canonical inclusion homomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgroup.sub"></a>`sub` | `t` |  |
| <a name="fld-subgroup.inclusion"></a>`inclusion` | `(elt, elt) MathMap.hom` |  |

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : t * elt list -> {quot : t, projection : (elt, elt) MathMap.hom}
```

`quotient (g, gens)` computes `g / <gens>` with canonical quotient homomorphism.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `t` |  |
| <a name="fld-quotient.projection"></a>`projection` | `(elt, elt) MathMap.hom` |  |

### <a name="val-homfromimages"></a>`homFromImages`

```sml
val homFromImages : t * t * elt list -> (elt, elt) MathMap.hom
```

`homFromImages (src, dst, genImages)` validates and constructs a group homomorphism from images of canonical generators.

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if the torsion relations are not preserved.

### <a name="val-subgrouplist"></a>`subgroupList`

```sml
val subgroupList : {bound : IntInf.int option, exactIndex : bool} -> t -> subgroup list
```

`subgroupList {bound, exactIndex} g` enumerates all finite-index subgroups of finite `g` of index `<= bound` (or exact index when `exactIndex = true`).

**Raises** [`MathError.Error`](../sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is infinite.

**Equivalents** Magma `Subgroups`; PARI/GP `subgrouplist`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subgrouplist.bound"></a>`bound` | `IntInf.int option` |  |
| <a name="fld-subgrouplist.exactindex"></a>`exactIndex` | `bool` |  |

## Character group operations (finite groups)

### <a name="val-charmul"></a>`charMul`

```sml
val charMul : t * char_elem * char_elem -> char_elem
```

`charMul (g, c1, c2)` multiplies characters `c1` and `c2` in the dual group `g^`.

**Equivalents** PARI/GP `charmul`.

### <a name="val-chardiv"></a>`charDiv`

```sml
val charDiv : t * char_elem * char_elem -> char_elem
```

`charDiv (g, c1, c2)` computes `c1 * c2^-1` in `g^`.

**Equivalents** PARI/GP `chardiv`.

### <a name="val-charconj"></a>`charConj`

```sml
val charConj : t * char_elem -> char_elem
```

`charConj (g, c)` returns the complex-conjugate (inverse) character `c^-1`.

**Equivalents** PARI/GP `charconj`.

### <a name="val-charpow"></a>`charPow`

```sml
val charPow : t * char_elem * IntInf.int -> char_elem
```

`charPow (g, c, k)` raises character `c` to signed integer power `k`.

**Equivalents** PARI/GP `charpow`.

### <a name="val-charorder"></a>`charOrder`

```sml
val charOrder : t * char_elem -> IntInf.int
```

`charOrder (g, c)` returns the exact multiplicative order of character `c`.

**Equivalents** PARI/GP `charorder`.

### <a name="val-charker"></a>`charKer`

```sml
val charKer : t * char_elem -> subgroup
```

`charKer (g, c)` returns the row-HNF subgroup `ker(c) <= g`.

**Equivalents** PARI/GP `charker`.

### <a name="val-charevalrational"></a>`charEvalRational`

```sml
val charEvalRational : t * char_elem * IntInf.int list -> Rational.t
```

`charEvalRational (g, c, x)` returns `r in Q/Z` such that `c(x) = exp(2*pi*i*r)`.

**Equivalents** PARI/GP `chareval`.

### <a name="val-chargalois"></a>`charGalois`

```sml
val charGalois : t * char_elem -> char_elem list
```

`charGalois (g, c)` returns the Galois-conjugacy orbit of character `c`.

**Equivalents** PARI/GP `chargalois`.

---

<sub>Generated by runedoc from lib/math/algebra/abelian\_group\_sig.sml; do not edit.</sub>
