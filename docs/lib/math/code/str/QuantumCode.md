# structure QuantumCode

[Coding Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **QuantumCode**

|  |  |
| --- | --- |
| Signature | [`QUANTUM_CODE`](../sig/QUANTUM_CODE.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/code/quantum\_code.sml](../../../../../lib/math/code/quantum_code.sml) |

## Synopsis

```sml
structure QuantumCode :> QUANTUM_CODE
```

Quantum stabilizer error-correcting codes `[[n, k, d]]_q` via the
Calderbank-Rains-Shor-Sloane (CRSS) symplectic framework `(H_x | H_z)` and
additive `F_{q^2}` Hermitian view, CSS constructions, famous built-in
stabilizer codes, symplectic weight enumerators `(A(z), B(z))` with the
quantum MacWilliams identity, exact quantum minimum distance, and BKQC
bounds (Magma V2.30 Chapter `H171`).

## Members

What each means is on [`QUANTUM_CODE`](../sig/QUANTUM_CODE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bkqc_entry`](../sig/QUANTUM_CODE.md#type-bkqc_entry) | `{dMax : int, dMin : int, k : int, n : int, q : IntInf.int}` |
| type | [`min_dist_partial`](../sig/QUANTUM_CODE.md#type-min_dist_partial) | `{bestWitness : pauli_vec option, lowerBound : int, nodesVisited : int, upperBound : int}` |
| type | [`min_dist_result`](../sig/QUANTUM_CODE.md#type-min_dist_result) | `{distance : int, isPure : bool, witness : pauli_vec option}` |
| type | [`pauli_vec`](../sig/QUANTUM_CODE.md#type-pauli_vec) | `poly * poly` |
| type | [`poly`](../sig/QUANTUM_CODE.md#type-poly) | `FiniteField.elt vector` |
| type | [`quantum_weight_dist`](../sig/QUANTUM_CODE.md#type-quantum_weight_dist) | `{aDist : weight_dist, bDist : weight_dist}` |
| type | [`t`](../sig/QUANTUM_CODE.md#type-t) | *a type of its own* |
| type | [`weight_dist`](../sig/QUANTUM_CODE.md#type-weight_dist) | `(int * IntInf.int) list` |
| val | [`bkqcBounds`](../sig/QUANTUM_CODE.md#val-bkqcbounds) | `IntInf.int * int * int -> bkqc_entry` |
| val | [`cssCode`](../sig/QUANTUM_CODE.md#val-csscode) | `LinCode.t * LinCode.t -> t` |
| val | [`cssCodeFromDualOrthogonal`](../sig/QUANTUM_CODE.md#val-csscodefromdualorthogonal) | `LinCode.t -> t` |
| val | [`dimension`](../sig/QUANTUM_CODE.md#val-dimension) | `t -> int` |
| val | [`field`](../sig/QUANTUM_CODE.md#val-field) | `t -> FiniteField.field` |
| val | [`fiveQubitCode`](../sig/QUANTUM_CODE.md#val-fivequbitcode) | `unit -> t` |
| val | [`fromAdditiveCode`](../sig/QUANTUM_CODE.md#val-fromadditivecode) | `AddCode.t -> t` |
| val | [`fromStabilizer`](../sig/QUANTUM_CODE.md#val-fromstabilizer) | `FiniteField.field * poly vector * poly vector -> t` |
| val | [`golayQuantumCode`](../sig/QUANTUM_CODE.md#val-golayquantumcode) | `unit -> t` |
| val | [`inNormalizer`](../sig/QUANTUM_CODE.md#val-innormalizer) | `t * pauli_vec -> bool` |
| val | [`inStabilizer`](../sig/QUANTUM_CODE.md#val-instabilizer) | `t * pauli_vec -> bool` |
| val | [`isCommuting`](../sig/QUANTUM_CODE.md#val-iscommuting) | `FiniteField.field * poly vector * poly vector -> bool` |
| val | [`isCss`](../sig/QUANTUM_CODE.md#val-iscss) | `t -> bool` |
| val | [`length`](../sig/QUANTUM_CODE.md#val-length) | `t -> int` |
| val | [`minimumDistance`](../sig/QUANTUM_CODE.md#val-minimumdistance) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> (min_dist_result, min_dist_partial) MathError.decision` |
| val | [`normalizerMatrix`](../sig/QUANTUM_CODE.md#val-normalizermatrix) | `t -> poly vector * poly vector` |
| val | [`quantumHammingBound`](../sig/QUANTUM_CODE.md#val-quantumhammingbound) | `IntInf.int * int * int -> int` |
| val | [`quantumMacWilliams`](../sig/QUANTUM_CODE.md#val-quantummacwilliams) | `{aDist : weight_dist, length : int, q : IntInf.int, stabilizerCard : IntInf.int} -> weight_dist` |
| val | [`quantumSingletonBound`](../sig/QUANTUM_CODE.md#val-quantumsingletonbound) | `int * int -> int` |
| val | [`quasiCyclicQuantum`](../sig/QUANTUM_CODE.md#val-quasicyclicquantum) | `{circulantSize : int, field : FiniteField.field, polyA : poly, polyB : poly} -> t` |
| val | [`shorCode`](../sig/QUANTUM_CODE.md#val-shorcode) | `unit -> t` |
| val | [`stabilizerMatrix`](../sig/QUANTUM_CODE.md#val-stabilizermatrix) | `t -> poly vector * poly vector` |
| val | [`stabilizerRank`](../sig/QUANTUM_CODE.md#val-stabilizerrank) | `t -> int` |
| val | [`steaneCode`](../sig/QUANTUM_CODE.md#val-steanecode) | `unit -> t` |
| val | [`surfaceCode`](../sig/QUANTUM_CODE.md#val-surfacecode) | `int -> t` |
| val | [`symplecticInner`](../sig/QUANTUM_CODE.md#val-symplecticinner) | `FiniteField.field * pauli_vec * pauli_vec -> FiniteField.elt` |
| val | [`symplecticWeight`](../sig/QUANTUM_CODE.md#val-symplecticweight) | `pauli_vec -> int` |
| val | [`toAdditiveCode`](../sig/QUANTUM_CODE.md#val-toadditivecode) | `t -> AddCode.t` |
| val | [`toricCode`](../sig/QUANTUM_CODE.md#val-toriccode) | `int -> t` |
| val | [`weightDistributions`](../sig/QUANTUM_CODE.md#val-weightdistributions) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> quantum_weight_dist` |
| val | [`weightEnumerators`](../sig/QUANTUM_CODE.md#val-weightenumerators) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> t -> IntPoly.t * IntPoly.t` |

---

<sub>Generated by runedoc from lib/math/code/quantum\_code.sml; do not edit.</sub>
