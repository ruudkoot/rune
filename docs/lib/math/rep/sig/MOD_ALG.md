# signature MOD_ALG

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; **MOD_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 42 of 42 entries documented |
| Tests | not listed |
| Source | [lib/math/rep/mod\_alg\_sig.sml](../../../../../lib/math/rep/mod_alg_sig.sml) |

## Synopsis

```sml
signature MOD_ALG
structure ModAlg :> MOD_ALG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ModAlg`](../str/ModAlg.md) |  | [lib/math/rep/mod\_alg.sml](../../../../../lib/math/rep/mod_alg.sml) |

Right row-action modules over finite-dimensional algebras and group algebras
(`H99`), represented by action matrices `[M_1, ..., M_r]` (`v |-> v * M_i`).

Supports cyclic and subspace spinning, submodules, quotients, basis change,
direct sums, duals, tensor, exterior, and symmetric powers, induction and
restriction, `Hom` spaces (`AHom`/`GHom`) via [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md), and
endomorphism algebras.

**Equivalents** Magma V2.30 `H99` (`Modules over an Algebra and Group Representations`), `RModule`, `GModule`, [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus), `quo`, `DirectSum`, `Dual`,
`TensorProduct`, `ExteriorPower`, `SymmetricPower`, `Induction`,
`Restriction`, `AHom`, `GHom`, `EndomorphismAlgebra`.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Submodules, spinning, quotients, and basis change](#submodules-spinning-quotients-and-basis-change) &middot;
[Functorial constructions: direct sum, dual, tensor, exterior, symmetric, induction, Hom, End](#functorial-constructions-direct-sum-dual-tensor-exterior-symmetric-induction-hom-end)

## Interface

<pre>
signature MOD_ALG =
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
  type 'k <a href="#type-t">t</a>
  type 'k <a href="#type-subspace">subspace</a> = {
    <a href="#fld-subspace.basis">basis</a> : 'k MatCtx.mat,
    <a href="#fld-subspace.pivots">pivots</a> : int vector,
    <a href="#fld-subspace.dim">dim</a> : int,
    <a href="#fld-subspace.ambientdim">ambientDim</a> : int
  }
  type 'k <a href="#type-module_action">module_action</a> = {
    <a href="#fld-module_action.dim">dim</a> : int,
    <a href="#fld-module_action.gens">gens</a> : 'k MatCtx.mat list
  }
  type 'k <a href="#type-mod_hom">mod_hom</a> = {
    <a href="#fld-mod_hom.domain">domain</a> : 'k t,
    <a href="#fld-mod_hom.codomain">codomain</a> : 'k t,
    <a href="#fld-mod_hom.matrix">matrix</a> : 'k MatCtx.mat
  }
  type 'k <a href="#type-hom_space">hom_space</a> = {
    <a href="#fld-hom_space.domain">domain</a> : 'k t,
    <a href="#fld-hom_space.codomain">codomain</a> : 'k t,
    <a href="#fld-hom_space.dim">dim</a> : int,
    <a href="#fld-hom_space.basis">basis</a> : 'k MatCtx.mat list,
    <a href="#fld-hom_space.tohom">toHom</a> : 'k vector -&gt; 'k mod_hom
  }
  type 'k <a href="#type-endo_ring">endo_ring</a> = {
    <a href="#fld-endo_ring.module">module</a> : 'k t,
    <a href="#fld-endo_ring.dim">dim</a> : int,
    <a href="#fld-endo_ring.basis">basis</a> : 'k MatCtx.mat list,
    <a href="#fld-endo_ring.multables">mulTables</a> : 'k MatCtx.mat vector
  }
  val <a href="#val-fromactionmatrices">fromActionMatrices</a> : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -&gt; 'k t
  val <a href="#val-fromgroupactionmatrices">fromGroupActionMatrices</a> : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -&gt; 'k t
  val <a href="#val-trivialmodule">trivialModule</a> : 'k RingCtx.field_ctx * int -&gt; 'k t
  val <a href="#val-regularmodule">regularModule</a> : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -&gt; 'k t
  val <a href="#val-permutationmodule">permutationModule</a> : 'k RingCtx.field_ctx * int * Perm.t list -&gt; 'k t
  val <a href="#val-fromspinaction">fromSpinAction</a> : 'k RingCtx.field_ctx * 'k module_action -&gt; 'k t
  val <a href="#val-tospinaction">toSpinAction</a> : 'k t -&gt; 'k module_action
  val <a href="#val-field">field</a> : 'k t -&gt; 'k RingCtx.field_ctx
  val <a href="#val-dim">dim</a> : 'k t -&gt; int
  val <a href="#val-numgens">numGens</a> : 'k t -&gt; int
  val <a href="#val-actionmatrices">actionMatrices</a> : 'k t -&gt; 'k MatCtx.mat list
  val <a href="#val-isgroupmodule">isGroupModule</a> : 'k t -&gt; bool
  val <a href="#val-actrow">actRow</a> : 'k t * 'k vector * int -&gt; 'k vector
  val <a href="#val-issubmodule">isSubmodule</a> : 'k t * 'k MatCtx.mat -&gt; bool
  val <a href="#val-spinvector">spinVector</a> : 'k t * 'k vector -&gt; 'k subspace
  val <a href="#val-spinsubspace">spinSubspace</a> : 'k t * 'k MatCtx.mat -&gt; 'k subspace
  val <a href="#val-submodule">submodule</a> : 'k t * 'k subspace -&gt; {<a href="#fld-submodule.submod">subMod</a> : 'k t, <a href="#fld-submodule.inclusion">inclusion</a> : 'k mod_hom}
  val <a href="#val-quotient">quotient</a> : 'k t * 'k subspace -&gt; {<a href="#fld-quotient.quot">quot</a> : 'k t, <a href="#fld-quotient.projection">projection</a> : 'k mod_hom}
  val <a href="#val-subspacesum">subspaceSum</a> : 'k t * 'k subspace * 'k subspace -&gt; 'k subspace
  val <a href="#val-subspacemeet">subspaceMeet</a> : 'k t * 'k subspace * 'k subspace -&gt; 'k subspace
  val <a href="#val-changebasis">changeBasis</a> : 'k t * 'k MatCtx.mat -&gt; 'k t
  val <a href="#val-directsum">directSum</a> : 'k t list -&gt; {
    <a href="#fld-directsum.module">module</a> : 'k t,
    <a href="#fld-directsum.embeddings">embeddings</a> : 'k mod_hom list,
    <a href="#fld-directsum.projections">projections</a> : 'k mod_hom list
  }
  val <a href="#val-dual">dual</a> : 'k t -&gt; 'k t
  val <a href="#val-transposemodule">transposeModule</a> : 'k t -&gt; 'k t
  val <a href="#val-tensorproduct">tensorProduct</a> : 'k t * 'k t -&gt; 'k t
  val <a href="#val-exteriorpower">exteriorPower</a> : budget -&gt; 'k t * int -&gt; 'k t
  val <a href="#val-symmetricpower">symmetricPower</a> : budget -&gt; 'k t * int -&gt; 'k t
  val <a href="#val-restrictbywords">restrictByWords</a> : 'k t * int list list -&gt; 'k t
  val <a href="#val-induce">induce</a> :
      budget -&gt; 'g RingCtx.group_ctx
      -&gt; {
        <a href="#fld-induce.submod">subMod</a> : 'k t,
        <a href="#fld-induce.evalsub">evalSub</a> : 'g -&gt; 'k MatCtx.mat,
        <a href="#fld-induce.insub">inSub</a> : 'g -&gt; bool,
        <a href="#fld-induce.groupgens">groupGens</a> : 'g list,
        <a href="#fld-induce.cosetreps">cosetReps</a> : 'g vector
      }
      -&gt; 'k t
  val <a href="#val-ismodulehom">isModuleHom</a> : 'k t * 'k t * 'k MatCtx.mat -&gt; bool
  val <a href="#val-composehom">composeHom</a> : 'k mod_hom * 'k mod_hom -&gt; 'k mod_hom
  val <a href="#val-kernelofhom">kernelOfHom</a> : 'k mod_hom -&gt; 'k subspace
  val <a href="#val-imageofhom">imageOfHom</a> : 'k mod_hom -&gt; 'k subspace
  val <a href="#val-homspace">homSpace</a> : budget -&gt; 'k t * 'k t -&gt; 'k hom_space
  val <a href="#val-endomorphismring">endomorphismRing</a> : budget -&gt; 'k t -&gt; 'k endo_ring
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

### <a name="type-t"></a>`t`

```sml
type 'k t
```

Right row-action module over an algebra or group algebra on `K^dim`.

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

### <a name="type-module_action"></a>`module_action`

```sml
type 'k module_action = {
  dim : int,
  gens : 'k MatCtx.mat list
}
```

Raw right row-module action record matching [`SPIN_BASIS.module_action`](../../group/sig/SPIN_BASIS.md#type-module_action).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-module_action.dim"></a>`dim` | `int` |  |
| <a name="fld-module_action.gens"></a>`gens` | `'k MatCtx.mat list` |  |

### <a name="type-mod_hom"></a>`mod_hom`

```sml
type 'k mod_hom = {
  domain : 'k t,
  codomain : 'k t,
  matrix : 'k MatCtx.mat
}
```

Module homomorphism `f : domain -> codomain` (`M_i * matrix = matrix * N_i`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mod_hom.domain"></a>`domain` | `'k t` |  |
| <a name="fld-mod_hom.codomain"></a>`codomain` | `'k t` |  |
| <a name="fld-mod_hom.matrix"></a>`matrix` | `'k MatCtx.mat` |  |

### <a name="type-hom_space"></a>`hom_space`

```sml
type 'k hom_space = {
  domain : 'k t,
  codomain : 'k t,
  dim : int,
  basis : 'k MatCtx.mat list,
  toHom : 'k vector -> 'k mod_hom
}
```

Vector space `Hom_A(domain, codomain)` with basis of intertwining matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hom_space.domain"></a>`domain` | `'k t` |  |
| <a name="fld-hom_space.codomain"></a>`codomain` | `'k t` |  |
| <a name="fld-hom_space.dim"></a>`dim` | `int` |  |
| <a name="fld-hom_space.basis"></a>`basis` | `'k MatCtx.mat list` |  |
| <a name="fld-hom_space.tohom"></a>`toHom` | `'k vector -> 'k mod_hom` |  |

### <a name="type-endo_ring"></a>`endo_ring`

```sml
type 'k endo_ring = {
  module : 'k t,
  dim : int,
  basis : 'k MatCtx.mat list,
  mulTables : 'k MatCtx.mat vector
}
```

Endomorphism algebra `End_A(M)` with matrix basis and multiplication tables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-endo_ring.module"></a>`module` | `'k t` |  |
| <a name="fld-endo_ring.dim"></a>`dim` | `int` |  |
| <a name="fld-endo_ring.basis"></a>`basis` | `'k MatCtx.mat list` |  |
| <a name="fld-endo_ring.multables"></a>`mulTables` | `'k MatCtx.mat vector` |  |

## Construction and inspection

### <a name="val-fromactionmatrices"></a>`fromActionMatrices`

```sml
val fromActionMatrices : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k t
```

`fromActionMatrices (ctx, dim, mats)` builds a right `A`\-module of dimension `dim` with generator matrices `mats`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `dim < 0` or any matrix is not `dim x dim`.

**Equivalents** Magma V2.30 `RModule`.

### <a name="val-fromgroupactionmatrices"></a>`fromGroupActionMatrices`

```sml
val fromGroupActionMatrices : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k t
```

`fromGroupActionMatrices (ctx, dim, mats)` builds a right `K[G]`\-module validating that every generator matrix is invertible.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular` if any matrix is singular or wrong size.

**Equivalents** Magma V2.30 `GModule`.

### <a name="val-trivialmodule"></a>`trivialModule`

```sml
val trivialModule : 'k RingCtx.field_ctx * int -> 'k t
```

`trivialModule (ctx, numGens)` builds the 1-dimensional trivial `K[G]`\-module on `numGens` generators.

### <a name="val-regularmodule"></a>`regularModule`

```sml
val regularModule : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k t
```

`regularModule (ctx, rightMulTables)` builds the right regular `A`\-module from basis right-multiplication tables.

### <a name="val-permutationmodule"></a>`permutationModule`

```sml
val permutationModule : 'k RingCtx.field_ctx * int * Perm.t list -> 'k t
```

`permutationModule (ctx, deg, perms)` constructs the `deg`\-dimensional permutation `K[G]`\-module for `perms`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if degrees mismatch.

**Equivalents** Magma V2.30 `PermutationModule`.

### <a name="val-fromspinaction"></a>`fromSpinAction`

```sml
val fromSpinAction : 'k RingCtx.field_ctx * 'k module_action -> 'k t
```

`fromSpinAction (ctx, act)` wraps a [`SPIN_BASIS.module_action`](../../group/sig/SPIN_BASIS.md#type-module_action) as a right [`MOD_ALG.t`](#type-t).

### <a name="val-tospinaction"></a>`toSpinAction`

```sml
val toSpinAction : 'k t -> 'k module_action
```

`toSpinAction m` extracts the underlying [`SPIN_BASIS.module_action`](../../group/sig/SPIN_BASIS.md#type-module_action) of `m`.

### <a name="val-field"></a>`field`

```sml
val field : 'k t -> 'k RingCtx.field_ctx
```

`field m` returns the base [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx).

### <a name="val-dim"></a>`dim`

```sml
val dim : 'k t -> int
```

`dim m` returns the vector-space dimension of `m`.

**Equivalents** Magma V2.30 `Dimension`.

### <a name="val-numgens"></a>`numGens`

```sml
val numGens : 'k t -> int
```

`numGens m` returns the number of defining action matrices of `m`.

### <a name="val-actionmatrices"></a>`actionMatrices`

```sml
val actionMatrices : 'k t -> 'k MatCtx.mat list
```

`actionMatrices m` returns the defining right-action matrices `[M_1, ..., M_r]` of `m`.

**Equivalents** Magma V2.30 `ActionGenerators`.

### <a name="val-isgroupmodule"></a>`isGroupModule`

```sml
val isGroupModule : 'k t -> bool
```

`isGroupModule m` returns `true` iff `m` is a `K[G]`\-module with invertible action generators.

### <a name="val-actrow"></a>`actRow`

```sml
val actRow : 'k t * 'k vector * int -> 'k vector
```

`actRow (m, v, genIdx)` computes `v * M_{genIdx}` for 0-based `genIdx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch`.

### <a name="val-issubmodule"></a>`isSubmodule`

```sml
val isSubmodule : 'k t * 'k MatCtx.mat -> bool
```

`isSubmodule (m, rows)` tests whether the row span of `rows` is invariant under all action matrices of `m`.

## Submodules, spinning, quotients, and basis change

### <a name="val-spinvector"></a>`spinVector`

```sml
val spinVector : 'k t * 'k vector -> 'k subspace
```

`spinVector (m, v)` returns the smallest `m`\-invariant subspace containing row vector `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `Vector.length v <> dim m`.

**Equivalents** Magma V2.30 [`sub`](../../../rational/sig/RATIONAL.md#val-op-minus) (cyclic spin).

### <a name="val-spinsubspace"></a>`spinSubspace`

```sml
val spinSubspace : 'k t * 'k MatCtx.mat -> 'k subspace
```

`spinSubspace (m, rows)` returns the smallest `m`\-invariant subspace containing the rows of `rows`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if column width differs from `dim m`.

### <a name="val-submodule"></a>`submodule`

```sml
val submodule : 'k t * 'k subspace -> {subMod : 'k t, inclusion : 'k mod_hom}
```

`submodule (m, sub)` restricts `m` to invariant `sub`, returning `{subMod, inclusion}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not `m`\-invariant.

**Equivalents** Magma V2.30 `sub`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-submodule.submod"></a>`subMod` | `'k t` |  |
| <a name="fld-submodule.inclusion"></a>`inclusion` | `'k mod_hom` |  |

### <a name="val-quotient"></a>`quotient`

```sml
val quotient : 'k t * 'k subspace -> {quot : 'k t, projection : 'k mod_hom}
```

`quotient (m, sub)` constructs the quotient module `m / sub` with canonical projection `{quot, projection}`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `sub` is not `m`\-invariant.

**Equivalents** Magma V2.30 `quo`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quotient.quot"></a>`quot` | `'k t` |  |
| <a name="fld-quotient.projection"></a>`projection` | `'k mod_hom` |  |

### <a name="val-subspacesum"></a>`subspaceSum`

```sml
val subspaceSum : 'k t * 'k subspace * 'k subspace -> 'k subspace
```

`subspaceSum (m, s1, s2)` computes the invariant submodule sum `s1 + s2`.

### <a name="val-subspacemeet"></a>`subspaceMeet`

```sml
val subspaceMeet : 'k t * 'k subspace * 'k subspace -> 'k subspace
```

`subspaceMeet (m, s1, s2)` computes the invariant submodule intersection `s1 cap s2`.

### <a name="val-changebasis"></a>`changeBasis`

```sml
val changeBasis : 'k t * 'k MatCtx.mat -> 'k t
```

`changeBasis (m, p)` conjugates every action matrix `M_i` to `p * M_i * p^-1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or `Singular` if `p` is not square invertible.

## Functorial constructions: direct sum, dual, tensor, exterior, symmetric, induction, Hom, End

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'k t list -> {
  module : 'k t,
  embeddings : 'k mod_hom list,
  projections : 'k mod_hom list
}
```

`directSum mods` builds the external direct sum `(+) mods` with canonical embeddings and projections.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if `mods` is empty or generator counts differ.

**Equivalents** Magma V2.30 `DirectSum`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directsum.module"></a>`module` | `'k t` |  |
| <a name="fld-directsum.embeddings"></a>`embeddings` | `'k mod_hom list` |  |
| <a name="fld-directsum.projections"></a>`projections` | `'k mod_hom list` |  |

### <a name="val-dual"></a>`dual`

```sml
val dual : 'k t -> 'k t
```

`dual m` computes the contragredient dual `(M_i^-1)^T` for `K[G]`\-modules (or `M_i^T` for non-group algebra modules).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `isGroupModule m` and a generator is singular.

**Equivalents** Magma V2.30 `Dual`.

### <a name="val-transposemodule"></a>`transposeModule`

```sml
val transposeModule : 'k t -> 'k t
```

`transposeModule m` replaces every action matrix `M_i` by its transpose `M_i^T`.

### <a name="val-tensorproduct"></a>`tensorProduct`

```sml
val tensorProduct : 'k t * 'k t -> 'k t
```

`tensorProduct (m1, m2)` constructs the diagonal Kronecker tensor product `m1 (x) m2` (`M_i (x) N_i`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `RingMismatch` if generator counts or fields differ.

**Equivalents** Magma V2.30 `TensorProduct`.

### <a name="val-exteriorpower"></a>`exteriorPower`

```sml
val exteriorPower : budget -> 'k t * int -> 'k t
```

`exteriorPower bdg (m, k)` constructs the `k`\-th exterior power `Lambda^k(m)` of group module `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `k < 0` or `C(dim m, k)` exceeds `#maxAlgDim bdg`.

**Equivalents** Magma V2.30 `ExteriorPower`.

### <a name="val-symmetricpower"></a>`symmetricPower`

```sml
val symmetricPower : budget -> 'k t * int -> 'k t
```

`symmetricPower bdg (m, k)` constructs the `k`\-th symmetric power `Sym^k(m)` of group module `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if `k < 0` or dimension exceeds `#maxAlgDim bdg`.

**Equivalents** Magma V2.30 `SymmetricPower`.

### <a name="val-restrictbywords"></a>`restrictByWords`

```sml
val restrictByWords : 'k t * int list list -> 'k t
```

`restrictByWords (m, words)` restricts `K[G]`\-module `m` to subgroup generators given as signed 1-based words.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `m` is not a group module or a word index is out of range.

**Equivalents** Magma V2.30 `Restriction`.

### <a name="val-induce"></a>`induce`

```sml
val induce :
    budget -> 'g RingCtx.group_ctx
    -> {
      subMod : 'k t,
      evalSub : 'g -> 'k MatCtx.mat,
      inSub : 'g -> bool,
      groupGens : 'g list,
      cosetReps : 'g vector
    }
    -> 'k t
```

`induce bdg gCtx args` builds the induced `K[G]`\-module `Ind_H^G(subMod)` from right coset transversals `cosetReps`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `Budget` if coset data is invalid or induced dimension exceeds budget.

**Equivalents** Magma V2.30 `Induction`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-induce.submod"></a>`subMod` | `'k t` |  |
| <a name="fld-induce.evalsub"></a>`evalSub` | `'g -> 'k MatCtx.mat` |  |
| <a name="fld-induce.insub"></a>`inSub` | `'g -> bool` |  |
| <a name="fld-induce.groupgens"></a>`groupGens` | `'g list` |  |
| <a name="fld-induce.cosetreps"></a>`cosetReps` | `'g vector` |  |

### <a name="val-ismodulehom"></a>`isModuleHom`

```sml
val isModuleHom : 'k t * 'k t * 'k MatCtx.mat -> bool
```

`isModuleHom (m1, m2, mat)` tests whether `M_i * mat = mat * N_i` for every generator `i`.

### <a name="val-composehom"></a>`composeHom`

```sml
val composeHom : 'k mod_hom * 'k mod_hom -> 'k mod_hom
```

`composeHom (f, g)` composes compatible module homomorphisms `f : A -> B` and `g : B -> C`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if dimensions do not match.

### <a name="val-kernelofhom"></a>`kernelOfHom`

```sml
val kernelOfHom : 'k mod_hom -> 'k subspace
```

`kernelOfHom f` returns the invariant kernel subspace `ker(f) <= domain f`.

### <a name="val-imageofhom"></a>`imageOfHom`

```sml
val imageOfHom : 'k mod_hom -> 'k subspace
```

`imageOfHom f` returns the invariant image subspace `im(f) <= codomain f`.

### <a name="val-homspace"></a>`homSpace`

```sml
val homSpace : budget -> 'k t * 'k t -> 'k hom_space
```

`homSpace bdg (m1, m2)` solves the exact linear intertwining system for `Hom_A(m1, m2)` via [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md).

**Equivalents** Magma V2.30 `AHom`, `GHom`.

### <a name="val-endomorphismring"></a>`endomorphismRing`

```sml
val endomorphismRing : budget -> 'k t -> 'k endo_ring
```

`endomorphismRing bdg m` computes `End_A(m)` with matrix basis and multiplication tables.

**Equivalents** Magma V2.30 `EndomorphismAlgebra`.

---

<sub>Generated by runedoc from lib/math/rep/mod\_alg\_sig.sml; do not edit.</sub>
