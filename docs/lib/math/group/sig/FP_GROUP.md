# signature FP_GROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **FP_GROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/math/group/fp\_group\_sig.sml](../../../../../lib/math/group/fp_group_sig.sml) |

## Synopsis

```sml
signature FP_GROUP
structure FpGroup :> FP_GROUP where type free_group = FreeGroup.t and type word = FreeGroup.word and type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FpGroup`](../str/FpGroup.md) | Finitely presented groups (Magma V2.30 Chapters `H79`\-`H80`): presentations `<X \| R>`, abelianization, Tietze simplification with exact word maps, Reidemeister-Schreier subgroup rewriting, direct and free products, quotients, and bounded semi-decidable order, triviality, and regular permutation representation procedures. | [lib/math/group/fp\_group.sml](../../../../../lib/math/group/fp_group.sml) |

Finitely presented groups (`H79`\-`H80`): presentations `<X | R>`, Tietze
simplification, Reidemeister-Schreier rewriting, and abelianization.

Provides abelian invariants, Tietze moves, Reidemeister-Schreier subgroup
presentations, quotients, direct and free products, and bounded
semi-decidable triviality and order procedures.

**Equivalents** Magma V2.30 `H79` (`Introduction to FP-Groups`),
`H80` (`Finitely Presented Groups`), `quo`, `AbelianInvariants`,
`Simplify`, `Rewrite`, `DirectProduct`, `FreeProduct`, `Order`,
`CosetImage`; GAP 4.12.1 [`FpGroup`](../str/FpGroup.md), `SimplifiedFpGroup`,
`PresentationSubgroupRrs`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Abelianization, Tietze transformations, products, and quotients](#abelianization-tietze-transformations-products-and-quotients) &middot;
[Reidemeister-Schreier and semi-decidable decision procedures](#reidemeister-schreier-and-semi-decidable-decision-procedures)

## Interface

<pre>
signature FP_GROUP =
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
  type <a href="#type-free_group">free_group</a>
  eqtype <a href="#type-word">word</a>
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-t">t</a>
  type <a href="#type-tietze_result">tietze_result</a> = {
    <a href="#fld-tietze_result.group">group</a> : t,
    <a href="#fld-tietze_result.forward">forward</a> : word -&gt; word,
    <a href="#fld-tietze_result.backward">backward</a> : word -&gt; word
  }
  val <a href="#val-make">make</a> : free_group * word list -&gt; t
  val <a href="#val-fromrelators">fromRelators</a> : int * int vector list -&gt; t
  val <a href="#val-fromequations">fromEquations</a> : free_group * (word * word) list -&gt; t
  val <a href="#val-freegroup">freeGroup</a> : t -&gt; free_group
  val <a href="#val-numgenerators">numGenerators</a> : t -&gt; int
  val <a href="#val-generators">generators</a> : t -&gt; word list
  val <a href="#val-relators">relators</a> : t -&gt; word list
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-abelianinvariants">abelianInvariants</a> : t -&gt; AbelianGroup.t
  val <a href="#val-simplify">simplify</a> : budget -&gt; t -&gt; tietze_result
  val <a href="#val-addgenerator">addGenerator</a> : t * string * word -&gt; t
  val <a href="#val-addrelators">addRelators</a> : t * word list -&gt; t
  val <a href="#val-quotient">quotient</a> : t * word list -&gt; {<a href="#fld-quotient.quot">quot</a> : t, <a href="#fld-quotient.hom">hom</a> : (word, word) MathMap.hom}
  val <a href="#val-directproduct">directProduct</a> : t * t -&gt; t
  val <a href="#val-freeproduct">freeProduct</a> : t * t -&gt; t
  val <a href="#val-rewritesubgroup">rewriteSubgroup</a> : budget -&gt; t * word list -&gt; (tietze_result, int) MathError.decision
  val <a href="#val-istrivial">isTrivial</a> : budget -&gt; t -&gt; (bool, string) MathError.decision
  val <a href="#val-order">order</a> : budget -&gt; t -&gt; (IntInf.int, int) MathError.decision
  val <a href="#val-topermgroup">toPermGroup</a> : budget -&gt; t -&gt; ({<a href="#fld-topermgroup.group">group</a> : perm_group, <a href="#fld-topermgroup.hom">hom</a> : (word, Perm.t) MathMap.hom}, int) MathError.decision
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

### <a name="type-free_group"></a>`free_group`

```sml
type free_group
```

Free group handle ([`FREE_GROUP.t`](../sig/FREE_GROUP.md#type-t), refined via `where type`).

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

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable finitely presented group `<X | R>`.

### <a name="type-tietze_result"></a>`tietze_result`

```sml
type tietze_result = {
  group : t,
  forward : word -> word,
  backward : word -> word
}
```

Presentation transformed by Tietze or Reidemeister-Schreier maps with word translations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tietze_result.group"></a>`group` | `t` |  |
| <a name="fld-tietze_result.forward"></a>`forward` | `word -> word` |  |
| <a name="fld-tietze_result.backward"></a>`backward` | `word -> word` |  |

## Construction and inspection

### <a name="val-make"></a>`make`

```sml
val make : free_group * word list -> t
```

`make (fg, relators)` constructs the finitely presented group `fg / <<relators>>`.

**Equivalents** Magma V2.30 `quo<F | R>`.

### <a name="val-fromrelators"></a>`fromRelators`

```sml
val fromRelators : int * int vector list -> t
```

`fromRelators (numGens, rawRelators)` builds `<x_1, ..., x_n | rawRelators>` directly from signed `int vector`s.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numGens < 0` or any relator has invalid generator indices.

### <a name="val-fromequations"></a>`fromEquations`

```sml
val fromEquations : free_group * (word * word) list -> t
```

`fromEquations (fg, eqns)` builds `fg / <<u * v^-1 : (u, v) in eqns>>`.

### <a name="val-freegroup"></a>`freeGroup`

```sml
val freeGroup : t -> free_group
```

`freeGroup g` returns the ambient free group `fg` of `g`.

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : t -> int
```

`numGenerators g` returns the number of generators of `g`.

### <a name="val-generators"></a>`generators`

```sml
val generators : t -> word list
```

`generators g` returns the generator words of `g`.

### <a name="val-relators"></a>`relators`

```sml
val relators : t -> word list
```

`relators g` returns the defining relator words of `g`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString g` formats `<X | R>` in readable ASCII notation.

## Abelianization, Tietze transformations, products, and quotients

### <a name="val-abelianinvariants"></a>`abelianInvariants`

```sml
val abelianInvariants : t -> AbelianGroup.t
```

`abelianInvariants g` computes the exact abelianization `g / [g, g]` via [`AbelianGroup.fromRelations`](../../algebra/sig/ABELIAN_GROUP.md#val-fromrelations).

**Equivalents** Magma V2.30 `AbelianQuotientInvariants`.

### <a name="val-simplify"></a>`simplify`

```sml
val simplify : budget -> t -> tietze_result
```

`simplify bdg g` applies Tietze eliminations and substring replacements to shrink `g`.

**Equivalents** Magma V2.30 `Simplify`.

### <a name="val-addgenerator"></a>`addGenerator`

```sml
val addGenerator : t * string * word -> t
```

`addGenerator (g, name, defWord)` adds a redundant generator `name = defWord` via a Tietze move.

**Equivalents** Magma V2.30 `AddGenerator`.

### <a name="val-addrelators"></a>`addRelators`

```sml
val addRelators : t * word list -> t
```

`addRelators (g, extraRels)` appends relators `extraRels` to form a quotient presentation.

**Equivalents** Magma V2.30 `AddRelation`.

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : t * word list -> {quot : t, hom : (word, word) MathMap.hom}
```

`quotient (g, rels)` returns `g / <<rels>>` together with the canonical projection on words.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `t` |  |
| <a name="fld-quotient.hom"></a>`hom` | `(word, word) MathMap.hom` |  |

### <a name="val-directproduct"></a>`directProduct`

```sml
val directProduct : t * t -> t
```

`directProduct (g1, g2)` constructs a presentation of `g1 x g2` with commuting relators.

**Equivalents** Magma V2.30 `DirectProduct` on `GrpFP`.

### <a name="val-freeproduct"></a>`freeProduct`

```sml
val freeProduct : t * t -> t
```

`freeProduct (g1, g2)` constructs the disjoint-generator free product `g1 * g2`.

**Equivalents** Magma V2.30 `FreeProduct`.

## Reidemeister-Schreier and semi-decidable decision procedures

### <a name="val-rewritesubgroup"></a>`rewriteSubgroup`

```sml
val rewriteSubgroup : budget -> t * word list -> (tietze_result, int) MathError.decision
```

`rewriteSubgroup bdg (g, subGens)` computes a presentation of finite-index `<subGens> <= g` via Reidemeister-Schreier.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) cleanly if coset enumeration exceeds `#maxCosets bdg`.

**Equivalents** Magma V2.30 `Rewrite`.

### <a name="val-istrivial"></a>`isTrivial`

```sml
val isTrivial : budget -> t -> (bool, string) MathError.decision
```

`isTrivial bdg g` attempts to decide whether `g` is trivial via abelianization, Tietze, and coset enumeration.

Returns `Decided false` when a nontrivial quotient proves non-triviality, `Decided true` when
triviality is proved, or `Undetermined` on budget exhaustion.

### <a name="val-order"></a>`order`

```sml
val order : budget -> t -> (IntInf.int, int) MathError.decision
```

`order bdg g` attempts to compute `|g|` via bounded Todd-Coxeter coset enumeration over `{1}`.

**Equivalents** Magma V2.30 `Order` on `GrpFP`.

### <a name="val-topermgroup"></a>`toPermGroup`

```sml
val toPermGroup : budget -> t -> ({group : perm_group, hom : (word, Perm.t) MathMap.hom}, int) MathError.decision
```

`toPermGroup bdg g` computes a faithful regular permutation rep of finite `g` via Todd-Coxeter.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) cleanly if coset count exceeds `#maxCosets bdg`.

**Equivalents** Magma V2.30 `CosetImage`, `PermutationGroup` on `GrpFP`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topermgroup.group"></a>`group` | `perm_group` |  |
| <a name="fld-topermgroup.hom"></a>`hom` | `(word, Perm.t) MathMap.hom` |  |

---

<sub>Generated by runedoc from lib/math/group/fp\_group\_sig.sml; do not edit.</sub>
