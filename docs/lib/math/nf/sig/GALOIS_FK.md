# signature GALOIS_FK

[Number Fields](../README.md) &rsaquo; Mathematics &rsaquo; **GALOIS_FK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/math/nf/galois\_fk\_sig.sml](../../../../../lib/math/nf/galois_fk_sig.sml) |

## Synopsis

```sml
signature GALOIS_FK
structure GaloisFk :> GALOIS_FK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GaloisFk`](../str/GaloisFk.md) | Fieker-Kluners arbitrary-degree Stauduhar Galois group computation (`H40`) over `Q`, algebraic number fields `K`, and rational function fields `Q(t)` and `F_q(t)`, returning exact 1-based right-action `PermGroup.t` handles. | [lib/math/nf/galois\_fk.sml](../../../../../lib/math/nf/galois_fk.sml) |

Fieker-Kluners arbitrary-degree Stauduhar Galois group computation (`H40`)
over `Q`, algebraic number fields `K`, and rational function fields `Q(t)`
and `F_q(t)`, returning exact 1-based right-action [`PermGroup.t`](../../group/sig/PERM_GROUP.md#type-t) handles.

Combines Frobenius cycle-type lower-bound filtering, Jordan primitivity
certification, certified `p`\-adic LLL subfield and block-system imprimitivity
reduction into wreath products, Stauduhar descent through maximal subgroups
using relative `H`\-invariants with Tschirnhaus separation, and `p`\-adic
invariant interpolation for fixed subfields. Zero mutable `ref` caches.

**Equivalents** Magma V2.30 H40 `GaloisGroup`, `GaloisSubgroup`,
`GaloisSubfields`, `GaloisProof`, `TransitiveGroupIdentification`,
`Automorphisms`; PARI/GP `polgalois`, `galoissubfields`; GAP
`TransitiveIdentification`.

## Contents

[Types](#types) &middot;
[Budgets](#budgets) &middot;
[Galois group computation](#galois-group-computation) &middot;
[Inspection and root accessors](#inspection-and-root-accessors) &middot;
[Subfields and Dokchitser conjugacy-class resolvents](#subfields-and-dokchitser-conjugacy-class-resolvents)

## Interface

<pre>
signature GALOIS_FK =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxcosets">maxCosets</a> : int,
    <a href="#fld-budget.maxbacktracknodes">maxBacktrackNodes</a> : int,
    <a href="#fld-budget.maxrewriterules">maxRewriteRules</a> : int,
    <a href="#fld-budget.maxfsastates">maxFsaStates</a> : int,
    <a href="#fld-budget.maxsubgroups">maxSubgroups</a> : int,
    <a href="#fld-budget.maxcomptreedepth">maxCompTreeDepth</a> : int
  }
  type <a href="#type-t">t</a>
  type <a href="#type-subfield_entry">subfield_entry</a> = {
    <a href="#fld-subfield_entry.degree">degree</a> : int,
    <a href="#fld-subfield_entry.poly">poly</a> : IntPoly.t,
    <a href="#fld-subfield_entry.embedding">embedding</a> : RatPoly.t,
    <a href="#fld-subfield_entry.blocksystem">blockSystem</a> : int list list,
    <a href="#fld-subfield_entry.fixingsubgroup">fixingSubgroup</a> : PermGroup.t
  }
  type <a href="#type-nf_galois_result">nf_galois_result</a> = {
    <a href="#fld-nf_galois_result.group">group</a> : PermGroup.t,
    <a href="#fld-nf_galois_result.degree">degree</a> : int,
    <a href="#fld-nf_galois_result.order">order</a> : IntInf.int,
    <a href="#fld-nf_galois_result.transitiveid">transitiveId</a> : (int * int) option,
    <a href="#fld-nf_galois_result.name">name</a> : string,
    <a href="#fld-nf_galois_result.frobenius">frobenius</a> : Perm.t
  }
  type <a href="#type-funfield_galois_result">funfield_galois_result</a> = {
    <a href="#fld-funfield_galois_result.group">group</a> : PermGroup.t,
    <a href="#fld-funfield_galois_result.degree">degree</a> : int,
    <a href="#fld-funfield_galois_result.order">order</a> : IntInf.int,
    <a href="#fld-funfield_galois_result.transitiveid">transitiveId</a> : (int * int) option,
    <a href="#fld-funfield_galois_result.name">name</a> : string,
    <a href="#fld-funfield_galois_result.basepoint">basePoint</a> : IntInf.int
  }
  val <a href="#val-defaultbudget">defaultBudget</a> : budget
  val <a href="#val-strict16mib">strict16MiB</a> : budget
  val <a href="#val-galoisgroupq">galoisGroupQ</a> : budget -&gt; IntPoly.t -&gt; t
  val <a href="#val-galoisgroupratpoly">galoisGroupRatPoly</a> : budget -&gt; RatPoly.t -&gt; t
  val <a href="#val-galoisgroupnf">galoisGroupNf</a> : budget -&gt; Nf.t * Nf.elt PolyCtx.poly -&gt; nf_galois_result
  val <a href="#val-galoisgroupfunfield">galoisGroupFunField</a> : budget -&gt; Rational.t RatFunc.rfrac PolyCtx.poly -&gt; funfield_galois_result
  val <a href="#val-galoisgroupfunfieldff">galoisGroupFunFieldFF</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly
      -&gt; {<a href="#fld-galoisgroupfunfieldff.group">group</a> : PermGroup.t, <a href="#fld-galoisgroupfunfieldff.degree">degree</a> : int, <a href="#fld-galoisgroupfunfieldff.order">order</a> : IntInf.int, <a href="#fld-galoisgroupfunfieldff.transitiveid">transitiveId</a> : (int * int) option, <a href="#fld-galoisgroupfunfieldff.name">name</a> : string}
  val <a href="#val-group">group</a> : t -&gt; PermGroup.t
  val <a href="#val-poly">poly</a> : t -&gt; IntPoly.t
  val <a href="#val-degree">degree</a> : t -&gt; int
  val <a href="#val-order">order</a> : t -&gt; IntInf.int
  val <a href="#val-prime">prime</a> : t -&gt; IntInf.int
  val <a href="#val-unramdeg">unramDeg</a> : t -&gt; int
  val <a href="#val-localext">localExt</a> : t -&gt; PadicExt.ext
  val <a href="#val-roots">roots</a> : t -&gt; PadicExt.elt vector
  val <a href="#val-rootsatprec">rootsAtPrec</a> : t * int -&gt; PadicExt.elt vector
  val <a href="#val-frobenius">frobenius</a> : t -&gt; Perm.t
  val <a href="#val-transitiveid">transitiveId</a> : t -&gt; (int * int) option
  val <a href="#val-name">name</a> : t -&gt; string
  val <a href="#val-provenance">provenance</a> : t -&gt; MathError.provenance
  val <a href="#val-iseven">isEven</a> : t -&gt; bool
  val <a href="#val-isabelian">isAbelian</a> : t -&gt; bool
  val <a href="#val-issolvable">isSolvable</a> : budget -&gt; t -&gt; bool
  val <a href="#val-isprimitive">isPrimitive</a> : t -&gt; bool
  val <a href="#val-blocksystems">blockSystems</a> : budget -&gt; t -&gt; PermGroup.block_system list
  val <a href="#val-galoissubfields">galoisSubfields</a> : budget -&gt; t -&gt; subfield_entry list
  val <a href="#val-fixedsubfield">fixedSubfield</a> : budget -&gt; t * PermGroup.t -&gt; subfield_entry
  val <a href="#val-conjugacyclasspolys">conjugacyClassPolys</a> : budget -&gt; t * IntPoly.t -&gt; (PermSubgroups.conj_class * IntPoly.t) list
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxCosets : int,
  maxBacktrackNodes : int,
  maxRewriteRules : int,
  maxFsaStates : int,
  maxSubgroups : int,
  maxCompTreeDepth : int
}
```

Explicit group-theory resource budget matching [`GroupBudget.t`](../../group/sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable Galois group handle over `Q` with certified `p`\-adic root mapping.

### <a name="type-subfield_entry"></a>`subfield_entry`

```sml
type subfield_entry = {
  degree : int,
  poly : IntPoly.t,
  embedding : RatPoly.t,
  blockSystem : int list list,
  fixingSubgroup : PermGroup.t
}
```

Fixed subfield `K^H` of `Q[x]/(f)` determined by a block system or subgroup containing `Stab(1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subfield_entry.degree"></a>`degree` | `int` | Subfield degree `[M : Q]`. |
| <a name="fld-subfield_entry.poly"></a>`poly` | `IntPoly.t` | Monic irreducible defining polynomial of `M` over `Q`. |
| <a name="fld-subfield_entry.embedding"></a>`embedding` | `RatPoly.t` | Embedding polynomial expressing the generator of `M` in `Q[x]/(f)`. |
| <a name="fld-subfield_entry.blocksystem"></a>`blockSystem` | `int list list` | Partition of `{1, ..., n}` into [`degree`](#val-degree) blocks fixed by `fixingSubgroup`. |
| <a name="fld-subfield_entry.fixingsubgroup"></a>`fixingSubgroup` | `PermGroup.t` | Subgroup `H <= Gal(f)` fixing `M` (`Stab_G(1) <= H`). |

### <a name="type-nf_galois_result"></a>`nf_galois_result`

```sml
type nf_galois_result = {
  group : PermGroup.t,
  degree : int,
  order : IntInf.int,
  transitiveId : (int * int) option,
  name : string,
  frobenius : Perm.t
}
```

Galois group result for an irreducible polynomial over a number field `K`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nf_galois_result.group"></a>`group` | `PermGroup.t` | Exact transitive right-action Galois group `Gal(g / K) <= S_m`. |
| <a name="fld-nf_galois_result.degree"></a>`degree` | `int` | Relative polynomial degree `m`. |
| <a name="fld-nf_galois_result.order"></a>`order` | `IntInf.int` | Group order `\|Gal(g / K)\|`. |
| <a name="fld-nf_galois_result.transitiveid"></a>`transitiveId` | `(int * int) option` | Transitive group ID `(m, id)` when `m <= 12`. |
| <a name="fld-nf_galois_result.name"></a>`name` | `string` | Human-readable group name. |
| <a name="fld-nf_galois_result.frobenius"></a>`frobenius` | `Perm.t` | Certified Frobenius permutation at the chosen split prime. |

### <a name="type-funfield_galois_result"></a>`funfield_galois_result`

```sml
type funfield_galois_result = {
  group : PermGroup.t,
  degree : int,
  order : IntInf.int,
  transitiveId : (int * int) option,
  name : string,
  basePoint : IntInf.int
}
```

Galois group result for an irreducible polynomial over `Q(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-funfield_galois_result.group"></a>`group` | `PermGroup.t` | Exact transitive right-action Galois group `Gal(f / Q(t)) <= S_n`. |
| <a name="fld-funfield_galois_result.degree"></a>`degree` | `int` | Polynomial degree `n` in `y`. |
| <a name="fld-funfield_galois_result.order"></a>`order` | `IntInf.int` | Group order `\|Gal(f / Q(t))\|`. |
| <a name="fld-funfield_galois_result.transitiveid"></a>`transitiveId` | `(int * int) option` | Transitive group ID `(n, id)` when `n <= 12`. |
| <a name="fld-funfield_galois_result.name"></a>`name` | `string` | Human-readable group name. |
| <a name="fld-funfield_galois_result.basepoint"></a>`basePoint` | `IntInf.int` | Unramified integer specialization point `t_0` used for series roots. |

## Budgets

### <a name="val-defaultbudget"></a>`defaultBudget`

```sml
val defaultBudget : budget
```

Default workstation budget for Fieker-Kluners Galois computations.

### <a name="val-strict16mib"></a>`strict16MiB`

```sml
val strict16MiB : budget
```

Tight budget proven safe inside a 16 MiB fixed-heap VM.

## Galois group computation

### <a name="val-galoisgroupq"></a>`galoisGroupQ`

```sml
val galoisGroupQ : budget -> IntPoly.t -> t
```

`galoisGroupQ bdg poly` computes the exact Galois group of irreducible `poly in Z[x]` over `Q` via Fieker-Kluners descent.

Returns an immutable [`t`](#type-t) carrying the exact [`PermGroup.t`](../../group/sig/PERM_GROUP.md#type-t) on `{1, ..., deg poly}`
aligned with certified `p`\-adic roots in an unramified [`PadicExt.ext`](../../padic/sig/PADIC_EXT.md#type-ext).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `deg poly < 1`, `NotIrreducible` if `poly` is reducible over `Q`, or `Budget` on budget overflow.

**Equivalents** Magma V2.30 H40 `GaloisGroup`; PARI/GP `polgalois`.

### <a name="val-galoisgroupratpoly"></a>`galoisGroupRatPoly`

```sml
val galoisGroupRatPoly : budget -> RatPoly.t -> t
```

`galoisGroupRatPoly bdg poly` computes the exact Galois group of irreducible `poly in Q[x]` over `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget`.

**Equivalents** Magma V2.30 H40 `GaloisGroup`.

### <a name="val-galoisgroupnf"></a>`galoisGroupNf`

```sml
val galoisGroupNf : budget -> Nf.t * Nf.elt PolyCtx.poly -> nf_galois_result
```

`galoisGroupNf bdg (k, relPoly)` computes the exact Galois group of irreducible `relPoly in K[y]` over number field `k`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget`.

**Equivalents** Magma V2.30 H40 `GaloisGroup` over `FldNum`.

### <a name="val-galoisgroupfunfield"></a>`galoisGroupFunField`

```sml
val galoisGroupFunField : budget -> Rational.t RatFunc.rfrac PolyCtx.poly -> funfield_galois_result
```

`galoisGroupFunField bdg poly` computes the exact Galois group of irreducible `poly in Q(t)[y]` over `Q(t)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget`.

**Equivalents** Magma V2.30 H40 `GaloisGroup` over `FldFunRat`.

### <a name="val-galoisgroupfunfieldff"></a>`galoisGroupFunFieldFF`

```sml
val galoisGroupFunFieldFF :
    budget -> 'a RingCtx.finite_field_ctx * 'a RatFunc.rfrac PolyCtx.poly
    -> {group : PermGroup.t, degree : int, order : IntInf.int, transitiveId : (int * int) option, name : string}
```

`galoisGroupFunFieldFF bdg (ffCtx, poly)` computes the Galois group of separable irreducible `poly in F_q(t)[y]` over `F_q(t)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `NotIrreducible`, or `Budget`.

**Equivalents** Magma V2.30 H40 `GaloisGroup` over `F_q(t)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-galoisgroupfunfieldff.group"></a>`group` | `PermGroup.t` |  |
| <a name="fld-galoisgroupfunfieldff.degree"></a>`degree` | `int` |  |
| <a name="fld-galoisgroupfunfieldff.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-galoisgroupfunfieldff.transitiveid"></a>`transitiveId` | `(int * int) option` |  |
| <a name="fld-galoisgroupfunfieldff.name"></a>`name` | `string` |  |

## Inspection and root accessors

### <a name="val-group"></a>`group`

```sml
val group : t -> PermGroup.t
```

`group g` returns the exact 1-based right-action transitive permutation group `Gal(f / Q)`.

### <a name="val-poly"></a>`poly`

```sml
val poly : t -> IntPoly.t
```

`poly g` returns the monic integer defining polynomial of `g`.

### <a name="val-degree"></a>`degree`

```sml
val degree : t -> int
```

`degree g` returns the degree `n` of `poly g`.

### <a name="val-order"></a>`order`

```sml
val order : t -> IntInf.int
```

`order g` returns the exact Galois group order `|Gal(f / Q)|`.

### <a name="val-prime"></a>`prime`

```sml
val prime : t -> IntInf.int
```

`prime g` returns the unramified prime `p` of the `p`\-adic splitting extension.

### <a name="val-unramdeg"></a>`unramDeg`

```sml
val unramDeg : t -> int
```

`unramDeg g` returns the inertia degree `L = [Q_{p^L} : Q_p]` of the local splitting field.

### <a name="val-localext"></a>`localExt`

```sml
val localExt : t -> PadicExt.ext
```

`localExt g` returns the unramified [`PadicExt.ext`](../../padic/sig/PADIC_EXT.md#type-ext) containing all `n` roots of `poly g`.

### <a name="val-roots"></a>`roots`

```sml
val roots : t -> PadicExt.elt vector
```

`roots g` returns the `n` certified `p`\-adic roots aligned with the point numbering `{1, ..., n}` of `group g`.

### <a name="val-rootsatprec"></a>`rootsAtPrec`

```sml
val rootsAtPrec : t * int -> PadicExt.elt vector
```

`rootsAtPrec (g, prec)` Hensel-lifts all `n` `p`\-adic roots of `g` to `prec >= 1` uniformizer digits preserving root order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Precision` if `prec < 1`.

### <a name="val-frobenius"></a>`frobenius`

```sml
val frobenius : t -> Perm.t
```

`frobenius g` returns the exact Frobenius permutation `sigma_p in group g` acting on `roots g`.

### <a name="val-transitiveid"></a>`transitiveId`

```sml
val transitiveId : t -> (int * int) option
```

`transitiveId g` returns `SOME (n, id)` identifying `group g` in the GAP/Magma transitive group database when `n <= 12`.

**Equivalents** Magma V2.30 H40 `TransitiveGroupIdentification`; GAP `TransitiveIdentification`.

### <a name="val-name"></a>`name`

```sml
val name : t -> string
```

`name g` returns a human-readable name for `group g`.

### <a name="val-provenance"></a>`provenance`

```sml
val provenance : t -> MathError.provenance
```

`provenance g` returns [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven) for unconditionally certified Galois groups.

### <a name="val-iseven"></a>`isEven`

```sml
val isEven : t -> bool
```

`isEven g` returns `true` iff `group g <= A_n` (equivalently `disc(poly g)` is a square in `Z`).

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : t -> bool
```

`isAbelian g` returns `true` iff `group g` is abelian.

### <a name="val-issolvable"></a>`isSolvable`

```sml
val isSolvable : budget -> t -> bool
```

`isSolvable bdg g` returns `true` iff `group g` is solvable.

### <a name="val-isprimitive"></a>`isPrimitive`

```sml
val isPrimitive : t -> bool
```

`isPrimitive g` returns `true` iff `group g` acts primitively on `{1, ..., n}`.

### <a name="val-blocksystems"></a>`blockSystems`

```sml
val blockSystems : budget -> t -> PermGroup.block_system list
```

`blockSystems bdg g` returns all nontrivial block systems of `group g`.

## Subfields and Dokchitser conjugacy-class resolvents

### <a name="val-galoissubfields"></a>`galoisSubfields`

```sml
val galoisSubfields : budget -> t -> subfield_entry list
```

`galoisSubfields bdg g` computes all intermediate subfields `Q <= M <= Q[x]/(f)` via `p`\-adic block-sum interpolation.

**Equivalents** Magma V2.30 H40 `GaloisSubfields`.

### <a name="val-fixedsubfield"></a>`fixedSubfield`

```sml
val fixedSubfield : budget -> t * PermGroup.t -> subfield_entry
```

`fixedSubfield bdg (g, sub)` computes the fixed subfield `K^sub` for subgroup `sub` satisfying `Stab_G(1) <= sub <= group g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not a subgroup of `group g` containing `Stab_G(1)`.

**Equivalents** Magma V2.30 H40 `GaloisSubgroup`, `GaloisSubfields`.

### <a name="val-conjugacyclasspolys"></a>`conjugacyClassPolys`

```sml
val conjugacyClassPolys : budget -> t * IntPoly.t -> (PermSubgroups.conj_class * IntPoly.t) list
```

`conjugacyClassPolys bdg (g, hPoly)` computes Dokchitser's exact conjugacy-class polynomials `prod_{s in C} (T - sum_i h(r_i) r_{i^s})` for `group g`.

---

<sub>Generated by runedoc from lib/math/nf/galois\_fk\_sig.sml; do not edit.</sub>
