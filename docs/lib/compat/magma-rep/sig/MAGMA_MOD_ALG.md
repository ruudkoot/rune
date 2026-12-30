# signature MAGMA_MOD_ALG

[Magma V2.30 Representation Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_ALG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/rep/magma\_mod\_alg\_sig.sml](../../../../../lib/compat/magma/rep/magma_mod_alg_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_ALG
structure MagmaModAlg :> MAGMA_MOD_ALG where type 'k mod_t = 'k ModAlg.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModAlg`](../str/MagmaModAlg.md) | Typed Magma V2.30 algebra-module and MeatAxe compatibility facade (`H99`: `ModAlg` / `ModGrp`), dispatching directly to `ModAlg` and `MeatAxe`. | [lib/compat/magma/rep/magma\_mod\_alg.sml](../../../../../lib/compat/magma/rep/magma_mod_alg.sml) |

Typed Magma V2.30 algebra-module and MeatAxe compatibility facade (`H99`:
[`ModAlg`](../../../math/rep/str/ModAlg.md) / `ModGrp`), wrapping [`MOD_ALG`](../../../math/rep/sig/MOD_ALG.md) and [`MEATAXE`](../../../math/rep/sig/MEATAXE.md).

**Equivalents** Magma V2.30 `H99` (`Modules over an Algebra and Group Representations`), [`RModule`](#val-rmodule), [`GModule`](#val-gmodule), [`Meataxe`](#val-meataxe), [`IsIrreducible`](#val-isirreducible),
[`IsAbsolutelyIrreducible`](#val-isabsolutelyirreducible), [`Constituents`](#val-constituents), [`CompositionFactors`](#val-compositionfactors),
[`CompositionSeries`](#val-compositionseries), [`SubmoduleLattice`](#val-submodulelattice), [`IndecomposableSummands`](#val-indecomposablesummands),
[`IsIsomorphic`](#val-isisomorphic), [`AHom`](#val-ahom), [`GHom`](#val-ghom), [`EndomorphismAlgebra`](#val-endomorphismalgebra), [`DirectSum`](#val-directsum), [`Dual`](#val-dual),
[`TensorProduct`](#val-tensorproduct), [`ExteriorPower`](#val-exteriorpower), [`SymmetricPower`](#val-symmetricpower), `Induction`,
`Restriction`.

## Contents

[Types](#types) &middot;
[Construction and module functoriality](#construction-and-module-functoriality) &middot;
[Holt-Rees MeatAxe intrinsics over finite fields](#holt-rees-meataxe-intrinsics-over-finite-fields)

## Interface

<pre>
signature MAGMA_MOD_ALG =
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
  type 'k <a href="#type-lattice_node">lattice_node</a> = {
    <a href="#fld-lattice_node.id">id</a> : int,
    <a href="#fld-lattice_node.subspace">subspace</a> : 'k subspace,
    <a href="#fld-lattice_node.dim">dim</a> : int,
    <a href="#fld-lattice_node.parents">parents</a> : int list,
    <a href="#fld-lattice_node.children">children</a> : int list,
    <a href="#fld-lattice_node.isminimal">isMinimal</a> : bool,
    <a href="#fld-lattice_node.ismaximal">isMaximal</a> : bool
  }
  val <a href="#val-rmodule">RModule</a> : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -&gt; 'k mod_t
  val <a href="#val-gmodule">GModule</a> : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -&gt; 'k mod_t
  val <a href="#val-permutationmodule">PermutationModule</a> : 'k RingCtx.field_ctx * int * Perm.t list -&gt; 'k mod_t
  val <a href="#val-dimension">Dimension</a> : 'k mod_t -&gt; int
  val <a href="#val-actiongenerators">ActionGenerators</a> : 'k mod_t -&gt; 'k MatCtx.mat list
  val <a href="#val-submodule">Submodule</a> : 'k mod_t * 'k MatCtx.mat -&gt; 'k mod_t * 'k MatCtx.mat
  val <a href="#val-quotientmodule">QuotientModule</a> : 'k mod_t * 'k subspace -&gt; 'k mod_t * 'k MatCtx.mat
  val <a href="#val-directsum">DirectSum</a> : 'k mod_t list -&gt; 'k mod_t
  val <a href="#val-dual">Dual</a> : 'k mod_t -&gt; 'k mod_t
  val <a href="#val-tensorproduct">TensorProduct</a> : 'k mod_t * 'k mod_t -&gt; 'k mod_t
  val <a href="#val-exteriorpower">ExteriorPower</a> : budget -&gt; 'k mod_t * int -&gt; 'k mod_t
  val <a href="#val-symmetricpower">SymmetricPower</a> : budget -&gt; 'k mod_t * int -&gt; 'k mod_t
  val <a href="#val-ahom">AHom</a> : budget -&gt; 'k mod_t * 'k mod_t -&gt; 'k MatCtx.mat list
  val <a href="#val-ghom">GHom</a> : budget -&gt; 'k mod_t * 'k mod_t -&gt; 'k MatCtx.mat list
  val <a href="#val-endomorphismalgebra">EndomorphismAlgebra</a> : budget -&gt; 'k mod_t -&gt; 'k MatCtx.mat list * 'k MatCtx.mat vector
  val <a href="#val-meataxe">Meataxe</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * 'k mod_t
      -&gt; 'k subspace option * MathError.provenance * Random.gen
  val <a href="#val-isirreducible">IsIrreducible</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; MathError.rand_mode
      -&gt; Random.gen * 'k mod_t
      -&gt; bool MathError.verified * Random.gen
  val <a href="#val-isabsolutelyirreducible">IsAbsolutelyIrreducible</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k mod_t
      -&gt; bool * int * 'k MatCtx.mat option * Random.gen
  val <a href="#val-constituents">Constituents</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k mod_t
      -&gt; 'k mod_t list * Random.gen
  val <a href="#val-compositionfactors">CompositionFactors</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k mod_t
      -&gt; ('k mod_t * int) list * Random.gen
  val <a href="#val-compositionseries">CompositionSeries</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k mod_t
      -&gt; 'k mod_t list * 'k MatCtx.mat * Random.gen
  val <a href="#val-submodulelattice">SubmoduleLattice</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k mod_t
      -&gt; ('k lattice_node vector, 'k lattice_node vector) MathError.decision * Random.gen
  val <a href="#val-indecomposablesummands">IndecomposableSummands</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k mod_t
      -&gt; 'k mod_t list * 'k MatCtx.mat * Random.gen
  val <a href="#val-isisomorphic">IsIsomorphic</a> :
      budget -&gt; 'k RingCtx.finite_field_ctx -&gt; Random.gen * 'k mod_t * 'k mod_t
      -&gt; bool * 'k MatCtx.mat option * Random.gen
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

Explicit algebra and representation budget matching [`NCALG_BUDGET.t`](../../../math/ncalg/sig/NCALG_BUDGET.md#type-t).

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

Right module handle ([`MOD_ALG.t`](../../../math/rep/sig/MOD_ALG.md#type-t), refined via `where type`).

### <a name="type-subspace"></a>`subspace`

```sml
type 'k subspace = {
  basis : 'k MatCtx.mat,
  pivots : int vector,
  dim : int,
  ambientDim : int
}
```

Invariant subspace matching [`MOD_ALG.subspace`](../../../math/rep/sig/MOD_ALG.md#type-subspace).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subspace.basis"></a>`basis` | `'k MatCtx.mat` |  |
| <a name="fld-subspace.pivots"></a>`pivots` | `int vector` |  |
| <a name="fld-subspace.dim"></a>`dim` | `int` |  |
| <a name="fld-subspace.ambientdim"></a>`ambientDim` | `int` |  |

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

Submodule lattice node matching [`MEATAXE.lattice_node`](../../../math/rep/sig/MEATAXE.md#type-lattice_node).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lattice_node.id"></a>`id` | `int` |  |
| <a name="fld-lattice_node.subspace"></a>`subspace` | `'k subspace` |  |
| <a name="fld-lattice_node.dim"></a>`dim` | `int` |  |
| <a name="fld-lattice_node.parents"></a>`parents` | `int list` |  |
| <a name="fld-lattice_node.children"></a>`children` | `int list` |  |
| <a name="fld-lattice_node.isminimal"></a>`isMinimal` | `bool` |  |
| <a name="fld-lattice_node.ismaximal"></a>`isMaximal` | `bool` |  |

## Construction and module functoriality

### <a name="val-rmodule"></a>`RModule`

```sml
val RModule : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k mod_t
```

`RModule (ctx, dim, mats)` builds a right `A`\-module of dimension `dim` with action matrices `mats`.

### <a name="val-gmodule"></a>`GModule`

```sml
val GModule : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k mod_t
```

`GModule (ctx, dim, mats)` builds a right `K[G]`\-module with invertible action matrices `mats`.

### <a name="val-permutationmodule"></a>`PermutationModule`

```sml
val PermutationModule : 'k RingCtx.field_ctx * int * Perm.t list -> 'k mod_t
```

`PermutationModule (ctx, deg, perms)` builds the `deg`\-dimensional permutation module for `perms`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'k mod_t -> int
```

`Dimension m` returns `dim_K(m)`.

### <a name="val-actiongenerators"></a>`ActionGenerators`

```sml
val ActionGenerators : 'k mod_t -> 'k MatCtx.mat list
```

`ActionGenerators m` returns the defining right-action matrices `[M_1, ..., M_r]`.

### <a name="val-submodule"></a>`Submodule`

```sml
val Submodule : 'k mod_t * 'k MatCtx.mat -> 'k mod_t * 'k MatCtx.mat
```

`Submodule (m, rows)` spins the invariant submodule generated by `rows` and returns `(subMod, basis)`.

### <a name="val-quotientmodule"></a>`QuotientModule`

```sml
val QuotientModule : 'k mod_t * 'k subspace -> 'k mod_t * 'k MatCtx.mat
```

`QuotientModule (m, sub)` returns `(quotMod, projMat)` for `m / sub`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : 'k mod_t list -> 'k mod_t
```

`DirectSum ms` constructs the external direct sum of modules `ms`.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : 'k mod_t -> 'k mod_t
```

`Dual m` constructs the contragredient dual module of `m`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : 'k mod_t * 'k mod_t -> 'k mod_t
```

`TensorProduct (m1, m2)` constructs the diagonal Kronecker tensor product `m1 (x) m2`.

### <a name="val-exteriorpower"></a>`ExteriorPower`

```sml
val ExteriorPower : budget -> 'k mod_t * int -> 'k mod_t
```

`ExteriorPower bdg (m, k)` constructs `Lambda^k(m)`.

### <a name="val-symmetricpower"></a>`SymmetricPower`

```sml
val SymmetricPower : budget -> 'k mod_t * int -> 'k mod_t
```

`SymmetricPower bdg (m, k)` constructs `Sym^k(m)`.

### <a name="val-ahom"></a>`AHom`

```sml
val AHom : budget -> 'k mod_t * 'k mod_t -> 'k MatCtx.mat list
```

`AHom bdg (m1, m2)` returns a matrix basis of `Hom_A(m1, m2)`.

### <a name="val-ghom"></a>`GHom`

```sml
val GHom : budget -> 'k mod_t * 'k mod_t -> 'k MatCtx.mat list
```

`GHom bdg (m1, m2)` returns a matrix basis of `Hom_{K[G]}(m1, m2)`.

### <a name="val-endomorphismalgebra"></a>`EndomorphismAlgebra`

```sml
val EndomorphismAlgebra : budget -> 'k mod_t -> 'k MatCtx.mat list * 'k MatCtx.mat vector
```

`EndomorphismAlgebra bdg m` returns `(basis, mulTables)` for `End_A(m)`.

## Holt-Rees MeatAxe intrinsics over finite fields

### <a name="val-meataxe"></a>`Meataxe`

```sml
val Meataxe :
    budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * 'k mod_t
    -> 'k subspace option * MathError.provenance * Random.gen
```

`Meataxe bdg ffCtx mode (rng, m)` runs Norton's irreducibility split returning `(SOME sub, prov, rng')` or `(NONE, prov, rng')`.

### <a name="val-isirreducible"></a>`IsIrreducible`

```sml
val IsIrreducible :
    budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
    -> Random.gen * 'k mod_t
    -> bool MathError.verified * Random.gen
```

`IsIrreducible bdg ffCtx mode (rng, m)` decides irreducibility of `m` over `ffCtx`.

### <a name="val-isabsolutelyirreducible"></a>`IsAbsolutelyIrreducible`

```sml
val IsAbsolutelyIrreducible :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k mod_t
    -> bool * int * 'k MatCtx.mat option * Random.gen
```

`IsAbsolutelyIrreducible bdg ffCtx (rng, m)` returns `(isAbsIrred, splittingDeg, endoGenOpt, rng')`.

### <a name="val-constituents"></a>`Constituents`

```sml
val Constituents :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k mod_t
    -> 'k mod_t list * Random.gen
```

`Constituents bdg ffCtx (rng, m)` returns distinct isomorphism classes of composition factors of `m`.

### <a name="val-compositionfactors"></a>`CompositionFactors`

```sml
val CompositionFactors :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k mod_t
    -> ('k mod_t * int) list * Random.gen
```

`CompositionFactors bdg ffCtx (rng, m)` returns `(factor, multiplicity)` pairs for `m`.

### <a name="val-compositionseries"></a>`CompositionSeries`

```sml
val CompositionSeries :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k mod_t
    -> 'k mod_t list * 'k MatCtx.mat * Random.gen
```

`CompositionSeries bdg ffCtx (rng, m)` returns `(factors, basisMat, rng')` for a Jordan-Holder series of `m`.

### <a name="val-submodulelattice"></a>`SubmoduleLattice`

```sml
val SubmoduleLattice :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k mod_t
    -> ('k lattice_node vector, 'k lattice_node vector) MathError.decision * Random.gen
```

`SubmoduleLattice bdg ffCtx (rng, m)` builds the submodule lattice Hasse diagram via Lux-Muller-Ringe.

### <a name="val-indecomposablesummands"></a>`IndecomposableSummands`

```sml
val IndecomposableSummands :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k mod_t
    -> 'k mod_t list * 'k MatCtx.mat * Random.gen
```

`IndecomposableSummands bdg ffCtx (rng, m)` returns `(summands, basisMat, rng')` via Fitting and idempotent lifting.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic :
    budget -> 'k RingCtx.finite_field_ctx -> Random.gen * 'k mod_t * 'k mod_t
    -> bool * 'k MatCtx.mat option * Random.gen
```

`IsIsomorphic bdg ffCtx (rng, m1, m2)` returns `(true, SOME P, rng')` iff `m1` and `m2` are isomorphic.

---

<sub>Generated by runedoc from lib/compat/magma/rep/magma\_mod\_alg\_sig.sml; do not edit.</sub>
