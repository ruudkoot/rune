# signature MEATAXE

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; **MEATAXE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/math/rep/meataxe\_sig.sml](../../../../../lib/math/rep/meataxe_sig.sml) |

## Synopsis

```sml
signature MEATAXE
structure MeatAxe :> MEATAXE where type 'k mod_t = 'k ModAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeatAxe`](../str/MeatAxe.md) |  | [lib/math/rep/meataxe.sml](../../../../../lib/math/rep/meataxe.sml) |

Holt-Rees MeatAxe over finite fields (`H99`) reusing [`SPIN_BASIS`](../../group/sig/SPIN_BASIS.md) from
`lib/math/group`: irreducibility, absolute irreducibility, constituents,
composition series, Lux-Muller-Ringe submodule lattices, and indecomposable
summands.

Threads [`Random.gen`](../../../random/sig/RANDOM.md#type-gen) and [`MathError.rand_mode`](../../algebra/sig/MATH_ERROR.md#type-rand_mode) explicitly (defaulting to
verified [`MathError.LasVegas`](../../algebra/sig/MATH_ERROR.md#con-lasvegas) \-\> [`MathError.Proven`](../../algebra/sig/MATH_ERROR.md#con-proven)) with zero hidden
mutable state.

**Equivalents** Magma V2.30 `H99` ([`MeatAxe`](../str/MeatAxe.md)), `Meataxe`, `IsIrreducible`,
`IsAbsolutelyIrreducible`, `Constituents`, `CompositionFactors`,
`CompositionSeries`, `MinimalSubmodules`, `MaximalSubmodules`, `Socle`,
`SocleSeries`, `JacobsonRadical`, `RadicalSeries`, `SubmoduleLattice`,
`IndecomposableSummands`, `IsIndecomposable`, `IsIsomorphic`; GAP 4.12.1
[`MeatAxe`](../str/MeatAxe.md).

## Contents

[Types](#types) &middot;
[Irreducibility, absolute irreducibility, and isomorphism](#irreducibility-absolute-irreducibility-and-isomorphism) &middot;
[Composition series, constituents, socle/radical series, lattice, and Krull-Schmidt](#composition-series-constituents-socleradical-series-lattice-and-krull-schmidt)

## Interface

<pre>
signature MEATAXE =
sig
  type <a href="#type-budget">budget</a> = {
    <a href="#fld-budget.math">math</a> : MathBudget.t,
    <a href="#fld-budget.maxalgdim">maxAlgDim</a> : int,
    <a href="#fld-budget.maxgbdegree">maxGbDegree</a> : int,
    <a href="#fld-budget.maxgbpolys">maxGbPolys</a> : int,
    <a href="#fld-budget.maxgboverlaps">maxGbOverlaps</a> : int,
    <a href="#fld-budget.maxresolutiondeg">maxResolutionDeg</a> : int,
    <a href="#fld-budget.maxclifforddim">maxCliffordDim</a> : int,
    <a href="#fld-budget.maxgrouporder">maxGroupOrder</a> : int
  }
  type 'k <a href="#type-mod_t">mod_t</a>
  type 'k <a href="#type-subspace">subspace</a> = {
    <a href="#fld-subspace.basis">basis</a> : 'k MatCtx.mat,
    <a href="#fld-subspace.pivots">pivots</a> : int vector,
    <a href="#fld-subspace.dim">dim</a> : int,
    <a href="#fld-subspace.ambientdim">ambientDim</a> : int
  }
  datatype 'k <a href="#type-split_result">split_result</a> =
      <a href="#con-irreducible">Irreducible</a>
    | <a href="#con-propersubmodule">ProperSubmodule</a> of 'k subspace
  type 'k <a href="#type-comp_factor">comp_factor</a> = {
    <a href="#fld-comp_factor.module">module</a> : 'k mod_t,
    <a href="#fld-comp_factor.mult">mult</a> : int
  }
  type 'k <a href="#type-lattice_node">lattice_node</a> = {
    <a href="#fld-lattice_node.id">id</a> : int,
    <a href="#fld-lattice_node.subspace">subspace</a> : 'k subspace,
    <a href="#fld-lattice_node.dim">dim</a> : int,
    <a href="#fld-lattice_node.parents">parents</a> : int list,
    <a href="#fld-lattice_node.children">children</a> : int list,
    <a href="#fld-lattice_node.isminimal">isMinimal</a> : bool,
    <a href="#fld-lattice_node.ismaximal">isMaximal</a> : bool
  }
  type 'k <a href="#type-summand_decomp">summand_decomp</a> = {
    <a href="#fld-summand_decomp.summands">summands</a> : 'k mod_t list,
    <a href="#fld-summand_decomp.basis">basis</a> : 'k MatCtx.mat,
    <a href="#fld-summand_decomp.idempotents">idempotents</a> : 'k MatCtx.mat list
  }
  type 'k <a href="#type-loewy_series">loewy_series</a> = {
    <a href="#fld-loewy_series.subspaces">subspaces</a> : 'k subspace list,
    <a href="#fld-loewy_series.layers">layers</a> : 'k mod_t list
  }
  val <a href="#val-split">split</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k split_result MathError.verified * Random.gen
  val <a href="#val-isirreducible">isIrreducible</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * 'k mod_t
      -&gt; bool MathError.verified * Random.gen
  val <a href="#val-isabsolutelyirreducible">isAbsolutelyIrreducible</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; {<a href="#fld-isabsolutelyirreducible.isabsirred">isAbsIrred</a> : bool, <a href="#fld-isabsolutelyirreducible.splittingdeg">splittingDeg</a> : int, <a href="#fld-isabsolutelyirreducible.endogenopt">endoGenOpt</a> : 'k MatCtx.mat option} * Random.gen
  val <a href="#val-isisomorphic">isIsomorphic</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t * 'k mod_t
      -&gt; 'k MatCtx.mat option * Random.gen
  val <a href="#val-compositionseries">compositionSeries</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; {<a href="#fld-compositionseries.basis">basis</a> : 'k MatCtx.mat, <a href="#fld-compositionseries.subspaces">subspaces</a> : 'k subspace list, <a href="#fld-compositionseries.factors">factors</a> : 'k mod_t list} * Random.gen
  val <a href="#val-compositionfactors">compositionFactors</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k comp_factor list * Random.gen
  val <a href="#val-constituents">constituents</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k mod_t list * Random.gen
  val <a href="#val-minimalsubmodules">minimalSubmodules</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k subspace list * Random.gen
  val <a href="#val-maximalsubmodules">maximalSubmodules</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k subspace list * Random.gen
  val <a href="#val-socle">socle</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k subspace * Random.gen
  val <a href="#val-socleseries">socleSeries</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k loewy_series * Random.gen
  val <a href="#val-jacobsonradical">jacobsonRadical</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k subspace * Random.gen
  val <a href="#val-radicalseries">radicalSeries</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k loewy_series * Random.gen
  val <a href="#val-submodulelattice">submoduleLattice</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; ('k lattice_node vector, 'k lattice_node vector) MathError.decision * Random.gen
  val <a href="#val-isindecomposable">isIndecomposable</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; bool * Random.gen
  val <a href="#val-indecomposablesummands">indecomposableSummands</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k summand_decomp * Random.gen
  val <a href="#val-issemisimple">isSemisimple</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx
      -&gt; Random.gen * 'k mod_t
      -&gt; bool * Random.gen
end
</pre>

## Types

### <a name="type-budget"></a>`budget`

```sml
type budget = {
  math : MathBudget.t,
  maxAlgDim : int,
  maxGbDegree : int,
  maxGbPolys : int,
  maxGbOverlaps : int,
  maxResolutionDeg : int,
  maxCliffordDim : int,
  maxGroupOrder : int
}
```

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../ncalg/sig/NCALG_BUDGET.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-budget.math"></a>`math` | `MathBudget.t` |  |
| <a name="fld-budget.maxalgdim"></a>`maxAlgDim` | `int` |  |
| <a name="fld-budget.maxgbdegree"></a>`maxGbDegree` | `int` |  |
| <a name="fld-budget.maxgbpolys"></a>`maxGbPolys` | `int` |  |
| <a name="fld-budget.maxgboverlaps"></a>`maxGbOverlaps` | `int` |  |
| <a name="fld-budget.maxresolutiondeg"></a>`maxResolutionDeg` | `int` |  |
| <a name="fld-budget.maxclifforddim"></a>`maxCliffordDim` | `int` |  |
| <a name="fld-budget.maxgrouporder"></a>`maxGroupOrder` | `int` |  |

### <a name="type-mod_t"></a>`mod_t`

```sml
type 'k mod_t
```

Right module handle ([`MOD_ALG.t`](../sig/MOD_ALG.md#type-t), refined via `where type`).

### <a name="type-subspace"></a>`subspace`

```sml
type 'k subspace = {
  basis : 'k MatCtx.mat,
  pivots : int vector,
  dim : int,
  ambientDim : int
}
```

Row-echelonized invariant subspace matching [`SPIN_BASIS.subspace`](../../group/sig/SPIN_BASIS.md#type-subspace).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subspace.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-subspace.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-subspace.dim"></a>`dim` | `int` |  |
| <a name="fld-subspace.ambientdim"></a>`ambientDim` | `int` |  |

### <a name="type-split_result"></a>`split_result`

```sml
datatype 'k split_result =
    Irreducible
  | ProperSubmodule of 'k subspace
```

Outcome of Holt-Rees Norton irreducibility splitting matching [`SPIN_BASIS.split_result`](../../group/sig/SPIN_BASIS.md#type-split_result).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-irreducible"></a>`Irreducible` |  | Proved irreducible via Norton's test. |
| <a name="con-propersubmodule"></a>`ProperSubmodule` | `'k subspace` | Explicit proper nonzero invariant subspace found. |

### <a name="type-comp_factor"></a>`comp_factor`

```sml
type 'k comp_factor = {
  module : 'k mod_t,
  mult : int
}
```

Irreducible composition factor paired with its Jordan-Holder multiplicity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-comp_factor.module"></a>`module` | `'k mod_t` |  |
| <a name="fld-comp_factor.mult"></a>`mult` | `int` |  |

### <a name="type-lattice_node"></a>`lattice_node`

```sml
type 'k lattice_node = {
  id : int,
  subspace : 'k subspace,
  dim : int,
  parents : int list,
  children : int list,
  isMinimal : bool,
  isMaximal : bool
}
```

Node in the Hasse diagram of the submodule lattice of `M` (Lux-Muller-Ringe).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lattice_node.id"></a>`id` | `int` |  |
| <a name="fld-lattice_node.subspace"></a>`subspace` | `'k subspace` |  |
| <a name="fld-lattice_node.dim"></a>`dim` | `int` |  |
| <a name="fld-lattice_node.parents"></a>`parents` | `int list` |  |
| <a name="fld-lattice_node.children"></a>`children` | `int list` |  |
| <a name="fld-lattice_node.isminimal"></a>`isMinimal` | `bool` |  |
| <a name="fld-lattice_node.ismaximal"></a>`isMaximal` | `bool` |  |

### <a name="type-summand_decomp"></a>`summand_decomp`

```sml
type 'k summand_decomp = {
  summands : 'k mod_t list,
  basis : 'k MatCtx.mat,
  idempotents : 'k MatCtx.mat list
}
```

Krull-Schmidt decomposition `M = M_1 (+) ... (+) M_r` into indecomposable summands.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summand_decomp.summands"></a>`summands` | `'k mod_t list` |  |
| <a name="fld-summand_decomp.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-summand_decomp.idempotents"></a>`idempotents` | `'k MatCtx.mat list` |  |

### <a name="type-loewy_series"></a>`loewy_series`

```sml
type 'k loewy_series = {
  subspaces : 'k subspace list,
  layers : 'k mod_t list
}
```

Loewy (socle or radical) filtration with subspaces and semisimple layer quotients.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loewy_series.subspaces"></a>`subspaces` | `'k subspace list` |  |
| <a name="fld-loewy_series.layers"></a>`layers` | `'k mod_t list` |  |

## Irreducibility, absolute irreducibility, and isomorphism

### <a name="val-split"></a>`split`

```sml
val split :
    budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * 'k mod_t
    -> 'k split_result MathError.verified * Random.gen
```

`split bdg ctx mode (rng, m)` runs the Holt-Rees Norton irreducibility split over finite field `ctx`.

**Equivalents** Magma V2.30 `Meataxe`.

### <a name="val-isirreducible"></a>`isIrreducible`

```sml
val isIrreducible :
    budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * 'k mod_t
    -> bool MathError.verified * Random.gen
```

`isIrreducible bdg ctx mode (rng, m)` decides whether `m` is irreducible over `ctx`.

**Equivalents** Magma V2.30 `IsIrreducible`.

### <a name="val-isabsolutelyirreducible"></a>`isAbsolutelyIrreducible`

```sml
val isAbsolutelyIrreducible :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> {isAbsIrred : bool, splittingDeg : int, endoGenOpt : 'k MatCtx.mat option} * Random.gen
```

`isAbsolutelyIrreducible bdg ctx (rng, m)` tests absolute irreducibility and finds the splitting field degree.

**Equivalents** Magma V2.30 `IsAbsolutelyIrreducible`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isabsolutelyirreducible.isabsirred"></a>`isAbsIrred` | `bool` |  |
| <a name="fld-isabsolutelyirreducible.splittingdeg"></a>`splittingDeg` | `int` |  |
| <a name="fld-isabsolutelyirreducible.endogenopt"></a>`endoGenOpt` | `'k MatCtx.mat option` |  |

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t * 'k mod_t
    -> 'k MatCtx.mat option * Random.gen
```

`isIsomorphic bdg ctx (rng, m1, m2)` finds an invertible intertwining matrix `P` with `P * N_i = M_i * P`, or `NONE`.

**Equivalents** Magma V2.30 `IsIsomorphic`.

## Composition series, constituents, socle/radical series, lattice, and Krull-Schmidt

### <a name="val-compositionseries"></a>`compositionSeries`

```sml
val compositionSeries :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> {basis : 'k MatCtx.mat, subspaces : 'k subspace list, factors : 'k mod_t list} * Random.gen
```

`compositionSeries bdg ctx (rng, m)` computes a Jordan-Holder filtration, change of basis, and simple quotients.

**Equivalents** Magma V2.30 `CompositionSeries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compositionseries.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-compositionseries.subspaces"></a>`subspaces` | `'k subspace list` |  |
| <a name="fld-compositionseries.factors"></a>`factors` | `'k mod_t list` |  |

### <a name="val-compositionfactors"></a>`compositionFactors`

```sml
val compositionFactors :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k comp_factor list * Random.gen
```

`compositionFactors bdg ctx (rng, m)` returns distinct irreducible factors with Jordan-Holder multiplicities.

**Equivalents** Magma V2.30 `CompositionFactors`.

### <a name="val-constituents"></a>`constituents`

```sml
val constituents :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k mod_t list * Random.gen
```

`constituents bdg ctx (rng, m)` returns pairwise non-isomorphic irreducible constituents of `m`.

**Equivalents** Magma V2.30 `Constituents`.

### <a name="val-minimalsubmodules"></a>`minimalSubmodules`

```sml
val minimalSubmodules :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k subspace list * Random.gen
```

`minimalSubmodules bdg ctx (rng, m)` enumerates all minimal nonzero submodules of `m` via peakwords.

**Equivalents** Magma V2.30 `MinimalSubmodules`.

### <a name="val-maximalsubmodules"></a>`maximalSubmodules`

```sml
val maximalSubmodules :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k subspace list * Random.gen
```

`maximalSubmodules bdg ctx (rng, m)` enumerates all maximal proper submodules of `m` via dual minimal submodules.

**Equivalents** Magma V2.30 `MaximalSubmodules`.

### <a name="val-socle"></a>`socle`

```sml
val socle :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k subspace * Random.gen
```

`socle bdg ctx (rng, m)` computes the socle `soc(m)` (sum of all minimal submodules of `m`).

**Equivalents** Magma V2.30 `Socle`.

### <a name="val-socleseries"></a>`socleSeries`

```sml
val socleSeries :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k loewy_series * Random.gen
```

`socleSeries bdg ctx (rng, m)` computes the ascending socle series `0 < soc(m) < ... <= m`.

**Equivalents** Magma V2.30 `SocleSeries`.

### <a name="val-jacobsonradical"></a>`jacobsonRadical`

```sml
val jacobsonRadical :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k subspace * Random.gen
```

`jacobsonRadical bdg ctx (rng, m)` computes the radical `rad(m)` (intersection of all maximal submodules of `m`).

**Equivalents** Magma V2.30 `JacobsonRadical`.

### <a name="val-radicalseries"></a>`radicalSeries`

```sml
val radicalSeries :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k loewy_series * Random.gen
```

`radicalSeries bdg ctx (rng, m)` computes the descending radical series `m > rad(m) > ... > 0`.

**Equivalents** Magma V2.30 `RadicalSeries`.

### <a name="val-submodulelattice"></a>`submoduleLattice`

```sml
val submoduleLattice :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> ('k lattice_node vector, 'k lattice_node vector) MathError.decision * Random.gen
```

`submoduleLattice bdg ctx (rng, m)` constructs the full submodule lattice via Lux-Muller-Ringe local submodules.

Returns [`MathError.Undetermined`](../../algebra/sig/MATH_ERROR.md#con-undetermined) with partial lattice nodes if the submodule count exceeds budget.

**Equivalents** Magma V2.30 `SubmoduleLattice`.

### <a name="val-isindecomposable"></a>`isIndecomposable`

```sml
val isIndecomposable :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> bool * Random.gen
```

`isIndecomposable bdg ctx (rng, m)` tests whether `m` admits no nontrivial direct-sum splitting.

**Equivalents** Magma V2.30 `IsIndecomposable`.

### <a name="val-indecomposablesummands"></a>`indecomposableSummands`

```sml
val indecomposableSummands :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> 'k summand_decomp * Random.gen
```

`indecomposableSummands bdg ctx (rng, m)` splits `m` via Fitting decomposition and idempotent lifting in `End_A(m)`.

**Equivalents** Magma V2.30 `IndecomposableSummands`.

### <a name="val-issemisimple"></a>`isSemisimple`

```sml
val isSemisimple :
    budget -> 'k RingCtx.finite_field_ctx
    -> Random.gen * 'k mod_t
    -> bool * Random.gen
```

`isSemisimple bdg ctx (rng, m)` returns `true` iff `m` equals its socle (`rad(m) = 0`).

**Equivalents** Magma V2.30 `IsSemisimple`.

---

<sub>Generated by runedoc from lib/math/rep/meataxe\_sig.sml; do not edit.</sub>
