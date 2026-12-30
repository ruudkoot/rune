# structure MagmaCodeAdd

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCodeAdd**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CODE_ADD`](../sig/MAGMA_CODE_ADD.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

## Synopsis

```sml
structure MagmaCodeAdd :> MAGMA_CODE_ADD where type code = AddCode.t
```

Magma V2.30 typed Additive Codes compatibility facade (`H170`).

## Members

What each means is on [`MAGMA_CODE_ADD`](../sig/MAGMA_CODE_ADD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`aut_group`](../sig/MAGMA_CODE_ADD.md#type-aut_group) | `{generators : Perm.t list, orbits : int list list, order : IntInf.int}` |
| type | [`code`](../sig/MAGMA_CODE_ADD.md#type-code) | `AddCode.t` |
| type | [`codeword`](../sig/MAGMA_CODE_ADD.md#type-codeword) | `FiniteField.elt vector` |
| type | [`inner_product`](../sig/MAGMA_CODE_ADD.md#type-inner_product) | `AddCode.inner_product` |
| type | [`min_weight_partial`](../sig/MAGMA_CODE_ADD.md#type-min_weight_partial) | `{bestWitness : codeword option, nodesVisited : int, upperBound : int}` |
| type | [`min_weight_result`](../sig/MAGMA_CODE_ADD.md#type-min_weight_result) | `{distance : int, witness : codeword option}` |
| type | [`weight_dist`](../sig/MAGMA_CODE_ADD.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`AdditiveCode`](../sig/MAGMA_CODE_ADD.md#val-additivecode) | `{baseField : FiniteField.field, extField : FiniteField.field, gens : codeword list, length : int} -> AddCode.t` |
| val | [`BaseField`](../sig/MAGMA_CODE_ADD.md#val-basefield) | `AddCode.t -> FiniteField.field` |
| val | [`BaseMatrix`](../sig/MAGMA_CODE_ADD.md#val-basematrix) | `AddCode.t -> codeword vector` |
| val | [`Cardinality`](../sig/MAGMA_CODE_ADD.md#val-cardinality) | `AddCode.t -> IntInf.int` |
| val | [`Dual`](../sig/MAGMA_CODE_ADD.md#val-dual) | `AddCode.inner_product * AddCode.t -> AddCode.t` |
| val | [`Equal`](../sig/MAGMA_CODE_ADD.md#val-equal) | `AddCode.t * AddCode.t -> bool` |
| val | [`ExtensionDegree`](../sig/MAGMA_CODE_ADD.md#val-extensiondegree) | `AddCode.t -> int` |
| val | [`ExtensionField`](../sig/MAGMA_CODE_ADD.md#val-extensionfield) | `AddCode.t -> FiniteField.field` |
| val | [`FromLinearCode`](../sig/MAGMA_CODE_ADD.md#val-fromlinearcode) | `FiniteField.field * LinCode.t -> AddCode.t` |
| val | [`GeneratorMatrix`](../sig/MAGMA_CODE_ADD.md#val-generatormatrix) | `AddCode.t -> codeword vector` |
| val | [`HermitianDual`](../sig/MAGMA_CODE_ADD.md#val-hermitiandual) | `AddCode.t -> AddCode.t` |
| val | [`InnerProduct`](../sig/MAGMA_CODE_ADD.md#val-innerproduct) | `AddCode.t * AddCode.inner_product * codeword * codeword -> FiniteField.elt` |
| val | [`IsSelfDual`](../sig/MAGMA_CODE_ADD.md#val-isselfdual) | `AddCode.inner_product * AddCode.t -> bool` |
| val | [`IsSelfOrthogonal`](../sig/MAGMA_CODE_ADD.md#val-isselforthogonal) | `AddCode.inner_product * AddCode.t -> bool` |
| val | [`IsSubcode`](../sig/MAGMA_CODE_ADD.md#val-issubcode) | `AddCode.t * AddCode.t -> bool` |
| val | [`KDimension`](../sig/MAGMA_CODE_ADD.md#val-kdimension) | `AddCode.t -> int` |
| val | [`Length`](../sig/MAGMA_CODE_ADD.md#val-length) | `AddCode.t -> int` |
| val | [`Member`](../sig/MAGMA_CODE_ADD.md#val-member) | `AddCode.t * codeword -> bool` |
| val | [`MinimumWeight`](../sig/MAGMA_CODE_ADD.md#val-minimumweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> AddCode.t -> (min_weight_result, min_weight_partial) MathError.decision` |
| val | [`PermutationGroup`](../sig/MAGMA_CODE_ADD.md#val-permutationgroup) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> AddCode.t -> aut_group` |
| val | [`SymplecticDual`](../sig/MAGMA_CODE_ADD.md#val-symplecticdual) | `AddCode.t -> AddCode.t` |
| val | [`TraceDual`](../sig/MAGMA_CODE_ADD.md#val-tracedual) | `AddCode.t -> AddCode.t` |
| val | [`Weight`](../sig/MAGMA_CODE_ADD.md#val-weight) | `codeword -> int` |
| val | [`WeightDistribution`](../sig/MAGMA_CODE_ADD.md#val-weightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> AddCode.t -> weight_dist` |
| val | [`WeightEnumerator`](../sig/MAGMA_CODE_ADD.md#val-weightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> AddCode.t -> IntPoly.t` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp.sml; do not edit.</sub>
