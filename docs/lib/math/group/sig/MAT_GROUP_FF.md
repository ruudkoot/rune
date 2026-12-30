# signature MAT_GROUP_FF

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **MAT_GROUP_FF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/group/mat\_group\_ff\_sig.sml](../../../../../lib/math/group/mat_group_ff_sig.sml) |

## Synopsis

```sml
signature MAT_GROUP_FF
structure MatGroupFF :> MAT_GROUP_FF where type 'a comp_tree = 'a CompTree.node and type slp = SlpGroup.slp and type perm_group = PermGroup.t and type pc_group = PcGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MatGroupFF`](../str/MatGroupFF.md) | Matrix groups over finite fields (`H67`) backed by immutable Aschbacher Composition Trees ([`CompTree.node`](../sig/COMP_TREE.md#type-node)) and `LMG*` structural algorithms. | [lib/math/group/mat\_group\_ff.sml](../../../../../lib/math/group/mat_group_ff.sml) |

Matrix groups over finite fields (`H67`) backed by immutable Aschbacher
Composition Trees ([`COMP_TREE.node`](../sig/COMP_TREE.md#type-node)) and `LMG*` structural algorithms.

Provides exact order (`LMGOrder`), constructive membership (`LMGMembership`),
Sylow subgroups (`LMGSylow`), solvable radical (`LMGRadical`), chief and
composition factors (`LMGChiefFactors`, `LMGCompositionFactors`), radical
quotients, and conjugacy classes with zero hidden `ref` caches.

**Equivalents** Magma V2.30 `H67` (`Matrix Groups over Finite Fields`),
`LMGOrder`, `LMGMembership`, `LMGSylow`, `LMGRadical`, `LMGCentre`,
`LMGChiefFactors`, `LMGCompositionFactors`, `LMGRadicalQuotient`,
`IsIrreducible`, `IsAbsolutelyIrreducible`, `IsPrimitive`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[LMG\* membership, order, and structural queries](#lmg-membership-order-and-structural-queries)

## Interface

<pre>
signature MAT_GROUP_FF =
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
  type 'a <a href="#type-comp_tree">comp_tree</a>
  type <a href="#type-slp">slp</a>
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-pc_group">pc_group</a>
  type 'a <a href="#type-t">t</a>
  type <a href="#type-chief_factor">chief_factor</a> = {
    <a href="#fld-chief_factor.order">order</a> : IntInf.int,
    <a href="#fld-chief_factor.name">name</a> : string,
    <a href="#fld-chief_factor.isabelian">isAbelian</a> : bool
  }
  type 'a <a href="#type-conj_class">conj_class</a> = {
    <a href="#fld-conj_class.rep">rep</a> : 'a MatCtx.mat,
    <a href="#fld-conj_class.order">order</a> : IntInf.int,
    <a href="#fld-conj_class.length">length</a> : IntInf.int
  }
  val <a href="#val-fromgens">fromGens</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; int * 'a MatCtx.mat list * Random.gen
      -&gt; 'a t * Random.gen
  val <a href="#val-fromgensdet">fromGensDet</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; int * 'a MatCtx.mat list -&gt; 'a t
  val <a href="#val-fieldctx">fieldCtx</a> : 'a t -&gt; 'a RingCtx.finite_field_ctx
  val <a href="#val-degree">degree</a> : 'a t -&gt; int
  val <a href="#val-generators">generators</a> : 'a t -&gt; 'a MatCtx.mat list
  val <a href="#val-comptree">compTree</a> : 'a t -&gt; 'a comp_tree
  val <a href="#val-provenance">provenance</a> : 'a t -&gt; MathError.provenance
  val <a href="#val-order">order</a> : 'a t -&gt; IntInf.int
  val <a href="#val-member">member</a> : 'a t * 'a MatCtx.mat -&gt; bool
  val <a href="#val-elementtoslp">elementToSlp</a> : 'a t * 'a MatCtx.mat -&gt; slp option
  val <a href="#val-elemorder">elemOrder</a> : 'a t * 'a MatCtx.mat -&gt; IntInf.int
  val <a href="#val-random">random</a> : 'a t * Random.gen -&gt; 'a MatCtx.mat * Random.gen
  val <a href="#val-issubgroup">isSubgroup</a> : 'a t * 'a t -&gt; bool
  val <a href="#val-index">index</a> : 'a t * 'a t -&gt; IntInf.int
  val <a href="#val-isnormal">isNormal</a> : 'a t * 'a t -&gt; bool
  val <a href="#val-isabelian">isAbelian</a> : 'a t -&gt; bool
  val <a href="#val-issoluble">isSoluble</a> : 'a t -&gt; bool
  val <a href="#val-isnilpotent">isNilpotent</a> : 'a t -&gt; bool
  val <a href="#val-isirreducible">isIrreducible</a> : budget -&gt; 'a t * Random.gen -&gt; bool MathError.verified * Random.gen
  val <a href="#val-isabsolutelyirreducible">isAbsolutelyIrreducible</a> : budget -&gt; 'a t * Random.gen -&gt; bool * Random.gen
  val <a href="#val-isprimitive">isPrimitive</a> : budget -&gt; 'a t * Random.gen -&gt; bool * Random.gen
  val <a href="#val-sylowsubgroup">sylowSubgroup</a> : budget -&gt; 'a t * IntInf.int * Random.gen -&gt; 'a t * Random.gen
  val <a href="#val-solvableradical">solvableRadical</a> : budget -&gt; 'a t * Random.gen -&gt; 'a t * Random.gen
  val <a href="#val-center">center</a> : budget -&gt; 'a t * Random.gen -&gt; 'a t * Random.gen
  val <a href="#val-derivedsubgroup">derivedSubgroup</a> : budget -&gt; 'a t * Random.gen -&gt; 'a t * Random.gen
  val <a href="#val-chieffactors">chiefFactors</a> : budget -&gt; 'a t -&gt; chief_factor list
  val <a href="#val-compositionfactors">compositionFactors</a> : budget -&gt; 'a t -&gt; {<a href="#fld-compositionfactors.order">order</a> : IntInf.int, <a href="#fld-compositionfactors.name">name</a> : string} list
  val <a href="#val-radicalquotient">radicalQuotient</a> : budget -&gt; 'a t * Random.gen -&gt; {<a href="#fld-radicalquotient.permgroup">permGroup</a> : perm_group, <a href="#fld-radicalquotient.hom">hom</a> : ('a MatCtx.mat, Perm.t) MathMap.hom} * Random.gen
  val <a href="#val-conjugacyclasses">conjugacyClasses</a> : budget -&gt; 'a t * Random.gen -&gt; 'a conj_class list * Random.gen
  val <a href="#val-topcgroupopt">toPcGroupOpt</a> : budget -&gt; 'a t -&gt; pc_group option
  val <a href="#val-groupctx">groupCtx</a> : 'a t -&gt; 'a MatCtx.mat RingCtx.group_ctx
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

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-comp_tree"></a>`comp_tree`

```sml
type 'a comp_tree
```

Composition tree node ([`COMP_TREE.node`](../sig/COMP_TREE.md#type-node), refined via `where type`).

### <a name="type-slp"></a>`slp`

```sml
type slp
```

Straight-line program handle ([`SLP_GROUP.slp`](../sig/SLP_GROUP.md#type-slp), refined via `where type`).

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-pc_group"></a>`pc_group`

```sml
type pc_group
```

Finite soluble PC group handle ([`PC_GROUP.t`](../sig/PC_GROUP.md#type-t), refined via `where type`).

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable finite-field matrix group carrying its [`comp_tree`](#type-comp_tree), field context, order, and provenance.

### <a name="type-chief_factor"></a>`chief_factor`

```sml
type chief_factor = {
  order : IntInf.int,
  name : string,
  isAbelian : bool
}
```

Chief factor summary for a finite-field matrix group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chief_factor.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-chief_factor.name"></a>`name` | `string` |  |
| <a name="fld-chief_factor.isabelian"></a>`isAbelian` | `bool` |  |

### <a name="type-conj_class"></a>`conj_class`

```sml
type 'a conj_class = {
  rep : 'a MatCtx.mat,
  order : IntInf.int,
  length : IntInf.int
}
```

Conjugacy class summary for a finite-field matrix group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conj_class.rep"></a>`rep` | `'a MatCtx.mat` |  |
| <a name="fld-conj_class.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-conj_class.length"></a>`length` | `IntInf.int` |  |

## Construction and inspection

### <a name="val-fromgens"></a>`fromGens`

```sml
val fromGens :
    budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
    -> int * 'a MatCtx.mat list * Random.gen
    -> 'a t * Random.gen
```

`fromGens bdg ctx mode (deg, gens, rng)` builds an enriched finite-field matrix group with composition tree.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on invalid or singular generators or budget overflow.

### <a name="val-fromgensdet"></a>`fromGensDet`

```sml
val fromGensDet : budget -> 'a RingCtx.finite_field_ctx -> int * 'a MatCtx.mat list -> 'a t
```

`fromGensDet bdg ctx (deg, gens)` builds a deterministically seeded [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven) finite-field matrix group.

### <a name="val-fieldctx"></a>`fieldCtx`

```sml
val fieldCtx : 'a t -> 'a RingCtx.finite_field_ctx
```

`fieldCtx g` returns the defining [`RingCtx.finite_field_ctx`](../../algebra/sig/RING_CTX.md#type-finite_field_ctx).

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a t -> int
```

`degree g` returns the matrix degree `d`.

### <a name="val-generators"></a>`generators`

```sml
val generators : 'a t -> 'a MatCtx.mat list
```

`generators g` returns the generating matrices of `g`.

### <a name="val-comptree"></a>`compTree`

```sml
val compTree : 'a t -> 'a comp_tree
```

`compTree g` returns the immutable [`comp_tree`](#type-comp_tree) backing `g`.

### <a name="val-provenance"></a>`provenance`

```sml
val provenance : 'a t -> MathError.provenance
```

`provenance g` returns [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven) or [`MathError.Probable`](../../algebra/sig/MATH_ERROR.md#con-probable).

## LMG\* membership, order, and structural queries

### <a name="val-order"></a>`order`

```sml
val order : 'a t -> IntInf.int
```

`order g` returns the exact order `|g|`.

**Equivalents** Magma V2.30 `LMGOrder`, `Order`.

### <a name="val-member"></a>`member`

```sml
val member : 'a t * 'a MatCtx.mat -> bool
```

`member (g, m)` decides whether matrix `m` belongs to `g`.

**Equivalents** Magma V2.30 `LMGMembership`, `in`.

### <a name="val-elementtoslp"></a>`elementToSlp`

```sml
val elementToSlp : 'a t * 'a MatCtx.mat -> slp option
```

`elementToSlp (g, m)` returns a constructive SLP for `m` in `generators g`, or `NONE`.

### <a name="val-elemorder"></a>`elemOrder`

```sml
val elemOrder : 'a t * 'a MatCtx.mat -> IntInf.int
```

`elemOrder (g, m)` computes the exact multiplicative order of invertible `m` in `GL(d, q)`.

**Equivalents** Magma V2.30 `ProjectiveOrder`, `Order`.

### <a name="val-random"></a>`random`

```sml
val random : 'a t * Random.gen -> 'a MatCtx.mat * Random.gen
```

`random (g, rng)` draws a random element of `g`.

### <a name="val-issubgroup"></a>`isSubgroup`

```sml
val isSubgroup : 'a t * 'a t -> bool
```

`isSubgroup (h, g)` returns `true` iff every generator of `h` belongs to `g`.

### <a name="val-index"></a>`index`

```sml
val index : 'a t * 'a t -> IntInf.int
```

`index (g, h)` returns `[g : h]` for subgroup `h <= g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `h` is not a subgroup of `g`.

### <a name="val-isnormal"></a>`isNormal`

```sml
val isNormal : 'a t * 'a t -> bool
```

`isNormal (n, g)` returns `true` iff `n` is a normal subgroup of `g`.

### <a name="val-isabelian"></a>`isAbelian`

```sml
val isAbelian : 'a t -> bool
```

`isAbelian g` returns `true` iff `g` is abelian.

### <a name="val-issoluble"></a>`isSoluble`

```sml
val isSoluble : 'a t -> bool
```

`isSoluble g` returns `true` iff `g` is soluble.

**Equivalents** Magma V2.30 `LMGIsSoluble`.

### <a name="val-isnilpotent"></a>`isNilpotent`

```sml
val isNilpotent : 'a t -> bool
```

`isNilpotent g` returns `true` iff `g` is nilpotent.

**Equivalents** Magma V2.30 `LMGIsNilpotent`.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible : budget -> 'a t * Random.gen -> bool MathError.verified * Random.gen
```

`isIrreducible bdg (g, rng)` tests irreducibility of `g` on its natural row module via [`SPIN_BASIS`](../sig/SPIN_BASIS.md).

**Equivalents** Magma V2.30 `IsIrreducible`.

### <a name="val-isabsolutelyirreducible"></a>`isAbsolutelyIrreducible`

```sml
val isAbsolutelyIrreducible : budget -> 'a t * Random.gen -> bool * Random.gen
```

`isAbsolutelyIrreducible bdg (g, rng)` tests absolute irreducibility of `g` on its natural row module.

**Equivalents** Magma V2.30 `IsAbsolutelyIrreducible`.

### <a name="val-isprimitive"></a>`isPrimitive`

```sml
val isPrimitive : budget -> 'a t * Random.gen -> bool * Random.gen
```

`isPrimitive bdg (g, rng)` tests whether irreducible `g` is linear-primitive (no C2 block system).

**Equivalents** Magma V2.30 `IsPrimitive`.

### <a name="val-sylowsubgroup"></a>`sylowSubgroup`

```sml
val sylowSubgroup : budget -> 'a t * IntInf.int * Random.gen -> 'a t * Random.gen
```

`sylowSubgroup bdg (g, p, rng)` computes a Sylow `p`\-subgroup of `g`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `NotPrime` if `p` is not prime.

**Equivalents** Magma V2.30 `LMGSylow`.

### <a name="val-solvableradical"></a>`solvableRadical`

```sml
val solvableRadical : budget -> 'a t * Random.gen -> 'a t * Random.gen
```

`solvableRadical bdg (g, rng)` computes the largest normal soluble subgroup `O_infinity(g)`.

**Equivalents** Magma V2.30 `LMGRadical`.

### <a name="val-center"></a>`center`

```sml
val center : budget -> 'a t * Random.gen -> 'a t * Random.gen
```

`center bdg (g, rng)` computes the center `Z(g)`.

**Equivalents** Magma V2.30 `LMGCentre`.

### <a name="val-derivedsubgroup"></a>`derivedSubgroup`

```sml
val derivedSubgroup : budget -> 'a t * Random.gen -> 'a t * Random.gen
```

`derivedSubgroup bdg (g, rng)` computes `[g, g]`.

**Equivalents** Magma V2.30 `LMGDerivedGroup`.

### <a name="val-chieffactors"></a>`chiefFactors`

```sml
val chiefFactors : budget -> 'a t -> chief_factor list
```

`chiefFactors bdg g` computes the chief factors of `g`.

**Equivalents** Magma V2.30 `LMGChiefFactors`.

### <a name="val-compositionfactors"></a>`compositionFactors`

```sml
val compositionFactors : budget -> 'a t -> {order : IntInf.int, name : string} list
```

`compositionFactors bdg g` computes the simple composition factors of `g`.

**Equivalents** Magma V2.30 `LMGCompositionFactors`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositionfactors.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-compositionfactors.name"></a>`name` | `string` |  |

### <a name="val-radicalquotient"></a>`radicalQuotient`

```sml
val radicalQuotient : budget -> 'a t * Random.gen -> {permGroup : perm_group, hom : ('a MatCtx.mat, Perm.t) MathMap.hom} * Random.gen
```

`radicalQuotient bdg (g, rng)` computes `g / O_infinity(g)` as a permutation group with quotient map.

**Equivalents** Magma V2.30 `LMGRadicalQuotient`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-radicalquotient.permgroup"></a>`permGroup` | `perm_group` |  |
| <a name="fld-radicalquotient.hom"></a>`hom` | `('a MatCtx.mat, Perm.t) MathMap.hom` |  |

### <a name="val-conjugacyclasses"></a>`conjugacyClasses`

```sml
val conjugacyClasses : budget -> 'a t * Random.gen -> 'a conj_class list * Random.gen
```

`conjugacyClasses bdg (g, rng)` computes conjugacy class representatives and sizes of `g`.

**Equivalents** Magma V2.30 `LMGClasses`.

### <a name="val-topcgroupopt"></a>`toPcGroupOpt`

```sml
val toPcGroupOpt : budget -> 'a t -> pc_group option
```

`toPcGroupOpt bdg g` converts soluble `g` into an isomorphic [`PC_GROUP.t`](../sig/PC_GROUP.md#type-t), or returns `NONE` if non-soluble.

### <a name="val-groupctx"></a>`groupCtx`

```sml
val groupCtx : 'a t -> 'a MatCtx.mat RingCtx.group_ctx
```

`groupCtx g` exposes `g` as a first-class [`RingCtx.group_ctx`](../../algebra/sig/RING_CTX.md#type-group_ctx).

---

<sub>Generated by runedoc from lib/math/group/mat\_group\_ff\_sig.sml; do not edit.</sub>
