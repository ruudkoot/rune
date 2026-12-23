# structure SparseLinAlg

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **SparseLinAlg**

|  |  |
| --- | --- |
| Signature | [`SPARSE_LIN_ALG`](../sig/SPARSE_LIN_ALG.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/float/sparse\_linalg.sml](../../../../../lib/math/float/sparse_linalg.sml) |

## Synopsis

```sml
structure SparseLinAlg :> SPARSE_LIN_ALG
```

Sparse CSR matrices, preconditioned Conjugate Gradient, RCM-ordered sparse
LDL^T direct solver, Thick-Restart Lanczos symmetric eigensolver, and
power iteration.

## Members

What each means is on [`SPARSE_LIN_ALG`](../sig/SPARSE_LIN_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cg_options`](../sig/SPARSE_LIN_ALG.md#type-cg_options) | `{maxIter : int, precond : precond, tol : real}` |
| type | [`cg_result`](../sig/SPARSE_LIN_ALG.md#type-cg_result) | `{converged : bool, iterations : int, residualNorm : real, solution : real vector}` |
| type | [`csr_mat`](../sig/SPARSE_LIN_ALG.md#type-csr_mat) | *a type of its own* |
| type | [`eigen_options`](../sig/SPARSE_LIN_ALG.md#type-eigen_options) | `{k : int, maxIter : int, seed : Word64.word, tol : real}` |
| type | [`eigen_result`](../sig/SPARSE_LIN_ALG.md#type-eigen_result) | `{converged : bool, values : real vector, vectors : real vector vector}` |
| datatype | [`precond`](../sig/SPARSE_LIN_ALG.md#type-precond) | `PrecondNone` &#124; `PrecondJacobi` &#124; `PrecondSsor` &#124; `PrecondIc0` |
| type | [`spd_factor`](../sig/SPARSE_LIN_ALG.md#type-spd_factor) | *a type of its own* |
| val | [`colIdx`](../sig/SPARSE_LIN_ALG.md#val-colidx) | `csr_mat -> int vector` |
| val | [`colNormsSq`](../sig/SPARSE_LIN_ALG.md#val-colnormssq) | `csr_mat -> real Tensor.t` |
| val | [`cols`](../sig/SPARSE_LIN_ALG.md#val-cols) | `csr_mat -> int` |
| val | [`diag`](../sig/SPARSE_LIN_ALG.md#val-diag) | `csr_mat -> real vector` |
| val | [`factorSparseSpd`](../sig/SPARSE_LIN_ALG.md#val-factorsparsespd) | `csr_mat -> spd_factor` |
| val | [`fromCsr`](../sig/SPARSE_LIN_ALG.md#val-fromcsr) | `{colIdx : int vector, cols : int, rowPtr : int vector, rows : int, values : real vector} -> csr_mat` |
| val | [`fromCsrReal`](../sig/SPARSE_LIN_ALG.md#val-fromcsrreal) | `{colIdx : int vector, cols : int, rowPtr : int vector, rows : int, values : RealVector.vector} -> csr_mat` |
| val | [`fromTensor`](../sig/SPARSE_LIN_ALG.md#val-fromtensor) | `{tol : real} -> real Tensor.t -> csr_mat` |
| val | [`fromTriplets`](../sig/SPARSE_LIN_ALG.md#val-fromtriplets) | `{cols : int, entries : (int * int * real) list, rows : int} -> csr_mat` |
| val | [`logDetFactor`](../sig/SPARSE_LIN_ALG.md#val-logdetfactor) | `spd_factor -> real` |
| val | [`matMulDense`](../sig/SPARSE_LIN_ALG.md#val-matmuldense) | `csr_mat * real Tensor.t -> real Tensor.t` |
| val | [`matMulDenseT`](../sig/SPARSE_LIN_ALG.md#val-matmuldenset) | `csr_mat * real Tensor.t -> real Tensor.t` |
| val | [`matVec`](../sig/SPARSE_LIN_ALG.md#val-matvec) | `csr_mat * real vector -> real vector` |
| val | [`matVecT`](../sig/SPARSE_LIN_ALG.md#val-matvect) | `csr_mat * real vector -> real vector` |
| val | [`nnz`](../sig/SPARSE_LIN_ALG.md#val-nnz) | `csr_mat -> int` |
| val | [`powerIteration`](../sig/SPARSE_LIN_ALG.md#val-poweriteration) | `{maxIter : int, seed : Word64.word, tol : real} -> (real vector -> real vector) * int -> {converged : bool, iterations : int, value : real, vector : real vector}` |
| val | [`rcmOrder`](../sig/SPARSE_LIN_ALG.md#val-rcmorder) | `csr_mat -> int vector` |
| val | [`rowEntries`](../sig/SPARSE_LIN_ALG.md#val-rowentries) | `csr_mat * int -> (int * real) list` |
| val | [`rowPtr`](../sig/SPARSE_LIN_ALG.md#val-rowptr) | `csr_mat -> int vector` |
| val | [`rows`](../sig/SPARSE_LIN_ALG.md#val-rows) | `csr_mat -> int` |
| val | [`scaleCols`](../sig/SPARSE_LIN_ALG.md#val-scalecols) | `csr_mat * real Tensor.t -> csr_mat` |
| val | [`scaleRows`](../sig/SPARSE_LIN_ALG.md#val-scalerows) | `csr_mat * real Tensor.t -> csr_mat` |
| val | [`sliceRows`](../sig/SPARSE_LIN_ALG.md#val-slicerows) | `csr_mat * int vector -> csr_mat` |
| val | [`solveCg`](../sig/SPARSE_LIN_ALG.md#val-solvecg) | `cg_options -> csr_mat * real vector * real vector option -> cg_result` |
| val | [`solveFactor`](../sig/SPARSE_LIN_ALG.md#val-solvefactor) | `spd_factor * real vector -> real vector` |
| val | [`solveFactorMat`](../sig/SPARSE_LIN_ALG.md#val-solvefactormat) | `spd_factor * real Tensor.t -> real Tensor.t` |
| val | [`solveSparseSym`](../sig/SPARSE_LIN_ALG.md#val-solvesparsesym) | `csr_mat * real vector -> real vector` |
| val | [`symEigenLargest`](../sig/SPARSE_LIN_ALG.md#val-symeigenlargest) | `eigen_options -> csr_mat -> eigen_result` |
| val | [`symEigenSmallest`](../sig/SPARSE_LIN_ALG.md#val-symeigensmallest) | `eigen_options -> csr_mat -> eigen_result` |
| val | [`toTensor`](../sig/SPARSE_LIN_ALG.md#val-totensor) | `csr_mat -> real Tensor.t` |
| val | [`transpose`](../sig/SPARSE_LIN_ALG.md#val-transpose) | `csr_mat -> csr_mat` |
| val | [`valuesReal`](../sig/SPARSE_LIN_ALG.md#val-valuesreal) | `csr_mat -> RealVector.vector` |

---

<sub>Generated by runedoc from lib/math/float/sparse\_linalg.sml; do not edit.</sub>
