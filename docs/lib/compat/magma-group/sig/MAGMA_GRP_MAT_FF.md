# signature MAGMA_GRP_MAT_FF

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_MAT_FF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_mat\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_mat_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_MAT_FF
structure MagmaGrpMatFF :> MAGMA_GRP_MAT_FF where type 'a grp = 'a MatGroupFF.t and type 'a tree = 'a CompTree.node and type slp = SlpGroup.slp and type perm_grp = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpMatFF`](../str/MagmaGrpMatFF.md) | Magma V2.30 matrix groups over finite fields and `LMG*` (`H67`). | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../../lib/compat/magma/group/magma_grp_mat.sml) |

Magma V2.30 matrix groups over finite fields and `LMG*` (`H67`).

**Equivalents** Magma V2.30 `H67` (`Matrix Groups over Finite Fields`),
[`CompositionTree`](#val-compositiontree), [`LMGOrder`](#val-lmgorder), [`LMGMembership`](#val-lmgmembership), [`LMGSylow`](#val-lmgsylow), [`LMGRadical`](#val-lmgradical),
[`LMGCentre`](#val-lmgcentre), [`LMGChiefFactors`](#val-lmgchieffactors), [`LMGCompositionFactors`](#val-lmgcompositionfactors), [`IsIrreducible`](#val-isirreducible),
[`IsAbsolutelyIrreducible`](#val-isabsolutelyirreducible).

## Interface

<pre>
signature MAGMA_GRP_MAT_FF =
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
  type 'a <a href="#type-grp">grp</a>
  type 'a <a href="#type-tree">tree</a>
  type <a href="#type-slp">slp</a>
  type <a href="#type-perm_grp">perm_grp</a>
  val <a href="#val-matrixgroupff">MatrixGroupFF</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; int * 'a MatCtx.mat list * Random.gen
      -&gt; 'a grp * Random.gen
  val <a href="#val-compositiontree">CompositionTree</a> : 'a grp -&gt; 'a tree
  val <a href="#val-lmgorder">LMGOrder</a> : 'a grp -&gt; IntInf.int
  val <a href="#val-lmgmembership">LMGMembership</a> : 'a grp * 'a MatCtx.mat -&gt; bool
  val <a href="#val-compositiontreeelementtoword">CompositionTreeElementToWord</a> : 'a grp * 'a MatCtx.mat -&gt; bool * slp option
  val <a href="#val-lmgsylow">LMGSylow</a> : budget -&gt; 'a grp * IntInf.int * Random.gen -&gt; 'a grp * Random.gen
  val <a href="#val-lmgradical">LMGRadical</a> : budget -&gt; 'a grp * Random.gen -&gt; 'a grp * Random.gen
  val <a href="#val-lmgcentre">LMGCentre</a> : budget -&gt; 'a grp * Random.gen -&gt; 'a grp * Random.gen
  val <a href="#val-lmgchieffactors">LMGChiefFactors</a> : budget -&gt; 'a grp -&gt; {<a href="#fld-lmgchieffactors.order">order</a> : IntInf.int, <a href="#fld-lmgchieffactors.name">name</a> : string, <a href="#fld-lmgchieffactors.isabelian">isAbelian</a> : bool} list
  val <a href="#val-lmgcompositionfactors">LMGCompositionFactors</a> : budget -&gt; 'a grp -&gt; {<a href="#fld-lmgcompositionfactors.order">order</a> : IntInf.int, <a href="#fld-lmgcompositionfactors.name">name</a> : string} list
  val <a href="#val-lmgradicalquotient">LMGRadicalQuotient</a> : budget -&gt; 'a grp * Random.gen -&gt; perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom * Random.gen
  val <a href="#val-isirreducible">IsIrreducible</a> : budget -&gt; 'a grp * Random.gen -&gt; bool MathError.verified * Random.gen
  val <a href="#val-isabsolutelyirreducible">IsAbsolutelyIrreducible</a> : budget -&gt; 'a grp * Random.gen -&gt; bool * Random.gen
end
</pre>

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

Explicit group-theory resource budget matching [`GROUP_BUDGET.t`](../../../math/group/sig/GROUP_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxcosets"></a>`maxCosets` | `int` |  |
| <a name="fld-budget.maxbacktracknodes"></a>`maxBacktrackNodes` | `int` |  |
| <a name="fld-budget.maxrewriterules"></a>`maxRewriteRules` | `int` |  |
| <a name="fld-budget.maxfsastates"></a>`maxFsaStates` | `int` |  |
| <a name="fld-budget.maxsubgroups"></a>`maxSubgroups` | `int` |  |
| <a name="fld-budget.maxcomptreedepth"></a>`maxCompTreeDepth` | `int` |  |

### <a name="type-grp"></a>`grp`

```sml
type 'a grp
```

Finite-field matrix group handle ([`MAT_GROUP_FF.t`](../../../math/group/sig/MAT_GROUP_FF.md#type-t), refined via `where type`).

### <a name="type-tree"></a>`tree`

```sml
type 'a tree
```

Composition tree node ([`COMP_TREE.node`](../../../math/group/sig/COMP_TREE.md#type-node), refined via `where type`).

### <a name="type-slp"></a>`slp`

```sml
type slp
```

Straight-line program handle ([`SLP_GROUP.slp`](../../../math/group/sig/SLP_GROUP.md#type-slp), refined via `where type`).

### <a name="type-perm_grp"></a>`perm_grp`

```sml
type perm_grp
```

Permutation group handle ([`PERM_GROUP.t`](../../../math/group/sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="val-matrixgroupff"></a>`MatrixGroupFF`

```sml
val MatrixGroupFF :
    budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
    -> int * 'a MatCtx.mat list * Random.gen
    -> 'a grp * Random.gen
```

`MatrixGroupFF bdg ctx mode (d, gens, rng)` builds an enriched finite-field matrix group with composition tree.

### <a name="val-compositiontree"></a>`CompositionTree`

```sml
val CompositionTree : 'a grp -> 'a tree
```

`CompositionTree g` returns the immutable composition tree of `g`.

### <a name="val-lmgorder"></a>`LMGOrder`

```sml
val LMGOrder : 'a grp -> IntInf.int
```

`LMGOrder g` returns the exact order `|g|`.

### <a name="val-lmgmembership"></a>`LMGMembership`

```sml
val LMGMembership : 'a grp * 'a MatCtx.mat -> bool
```

`LMGMembership (g, m)` decides whether `m` belongs to `g`.

### <a name="val-compositiontreeelementtoword"></a>`CompositionTreeElementToWord`

```sml
val CompositionTreeElementToWord : 'a grp * 'a MatCtx.mat -> bool * slp option
```

`CompositionTreeElementToWord (g, m)` returns `(true, SOME slp)` iff `m in g`.

### <a name="val-lmgsylow"></a>`LMGSylow`

```sml
val LMGSylow : budget -> 'a grp * IntInf.int * Random.gen -> 'a grp * Random.gen
```

`LMGSylow bdg (g, p, rng)` computes a Sylow `p`\-subgroup of `g`.

### <a name="val-lmgradical"></a>`LMGRadical`

```sml
val LMGRadical : budget -> 'a grp * Random.gen -> 'a grp * Random.gen
```

`LMGRadical bdg (g, rng)` computes the solvable radical of `g`.

### <a name="val-lmgcentre"></a>`LMGCentre`

```sml
val LMGCentre : budget -> 'a grp * Random.gen -> 'a grp * Random.gen
```

`LMGCentre bdg (g, rng)` computes the center of `g`.

### <a name="val-lmgchieffactors"></a>`LMGChiefFactors`

```sml
val LMGChiefFactors : budget -> 'a grp -> {order : IntInf.int, name : string, isAbelian : bool} list
```

`LMGChiefFactors bdg g` returns the chief factor summaries of `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmgchieffactors.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-lmgchieffactors.name"></a>`name` | `string` |  |
| <a name="fld-lmgchieffactors.isabelian"></a>`isAbelian` | `bool` |  |

### <a name="val-lmgcompositionfactors"></a>`LMGCompositionFactors`

```sml
val LMGCompositionFactors : budget -> 'a grp -> {order : IntInf.int, name : string} list
```

`LMGCompositionFactors bdg g` returns the simple composition factors of `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmgcompositionfactors.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-lmgcompositionfactors.name"></a>`name` | `string` |  |

### <a name="val-lmgradicalquotient"></a>`LMGRadicalQuotient`

```sml
val LMGRadicalQuotient : budget -> 'a grp * Random.gen -> perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom * Random.gen
```

`LMGRadicalQuotient bdg (g, rng)` returns `(permGroup, hom, rng')` for `g / O_infinity(g)`.

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible : budget -> 'a grp * Random.gen -> bool MathError.verified * Random.gen
```

`IsIrreducible bdg (g, rng)` tests natural-module irreducibility of `g`.

### <a name="val-isabsolutelyirreducible"></a>`IsAbsolutelyIrreducible`

```sml
val IsAbsolutelyIrreducible : budget -> 'a grp * Random.gen -> bool * Random.gen
```

`IsAbsolutelyIrreducible bdg (g, rng)` tests absolute irreducibility of `g`.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_mat\_sig.sml; do not edit.</sub>
