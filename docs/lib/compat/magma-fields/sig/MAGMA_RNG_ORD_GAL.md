# signature MAGMA_RNG_ORD_GAL

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_RNG_ORD_GAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/fields/magma\_rng\_ord\_sig.sml](../../../../../lib/compat/magma/fields/magma_rng_ord_sig.sml) |

## Synopsis

```sml
signature MAGMA_RNG_ORD_GAL
structure MagmaRngOrdGal :> MAGMA_RNG_ORD_GAL where type gal_data = GaloisFk.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaRngOrdGal`](../str/MagmaRngOrdGal.md) | Magma V2.30 typed Galois Groups and Automorphisms compatibility facade (`H40`). | [lib/compat/magma/fields/magma\_rng\_ord.sml](../../../../../lib/compat/magma/fields/magma_rng_ord.sml) |

Magma V2.30 Galois Groups and Automorphisms compatibility facade (`H40`).

**Equivalents** Magma V2.30 H40 [`GaloisGroup`](#val-galoisgroup), [`GaloisSubgroup`](#val-galoissubgroup),
[`GaloisSubfields`](#val-galoissubfields), `TransitiveGroupIdentification`, [`Automorphisms`](#val-automorphisms),
`CharacterTable`, `FixedField`, `Subfields`, [`Resolvent`](#val-resolvent).

## Interface

<pre>
signature MAGMA_RNG_ORD_GAL =
sig
  type <a href="#type-budget">budget</a> = GaloisFk.budget
  type <a href="#type-gal_data">gal_data</a>
  type <a href="#type-subfield_entry">subfield_entry</a> = GaloisFk.subfield_entry
  type <a href="#type-nf_galois_result">nf_galois_result</a> = GaloisFk.nf_galois_result
  type <a href="#type-funfield_galois_result">funfield_galois_result</a> = GaloisFk.funfield_galois_result
  val <a href="#val-defaultbudget">DefaultBudget</a> : budget
  val <a href="#val-galoisgroup">GaloisGroup</a> : budget -&gt; IntPoly.t -&gt; PermGroup.t * PadicExt.elt vector * gal_data
  val <a href="#val-galoisgrouprat">GaloisGroupRat</a> : budget -&gt; RatPoly.t -&gt; PermGroup.t * PadicExt.elt vector * gal_data
  val <a href="#val-galoisgroupnf">GaloisGroupNf</a> : budget -&gt; Nf.t * Nf.elt PolyCtx.poly -&gt; nf_galois_result
  val <a href="#val-galoisgroupfunfield">GaloisGroupFunField</a> : budget -&gt; Rational.t RatFunc.rfrac PolyCtx.poly -&gt; funfield_galois_result
  val <a href="#val-galoisgroupfunfieldff">GaloisGroupFunFieldFF</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly
      -&gt; {<a href="#fld-galoisgroupfunfieldff.group">group</a> : PermGroup.t, <a href="#fld-galoisgroupfunfieldff.degree">degree</a> : int, <a href="#fld-galoisgroupfunfieldff.order">order</a> : IntInf.int, <a href="#fld-galoisgroupfunfieldff.transitiveid">transitiveId</a> : (int * int) option, <a href="#fld-galoisgroupfunfieldff.name">name</a> : string}
  val <a href="#val-galoissubfields">GaloisSubfields</a> : budget -&gt; gal_data -&gt; subfield_entry list
  val <a href="#val-galoissubgroup">GaloisSubgroup</a> : budget -&gt; gal_data * PermGroup.t -&gt; subfield_entry
  val <a href="#val-transitiveidentification">TransitiveIdentification</a> : gal_data -&gt; (int * int) option
  val <a href="#val-galoisorder">GaloisOrder</a> : gal_data -&gt; IntInf.int
  val <a href="#val-galoisname">GaloisName</a> : gal_data -&gt; string
  val <a href="#val-frobeniuspermutation">FrobeniusPermutation</a> : gal_data -&gt; Perm.t
  val <a href="#val-isabelian">IsAbelian</a> : gal_data -&gt; bool
  val <a href="#val-issoluble">IsSoluble</a> : budget -&gt; gal_data -&gt; bool
  val <a href="#val-isprimitive">IsPrimitive</a> : gal_data -&gt; bool
  val <a href="#val-automorphisms">Automorphisms</a> : Nf.t -&gt; (Nf.elt, Nf.elt) MathMap.iso list
  val <a href="#val-resolvent">Resolvent</a> : IntPoly.t * int -&gt; IntPoly.t
  val <a href="#val-subcyclo">Subcyclo</a> : ZnStar.group * AbelianGroup.subgroup -&gt; IntPoly.t
end
</pre>

### <a name="type-budget"></a>`budget`

```sml
type budget = GaloisFk.budget
```

Resource budget matching [`GaloisFk.budget`](../../../math/nf/sig/GALOIS_FK.md#type-budget).

### <a name="type-gal_data"></a>`gal_data`

```sml
type gal_data
```

Galois group handle over `Q` ([`GaloisFk.t`](../../../math/nf/sig/GALOIS_FK.md#type-t)).

### <a name="type-subfield_entry"></a>`subfield_entry`

```sml
type subfield_entry = GaloisFk.subfield_entry
```

Fixed subfield entry ([`GaloisFk.subfield_entry`](../../../math/nf/sig/GALOIS_FK.md#type-subfield_entry)).

### <a name="type-nf_galois_result"></a>`nf_galois_result`

```sml
type nf_galois_result = GaloisFk.nf_galois_result
```

Number-field relative Galois result ([`GaloisFk.nf_galois_result`](../../../math/nf/sig/GALOIS_FK.md#type-nf_galois_result)).

### <a name="type-funfield_galois_result"></a>`funfield_galois_result`

```sml
type funfield_galois_result = GaloisFk.funfield_galois_result
```

Function-field Galois result ([`GaloisFk.funfield_galois_result`](../../../math/nf/sig/GALOIS_FK.md#type-funfield_galois_result)).

### <a name="val-defaultbudget"></a>`DefaultBudget`

```sml
val DefaultBudget : budget
```

Default resource budget for Fieker-Kluners Galois computations.

### <a name="val-galoisgroup"></a>`GaloisGroup`

```sml
val GaloisGroup : budget -> IntPoly.t -> PermGroup.t * PadicExt.elt vector * gal_data
```

`GaloisGroup bdg poly` computes `(group, roots, data)` for irreducible `poly in Z[x]` over `Q`.

### <a name="val-galoisgrouprat"></a>`GaloisGroupRat`

```sml
val GaloisGroupRat : budget -> RatPoly.t -> PermGroup.t * PadicExt.elt vector * gal_data
```

`GaloisGroupRat bdg poly` computes `(group, roots, data)` for irreducible `poly in Q[x]`.

### <a name="val-galoisgroupnf"></a>`GaloisGroupNf`

```sml
val GaloisGroupNf : budget -> Nf.t * Nf.elt PolyCtx.poly -> nf_galois_result
```

`GaloisGroupNf bdg (k, relPoly)` computes the Galois group of irreducible `relPoly` over number field `k`.

### <a name="val-galoisgroupfunfield"></a>`GaloisGroupFunField`

```sml
val GaloisGroupFunField : budget -> Rational.t RatFunc.rfrac PolyCtx.poly -> funfield_galois_result
```

`GaloisGroupFunField bdg poly` computes the Galois group of irreducible `poly` over `Q(t)`.

### <a name="val-galoisgroupfunfieldff"></a>`GaloisGroupFunFieldFF`

```sml
val GaloisGroupFunFieldFF :
    budget -> 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly
    -> {group : PermGroup.t, degree : int, order : IntInf.int, transitiveId : (int * int) option, name : string}
```

`GaloisGroupFunFieldFF bdg (ffCtx, poly)` computes the Galois group of separable irreducible `poly` over `F_q(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-galoisgroupfunfieldff.group"></a>`group` | `PermGroup.t` |  |
| <a name="fld-galoisgroupfunfieldff.degree"></a>`degree` | `int` |  |
| <a name="fld-galoisgroupfunfieldff.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-galoisgroupfunfieldff.transitiveid"></a>`transitiveId` | `(int * int) option` |  |
| <a name="fld-galoisgroupfunfieldff.name"></a>`name` | `string` |  |

### <a name="val-galoissubfields"></a>`GaloisSubfields`

```sml
val GaloisSubfields : budget -> gal_data -> subfield_entry list
```

`GaloisSubfields bdg data` returns all intermediate subfields of `Q[x]/(f)` via `p`\-adic interpolation.

### <a name="val-galoissubgroup"></a>`GaloisSubgroup`

```sml
val GaloisSubgroup : budget -> gal_data * PermGroup.t -> subfield_entry
```

`GaloisSubgroup bdg (data, sub)` computes the fixed subfield `K^sub` for `Stab_G(1) <= sub <= G`.

### <a name="val-transitiveidentification"></a>`TransitiveIdentification`

```sml
val TransitiveIdentification : gal_data -> (int * int) option
```

`TransitiveIdentification data` returns `SOME (deg, id)` when `deg <= 12`.

### <a name="val-galoisorder"></a>`GaloisOrder`

```sml
val GaloisOrder : gal_data -> IntInf.int
```

`GaloisOrder data` returns `|Gal(f / Q)|`.

### <a name="val-galoisname"></a>`GaloisName`

```sml
val GaloisName : gal_data -> string
```

`GaloisName data` returns a human-readable group name for `data`.

### <a name="val-frobeniuspermutation"></a>`FrobeniusPermutation`

```sml
val FrobeniusPermutation : gal_data -> Perm.t
```

`FrobeniusPermutation data` returns the certified Frobenius permutation acting on `roots`.

### <a name="val-isabelian"></a>`IsAbelian`

```sml
val IsAbelian : gal_data -> bool
```

`IsAbelian data` tests whether `Gal(f / Q)` is abelian.

### <a name="val-issoluble"></a>`IsSoluble`

```sml
val IsSoluble : budget -> gal_data -> bool
```

`IsSoluble bdg data` tests whether `Gal(f / Q)` is solvable.

### <a name="val-isprimitive"></a>`IsPrimitive`

```sml
val IsPrimitive : gal_data -> bool
```

`IsPrimitive data` tests whether `Gal(f / Q)` is primitive.

### <a name="val-automorphisms"></a>`Automorphisms`

```sml
val Automorphisms : Nf.t -> (Nf.elt, Nf.elt) MathMap.iso list
```

`Automorphisms k` returns all Q-automorphisms of number field `k`.

### <a name="val-resolvent"></a>`Resolvent`

```sml
val Resolvent : IntPoly.t * int -> IntPoly.t
```

`Resolvent (poly, invSpec)` computes a classical Galois resolvent polynomial via [`Galois.nfResolvent`](../../../math/nf/sig/GALOIS.md#val-nfresolvent).

### <a name="val-subcyclo"></a>`Subcyclo`

```sml
val Subcyclo : ZnStar.group * AbelianGroup.subgroup -> IntPoly.t
```

`Subcyclo (znGroup, sub)` computes the fixed subfield polynomial of `Q(zeta_n)` for subgroup `sub`.

---

<sub>Generated by runedoc from lib/compat/magma/fields/magma\_rng\_ord\_sig.sml; do not edit.</sub>
