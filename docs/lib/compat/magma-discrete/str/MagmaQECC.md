# structure MagmaQECC

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaQECC**

|  |  |
| --- | --- |
| Signature | [`MAGMA_QECC`](../sig/MAGMA_QECC.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

## Synopsis

```sml
structure MagmaQECC :> MAGMA_QECC where type code = QuantumCode.t
```

Magma V2.30 typed Quantum Codes compatibility facade (`H171`).

## Members

What each means is on [`MAGMA_QECC`](../sig/MAGMA_QECC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bkqc_entry`](../sig/MAGMA_QECC.md#type-bkqc_entry) | `{dMax : int, dMin : int, k : int, n : int, q : IntInf.int}` |
| type | [`code`](../sig/MAGMA_QECC.md#type-code) | `QuantumCode.t` |
| type | [`min_dist_partial`](../sig/MAGMA_QECC.md#type-min_dist_partial) | `{bestWitness : pauli_vec option, lowerBound : int, nodesVisited : int, upperBound : int}` |
| type | [`min_dist_result`](../sig/MAGMA_QECC.md#type-min_dist_result) | `{distance : int, isPure : bool, witness : pauli_vec option}` |
| type | [`pauli_vec`](../sig/MAGMA_QECC.md#type-pauli_vec) | `poly * poly` |
| type | [`poly`](../sig/MAGMA_QECC.md#type-poly) | `FiniteField.elt vector` |
| type | [`quantum_weight_dist`](../sig/MAGMA_QECC.md#type-quantum_weight_dist) | `{aDist : weight_dist, bDist : weight_dist}` |
| type | [`weight_dist`](../sig/MAGMA_QECC.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`BKQC`](../sig/MAGMA_QECC.md#val-bkqc) | `IntInf.int * int * int -> bkqc_entry` |
| val | [`BaseField`](../sig/MAGMA_QECC.md#val-basefield) | `QuantumCode.t -> FiniteField.field` |
| val | [`CSSCode`](../sig/MAGMA_QECC.md#val-csscode) | `LinCode.t * LinCode.t -> QuantumCode.t` |
| val | [`CSSCodeFromDualOrthogonal`](../sig/MAGMA_QECC.md#val-csscodefromdualorthogonal) | `LinCode.t -> QuantumCode.t` |
| val | [`Dimension`](../sig/MAGMA_QECC.md#val-dimension) | `QuantumCode.t -> int` |
| val | [`FiveQubitCode`](../sig/MAGMA_QECC.md#val-fivequbitcode) | `unit -> QuantumCode.t` |
| val | [`FromAdditiveCode`](../sig/MAGMA_QECC.md#val-fromadditivecode) | `AddCode.t -> QuantumCode.t` |
| val | [`GolayQuantumCode`](../sig/MAGMA_QECC.md#val-golayquantumcode) | `unit -> QuantumCode.t` |
| val | [`InNormalizer`](../sig/MAGMA_QECC.md#val-innormalizer) | `QuantumCode.t * pauli_vec -> bool` |
| val | [`InStabilizer`](../sig/MAGMA_QECC.md#val-instabilizer) | `QuantumCode.t * pauli_vec -> bool` |
| val | [`IsCSS`](../sig/MAGMA_QECC.md#val-iscss) | `QuantumCode.t -> bool` |
| val | [`IsCommuting`](../sig/MAGMA_QECC.md#val-iscommuting) | `FiniteField.field * poly vector * poly vector -> bool` |
| val | [`Length`](../sig/MAGMA_QECC.md#val-length) | `QuantumCode.t -> int` |
| val | [`MinimumWeight`](../sig/MAGMA_QECC.md#val-minimumweight) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> QuantumCode.t -> (min_dist_result, min_dist_partial) MathError.decision` |
| val | [`NormalizerCode`](../sig/MAGMA_QECC.md#val-normalizercode) | `QuantumCode.t -> poly vector * poly vector` |
| val | [`QuantumCode`](../sig/MAGMA_QECC.md#val-quantumcode) | `FiniteField.field * poly vector * poly vector -> QuantumCode.t` |
| val | [`QuantumHammingBound`](../sig/MAGMA_QECC.md#val-quantumhammingbound) | `IntInf.int * int * int -> int` |
| val | [`QuantumMacWilliams`](../sig/MAGMA_QECC.md#val-quantummacwilliams) | `{aDist : weight_dist, length : int, q : IntInf.int, stabilizerCard : IntInf.int} -> weight_dist` |
| val | [`QuantumQuasiCyclicCode`](../sig/MAGMA_QECC.md#val-quantumquasicycliccode) | `{circulantSize : int, field : FiniteField.field, polyA : poly, polyB : poly} -> QuantumCode.t` |
| val | [`QuantumSingletonBound`](../sig/MAGMA_QECC.md#val-quantumsingletonbound) | `int * int -> int` |
| val | [`QuantumWeightEnumerator`](../sig/MAGMA_QECC.md#val-quantumweightenumerator) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> QuantumCode.t -> IntPoly.t * IntPoly.t` |
| val | [`ShorCode`](../sig/MAGMA_QECC.md#val-shorcode) | `unit -> QuantumCode.t` |
| val | [`StabilizerMatrix`](../sig/MAGMA_QECC.md#val-stabilizermatrix) | `QuantumCode.t -> poly vector * poly vector` |
| val | [`StabilizerRank`](../sig/MAGMA_QECC.md#val-stabilizerrank) | `QuantumCode.t -> int` |
| val | [`SteaneCode`](../sig/MAGMA_QECC.md#val-steanecode) | `unit -> QuantumCode.t` |
| val | [`SurfaceCode`](../sig/MAGMA_QECC.md#val-surfacecode) | `int -> QuantumCode.t` |
| val | [`SymplecticInnerProduct`](../sig/MAGMA_QECC.md#val-symplecticinnerproduct) | `FiniteField.field * pauli_vec * pauli_vec -> FiniteField.elt` |
| val | [`SymplecticWeight`](../sig/MAGMA_QECC.md#val-symplecticweight) | `pauli_vec -> int` |
| val | [`ToAdditiveCode`](../sig/MAGMA_QECC.md#val-toadditivecode) | `QuantumCode.t -> AddCode.t` |
| val | [`ToricCode`](../sig/MAGMA_QECC.md#val-toriccode) | `int -> QuantumCode.t` |
| val | [`WeightDistribution`](../sig/MAGMA_QECC.md#val-weightdistribution) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> QuantumCode.t -> quantum_weight_dist` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp.sml; do not edit.</sub>
