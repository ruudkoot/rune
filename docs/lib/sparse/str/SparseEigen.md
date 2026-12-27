# structure SparseEigen

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **SparseEigen**

|  |  |
| --- | --- |
| Signature | [`SPARSE_EIGEN`](../sig/SPARSE_EIGEN.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/sparse/sparse\_eigen.sml](../../../../lib/sparse/sparse_eigen.sml) |

## Synopsis

```sml
structure SparseEigen :> SPARSE_EIGEN
```

Sparse symmetric/Hermitian eigensolvers ([`eigsh`](../sig/SPARSE_EIGEN.md#val-eigsh) Thick-Restart Lanczos and
[`lobpcg`](../sig/SPARSE_EIGEN.md#val-lobpcg)), general non-symmetric Krylov-Schur eigensolver ([`eigs`](../sig/SPARSE_EIGEN.md#val-eigs)), and
sparse SVD ([`svds`](../sig/SPARSE_EIGEN.md#val-svds) Thick-Restart Golub-Kahan-Lanczos and [`svdsRandomized`](../sig/SPARSE_EIGEN.md#val-svdsrandomized)).

## Members

What each means is on [`SPARSE_EIGEN`](../sig/SPARSE_EIGEN.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`eigs_options`](../sig/SPARSE_EIGEN.md#type-eigs_options) | `{k : int, maxIter : int, ncv : int option, seed : Word64.word, sigma : {im : real, re : real} option, tol : real, which : which_gen}` |
| type | [`eigs_result`](../sig/SPARSE_EIGEN.md#type-eigs_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| type | [`eigsh_options`](../sig/SPARSE_EIGEN.md#type-eigsh_options) | `{k : int, maxIter : int, mode : gen_mode, ncv : int option, seed : Word64.word, tol : real, which : which_sym}` |
| type | [`eigsh_result`](../sig/SPARSE_EIGEN.md#type-eigsh_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : real Tensor.t, vectors : 'a Tensor.t}` |
| datatype | [`gen_mode`](../sig/SPARSE_EIGEN.md#type-gen_mode) | `ModeRegular` &#124; `ModeShiftInvert` &#124; `ModeBuckling` &#124; `ModeCayley` |
| type | [`lobpcg_options`](../sig/SPARSE_EIGEN.md#type-lobpcg_options) | `{k : int, largest : bool, maxIter : int, seed : Word64.word, tol : real}` |
| datatype | [`svd_which`](../sig/SPARSE_EIGEN.md#type-svd_which) | `SvdLargest` &#124; `SvdSmallest` |
| type | [`svds_options`](../sig/SPARSE_EIGEN.md#type-svds_options) | `{k : int, maxIter : int, ncv : int option, seed : Word64.word, tol : real, which : svd_which}` |
| type | [`svds_result`](../sig/SPARSE_EIGEN.md#type-svds_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |
| datatype | [`which_gen`](../sig/SPARSE_EIGEN.md#type-which_gen) | `LM` &#124; `SM` &#124; `LR` &#124; `SR` &#124; `LI` &#124; `SI` |
| datatype | [`which_sym`](../sig/SPARSE_EIGEN.md#type-which_sym) | `LargestMag` &#124; `SmallestMag` &#124; `LargestAlg` &#124; `SmallestAlg` &#124; `BothEnds` |
| val | [`defaultEigsOptions`](../sig/SPARSE_EIGEN.md#val-defaulteigsoptions) | `eigs_options` |
| val | [`defaultEigshOptions`](../sig/SPARSE_EIGEN.md#val-defaulteigshoptions) | `eigsh_options` |
| val | [`defaultLobpcgOptions`](../sig/SPARSE_EIGEN.md#val-defaultlobpcgoptions) | `lobpcg_options` |
| val | [`defaultSvdsOptions`](../sig/SPARSE_EIGEN.md#val-defaultsvdsoptions) | `svds_options` |
| val | [`eigs`](../sig/SPARSE_EIGEN.md#val-eigs) | `eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> unit eigs_result` |
| val | [`eigsOp`](../sig/SPARSE_EIGEN.md#val-eigsop) | `eigs_options -> {a : 'a LinearOp.t} -> unit eigs_result` |
| val | [`eigsh`](../sig/SPARSE_EIGEN.md#val-eigsh) | `eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result` |
| val | [`eigshOp`](../sig/SPARSE_EIGEN.md#val-eigshop) | `eigsh_options -> {a : 'a LinearOp.t, bOp : 'a LinearOp.t option} -> 'a eigsh_result` |
| val | [`inverseIteration`](../sig/SPARSE_EIGEN.md#val-inverseiteration) | `{maxIter : int, seed : Word64.word, shift : real, tol : real} -> 'a SparseMat.t -> {converged : bool, iterations : int, value : real, vector : 'a Tensor.t}` |
| val | [`lobpcg`](../sig/SPARSE_EIGEN.md#val-lobpcg) | `lobpcg_options -> {a : 'a LinearOp.t, b : 'a LinearOp.t option, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a eigsh_result` |
| val | [`powerIteration`](../sig/SPARSE_EIGEN.md#val-poweriteration) | `{maxIter : int, seed : Word64.word, tol : real} -> 'a LinearOp.t -> {converged : bool, iterations : int, value : real, vector : 'a Tensor.t}` |
| val | [`subspaceIteration`](../sig/SPARSE_EIGEN.md#val-subspaceiteration) | `{k : int, maxIter : int, seed : Word64.word, tol : real} -> 'a LinearOp.t -> 'a eigsh_result` |
| val | [`svds`](../sig/SPARSE_EIGEN.md#val-svds) | `svds_options -> 'a SparseMat.t -> 'a svds_result` |
| val | [`svdsOp`](../sig/SPARSE_EIGEN.md#val-svdsop) | `svds_options -> 'a LinearOp.t -> 'a svds_result` |
| val | [`svdsRandomized`](../sig/SPARSE_EIGEN.md#val-svdsrandomized) | `{k : int, nPowerIter : int, oversampling : int, seed : Word64.word} -> 'a SparseMat.t -> {s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |

---

<sub>Generated by runedoc from lib/sparse/sparse\_eigen.sml; do not edit.</sub>
