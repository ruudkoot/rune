# structure MagmaGLat

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGLat**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GLAT`](../sig/MAGMA_GLAT.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

## Synopsis

```sml
structure MagmaGLat :> MAGMA_GLAT where type glat = GLattice.t
```

Magma V2.30 typed Lattices with Group Action compatibility facade (`H33`).

## Members

What each means is on [`MAGMA_GLAT`](../sig/MAGMA_GLAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`glat`](../sig/MAGMA_GLAT.md#type-glat) | `GLattice.t` |
| val | [`ActionGenerators`](../sig/MAGMA_GLAT.md#val-actiongenerators) | `GLattice.t -> IntMat.t list` |
| val | [`AntisymmetricForms`](../sig/MAGMA_GLAT.md#val-antisymmetricforms) | `GLattice.t -> IntMat.t list` |
| val | [`BravaisDual`](../sig/MAGMA_GLAT.md#val-bravaisdual) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t -> (GLattice.t, unit) MathError.decision` |
| val | [`BravaisGroup`](../sig/MAGMA_GLAT.md#val-bravaisgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t -> (GLattice.t, unit) MathError.decision` |
| val | [`Dimension`](../sig/MAGMA_GLAT.md#val-dimension) | `GLattice.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_GLAT.md#val-directsum) | `GLattice.t * GLattice.t -> GLattice.t` |
| val | [`Dual`](../sig/MAGMA_GLAT.md#val-dual) | `GLattice.t -> GLattice.t` |
| val | [`EndomorphismRing`](../sig/MAGMA_GLAT.md#val-endomorphismring) | `GLattice.t -> IntMat.t list` |
| val | [`ExteriorSquare`](../sig/MAGMA_GLAT.md#val-exteriorsquare) | `GLattice.t -> GLattice.t` |
| val | [`FromGram`](../sig/MAGMA_GLAT.md#val-fromgram) | `IntMat.t -> GLattice.t` |
| val | [`FromLattice`](../sig/MAGMA_GLAT.md#val-fromlattice) | `LatticeExt.t -> GLattice.t` |
| val | [`GIsomClasses`](../sig/MAGMA_GLAT.md#val-gisomclasses) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> IntInf.int list -> GLattice.t -> ((IntMat.t * GLattice.t) list, (IntMat.t * GLattice.t) list) MathError.decision` |
| val | [`GLattice`](../sig/MAGMA_GLAT.md#val-glattice) | `IntMat.t list -> GLattice.t` |
| val | [`GLatticeWithForm`](../sig/MAGMA_GLAT.md#val-glatticewithform) | `IntMat.t list * IntMat.t -> GLattice.t` |
| val | [`GramMatrix`](../sig/MAGMA_GLAT.md#val-grammatrix) | `GLattice.t -> IntMat.t option` |
| val | [`GroupElements`](../sig/MAGMA_GLAT.md#val-groupelements) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t -> (IntMat.t list, IntMat.t list) MathError.decision` |
| val | [`Hom`](../sig/MAGMA_GLAT.md#val-hom) | `GLattice.t * GLattice.t -> IntMat.t list` |
| val | [`InvariantForms`](../sig/MAGMA_GLAT.md#val-invariantforms) | `GLattice.t -> IntMat.t list` |
| val | [`IsBravaisGroup`](../sig/MAGMA_GLAT.md#val-isbravaisgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t -> (bool, unit) MathError.decision` |
| val | [`IsGLZConjugate`](../sig/MAGMA_GLAT.md#val-isglzconjugate) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t * GLattice.t -> (IntMat.t option, unit) MathError.decision` |
| val | [`IsIsomorphic`](../sig/MAGMA_GLAT.md#val-isisomorphic) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t * GLattice.t -> (IntMat.t option, unit) MathError.decision` |
| val | [`MaximalSublattices`](../sig/MAGMA_GLAT.md#val-maximalsublattices) | `IntInf.int -> GLattice.t -> (IntMat.t * GLattice.t) list` |
| val | [`MinimalSuperlattices`](../sig/MAGMA_GLAT.md#val-minimalsuperlattices) | `IntInf.int -> GLattice.t -> (IntMat.t * GLattice.t) list` |
| val | [`NaturalGModule`](../sig/MAGMA_GLAT.md#val-naturalgmodule) | `MatGroupQZ.int_mat_group -> GLattice.t` |
| val | [`Order`](../sig/MAGMA_GLAT.md#val-order) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t -> (IntInf.int, unit) MathError.decision` |
| val | [`PermutationModuleZ`](../sig/MAGMA_GLAT.md#val-permutationmodulez) | `PermGroup.t -> GLattice.t` |
| val | [`PositiveDefiniteForm`](../sig/MAGMA_GLAT.md#val-positivedefiniteform) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> GLattice.t -> (IntMat.t, unit) MathError.decision` |
| val | [`SublatticeFromBasis`](../sig/MAGMA_GLAT.md#val-sublatticefrombasis) | `GLattice.t * IntMat.t -> GLattice.t` |
| val | [`Sublattices`](../sig/MAGMA_GLAT.md#val-sublattices) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> IntInf.int list -> GLattice.t -> ((IntMat.t * GLattice.t) list, (IntMat.t * GLattice.t) list) MathError.decision` |
| val | [`SymmetricForms`](../sig/MAGMA_GLAT.md#val-symmetricforms) | `GLattice.t -> IntMat.t list` |
| val | [`SymmetricSquare`](../sig/MAGMA_GLAT.md#val-symmetricsquare) | `GLattice.t -> GLattice.t` |
| val | [`TensorProduct`](../sig/MAGMA_GLAT.md#val-tensorproduct) | `GLattice.t * GLattice.t -> GLattice.t` |
| val | [`ToMatGroup`](../sig/MAGMA_GLAT.md#val-tomatgroup) | `GLattice.t -> MatGroupQZ.int_mat_group` |
| val | [`TrivialGLattice`](../sig/MAGMA_GLAT.md#val-trivialglattice) | `int -> GLattice.t` |
| val | [`ZClasses`](../sig/MAGMA_GLAT.md#val-zclasses) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> IntInf.int list -> GLattice.t -> ((IntMat.t * GLattice.t) list, (IntMat.t * GLattice.t) list) MathError.decision` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad.sml; do not edit.</sub>
