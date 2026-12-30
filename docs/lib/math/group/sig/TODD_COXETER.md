# signature TODD_COXETER

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **TODD_COXETER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/group/todd\_coxeter\_sig.sml](../../../../../lib/math/group/todd_coxeter_sig.sml) |

## Synopsis

```sml
signature TODD_COXETER
structure ToddCoxeter :> TODD_COXETER where type fp_group = FpGroup.t and type word = FreeGroup.word and type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ToddCoxeter`](../str/ToddCoxeter.md) | Havas/ACE-style Todd-Coxeter coset enumeration (Magma V2.30 Chapter `H80`) with HLT, Felsch, and Hybrid strategies, coincidence processing, Sims table standardization, Schreier transversals, right-action permutation conversion, and Sims' Low-Index Subgroups backtrack search. | [lib/math/group/todd\_coxeter.sml](../../../../../lib/math/group/todd_coxeter.sml) |

Havas/ACE-style Todd-Coxeter coset enumeration (`H80`) and Sims' Low-Index
Subgroups backtrack enumeration.

Supports HLT, Felsch, and Hybrid strategies, coincidence processing, Sims
table standardization, and Schreier transversals. Every semi-decidable
search enforces `#maxCosets bdg` and returns [`MathError.decision`](../../algebra/sig/MATH_ERROR.md#type-decision) cleanly.

**Equivalents** Magma V2.30 [`ToddCoxeter`](../str/ToddCoxeter.md), `CosetTable`, `CosetAction`,
`CosetTableToRepresentation`, `Index`, `LowIndexSubgroups`,
`LowIndexNormalSubgroups`; GAP 4.12.1 `CosetTable`, `LowIndexSubgroupsFpGroup`,
`ACE`.

## Contents

[Types](#types) &middot;
[Coset enumeration and table inspection](#coset-enumeration-and-table-inspection) &middot;
[Sims Low-Index Subgroups](#sims-low-index-subgroups)

## Interface

<pre>
signature TODD_COXETER =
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
  type <a href="#type-fp_group">fp_group</a>
  eqtype <a href="#type-word">word</a>
  type <a href="#type-perm_group">perm_group</a>
  datatype <a href="#type-strategy">strategy</a> =
      <a href="#con-hlt">Hlt</a>
    | <a href="#con-felsch">Felsch</a>
    | <a href="#con-hybrid">Hybrid</a>
  type <a href="#type-coset_table">coset_table</a> = {
    <a href="#fld-coset_table.numcosets">numCosets</a> : int,
    <a href="#fld-coset_table.numgens">numGens</a> : int,
    <a href="#fld-coset_table.image">image</a> : int vector vector,
    <a href="#fld-coset_table.invimage">invImage</a> : int vector vector
  }
  type <a href="#type-partial_state">partial_state</a> = {
    <a href="#fld-partial_state.definedcosets">definedCosets</a> : int,
    <a href="#fld-partial_state.activecosets">activeCosets</a> : int,
    <a href="#fld-partial_state.maxcosetsreached">maxCosetsReached</a> : int
  }
  type <a href="#type-enum_opts">enum_opts</a> = {
    <a href="#fld-enum_opts.strategy">strategy</a> : strategy,
    <a href="#fld-enum_opts.standardize">standardize</a> : bool
  }
  type <a href="#type-low_index_opts">low_index_opts</a> = {
    <a href="#fld-low_index_opts.minindex">minIndex</a> : int,
    <a href="#fld-low_index_opts.maxindex">maxIndex</a> : int,
    <a href="#fld-low_index_opts.normalonly">normalOnly</a> : bool
  }
  type <a href="#type-low_index_entry">low_index_entry</a> = {
    <a href="#fld-low_index_entry.index">index</a> : int,
    <a href="#fld-low_index_entry.subgroupgens">subgroupGens</a> : word list,
    <a href="#fld-low_index_entry.cosettable">cosetTable</a> : coset_table,
    <a href="#fld-low_index_entry.isnormal">isNormal</a> : bool
  }
  val <a href="#val-enumerate">enumerate</a> : budget -&gt; enum_opts -&gt; fp_group * word list -&gt; (coset_table, partial_state) MathError.decision
  val <a href="#val-index">index</a> : budget -&gt; fp_group * word list -&gt; (int, partial_state) MathError.decision
  val <a href="#val-cosetaction">cosetAction</a> : coset_table -&gt; {<a href="#fld-cosetaction.permgroup">permGroup</a> : perm_group, <a href="#fld-cosetaction.genimages">genImages</a> : Perm.t vector}
  val <a href="#val-cosetrepresentatives">cosetRepresentatives</a> : coset_table -&gt; word vector
  val <a href="#val-traceword">traceWord</a> : coset_table * int * word -&gt; int option
  val <a href="#val-isstandard">isStandard</a> : coset_table -&gt; bool
  val <a href="#val-standardize">standardize</a> : coset_table -&gt; coset_table
  val <a href="#val-lowindexsubgroups">lowIndexSubgroups</a> : budget -&gt; low_index_opts -&gt; fp_group -&gt; (low_index_entry list, int) MathError.decision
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

### <a name="type-fp_group"></a>`fp_group`

```sml
type fp_group
```

Finitely presented group handle ([`FP_GROUP.t`](../sig/FP_GROUP.md#type-t), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
eqtype word
```

Freely reduced word ([`FREE_GROUP.word`](../sig/FREE_GROUP.md#type-word), refined via `where type`).

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-strategy"></a>`strategy`

```sml
datatype strategy =
    Hlt
  | Felsch
  | Hybrid
```

Coset definition and relator scanning strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hlt"></a>`Hlt` |  | Haselgrove-Leech-Trotter relator-based definition strategy. |
| <a name="con-felsch"></a>`Felsch` |  | Felsch table-based definition with immediate consequence deduction. |
| <a name="con-hybrid"></a>`Hybrid` |  | Alternating HLT scanning with Felsch deduction queue. |

### <a name="type-coset_table"></a>`coset_table`

```sml
type coset_table = {
  numCosets : int,
  numGens : int,
  image : int vector vector,
  invImage : int vector vector
}
```

Complete closed coset table (`0`\-based cosets; coset `0` is the subgroup `H`; `~1` is undefined).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coset_table.numcosets"></a>`numCosets` | `int` |  |
| <a name="fld-coset_table.numgens"></a>`numGens` | `int` |  |
| <a name="fld-coset_table.image"></a>`image` | `int vector vector` | `image[c][g]` \= image of coset `c` under generator `g` (`0`\-based). |
| <a name="fld-coset_table.invimage"></a>`invImage` | `int vector vector` | `invImage[c][g]` \= image of coset `c` under `g^-1`. |

### <a name="type-partial_state"></a>`partial_state`

```sml
type partial_state = {
  definedCosets : int,
  activeCosets : int,
  maxCosetsReached : int
}
```

Diagnostic partial progress returned inside [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) on budget exhaustion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partial_state.definedcosets"></a>`definedCosets` | `int` |  |
| <a name="fld-partial_state.activecosets"></a>`activeCosets` | `int` |  |
| <a name="fld-partial_state.maxcosetsreached"></a>`maxCosetsReached` | `int` |  |

### <a name="type-enum_opts"></a>`enum_opts`

```sml
type enum_opts = {
  strategy : strategy,
  standardize : bool
}
```

Options controlling Todd-Coxeter enumeration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enum_opts.strategy"></a>`strategy` | `strategy` |  |
| <a name="fld-enum_opts.standardize"></a>`standardize` | `bool` |  |

### <a name="type-low_index_opts"></a>`low_index_opts`

```sml
type low_index_opts = {
  minIndex : int,
  maxIndex : int,
  normalOnly : bool
}
```

Options controlling Sims' Low-Index Subgroups backtrack search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-low_index_opts.minindex"></a>`minIndex` | `int` |  |
| <a name="fld-low_index_opts.maxindex"></a>`maxIndex` | `int` |  |
| <a name="fld-low_index_opts.normalonly"></a>`normalOnly` | `bool` |  |

### <a name="type-low_index_entry"></a>`low_index_entry`

```sml
type low_index_entry = {
  index : int,
  subgroupGens : word list,
  cosetTable : coset_table,
  isNormal : bool
}
```

Subgroup discovered by [`lowIndexSubgroups`](#val-lowindexsubgroups) up to conjugacy in `G`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-low_index_entry.index"></a>`index` | `int` |  |
| <a name="fld-low_index_entry.subgroupgens"></a>`subgroupGens` | `word list` |  |
| <a name="fld-low_index_entry.cosettable"></a>`cosetTable` | `coset_table` |  |
| <a name="fld-low_index_entry.isnormal"></a>`isNormal` | `bool` |  |

## Coset enumeration and table inspection

### <a name="val-enumerate"></a>`enumerate`

```sml
val enumerate : budget -> enum_opts -> fp_group * word list -> (coset_table, partial_state) MathError.decision
```

`enumerate bdg opts (g, subGens)` enumerates cosets of `<subGens>` in `g` under `opts` and `bdg`.

Returns `Decided table` upon closure or `Undetermined {reason, partial}` if `#maxCosets bdg` is hit.

**Equivalents** Magma V2.30 [`ToddCoxeter`](../str/ToddCoxeter.md), `CosetTable`.

### <a name="val-index"></a>`index`

```sml
val index : budget -> fp_group * word list -> (int, partial_state) MathError.decision
```

`index bdg (g, subGens)` returns `Decided [g : <subGens>]` or `Undetermined` on budget exhaustion.

**Equivalents** Magma V2.30 `Index` on `GrpFP`.

### <a name="val-cosetaction"></a>`cosetAction`

```sml
val cosetAction : coset_table -> {permGroup : perm_group, genImages : Perm.t vector}
```

`cosetAction table` converts complete `table` into its right-action permutation group and generator images.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `table` is incomplete.

**Equivalents** Magma V2.30 `CosetAction`, `CosetTableToRepresentation`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cosetaction.permgroup"></a>`permGroup` | `perm_group` |  |
| <a name="fld-cosetaction.genimages"></a>`genImages` | `Perm.t vector` |  |

### <a name="val-cosetrepresentatives"></a>`cosetRepresentatives`

```sml
val cosetRepresentatives : coset_table -> word vector
```

`cosetRepresentatives table` extracts a Schreier transversal of coset words from complete `table`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `table` is incomplete.

### <a name="val-traceword"></a>`traceWord`

```sml
val traceWord : coset_table * int * word -> int option
```

`traceWord (table, startCoset, w)` traces word `w` from `startCoset`, returning `SOME endCoset` or `NONE`.

### <a name="val-isstandard"></a>`isStandard`

```sml
val isStandard : coset_table -> bool
```

`isStandard table` returns `true` iff `table` is in canonical Sims BFS-standard coset order.

### <a name="val-standardize"></a>`standardize`

```sml
val standardize : coset_table -> coset_table
```

`standardize table` permutes cosets of `table` into canonical Sims standard order (fixing coset `0`).

**Equivalents** Magma V2.30 `Standardize`.

## Sims Low-Index Subgroups

### <a name="val-lowindexsubgroups"></a>`lowIndexSubgroups`

```sml
val lowIndexSubgroups : budget -> low_index_opts -> fp_group -> (low_index_entry list, int) MathError.decision
```

`lowIndexSubgroups bdg opts g` enumerates conjugacy classes of subgroups of `g` with index in `[minIndex, maxIndex]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `minIndex < 1` or `maxIndex < minIndex`.

**Equivalents** Magma V2.30 `LowIndexSubgroups`, `LowIndexNormalSubgroups`.

---

<sub>Generated by runedoc from lib/math/group/todd\_coxeter\_sig.sml; do not edit.</sub>
