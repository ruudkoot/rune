# signature SPIN_BASIS

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; **SPIN_BASIS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/math/group/spin\_basis\_sig.sml](../../../../../lib/math/group/spin_basis_sig.sml) |

## Synopsis

```sml
signature SPIN_BASIS
structure SpinBasis :> SPIN_BASIS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SpinBasis`](../str/SpinBasis.md) | Finite-field row-module spin, Holt-Rees Norton irreducibility splitting, composition series, module isomorphism, endomorphism algebras, and classical invariant form detection over `RingCtx.field_ctx` and `RingCtx.finite_field_ctx`. | [lib/math/group/spin\_basis.sml](../../../../../lib/math/group/spin_basis.sml) |

Minimal finite-field row-module spin and Norton irreducibility core over
[`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx), [`RingCtx.finite_field_ctx`](../../algebra/sig/RING_CTX.md#type-finite_field_ctx), and [`MatCtx.mat`](../../linalg/sig/MAT_CTX.md#type-mat).

Provides cyclic submodule spinning, quotient/submodule restrictions,
Holt-Rees Norton irreducibility splitting, absolute irreducibility,
composition series, module isomorphism, and invariant bilinear/quadratic/
hermitian form detection for [`MAT_GROUP_FF`](../sig/MAT_GROUP_FF.md) and [`COMP_TREE`](../sig/COMP_TREE.md), designed for
direct reuse by `lib/math/rep` without any dependency cycle.

**Equivalents** Magma V2.30 `Spin`, `Meataxe`, `IsIrreducible`,
`IsAbsolutelyIrreducible`, `CompositionFactors`, `IsIsomorphic`,
`ClassicalForms`.

## Contents

[Types](#types) &middot;
[Subspace spinning and basis change (any exact field)](#subspace-spinning-and-basis-change-any-exact-field) &middot;
[Holt-Rees MeatAxe irreducibility, composition series, isomorphism, and forms](#holt-rees-meataxe-irreducibility-composition-series-isomorphism-and-forms)

## Interface

<pre>
signature SPIN_BASIS =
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
  type 'a <a href="#type-subspace">subspace</a> = {
    <a href="#fld-subspace.basis">basis</a> : 'a MatCtx.mat,
    <a href="#fld-subspace.pivots">pivots</a> : int vector,
    <a href="#fld-subspace.dim">dim</a> : int,
    <a href="#fld-subspace.ambientdim">ambientDim</a> : int
  }
  type 'a <a href="#type-module_action">module_action</a> = {
    <a href="#fld-module_action.dim">dim</a> : int,
    <a href="#fld-module_action.gens">gens</a> : 'a MatCtx.mat list
  }
  datatype 'a <a href="#type-split_result">split_result</a> =
      <a href="#con-irreducible">Irreducible</a>
    | <a href="#con-propersubmodule">ProperSubmodule</a> of 'a subspace
  datatype <a href="#type-form_kind">form_kind</a> =
      <a href="#con-symplecticform">SymplecticForm</a>
    | <a href="#con-unitaryform">UnitaryForm</a>
    | <a href="#con-orthogonalplus">OrthogonalPlus</a>
    | <a href="#con-orthogonalminus">OrthogonalMinus</a>
    | <a href="#con-orthogonalzero">OrthogonalZero</a>
  type 'a <a href="#type-comp_factor">comp_factor</a> = {
    <a href="#fld-comp_factor.action">action</a> : 'a module_action,
    <a href="#fld-comp_factor.mult">mult</a> : int
  }
  val <a href="#val-spinvector">spinVector</a> : 'a RingCtx.field_ctx -&gt; 'a module_action * 'a vector -&gt; 'a subspace
  val <a href="#val-spinsubspace">spinSubspace</a> : 'a RingCtx.field_ctx -&gt; 'a module_action * 'a MatCtx.mat -&gt; 'a subspace
  val <a href="#val-transposeaction">transposeAction</a> : 'a module_action -&gt; 'a module_action
  val <a href="#val-dualaction">dualAction</a> : 'a RingCtx.field_ctx -&gt; 'a module_action -&gt; 'a module_action
  val <a href="#val-restricttosubspace">restrictToSubspace</a> : 'a RingCtx.field_ctx -&gt; 'a module_action * 'a subspace -&gt; 'a module_action
  val <a href="#val-quotientbysubspace">quotientBySubspace</a> : 'a RingCtx.field_ctx -&gt; 'a module_action * 'a subspace -&gt; 'a module_action
  val <a href="#val-changebasis">changeBasis</a> : 'a RingCtx.field_ctx -&gt; 'a module_action * 'a MatCtx.mat -&gt; 'a module_action
  val <a href="#val-nortontest">nortonTest</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * 'a module_action
      -&gt; 'a split_result MathError.verified * Random.gen
  val <a href="#val-isirreducible">isIrreducible</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * 'a module_action
      -&gt; bool MathError.verified * Random.gen
  val <a href="#val-isabsolutelyirreducible">isAbsolutelyIrreducible</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * 'a module_action
      -&gt; {<a href="#fld-isabsolutelyirreducible.isabsirred">isAbsIrred</a> : bool, <a href="#fld-isabsolutelyirreducible.fielddeg">fieldDeg</a> : int, <a href="#fld-isabsolutelyirreducible.endogenopt">endoGenOpt</a> : 'a MatCtx.mat option} * Random.gen
  val <a href="#val-compositionseries">compositionSeries</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * 'a module_action
      -&gt; {<a href="#fld-compositionseries.basis">basis</a> : 'a MatCtx.mat, <a href="#fld-compositionseries.factors">factors</a> : 'a module_action list} * Random.gen
  val <a href="#val-compositionfactors">compositionFactors</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * 'a module_action
      -&gt; 'a comp_factor list * Random.gen
  val <a href="#val-areisomorphic">areIsomorphic</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * 'a module_action * 'a module_action
      -&gt; 'a MatCtx.mat option * Random.gen
  val <a href="#val-endoalgebrabasis">endoAlgebraBasis</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * 'a module_action
      -&gt; 'a MatCtx.mat list * Random.gen
  val <a href="#val-invariantform">invariantForm</a> :
      budget -&gt; 'a RingCtx.finite_field_ctx
      -&gt; Random.gen * 'a module_action
      -&gt; {<a href="#fld-invariantform.kind">kind</a> : form_kind, <a href="#fld-invariantform.form">form</a> : 'a MatCtx.mat} option * Random.gen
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

### <a name="type-subspace"></a>`subspace`

```sml
type 'a subspace = {
  basis : 'a MatCtx.mat,
  pivots : int vector,
  dim : int,
  ambientDim : int
}
```

Row-echelonized invariant subspace of `K^ambientDim` (`0`\-based pivot columns).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subspace.basis"></a>`basis` | `'a MatCtx.mat` |  |
| <a name="fld-subspace.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-subspace.dim"></a>`dim` | `int` |  |
| <a name="fld-subspace.ambientdim"></a>`ambientDim` | `int` |  |

### <a name="type-module_action"></a>`module_action`

```sml
type 'a module_action = {
  dim : int,
  gens : 'a MatCtx.mat list
}
```

Right row-module action `v |-> v * g_i` of matrix generators `gens` on `K^dim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-module_action.dim"></a>`dim` | `int` |  |
| <a name="fld-module_action.gens"></a>`gens` | `'a MatCtx.mat list` |  |

### <a name="type-split_result"></a>`split_result`

```sml
datatype 'a split_result =
    Irreducible
  | ProperSubmodule of 'a subspace
```

Outcome of Holt-Rees Norton irreducibility test on a finite-field row module.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-irreducible"></a>`Irreducible` |  | Proved irreducible via Norton's irreducibility test. |
| <a name="con-propersubmodule"></a>`ProperSubmodule` | `'a subspace` | Explicit proper nonzero invariant subspace found. |

### <a name="type-form_kind"></a>`form_kind`

```sml
datatype form_kind =
    SymplecticForm
  | UnitaryForm
  | OrthogonalPlus
  | OrthogonalMinus
  | OrthogonalZero
```

Invariant sesquilinear or quadratic form preserved by an irreducible matrix group action.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-symplecticform"></a>`SymplecticForm` |  | Non-degenerate alternating bilinear form `g * J * g^T = J`. |
| <a name="con-unitaryform"></a>`UnitaryForm` |  | Non-degenerate Hermitian form `g * H * (g^sigma)^T = H`. |
| <a name="con-orthogonalplus"></a>`OrthogonalPlus` |  | Non-degenerate symmetric/quadratic form of Witt index `d/2`. |
| <a name="con-orthogonalminus"></a>`OrthogonalMinus` |  | Non-degenerate symmetric/quadratic form of Witt index `d/2 - 1`. |
| <a name="con-orthogonalzero"></a>`OrthogonalZero` |  | Non-degenerate odd-dimensional symmetric/quadratic form. |

### <a name="type-comp_factor"></a>`comp_factor`

```sml
type 'a comp_factor = {
  action : 'a module_action,
  mult : int
}
```

Irreducible composition factor paired with its multiplicity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-comp_factor.action"></a>`action` | `'a module_action` |  |
| <a name="fld-comp_factor.mult"></a>`mult` | `int` |  |

## Subspace spinning and basis change (any exact field)

### <a name="val-spinvector"></a>`spinVector`

```sml
val spinVector : 'a RingCtx.field_ctx -> 'a module_action * 'a vector -> 'a subspace
```

`spinVector ctx (act, v)` returns the smallest `act`\-invariant row subspace containing `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length v <> #dim act`.

### <a name="val-spinsubspace"></a>`spinSubspace`

```sml
val spinSubspace : 'a RingCtx.field_ctx -> 'a module_action * 'a MatCtx.mat -> 'a subspace
```

`spinSubspace ctx (act, rows)` returns the smallest `act`\-invariant row subspace containing `rows`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if row widths differ from `#dim act`.

### <a name="val-transposeaction"></a>`transposeAction`

```sml
val transposeAction : 'a module_action -> 'a module_action
```

`transposeAction act` replaces each generator `g` by its transpose `g^T`.

### <a name="val-dualaction"></a>`dualAction`

```sml
val dualAction : 'a RingCtx.field_ctx -> 'a module_action -> 'a module_action
```

`dualAction ctx act` computes the contragredient group action `(g^-1)^T` for invertible generators.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if any generator is singular.

### <a name="val-restricttosubspace"></a>`restrictToSubspace`

```sml
val restrictToSubspace : 'a RingCtx.field_ctx -> 'a module_action * 'a subspace -> 'a module_action
```

`restrictToSubspace ctx (act, sub)` computes the induced action of `act` on invariant `sub`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not invariant under `act`.

### <a name="val-quotientbysubspace"></a>`quotientBySubspace`

```sml
val quotientBySubspace : 'a RingCtx.field_ctx -> 'a module_action * 'a subspace -> 'a module_action
```

`quotientBySubspace ctx (act, sub)` computes the induced action on `K^dim / sub`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not invariant under `act`.

### <a name="val-changebasis"></a>`changeBasis`

```sml
val changeBasis : 'a RingCtx.field_ctx -> 'a module_action * 'a MatCtx.mat -> 'a module_action
```

`changeBasis ctx (act, basis)` conjugates every generator `g` to `basis * g * basis^-1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `basis` is not invertible.

## Holt-Rees MeatAxe irreducibility, composition series, isomorphism, and forms

### <a name="val-nortontest"></a>`nortonTest`

```sml
val nortonTest :
    budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * 'a module_action
    -> 'a split_result MathError.verified * Random.gen
```

`nortonTest bdg ctx mode (rng, act)` runs the Holt-Rees Norton irreducibility split over `ctx`.

Under [`MathError.LasVegas`](../../algebra/sig/MATH_ERROR.md#con-lasvegas), returns [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven) whenever a proper submodule or Norton
proof is certified; under [`MathError.MonteCarlo`](../../algebra/sig/MATH_ERROR.md#con-montecarlo), may return [`MathError.Probable`](../../algebra/sig/MATH_ERROR.md#con-probable).

**Equivalents** Magma V2.30 `Meataxe`.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible :
    budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * 'a module_action
    -> bool MathError.verified * Random.gen
```

`isIrreducible bdg ctx mode (rng, act)` decides whether `act` is irreducible over `ctx`.

**Equivalents** Magma V2.30 `IsIrreducible`.

### <a name="val-isabsolutelyirreducible"></a>`isAbsolutelyIrreducible`

```sml
val isAbsolutelyIrreducible :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * 'a module_action
    -> {isAbsIrred : bool, fieldDeg : int, endoGenOpt : 'a MatCtx.mat option} * Random.gen
```

`isAbsolutelyIrreducible bdg ctx (rng, act)` checks absolute irreducibility and finds the splitting degree.

Returns `{isAbsIrred, fieldDeg, endoGenOpt}` where `endoGenOpt` generates the centralizing field
when `fieldDeg > 1`.

**Equivalents** Magma V2.30 `IsAbsolutelyIrreducible`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isabsolutelyirreducible.isabsirred"></a>`isAbsIrred` | `bool` |  |
| <a name="fld-isabsolutelyirreducible.fielddeg"></a>`fieldDeg` | `int` |  |
| <a name="fld-isabsolutelyirreducible.endogenopt"></a>`endoGenOpt` | `'a MatCtx.mat option` |  |

### <a name="val-compositionseries"></a>`compositionSeries`

```sml
val compositionSeries :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * 'a module_action
    -> {basis : 'a MatCtx.mat, factors : 'a module_action list} * Random.gen
```

`compositionSeries bdg ctx (rng, act)` computes a change-of-basis matrix and irreducible composition factors.

**Equivalents** Magma V2.30 `CompositionSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositionseries.basis"></a>`basis` | `'a MatCtx.mat` |  |
| <a name="fld-compositionseries.factors"></a>`factors` | `'a module_action list` |  |

### <a name="val-compositionfactors"></a>`compositionFactors`

```sml
val compositionFactors :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * 'a module_action
    -> 'a comp_factor list * Random.gen
```

`compositionFactors bdg ctx (rng, act)` collects irreducible composition factors up to isomorphism with multiplicities.

**Equivalents** Magma V2.30 `CompositionFactors`.

### <a name="val-areisomorphic"></a>`areIsomorphic`

```sml
val areIsomorphic :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * 'a module_action * 'a module_action
    -> 'a MatCtx.mat option * Random.gen
```

`areIsomorphic bdg ctx (rng, act1, act2)` finds invertible `P` with `P * g_i = h_i * P`, or `NONE`.

**Equivalents** Magma V2.30 `IsIsomorphic` on modules.

### <a name="val-endoalgebrabasis"></a>`endoAlgebraBasis`

```sml
val endoAlgebraBasis :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * 'a module_action
    -> 'a MatCtx.mat list * Random.gen
```

`endoAlgebraBasis bdg ctx (rng, act)` computes a `K`\-basis of `End_{K[G]}(act)`.

**Equivalents** Magma V2.30 `EndomorphismAlgebra`.

### <a name="val-invariantform"></a>`invariantForm`

```sml
val invariantForm :
    budget -> 'a RingCtx.finite_field_ctx
    -> Random.gen * 'a module_action
    -> {kind : form_kind, form : 'a MatCtx.mat} option * Random.gen
```

`invariantForm bdg ctx (rng, act)` searches for a non-degenerate classical form preserved by irreducible `act`.

Used by Aschbacher `C8` recognition in [`COMP_TREE`](../sig/COMP_TREE.md).

**Equivalents** Magma V2.30 `ClassicalForms`, [`SymplecticForm`](#con-symplecticform), [`UnitaryForm`](#con-unitaryform), `QuadraticForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invariantform.kind"></a>`kind` | `form_kind` |  |
| <a name="fld-invariantform.form"></a>`form` | `'a MatCtx.mat` |  |

---

<sub>Generated by runedoc from lib/math/group/spin\_basis\_sig.sml; do not edit.</sub>
