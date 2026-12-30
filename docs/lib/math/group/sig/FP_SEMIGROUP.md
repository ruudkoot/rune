# signature FP_SEMIGROUP

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **FP_SEMIGROUP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/math/group/fp\_semigroup\_sig.sml](../../../../../lib/math/group/fp_semigroup_sig.sml) |

## Synopsis

```sml
signature FP_SEMIGROUP
structure FpSemigroup :> FP_SEMIGROUP where type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FpSemigroup`](../str/FpSemigroup.md) | Finitely presented semigroups and monoids (Magma V2.30 Chapter `H86`) with semigroup Todd-Coxeter enumeration, faithful 0-based right-action transformation representations `(i)(a * b) = ((i)a)b`, idempotents, regularity, inverse/group predicates, Green's `L`, `R`, `H`, `D`, `J` relations via Tarjan SCCs on left/right Cayley graphs, eggbox matrices, and exact Schutzenberger permutation groups. | [lib/math/group/fp\_semigroup.sml](../../../../../lib/math/group/fp_semigroup.sml) |

Finitely presented semigroups and monoids (`H86`), transformation
representations, and Green's `L`, `R`, `H`, `D`, `J` relations.

Provides semigroup Todd-Coxeter enumeration, finite transformation
semigroups, idempotents, regularity, eggbox matrices, and Schutzenberger
groups using 0-based right-action transformations `(i)(a * b) = ((i)a)b`.

**Equivalents** Magma V2.30 `H86` (`Finitely Presented Semigroups`),
`FreeSemigroup`, `FreeMonoid`, [`ToddCoxeter`](../str/ToddCoxeter.md), `TransformationSemigroup`,
`Idempotents`, `IsRegular`, `LClasses`, `RClasses`, `HClasses`, `DClasses`,
`JClasses`, `SchutzenbergerGroup`; GAP 4.12.1 `semigroups` (`GreensDClasses`).

## Contents

[Types](#types) &middot;
[Presentation construction and inspection](#presentation-construction-and-inspection) &middot;
[Semigroup Todd-Coxeter and finite transformation semigroups](#semigroup-todd-coxeter-and-finite-transformation-semigroups) &middot;
[Green's L, R, H, D, J relations and Schutzenberger groups](#greens-l-r-h-d-j-relations-and-schutzenberger-groups)

## Interface

<pre>
signature FP_SEMIGROUP =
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
  type <a href="#type-perm_group">perm_group</a>
  type <a href="#type-word">word</a> = int vector
  type <a href="#type-t">t</a>
  type <a href="#type-trans_elt">trans_elt</a> = int vector
  type <a href="#type-trans_semigroup">trans_semigroup</a>
  type <a href="#type-green_class">green_class</a> = {
    <a href="#fld-green_class.rep">rep</a> : trans_elt,
    <a href="#fld-green_class.elements">elements</a> : trans_elt list,
    <a href="#fld-green_class.isregular">isRegular</a> : bool
  }
  type <a href="#type-green_d_class">green_d_class</a> = {
    <a href="#fld-green_d_class.rep">rep</a> : trans_elt,
    <a href="#fld-green_d_class.lclasses">lClasses</a> : green_class list,
    <a href="#fld-green_d_class.rclasses">rClasses</a> : green_class list,
    <a href="#fld-green_d_class.hclasssize">hClassSize</a> : int,
    <a href="#fld-green_d_class.isregular">isRegular</a> : bool,
    <a href="#fld-green_d_class.schutzenberger">schutzenberger</a> : perm_group
  }
  type <a href="#type-green_structure">green_structure</a> = {
    <a href="#fld-green_structure.lclasses">lClasses</a> : green_class list,
    <a href="#fld-green_structure.rclasses">rClasses</a> : green_class list,
    <a href="#fld-green_structure.hclasses">hClasses</a> : green_class list,
    <a href="#fld-green_structure.dclasses">dClasses</a> : green_d_class list,
    <a href="#fld-green_structure.jclasses">jClasses</a> : green_class list
  }
  val <a href="#val-makesemigroup">makeSemigroup</a> : int * (word * word) list -&gt; t
  val <a href="#val-makemonoid">makeMonoid</a> : int * (word * word) list -&gt; t
  val <a href="#val-ismonoid">isMonoid</a> : t -&gt; bool
  val <a href="#val-numgenerators">numGenerators</a> : t -&gt; int
  val <a href="#val-relations">relations</a> : t -&gt; (word * word) list
  val <a href="#val-totransformationsemigroup">toTransformationSemigroup</a> : budget -&gt; t -&gt; (trans_semigroup, int) MathError.decision
  val <a href="#val-fromtransformations">fromTransformations</a> : budget -&gt; int * trans_elt list -&gt; (trans_semigroup, int) MathError.decision
  val <a href="#val-transdegree">transDegree</a> : trans_semigroup -&gt; int
  val <a href="#val-transorder">transOrder</a> : trans_semigroup -&gt; int
  val <a href="#val-transelements">transElements</a> : trans_semigroup -&gt; trans_elt list
  val <a href="#val-transmul">transMul</a> : trans_elt * trans_elt -&gt; trans_elt
  val <a href="#val-transmember">transMember</a> : trans_semigroup * trans_elt -&gt; bool
  val <a href="#val-idempotents">idempotents</a> : trans_semigroup -&gt; trans_elt list
  val <a href="#val-isregular">isRegular</a> : trans_semigroup -&gt; bool
  val <a href="#val-isinverse">isInverse</a> : trans_semigroup -&gt; bool
  val <a href="#val-isgroup">isGroup</a> : trans_semigroup -&gt; bool
  val <a href="#val-greenrelations">greenRelations</a> : budget -&gt; trans_semigroup -&gt; green_structure
  val <a href="#val-lclass">lClass</a> : trans_semigroup * trans_elt -&gt; green_class
  val <a href="#val-rclass">rClass</a> : trans_semigroup * trans_elt -&gt; green_class
  val <a href="#val-hclass">hClass</a> : trans_semigroup * trans_elt -&gt; green_class
  val <a href="#val-dclass">dClass</a> : budget -&gt; trans_semigroup * trans_elt -&gt; green_d_class
  val <a href="#val-schutzenbergergroup">schutzenbergerGroup</a> : budget -&gt; trans_semigroup * trans_elt -&gt; perm_group
  val <a href="#val-eggboxmatrix">eggboxMatrix</a> : green_d_class -&gt; bool vector vector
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

### <a name="type-perm_group"></a>`perm_group`

```sml
type perm_group
```

Permutation group handle ([`PERM_GROUP.t`](../sig/PERM_GROUP.md#type-t), refined via `where type`).

### <a name="type-word"></a>`word`

```sml
type word = int vector
```

Word in 1-based positive semigroup/monoid generators `1..numGens`.

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable finitely presented semigroup or monoid `<X | u_i = v_i>`.

### <a name="type-trans_elt"></a>`trans_elt`

```sml
type trans_elt = int vector
```

Full transformation on `{0, ..., m - 1}` stored as its 0-based image vector.

### <a name="type-trans_semigroup"></a>`trans_semigroup`

```sml
type trans_semigroup
```

Enumerated finite transformation semigroup carrying degree, generators, and closed element set.

### <a name="type-green_class"></a>`green_class`

```sml
type green_class = {
  rep : trans_elt,
  elements : trans_elt list,
  isRegular : bool
}
```

Single Green equivalence class (`L`, `R`, `H`, or `J` class).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-green_class.rep"></a>`rep` | `trans_elt` |  |
| <a name="fld-green_class.elements"></a>`elements` | `trans_elt list` |  |
| <a name="fld-green_class.isregular"></a>`isRegular` | `bool` |  |

### <a name="type-green_d_class"></a>`green_d_class`

```sml
type green_d_class = {
  rep : trans_elt,
  lClasses : green_class list,
  rClasses : green_class list,
  hClassSize : int,
  isRegular : bool,
  schutzenberger : perm_group
}
```

Green `D`\-class eggbox decomposition paired with its Schutzenberger permutation group.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-green_d_class.rep"></a>`rep` | `trans_elt` |  |
| <a name="fld-green_d_class.lclasses"></a>`lClasses` | `green_class list` |  |
| <a name="fld-green_d_class.rclasses"></a>`rClasses` | `green_class list` |  |
| <a name="fld-green_d_class.hclasssize"></a>`hClassSize` | `int` |  |
| <a name="fld-green_d_class.isregular"></a>`isRegular` | `bool` |  |
| <a name="fld-green_d_class.schutzenberger"></a>`schutzenberger` | `perm_group` |  |

### <a name="type-green_structure"></a>`green_structure`

```sml
type green_structure = {
  lClasses : green_class list,
  rClasses : green_class list,
  hClasses : green_class list,
  dClasses : green_d_class list,
  jClasses : green_class list
}
```

Complete Green relation partition of a finite transformation semigroup.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-green_structure.lclasses"></a>`lClasses` | `green_class list` |  |
| <a name="fld-green_structure.rclasses"></a>`rClasses` | `green_class list` |  |
| <a name="fld-green_structure.hclasses"></a>`hClasses` | `green_class list` |  |
| <a name="fld-green_structure.dclasses"></a>`dClasses` | `green_d_class list` |  |
| <a name="fld-green_structure.jclasses"></a>`jClasses` | `green_class list` |  |

## Presentation construction and inspection

### <a name="val-makesemigroup"></a>`makeSemigroup`

```sml
val makeSemigroup : int * (word * word) list -> t
```

`makeSemigroup (numGens, rels)` builds a finitely presented semigroup `<x_1, ..., x_n | rels>`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numGens < 1`, any word is empty, or any symbol is out of range.

### <a name="val-makemonoid"></a>`makeMonoid`

```sml
val makeMonoid : int * (word * word) list -> t
```

`makeMonoid (numGens, rels)` builds a finitely presented monoid `<x_1, ..., x_n | rels>` (empty word allowed).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `numGens < 0` or any symbol is out of range.

### <a name="val-ismonoid"></a>`isMonoid`

```sml
val isMonoid : t -> bool
```

`isMonoid s` returns `true` iff `s` includes an explicit empty-word identity.

### <a name="val-numgenerators"></a>`numGenerators`

```sml
val numGenerators : t -> int
```

`numGenerators s` returns the number of generators of `s`.

### <a name="val-relations"></a>`relations`

```sml
val relations : t -> (word * word) list
```

`relations s` returns the defining `(lhs, rhs)` word pairs of `s`.

## Semigroup Todd-Coxeter and finite transformation semigroups

### <a name="val-totransformationsemigroup"></a>`toTransformationSemigroup`

```sml
val toTransformationSemigroup : budget -> t -> (trans_semigroup, int) MathError.decision
```

`toTransformationSemigroup bdg s` runs semigroup Todd-Coxeter to build a faithful transformation rep.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) cleanly if state count exceeds `#maxCosets bdg`.

**Equivalents** Magma V2.30 [`ToddCoxeter`](../str/ToddCoxeter.md) on `SgpFP`.

### <a name="val-fromtransformations"></a>`fromTransformations`

```sml
val fromTransformations : budget -> int * trans_elt list -> (trans_semigroup, int) MathError.decision
```

`fromTransformations bdg (deg, gens)` computes the transformation semigroup `<gens>` on `{0, ..., deg - 1}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if any image entry lies outside `0..deg-1`.

**Equivalents** Magma V2.30 `TransformationSemigroup`.

### <a name="val-transdegree"></a>`transDegree`

```sml
val transDegree : trans_semigroup -> int
```

`transDegree s` returns the transformation degree `m`.

### <a name="val-transorder"></a>`transOrder`

```sml
val transOrder : trans_semigroup -> int
```

`transOrder s` returns the exact number of elements `|s|`.

### <a name="val-transelements"></a>`transElements`

```sml
val transElements : trans_semigroup -> trans_elt list
```

`transElements s` returns all enumerated transformations of `s`.

### <a name="val-transmul"></a>`transMul`

```sml
val transMul : trans_elt * trans_elt -> trans_elt
```

`transMul (a, b)` computes the right-action composite `(i)(a * b) = ((i)a)b`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if degrees differ.

### <a name="val-transmember"></a>`transMember`

```sml
val transMember : trans_semigroup * trans_elt -> bool
```

`transMember (s, x)` returns `true` iff `x` belongs to `s`.

### <a name="val-idempotents"></a>`idempotents`

```sml
val idempotents : trans_semigroup -> trans_elt list
```

`idempotents s` returns all idempotents `e in s` satisfying `e * e = e`.

**Equivalents** Magma V2.30 `Idempotents`.

### <a name="val-isregular"></a>`isRegular`

```sml
val isRegular : trans_semigroup -> bool
```

`isRegular s` returns `true` iff every element `x in s` has `y in s` with `x * y * x = x`.

**Equivalents** Magma V2.30 `IsRegular`.

### <a name="val-isinverse"></a>`isInverse`

```sml
val isInverse : trans_semigroup -> bool
```

`isInverse s` returns `true` iff `s` is regular and its idempotents commute pairwise.

### <a name="val-isgroup"></a>`isGroup`

```sml
val isGroup : trans_semigroup -> bool
```

`isGroup s` returns `true` iff `s` is a finite group (single `H`\-class and regular).

## Green's L, R, H, D, J relations and Schutzenberger groups

### <a name="val-greenrelations"></a>`greenRelations`

```sml
val greenRelations : budget -> trans_semigroup -> green_structure
```

`greenRelations bdg s` computes all Green classes and Schutzenberger groups of `s`.

**Equivalents** Magma V2.30 `LClasses`, `RClasses`, `HClasses`, `DClasses`, `JClasses`.

### <a name="val-lclass"></a>`lClass`

```sml
val lClass : trans_semigroup * trans_elt -> green_class
```

`lClass (s, x)` computes the Green `L`\-class of `x` in `s`.

### <a name="val-rclass"></a>`rClass`

```sml
val rClass : trans_semigroup * trans_elt -> green_class
```

`rClass (s, x)` computes the Green `R`\-class of `x` in `s`.

### <a name="val-hclass"></a>`hClass`

```sml
val hClass : trans_semigroup * trans_elt -> green_class
```

`hClass (s, x)` computes the Green `H`\-class `L(x) cap R(x)` of `x` in `s`.

### <a name="val-dclass"></a>`dClass`

```sml
val dClass : budget -> trans_semigroup * trans_elt -> green_d_class
```

`dClass bdg (s, x)` computes the Green `D`\-class of `x` together with its Schutzenberger group.

### <a name="val-schutzenbergergroup"></a>`schutzenbergerGroup`

```sml
val schutzenbergerGroup : budget -> trans_semigroup * trans_elt -> perm_group
```

`schutzenbergerGroup bdg (s, x)` computes the Schutzenberger permutation group of `H(x)`.

**Equivalents** Magma V2.30 `SchutzenbergerGroup`.

### <a name="val-eggboxmatrix"></a>`eggboxMatrix`

```sml
val eggboxMatrix : green_d_class -> bool vector vector
```

`eggboxMatrix d` returns the `|rClasses| x |lClasses|` boolean matrix marking regular `H`\-classes containing an idempotent.

---

<sub>Generated by runedoc from lib/math/group/fp\_semigroup\_sig.sml; do not edit.</sub>
