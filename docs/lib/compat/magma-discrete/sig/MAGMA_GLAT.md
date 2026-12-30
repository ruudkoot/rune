# signature MAGMA_GLAT

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_GLAT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 36 of 36 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad_sig.sml) |

## Synopsis

```sml
signature MAGMA_GLAT
structure MagmaGLat :> MAGMA_GLAT where type glat = GLattice.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaGLat`](../str/MagmaGLat.md) | Magma V2.30 typed Lattices with Group Action compatibility facade (`H33`). | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

Magma V2.30 Lattices with Group Action compatibility facade (`H33`).

**Equivalents** Magma V2.30 `H33` ([`GLattice`](#val-glattice), [`NaturalGModule`](#val-naturalgmodule),
`PermutationModule`, [`InvariantForms`](#val-invariantforms), [`SymmetricForms`](#val-symmetricforms),
[`AntisymmetricForms`](#val-antisymmetricforms), [`PositiveDefiniteForm`](#val-positivedefiniteform), [`Hom`](#val-hom), [`EndomorphismRing`](#val-endomorphismring),
[`IsIsomorphic`](#val-isisomorphic), [`IsGLZConjugate`](#val-isglzconjugate), [`MaximalSublattices`](#val-maximalsublattices),
[`MinimalSuperlattices`](#val-minimalsuperlattices), [`Sublattices`](#val-sublattices), [`ZClasses`](#val-zclasses), [`BravaisGroup`](#val-bravaisgroup),
[`BravaisDual`](#val-bravaisdual), [`IsBravaisGroup`](#val-isbravaisgroup)).

## Interface

<pre>
signature MAGMA_GLAT =
sig
  type <a href="#type-glat">glat</a>
  val <a href="#val-glattice">GLattice</a> : IntMat.t list -&gt; glat
  val <a href="#val-glatticewithform">GLatticeWithForm</a> : IntMat.t list * IntMat.t -&gt; glat
  val <a href="#val-permutationmodulez">PermutationModuleZ</a> : PermGroup.t -&gt; glat
  val <a href="#val-fromlattice">FromLattice</a> : LatticeExt.t -&gt; glat
  val <a href="#val-fromgram">FromGram</a> : IntMat.t -&gt; glat
  val <a href="#val-naturalgmodule">NaturalGModule</a> : MatGroupQZ.int_mat_group -&gt; glat
  val <a href="#val-trivialglattice">TrivialGLattice</a> : int -&gt; glat
  val <a href="#val-dual">Dual</a> : glat -&gt; glat
  val <a href="#val-directsum">DirectSum</a> : glat * glat -&gt; glat
  val <a href="#val-tensorproduct">TensorProduct</a> : glat * glat -&gt; glat
  val <a href="#val-symmetricsquare">SymmetricSquare</a> : glat -&gt; glat
  val <a href="#val-exteriorsquare">ExteriorSquare</a> : glat -&gt; glat
  val <a href="#val-dimension">Dimension</a> : glat -&gt; int
  val <a href="#val-actiongenerators">ActionGenerators</a> : glat -&gt; IntMat.t list
  val <a href="#val-grammatrix">GramMatrix</a> : glat -&gt; IntMat.t option
  val <a href="#val-tomatgroup">ToMatGroup</a> : glat -&gt; MatGroupQZ.int_mat_group
  val <a href="#val-order">Order</a> : GroupBudget.t -&gt; glat -&gt; (IntInf.int, unit) MathError.decision
  val <a href="#val-groupelements">GroupElements</a> : GroupBudget.t -&gt; glat -&gt; (IntMat.t list, IntMat.t list) MathError.decision
  val <a href="#val-invariantforms">InvariantForms</a> : glat -&gt; IntMat.t list
  val <a href="#val-symmetricforms">SymmetricForms</a> : glat -&gt; IntMat.t list
  val <a href="#val-antisymmetricforms">AntisymmetricForms</a> : glat -&gt; IntMat.t list
  val <a href="#val-positivedefiniteform">PositiveDefiniteForm</a> : GroupBudget.t -&gt; glat -&gt; (IntMat.t, unit) MathError.decision
  val <a href="#val-hom">Hom</a> : glat * glat -&gt; IntMat.t list
  val <a href="#val-endomorphismring">EndomorphismRing</a> : glat -&gt; IntMat.t list
  val <a href="#val-isisomorphic">IsIsomorphic</a> : GroupBudget.t -&gt; glat * glat -&gt; (IntMat.t option, unit) MathError.decision
  val <a href="#val-isglzconjugate">IsGLZConjugate</a> : GroupBudget.t -&gt; glat * glat -&gt; (IntMat.t option, unit) MathError.decision
  val <a href="#val-sublatticefrombasis">SublatticeFromBasis</a> : glat * IntMat.t -&gt; glat
  val <a href="#val-maximalsublattices">MaximalSublattices</a> : IntInf.int -&gt; glat -&gt; (IntMat.t * glat) list
  val <a href="#val-minimalsuperlattices">MinimalSuperlattices</a> : IntInf.int -&gt; glat -&gt; (IntMat.t * glat) list
  val <a href="#val-sublattices">Sublattices</a> : GroupBudget.t -&gt; IntInf.int list -&gt; glat -&gt; ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision
  val <a href="#val-zclasses">ZClasses</a> : GroupBudget.t -&gt; IntInf.int list -&gt; glat -&gt; ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision
  val <a href="#val-gisomclasses">GIsomClasses</a> : GroupBudget.t -&gt; IntInf.int list -&gt; glat -&gt; ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision
  val <a href="#val-bravaisgroup">BravaisGroup</a> : GroupBudget.t -&gt; glat -&gt; (glat, unit) MathError.decision
  val <a href="#val-bravaisdual">BravaisDual</a> : GroupBudget.t -&gt; glat -&gt; (glat, unit) MathError.decision
  val <a href="#val-isbravaisgroup">IsBravaisGroup</a> : GroupBudget.t -&gt; glat -&gt; (bool, unit) MathError.decision
end
</pre>

### <a name="type-glat"></a>`glat`

```sml
type glat
```

`G`\-lattice handle ([`GLattice.t`](../../../math/rep/sig/G_LATTICE.md#type-t), refined via `where type`).

### <a name="val-glattice"></a>`GLattice`

```sml
val GLattice : IntMat.t list -> glat
```

`GLattice gens` constructs a `G`\-lattice from unimodular integer generators `gens`.

### <a name="val-glatticewithform"></a>`GLatticeWithForm`

```sml
val GLatticeWithForm : IntMat.t list * IntMat.t -> glat
```

`GLatticeWithForm (gens, gram)` constructs a `G`\-lattice with invariant positive-definite `gram`.

### <a name="val-permutationmodulez"></a>`PermutationModuleZ`

```sml
val PermutationModuleZ : PermGroup.t -> glat
```

`PermutationModuleZ grp` builds the natural permutation `G`\-lattice `Z[Omega]` of `grp`.

### <a name="val-fromlattice"></a>`FromLattice`

```sml
val FromLattice : LatticeExt.t -> glat
```

`FromLattice lat` constructs `(L, Aut(L))` from positive-definite lattice `lat`.

### <a name="val-fromgram"></a>`FromGram`

```sml
val FromGram : IntMat.t -> glat
```

`FromGram gram` constructs `(Z^n, Aut(Z^n, gram))` from integer Gram matrix `gram`.

### <a name="val-naturalgmodule"></a>`NaturalGModule`

```sml
val NaturalGModule : MatGroupQZ.int_mat_group -> glat
```

`NaturalGModule grp` builds the natural `G`\-lattice for integral matrix group `grp <= GL_n(Z)`.

### <a name="val-trivialglattice"></a>`TrivialGLattice`

```sml
val TrivialGLattice : int -> glat
```

`TrivialGLattice n` builds the rank-`n` `G`\-lattice with trivial action.

### <a name="val-dual"></a>`Dual`

```sml
val Dual : glat -> glat
```

`Dual lat` constructs the contragredient dual `G`\-lattice.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : glat * glat -> glat
```

`DirectSum (l1, l2)` forms the external direct sum `l1 (+) l2`.

### <a name="val-tensorproduct"></a>`TensorProduct`

```sml
val TensorProduct : glat * glat -> glat
```

`TensorProduct (l1, l2)` forms the Kronecker tensor product `l1 (x) l2`.

### <a name="val-symmetricsquare"></a>`SymmetricSquare`

```sml
val SymmetricSquare : glat -> glat
```

`SymmetricSquare lat` constructs `Sym^2(lat)`.

### <a name="val-exteriorsquare"></a>`ExteriorSquare`

```sml
val ExteriorSquare : glat -> glat
```

`ExteriorSquare lat` constructs `Lambda^2(lat)`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : glat -> int
```

`Dimension lat` returns the `Z`\-rank of `lat`.

### <a name="val-actiongenerators"></a>`ActionGenerators`

```sml
val ActionGenerators : glat -> IntMat.t list
```

`ActionGenerators lat` returns the defining unimodular generators of `lat`.

### <a name="val-grammatrix"></a>`GramMatrix`

```sml
val GramMatrix : glat -> IntMat.t option
```

`GramMatrix lat` returns `SOME F` if a validated invariant Gram matrix is attached, else `NONE`.

### <a name="val-tomatgroup"></a>`ToMatGroup`

```sml
val ToMatGroup : glat -> MatGroupQZ.int_mat_group
```

`ToMatGroup lat` exposes the acting integral matrix group as a [`MatGroupQZ.int_mat_group`](../../../math/group/sig/MAT_GROUP_QZ.md#type-int_mat_group).

### <a name="val-order"></a>`Order`

```sml
val Order : GroupBudget.t -> glat -> (IntInf.int, unit) MathError.decision
```

`Order bdg lat` computes the exact finite group order `|G|` within `bdg`.

### <a name="val-groupelements"></a>`GroupElements`

```sml
val GroupElements : GroupBudget.t -> glat -> (IntMat.t list, IntMat.t list) MathError.decision
```

`GroupElements bdg lat` enumerates elements of `G` within `bdg`.

### <a name="val-invariantforms"></a>`InvariantForms`

```sml
val InvariantForms : glat -> IntMat.t list
```

`InvariantForms lat` returns a primitive Z-basis of invariant bilinear forms of `lat`.

### <a name="val-symmetricforms"></a>`SymmetricForms`

```sml
val SymmetricForms : glat -> IntMat.t list
```

`SymmetricForms lat` returns a primitive Z-basis of symmetric invariant forms of `lat`.

### <a name="val-antisymmetricforms"></a>`AntisymmetricForms`

```sml
val AntisymmetricForms : glat -> IntMat.t list
```

`AntisymmetricForms lat` returns a primitive Z-basis of skew-symmetric invariant forms of `lat`.

### <a name="val-positivedefiniteform"></a>`PositiveDefiniteForm`

```sml
val PositiveDefiniteForm : GroupBudget.t -> glat -> (IntMat.t, unit) MathError.decision
```

`PositiveDefiniteForm bdg lat` finds a positive-definite symmetric invariant form of `lat`.

### <a name="val-hom"></a>`Hom`

```sml
val Hom : glat * glat -> IntMat.t list
```

`Hom (l1, l2)` returns a primitive Z-basis of `Hom_{Z[G]}(l1, l2)`.

### <a name="val-endomorphismring"></a>`EndomorphismRing`

```sml
val EndomorphismRing : glat -> IntMat.t list
```

`EndomorphismRing lat` returns a primitive Z-basis of `End_{Z[G]}(lat)`.

### <a name="val-isisomorphic"></a>`IsIsomorphic`

```sml
val IsIsomorphic : GroupBudget.t -> glat * glat -> (IntMat.t option, unit) MathError.decision
```

`IsIsomorphic bdg (l1, l2)` tests `G`\-lattice isomorphism returning unimodular witness `T`.

### <a name="val-isglzconjugate"></a>`IsGLZConjugate`

```sml
val IsGLZConjugate : GroupBudget.t -> glat * glat -> (IntMat.t option, unit) MathError.decision
```

`IsGLZConjugate bdg (l1, l2)` tests crystallographic `Z`\-class equivalence returning witness `U`.

### <a name="val-sublatticefrombasis"></a>`SublatticeFromBasis`

```sml
val SublatticeFromBasis : glat * IntMat.t -> glat
```

`SublatticeFromBasis (lat, basis)` constructs a validated `G`\-invariant sublattice from row basis `basis`.

### <a name="val-maximalsublattices"></a>`MaximalSublattices`

```sml
val MaximalSublattices : IntInf.int -> glat -> (IntMat.t * glat) list
```

`MaximalSublattices p lat` returns all maximal `G`\-invariant `p`\-sublattices `(B, M)`.

### <a name="val-minimalsuperlattices"></a>`MinimalSuperlattices`

```sml
val MinimalSuperlattices : IntInf.int -> glat -> (IntMat.t * glat) list
```

`MinimalSuperlattices p lat` returns all minimal `G`\-invariant `p`\-superlattices `(H, M)`.

### <a name="val-sublattices"></a>`Sublattices`

```sml
val Sublattices : GroupBudget.t -> IntInf.int list -> glat -> ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision
```

`Sublattices bdg primes lat` enumerates centered `G`\-invariant sublattices over `primes`.

### <a name="val-zclasses"></a>`ZClasses`

```sml
val ZClasses : GroupBudget.t -> IntInf.int list -> glat -> ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision
```

`ZClasses bdg primes lat` returns crystallographic `Z`\-class representatives over `primes`.

### <a name="val-gisomclasses"></a>`GIsomClasses`

```sml
val GIsomClasses : GroupBudget.t -> IntInf.int list -> glat -> ((IntMat.t * glat) list, (IntMat.t * glat) list) MathError.decision
```

`GIsomClasses bdg primes lat` returns `G`\-isomorphism representatives over `primes`.

### <a name="val-bravaisgroup"></a>`BravaisGroup`

```sml
val BravaisGroup : GroupBudget.t -> glat -> (glat, unit) MathError.decision
```

`BravaisGroup bdg lat` computes the Bravais group `B(G)` of `lat`.

### <a name="val-bravaisdual"></a>`BravaisDual`

```sml
val BravaisDual : GroupBudget.t -> glat -> (glat, unit) MathError.decision
```

`BravaisDual bdg lat` computes the dual Bravais group `B(dual(G))`.

### <a name="val-isbravaisgroup"></a>`IsBravaisGroup`

```sml
val IsBravaisGroup : GroupBudget.t -> glat -> (bool, unit) MathError.decision
```

`IsBravaisGroup bdg lat` tests whether `G = B(G)`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml; do not edit.</sub>
