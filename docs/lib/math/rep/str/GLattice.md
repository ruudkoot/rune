# structure GLattice

[Representation Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GLattice**

|  |  |
| --- | --- |
| Signature | [`G_LATTICE`](../sig/G_LATTICE.md) |
| Status | required |
| Members | 36 |
| Tests | not listed |
| Source | [lib/math/rep/g\_lattice.sml](../../../../../lib/math/rep/g_lattice.sml) |

## Synopsis

```sml
structure GLattice :> G_LATTICE
```

## Members

What each means is on [`G_LATTICE`](../sig/G_LATTICE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`t`](../sig/G_LATTICE.md#type-t) | *a type of its own* |
| val | [`bravaisDual`](../sig/G_LATTICE.md#val-bravaisdual) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t -> (t, unit) MathError.decision` |
| val | [`bravaisGroup`](../sig/G_LATTICE.md#val-bravaisgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t -> (t, unit) MathError.decision` |
| val | [`centeredSublattices`](../sig/G_LATTICE.md#val-centeredsublattices) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> IntInf.int list -> t -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision` |
| val | [`dimension`](../sig/G_LATTICE.md#val-dimension) | `t -> int` |
| val | [`directSum`](../sig/G_LATTICE.md#val-directsum) | `t * t -> t` |
| val | [`dual`](../sig/G_LATTICE.md#val-dual) | `t -> t` |
| val | [`endomorphismRing`](../sig/G_LATTICE.md#val-endomorphismring) | `t -> IntMat.t list` |
| val | [`exteriorSquare`](../sig/G_LATTICE.md#val-exteriorsquare) | `t -> t` |
| val | [`fromGenerators`](../sig/G_LATTICE.md#val-fromgenerators) | `IntMat.t list -> t` |
| val | [`fromGeneratorsWithForm`](../sig/G_LATTICE.md#val-fromgeneratorswithform) | `IntMat.t list * IntMat.t -> t` |
| val | [`fromGram`](../sig/G_LATTICE.md#val-fromgram) | `IntMat.t -> t` |
| val | [`fromLattice`](../sig/G_LATTICE.md#val-fromlattice) | `LatticeExt.t -> t` |
| val | [`fromPermGroup`](../sig/G_LATTICE.md#val-frompermgroup) | `PermGroup.t -> t` |
| val | [`gIsomRepresentatives`](../sig/G_LATTICE.md#val-gisomrepresentatives) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> IntInf.int list -> t -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision` |
| val | [`generators`](../sig/G_LATTICE.md#val-generators) | `t -> IntMat.t list` |
| val | [`gramMatrix`](../sig/G_LATTICE.md#val-grammatrix) | `t -> IntMat.t option` |
| val | [`groupElements`](../sig/G_LATTICE.md#val-groupelements) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t -> (IntMat.t list, IntMat.t list) MathError.decision` |
| val | [`groupOrder`](../sig/G_LATTICE.md#val-grouporder) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t -> (IntInf.int, unit) MathError.decision` |
| val | [`homSpace`](../sig/G_LATTICE.md#val-homspace) | `t * t -> IntMat.t list` |
| val | [`invariantForms`](../sig/G_LATTICE.md#val-invariantforms) | `t -> IntMat.t list` |
| val | [`isBravaisGroup`](../sig/G_LATTICE.md#val-isbravaisgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t -> (bool, unit) MathError.decision` |
| val | [`isGIsomorphic`](../sig/G_LATTICE.md#val-isgisomorphic) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t * t -> (IntMat.t option, unit) MathError.decision` |
| val | [`isZClassEquivalent`](../sig/G_LATTICE.md#val-iszclassequivalent) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t * t -> (IntMat.t option, unit) MathError.decision` |
| val | [`maximalSublattices`](../sig/G_LATTICE.md#val-maximalsublattices) | `IntInf.int -> t -> (IntMat.t * t) list` |
| val | [`minimalSuperlattices`](../sig/G_LATTICE.md#val-minimalsuperlattices) | `IntInf.int -> t -> (IntMat.t * t) list` |
| val | [`natural`](../sig/G_LATTICE.md#val-natural) | `MatGroupQZ.int_mat_group -> t` |
| val | [`positiveDefiniteForm`](../sig/G_LATTICE.md#val-positivedefiniteform) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> t -> (IntMat.t, unit) MathError.decision` |
| val | [`skewInvariantForms`](../sig/G_LATTICE.md#val-skewinvariantforms) | `t -> IntMat.t list` |
| val | [`sublatticeFromBasis`](../sig/G_LATTICE.md#val-sublatticefrombasis) | `t * IntMat.t -> t` |
| val | [`symInvariantForms`](../sig/G_LATTICE.md#val-syminvariantforms) | `t -> IntMat.t list` |
| val | [`symmetricSquare`](../sig/G_LATTICE.md#val-symmetricsquare) | `t -> t` |
| val | [`tensorProduct`](../sig/G_LATTICE.md#val-tensorproduct) | `t * t -> t` |
| val | [`toMatGroup`](../sig/G_LATTICE.md#val-tomatgroup) | `t -> MatGroupQZ.int_mat_group` |
| val | [`trivial`](../sig/G_LATTICE.md#val-trivial) | `int -> t` |
| val | [`zClassRepresentatives`](../sig/G_LATTICE.md#val-zclassrepresentatives) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int} -> IntInf.int list -> t -> ((IntMat.t * t) list, (IntMat.t * t) list) MathError.decision` |

---

<sub>Generated by runedoc from lib/math/rep/g\_lattice.sml; do not edit.</sub>
