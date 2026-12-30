# signature MAGMA_GRP_FREE

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GRP_FREE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_fp\_sig.sml](../../../../../lib/compat/magma/group/magma_grp_fp_sig.sml) |

## Synopsis

```sml
signature MAGMA_GRP_FREE
structure MagmaGrpFree :> MAGMA_GRP_FREE where type grp = FreeGroup.t and type word = FreeGroup.word and type subgrp = FreeGroup.subgroup
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGrpFree`](../str/MagmaGrpFree.md) | Magma V2.30 free group compatibility facade (`H78`). | [lib/compat/magma/group/magma\_grp\_fp.sml](../../../../../lib/compat/magma/group/magma_grp_fp.sml) |

Magma V2.30 free group compatibility facade (`H78`).

**Equivalents** Magma V2.30 `H78` (`Free Groups`), [`FreeGroup`](#val-freegroup), [`IsConjugate`](#val-isconjugate),
[`ExponentSum`](#val-exponentsum), [`NielsenReduction`](#val-nielsenreduction).

## Interface

<pre>
signature MAGMA_GRP_FREE =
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
  type <a href="#type-grp">grp</a>
  eqtype <a href="#type-word">word</a>
  type <a href="#type-subgrp">subgrp</a>
  val <a href="#val-freegroup">FreeGroup</a> : int -&gt; grp
  val <a href="#val-ngens">Ngens</a> : grp -&gt; int
  val <a href="#val-generators">Generators</a> : grp -&gt; word list
  val <a href="#val-word">Word</a> : grp * int vector -&gt; word
  val <a href="#val-elementtosequence">ElementToSequence</a> : word -&gt; int vector
  val <a href="#val-exponentsum">ExponentSum</a> : word * int -&gt; IntInf.int
  val <a href="#val-isconjugate">IsConjugate</a> : word * word -&gt; bool * word option
  val <a href="#val-nielsenreduction">NielsenReduction</a> : budget -&gt; grp * word list -&gt; word list
  val <a href="#val-subgroup">Subgroup</a> : budget -&gt; grp * word list -&gt; subgrp
  val <a href="#val-ismember">IsMember</a> : word * subgrp -&gt; bool
  val <a href="#val-indexopt">IndexOpt</a> : subgrp -&gt; IntInf.int option
  val <a href="#val-meet">Meet</a> : budget -&gt; subgrp * subgrp -&gt; subgrp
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
type grp
```

Free group handle ([`FREE_GROUP.t`](../../../math/group/sig/FREE_GROUP.md#type-t), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
eqtype word
```

Freely reduced word ([`FREE_GROUP.word`](../../../math/group/sig/FREE_GROUP.md#type-word), refined via `where type`).

### <a name="type-subgrp"></a>`subgrp`

```sml
type subgrp
```

Finitely generated free subgroup ([`FREE_GROUP.subgroup`](../../../math/group/sig/FREE_GROUP.md#type-subgroup), refined via `where type`).

### <a name="val-freegroup"></a>`FreeGroup`

```sml
val FreeGroup : int -> grp
```

`FreeGroup n` constructs `F_n`.

### <a name="val-ngens"></a>`Ngens`

```sml
val Ngens : grp -> int
```

`Ngens g` returns the rank `n`.

### <a name="val-generators"></a>`Generators`

```sml
val Generators : grp -> word list
```

`Generators g` returns `[x_1, ..., x_n]`.

### <a name="val-word"></a>`Word`

```sml
val Word : grp * int vector -> word
```

`Word (g, letters)` validates and freely reduces signed 1-based `letters`.

### <a name="val-elementtosequence"></a>`ElementToSequence`

```sml
val ElementToSequence : word -> int vector
```

`ElementToSequence w` returns the reduced signed `int vector` of `w`.

### <a name="val-exponentsum"></a>`ExponentSum`

```sml
val ExponentSum : word * int -> IntInf.int
```

`ExponentSum (w, i)` returns the net exponent sum of generator `i` in `w`.

### <a name="val-isconjugate"></a>`IsConjugate`

```sml
val IsConjugate : word * word -> bool * word option
```

`IsConjugate (u, v)` returns `(true, SOME c)` with `c^-1 * u * c = v`, else `(false, NONE)`.

### <a name="val-nielsenreduction"></a>`NielsenReduction`

```sml
val NielsenReduction : budget -> grp * word list -> word list
```

`NielsenReduction bdg (g, gens)` computes a Nielsen-reduced free basis of `<gens>`.

### <a name="val-subgroup"></a>`Subgroup`

```sml
val Subgroup : budget -> grp * word list -> subgrp
```

`Subgroup bdg (g, gens)` constructs the Stallings-folded subgroup `<gens> <= g`.

### <a name="val-ismember"></a>`IsMember`

```sml
val IsMember : word * subgrp -> bool
```

`IsMember (w, h)` decides membership `w in h` via Stallings graph folding.

### <a name="val-indexopt"></a>`IndexOpt`

```sml
val IndexOpt : subgrp -> IntInf.int option
```

`IndexOpt h` returns `SOME [F_n : h]` if finite index, else `NONE`.

### <a name="val-meet"></a>`Meet`

```sml
val Meet : budget -> subgrp * subgrp -> subgrp
```

`Meet bdg (h1, h2)` computes `h1 cap h2` via Stallings graph pullback.

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_fp\_sig.sml; do not edit.</sub>
