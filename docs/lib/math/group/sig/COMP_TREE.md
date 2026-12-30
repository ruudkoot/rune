# signature COMP_TREE

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **COMP_TREE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/math/group/comp\_tree\_sig.sml](../../../../../lib/math/group/comp_tree_sig.sml) |

## Synopsis

```sml
signature COMP_TREE
structure CompTree :> COMP_TREE where type slp = SlpGroup.slp and type perm_group = PermGroup.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CompTree`](../str/CompTree.md) | Aschbacher C1-C8 reductions, constructive classical recognition, and immutable Composition Trees (`H67`) over finite fields. | [lib/math/group/comp\_tree.sml](../../../../../lib/math/group/comp_tree.sml) |

Aschbacher C1-C8 reductions, constructive classical recognition, and
immutable Composition Trees (`H67`) over finite fields.

All randomized geometric probes thread explicit [`Random.gen`](../../../random/sig/RANDOM.md#type-gen) and honour
[`MathError.rand_mode`](../../algebra/sig/MATH_ERROR.md#type-rand_mode), defaulting to verified [`MathError.LasVegas`](../../algebra/sig/MATH_ERROR.md#con-lasvegas) (`Proven`).

**Equivalents** Magma V2.30 `H67` (`Matrix Groups over Finite Fields`),
`CompositionTree`, `CompositionTreeVerify`, `CompositionTreeOrder`,
`CompositionTreeElementToWord`, `RecogniseSL`, `RecogniseClassical`;
GAP 4.12.1 `recog` (`RecogniseGroup`).

## Contents

[Types](#types) &middot;
[Tree construction, verification, and queries](#tree-construction-verification-and-queries) &middot;
[Individual Aschbacher C1-C8 geometric recognizers](#individual-aschbacher-c1-c8-geometric-recognizers)

## Interface

<pre>
signature COMP_TREE =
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
  type <a href="#type-slp">slp</a>
  type <a href="#type-perm_group">perm_group</a>
  datatype <a href="#type-aschbacher_class">aschbacher_class</a> =
      <a href="#con-c1reducible">C1Reducible</a>
    | <a href="#con-c2imprimitive">C2Imprimitive</a>
    | <a href="#con-c3semilinear">C3Semilinear</a>
    | <a href="#con-c4tensorproduct">C4TensorProduct</a>
    | <a href="#con-c5subfield">C5Subfield</a>
    | <a href="#con-c6extraspecialnorm">C6ExtraspecialNorm</a>
    | <a href="#con-c7tensorinduced">C7TensorInduced</a>
    | <a href="#con-c8classical">C8Classical</a>
    | <a href="#con-c9almostsimple">C9AlmostSimple</a>
    | <a href="#con-smallleaf">SmallLeaf</a>
    | <a href="#con-trivialleaf">TrivialLeaf</a>
  datatype <a href="#type-classical_kind">classical_kind</a> =
      <a href="#con-classicsl">ClassicSL</a>
    | <a href="#con-classicsp">ClassicSp</a>
    | <a href="#con-classicsu">ClassicSU</a>
    | <a href="#con-classicomegaplus">ClassicOmegaPlus</a>
    | <a href="#con-classicomegaminus">ClassicOmegaMinus</a>
    | <a href="#con-classicomegazero">ClassicOmegaZero</a>
  type 'a <a href="#type-recognition">recognition</a> = {
    <a href="#fld-recognition.kind">kind</a> : classical_kind,
    <a href="#fld-recognition.degree">degree</a> : int,
    <a href="#fld-recognition.fieldorder">fieldOrder</a> : IntInf.int,
    <a href="#fld-recognition.order">order</a> : IntInf.int,
    <a href="#fld-recognition.stdgens">stdGens</a> : 'a MatCtx.mat list,
    <a href="#fld-recognition.toslp">toSlp</a> : 'a MatCtx.mat -&gt; slp option
  }
  type <a href="#type-leaf_summary">leaf_summary</a> = {
    <a href="#fld-leaf_summary.name">name</a> : string,
    <a href="#fld-leaf_summary.order">order</a> : IntInf.int,
    <a href="#fld-leaf_summary.classkind">classKind</a> : aschbacher_class
  }
  type 'a <a href="#type-node">node</a>
  val <a href="#val-build">build</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; int * 'a MatCtx.mat list * Random.gen
      -&gt; 'a node MathError.verified * Random.gen
  val <a href="#val-verify">verify</a> : budget -&gt; 'a RingCtx.finite_field_ctx -&gt; 'a node -&gt; bool
  val <a href="#val-order">order</a> : 'a node -&gt; IntInf.int
  val <a href="#val-depth">depth</a> : 'a node -&gt; int
  val <a href="#val-reductionclass">reductionClass</a> : 'a node -&gt; aschbacher_class
  val <a href="#val-leaffactors">leafFactors</a> : 'a node -&gt; leaf_summary list
  val <a href="#val-member">member</a> : 'a node * 'a MatCtx.mat -&gt; bool
  val <a href="#val-elementtoslp">elementToSlp</a> : 'a node * 'a MatCtx.mat -&gt; slp option
  val <a href="#val-randomelement">randomElement</a> : 'a node * Random.gen -&gt; 'a MatCtx.mat * Random.gen
  val <a href="#val-findc1reduction">findC1Reduction</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; 'a MatCtx.mat option * Random.gen
  val <a href="#val-findc2blocks">findC2Blocks</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; 'a MatCtx.mat list option * Random.gen
  val <a href="#val-findc3semilinear">findC3Semilinear</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; {<a href="#fld-findc3semilinear.extdegree">extDegree</a> : int, <a href="#fld-findc3semilinear.fieldgen">fieldGen</a> : 'a MatCtx.mat} option * Random.gen
  val <a href="#val-findc4tensor">findC4Tensor</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; {<a href="#fld-findc4tensor.dima">dimA</a> : int, <a href="#fld-findc4tensor.dimb">dimB</a> : int, <a href="#fld-findc4tensor.basis">basis</a> : 'a MatCtx.mat} option * Random.gen
  val <a href="#val-findc5subfield">findC5Subfield</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; {<a href="#fld-findc5subfield.subdegree">subDegree</a> : int, <a href="#fld-findc5subfield.conjmat">conjMat</a> : 'a MatCtx.mat} option * Random.gen
  val <a href="#val-findc8form">findC8Form</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; {<a href="#fld-findc8form.kind">kind</a> : classical_kind, <a href="#fld-findc8form.form">form</a> : 'a MatCtx.mat} option * Random.gen
  val <a href="#val-recognisesl">recogniseSL</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; 'a recognition option * Random.gen
  val <a href="#val-recogniseclassical">recogniseClassical</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * int * 'a MatCtx.mat list
      -&gt; 'a recognition option * Random.gen
  val <a href="#val-recognisesmalldegree">recogniseSmallDegree</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; int * 'a MatCtx.mat list
      -&gt; {<a href="#fld-recognisesmalldegree.permgroup">permGroup</a> : perm_group, <a href="#fld-recognisesmalldegree.iso">iso</a> : ('a MatCtx.mat, Perm.t) MathMap.iso} option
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

### <a name="type-aschbacher_class"></a>`aschbacher_class`

```sml
datatype aschbacher_class =
    C1Reducible
  | C2Imprimitive
  | C3Semilinear
  | C4TensorProduct
  | C5Subfield
  | C6ExtraspecialNorm
  | C7TensorInduced
  | C8Classical
  | C9AlmostSimple
  | SmallLeaf
  | TrivialLeaf
```

Aschbacher geometric reduction class or leaf category of a composition tree node.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-c1reducible"></a>`C1Reducible` |  | Reducible action: block-triangular projection onto submodule/quotient. |
| <a name="con-c2imprimitive"></a>`C2Imprimitive` |  | Imprimitive decomposition: permutation action on subspace blocks. |
| <a name="con-c3semilinear"></a>`C3Semilinear` |  | Semilinear action over an extension field `F_{q^e}`. |
| <a name="con-c4tensorproduct"></a>`C4TensorProduct` |  | Tensor product decomposition `A (x) B`. |
| <a name="con-c5subfield"></a>`C5Subfield` |  | Conjugate modulo scalars to matrices over a proper subfield. |
| <a name="con-c6extraspecialnorm"></a>`C6ExtraspecialNorm` |  | Normalizer of an extraspecial or symplectic-type `r`\-group. |
| <a name="con-c7tensorinduced"></a>`C7TensorInduced` |  | Tensor-induced permutation action on tensor factors. |
| <a name="con-c8classical"></a>`C8Classical` |  | Classical group preserving a non-degenerate sesquilinear/quadratic form. |
| <a name="con-c9almostsimple"></a>`C9AlmostSimple` |  | Almost simple non-classical leaf recognized constructively. |
| <a name="con-smallleaf"></a>`SmallLeaf` |  | Small matrix group handled via faithful permutation / BSGS leaf. |
| <a name="con-trivialleaf"></a>`TrivialLeaf` |  | Trivial matrix group leaf. |

### <a name="type-classical_kind"></a>`classical_kind`

```sml
datatype classical_kind =
    ClassicSL
  | ClassicSp
  | ClassicSU
  | ClassicOmegaPlus
  | ClassicOmegaMinus
  | ClassicOmegaZero
```

Classical family recognized constructively at a [`C8Classical`](#con-c8classical) leaf.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classicsl"></a>`ClassicSL` |  | Special linear group `SL(d, q)`. |
| <a name="con-classicsp"></a>`ClassicSp` |  | Symplectic group `Sp(d, q)`. |
| <a name="con-classicsu"></a>`ClassicSU` |  | Special unitary group `SU(d, q)`. |
| <a name="con-classicomegaplus"></a>`ClassicOmegaPlus` |  | Orthogonal group `Omega^+(d, q)`. |
| <a name="con-classicomegaminus"></a>`ClassicOmegaMinus` |  | Orthogonal group `Omega^-(d, q)`. |
| <a name="con-classicomegazero"></a>`ClassicOmegaZero` |  | Odd-dimensional orthogonal group `Omega(d, q)`. |

### <a name="type-recognition"></a>`recognition`

```sml
type 'a recognition = {
  kind : classical_kind,
  degree : int,
  fieldOrder : IntInf.int,
  order : IntInf.int,
  stdGens : 'a MatCtx.mat list,
  toSlp : 'a MatCtx.mat -> slp option
}
```

Constructive recognition certificate for a classical matrix group leaf.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recognition.kind"></a>`kind` | `classical_kind` |  |
| <a name="fld-recognition.degree"></a>`degree` | `int` |  |
| <a name="fld-recognition.fieldorder"></a>`fieldOrder` | `IntInf.int` |  |
| <a name="fld-recognition.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-recognition.stdgens"></a>`stdGens` | `'a MatCtx.mat list` |  |
| <a name="fld-recognition.toslp"></a>`toSlp` | `'a MatCtx.mat -> slp option` |  |

### <a name="type-leaf_summary"></a>`leaf_summary`

```sml
type leaf_summary = {
  name : string,
  order : IntInf.int,
  classKind : aschbacher_class
}
```

Summary record describing one leaf factor of a composition tree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-leaf_summary.name"></a>`name` | `string` |  |
| <a name="fld-leaf_summary.order"></a>`order` | `IntInf.int` |  |
| <a name="fld-leaf_summary.classkind"></a>`classKind` | `aschbacher_class` |  |

### <a name="type-node"></a>`node`

```sml
type 'a node
```

Immutable composition tree node storing reduction maps, image/kernel subtrees, and constructive membership.

## Tree construction, verification, and queries

### <a name="val-build"></a>`build`

```sml
val build :
    budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
    -> int * 'a MatCtx.mat list * Random.gen
    -> 'a node MathError.verified * Random.gen
```

`build bdg ctx mode (deg, gens, rng)` constructs a composition tree for `<gens> <= GL(deg, ctx)`.

Defaults to [`MathError.LasVegas`](../../algebra/sig/MATH_ERROR.md#con-lasvegas) verification ([`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven)); under [`MathError.MonteCarlo`](../../algebra/sig/MATH_ERROR.md#con-montecarlo)
returns [`MathError.Probable`](../../algebra/sig/MATH_ERROR.md#con-probable) without presentation verification.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` on invalid matrices or depth overflow.

**Equivalents** Magma V2.30 `CompositionTree`.

### <a name="val-verify"></a>`verify`

```sml
val verify : budget -> 'a RingCtx.finite_field_ctx -> 'a node -> bool
```

`verify bdg ctx tree` verifies the presentation implied by `tree` to certify `order tree`.

**Equivalents** Magma V2.30 `CompositionTreeVerify`.

### <a name="val-order"></a>`order`

```sml
val order : 'a node -> IntInf.int
```

`order tree` returns the product of leaf orders recorded in `tree`.

**Equivalents** Magma V2.30 `CompositionTreeOrder`.

### <a name="val-depth"></a>`depth`

```sml
val depth : 'a node -> int
```

`depth tree` returns the nesting depth of `tree`.

### <a name="val-reductionclass"></a>`reductionClass`

```sml
val reductionClass : 'a node -> aschbacher_class
```

`reductionClass tree` returns the top-level Aschbacher class of `tree`.

### <a name="val-leaffactors"></a>`leafFactors`

```sml
val leafFactors : 'a node -> leaf_summary list
```

`leafFactors tree` returns the ordered list of leaf factor summaries of `tree`.

### <a name="val-member"></a>`member`

```sml
val member : 'a node * 'a MatCtx.mat -> bool
```

`member (tree, m)` decides whether `m` lies in the group represented by `tree`.

### <a name="val-elementtoslp"></a>`elementToSlp`

```sml
val elementToSlp : 'a node * 'a MatCtx.mat -> slp option
```

`elementToSlp (tree, m)` expresses `m` as an SLP in the original generators, or `NONE` if `m` is outside the group.

**Equivalents** Magma V2.30 `CompositionTreeElementToWord`.

### <a name="val-randomelement"></a>`randomElement`

```sml
val randomElement : 'a node * Random.gen -> 'a MatCtx.mat * Random.gen
```

`randomElement (tree, rng)` samples a random element of the group via `tree`.

## Individual Aschbacher C1-C8 geometric recognizers

### <a name="val-findc1reduction"></a>`findC1Reduction`

```sml
val findC1Reduction :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> 'a MatCtx.mat option * Random.gen
```

`findC1Reduction bdg ctx (rng, deg, gens)` finds a basis-change matrix exposing a proper invariant subspace, or `NONE`.

### <a name="val-findc2blocks"></a>`findC2Blocks`

```sml
val findC2Blocks :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> 'a MatCtx.mat list option * Random.gen
```

`findC2Blocks bdg ctx (rng, deg, gens)` searches for a system of imprimitivity subspace blocks, or `NONE`.

### <a name="val-findc3semilinear"></a>`findC3Semilinear`

```sml
val findC3Semilinear :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> {extDegree : int, fieldGen : 'a MatCtx.mat} option * Random.gen
```

`findC3Semilinear bdg ctx (rng, deg, gens)` tests whether irreducible `<gens>` acts semilinearly over an extension field.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findc3semilinear.extdegree"></a>`extDegree` | `int` |  |
| <a name="fld-findc3semilinear.fieldgen"></a>`fieldGen` | `'a MatCtx.mat` |  |

### <a name="val-findc4tensor"></a>`findC4Tensor`

```sml
val findC4Tensor :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> {dimA : int, dimB : int, basis : 'a MatCtx.mat} option * Random.gen
```

`findC4Tensor bdg ctx (rng, deg, gens)` searches for a tensor product factorization `A (x) B`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findc4tensor.dima"></a>`dimA` | `int` |  |
| <a name="fld-findc4tensor.dimb"></a>`dimB` | `int` |  |
| <a name="fld-findc4tensor.basis"></a>`basis` | `'a MatCtx.mat` |  |

### <a name="val-findc5subfield"></a>`findC5Subfield`

```sml
val findC5Subfield :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> {subDegree : int, conjMat : 'a MatCtx.mat} option * Random.gen
```

`findC5Subfield bdg ctx (rng, deg, gens)` tests whether `<gens>` is conjugate mod scalars into a proper subfield.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findc5subfield.subdegree"></a>`subDegree` | `int` |  |
| <a name="fld-findc5subfield.conjmat"></a>`conjMat` | `'a MatCtx.mat` |  |

### <a name="val-findc8form"></a>`findC8Form`

```sml
val findC8Form :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> {kind : classical_kind, form : 'a MatCtx.mat} option * Random.gen
```

`findC8Form bdg ctx (rng, deg, gens)` detects a preserved classical form (symplectic, unitary, or orthogonal).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findc8form.kind"></a>`kind` | `classical_kind` |  |
| <a name="fld-findc8form.form"></a>`form` | `'a MatCtx.mat` |  |

### <a name="val-recognisesl"></a>`recogniseSL`

```sml
val recogniseSL :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> 'a recognition option * Random.gen
```

`recogniseSL bdg ctx (rng, deg, gens)` constructively recognizes `SL(deg, q)` and builds its SLP solver.

**Equivalents** Magma V2.30 `RecogniseSL`, `RecogniseSL2`.

### <a name="val-recogniseclassical"></a>`recogniseClassical`

```sml
val recogniseClassical :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * int * 'a MatCtx.mat list
    -> 'a recognition option * Random.gen
```

`recogniseClassical bdg ctx (rng, deg, gens)` constructively recognizes classical groups `SL`, `Sp`, `SU`, and `Omega`.

**Equivalents** Magma V2.30 `RecogniseClassical`.

### <a name="val-recognisesmalldegree"></a>`recogniseSmallDegree`

```sml
val recogniseSmallDegree :
    budget -> 'a RingCtx.finite_field_ctx
    -> int * 'a MatCtx.mat list
    -> {permGroup : perm_group, iso : ('a MatCtx.mat, Perm.t) MathMap.iso} option
```

`recogniseSmallDegree bdg ctx (deg, gens)` constructs a faithful permutation BSGS when the group or vector orbit is small.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recognisesmalldegree.permgroup"></a>`permGroup` | `perm_group` |  |
| <a name="fld-recognisesmalldegree.iso"></a>`iso` | `('a MatCtx.mat, Perm.t) MathMap.iso` |  |

---

<sub>Generated by runedoc from lib/math/group/comp\_tree\_sig.sml; do not edit.</sub>
