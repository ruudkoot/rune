# structure MagmaCodeLDPC

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaCodeLDPC**

|  |  |
| --- | --- |
| Signature | [`MAGMA_CODE_LDPC`](../sig/MAGMA_CODE_LDPC.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../../lib/compat/magma/discrete/magma_code_lp.sml) |

## Synopsis

```sml
structure MagmaCodeLDPC :> MAGMA_CODE_LDPC where type code = LdpcCode.t
```

Magma V2.30 typed LDPC Codes compatibility facade (`H167`).

## Members

What each means is on [`MAGMA_CODE_LDPC`](../sig/MAGMA_CODE_LDPC.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bp_result`](../sig/MAGMA_CODE_LDPC.md#type-bp_result) | `{codeword : bool vector, converged : bool, iterations : int, syndromeWeight : int}` |
| type | [`code`](../sig/MAGMA_CODE_LDPC.md#type-code) | `LdpcCode.t` |
| type | [`degree_dist`](../sig/MAGMA_CODE_LDPC.md#type-degree_dist) | `{checkDegrees : (int * int) list, varDegrees : (int * int) list}` |
| val | [`BSCLlrs`](../sig/MAGMA_CODE_LDPC.md#val-bscllrs) | `{crossover : real, received : bool vector} -> real vector` |
| val | [`DegreeDistribution`](../sig/MAGMA_CODE_LDPC.md#val-degreedistribution) | `LdpcCode.t -> degree_dist` |
| val | [`DesignRate`](../sig/MAGMA_CODE_LDPC.md#val-designrate) | `LdpcCode.t -> Rational.t` |
| val | [`ExactRank`](../sig/MAGMA_CODE_LDPC.md#val-exactrank) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> LdpcCode.t -> int` |
| val | [`FromTriplets`](../sig/MAGMA_CODE_LDPC.md#val-fromtriplets) | `{cols : int, ones : (int * int) list, rows : int} -> LdpcCode.t` |
| val | [`GallagerCode`](../sig/MAGMA_CODE_LDPC.md#val-gallagercode) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> {colWeight : int, n : int, rowWeight : int, seed : Word64.word} -> LdpcCode.t` |
| val | [`IsCodeword`](../sig/MAGMA_CODE_LDPC.md#val-iscodeword) | `LdpcCode.t * bool vector -> bool` |
| val | [`LDPCCode`](../sig/MAGMA_CODE_LDPC.md#val-ldpccode) | `bool SparseExactCore.csr -> LdpcCode.t` |
| val | [`LDPCDecode`](../sig/MAGMA_CODE_LDPC.md#val-ldpcdecode) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> LdpcCode.t * real vector -> bp_result` |
| val | [`LDPCDecodeMinSum`](../sig/MAGMA_CODE_LDPC.md#val-ldpcdecodeminsum) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> {scale : real} -> LdpcCode.t * real vector -> bp_result` |
| val | [`LDPCDensity`](../sig/MAGMA_CODE_LDPC.md#val-ldpcdensity) | `LdpcCode.t -> Rational.t` |
| val | [`LDPCGirth`](../sig/MAGMA_CODE_LDPC.md#val-ldpcgirth) | `LdpcCode.t -> int option` |
| val | [`Length`](../sig/MAGMA_CODE_LDPC.md#val-length) | `LdpcCode.t -> int` |
| val | [`MargulisCode`](../sig/MAGMA_CODE_LDPC.md#val-marguliscode) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> int -> LdpcCode.t` |
| val | [`NumberOfChecks`](../sig/MAGMA_CODE_LDPC.md#val-numberofchecks) | `LdpcCode.t -> int` |
| val | [`NumberOfNonZeroEntries`](../sig/MAGMA_CODE_LDPC.md#val-numberofnonzeroentries) | `LdpcCode.t -> int` |
| val | [`ParityCheckMatrix`](../sig/MAGMA_CODE_LDPC.md#val-paritycheckmatrix) | `LdpcCode.t -> bool SparseExactCore.csr` |
| val | [`QuasiCyclicCode`](../sig/MAGMA_CODE_LDPC.md#val-quasicycliccode) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> {circulantSize : int, shifts : int option vector vector} -> LdpcCode.t` |
| val | [`Syndrome`](../sig/MAGMA_CODE_LDPC.md#val-syndrome) | `LdpcCode.t * bool vector -> bool vector` |
| val | [`TannerGraph`](../sig/MAGMA_CODE_LDPC.md#val-tannergraph) | `LdpcCode.t -> GraphCsr.t` |
| val | [`ToLinearCode`](../sig/MAGMA_CODE_LDPC.md#val-tolinearcode) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBpIters : int, maxCodewords : int, maxMinWeightNodes : int} -> LdpcCode.t -> LinCode.t` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_code\_lp.sml; do not edit.</sub>
