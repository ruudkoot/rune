# structure NagF12

[NAG Compatibility: Sparse Linear Algebra, FFT &amp; Wavelets](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagF12**

|  |  |
| --- | --- |
| Signature | [`NAG_F12`](../sig/NAG_F12.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/compat/nag/sparsefft/nag\_f12.sml](../../../../../lib/compat/nag/sparsefft/nag_f12.sml) |

## Synopsis

```sml
structure NagF12 :> NAG_F12
```

NAG Mark 31.1 Chapter F12 compatibility facade.

## Members

What each means is on [`NAG_F12`](../sig/NAG_F12.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`arnoldi_action`](../sig/NAG_F12.md#type-arnoldi_action) | `'a SparseEigen.arnoldi_action` |
| type | [`arnoldi_options`](../sig/NAG_F12.md#type-arnoldi_options) | `{generalized : bool, k : int, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, maxIter : int, n : int, ncv : int option, seed : Word64.word, sigma : {im : real, re : real} option, symmetric : bool, tol : real, which : SparseEigen.which_gen}` |
| type | [`arnoldi_response`](../sig/NAG_F12.md#type-arnoldi_response) | `'a SparseEigen.arnoldi_response` |
| type | [`arnoldi_state`](../sig/NAG_F12.md#type-arnoldi_state) | `'a SparseEigen.arnoldi_state` |
| type | [`eigs_options`](../sig/NAG_F12.md#type-eigs_options) | `{k : int, maxIter : int, ncv : int option, seed : Word64.word, sigma : {im : real, re : real} option, tol : real, which : SparseEigen.which_gen}` |
| type | [`eigs_result`](../sig/NAG_F12.md#type-eigs_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| type | [`eigsh_options`](../sig/NAG_F12.md#type-eigsh_options) | `{k : int, maxIter : int, mode : SparseEigen.gen_mode, ncv : int option, seed : Word64.word, tol : real, which : SparseEigen.which_sym}` |
| type | [`eigsh_result`](../sig/NAG_F12.md#type-eigsh_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : real Tensor.t, vectors : 'a Tensor.t}` |
| type | [`feast_action`](../sig/NAG_F12.md#type-feast_action) | `SparseEigen.feast_action` |
| type | [`feast_contour`](../sig/NAG_F12.md#type-feast_contour) | `SparseEigen.feast_contour` |
| type | [`feast_general_result`](../sig/NAG_F12.md#type-feast_general_result) | `{converged : bool, count : int, iterations : int, residuals : real Tensor.t, subspaceDim : int, values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| type | [`feast_hermitian_result`](../sig/NAG_F12.md#type-feast_hermitian_result) | `{converged : bool, count : int, iterations : int, residuals : real Tensor.t, subspaceDim : int, values : real Tensor.t, vectors : 'a Tensor.t}` |
| type | [`feast_options`](../sig/NAG_F12.md#type-feast_options) | `{adaptive : bool, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, linearSolver : SparseEigen.feast_linear_solver, m0 : int, maxIter : int, numNodes : int, quadrature : SparseEigen.feast_quadrature, seed : Word64.word, tol : real}` |
| type | [`feast_response`](../sig/NAG_F12.md#type-feast_response) | `SparseEigen.feast_response` |
| type | [`feast_state`](../sig/NAG_F12.md#type-feast_state) | `SparseEigen.feast_state` |
| type | [`pep_options`](../sig/NAG_F12.md#type-pep_options) | `{k : int, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, maxIter : int, ncv : int option, seed : Word64.word, solver : SparseEigen.pep_solver, tol : real, which : SparseEigen.which_gen}` |
| type | [`pep_result`](../sig/NAG_F12.md#type-pep_result) | `{backwardErrors : real Tensor.t, converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| type | [`svds_options`](../sig/NAG_F12.md#type-svds_options) | `{k : int, maxIter : int, ncv : int option, seed : Word64.word, tol : real, which : SparseEigen.svd_which}` |
| type | [`svds_result`](../sig/NAG_F12.md#type-svds_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |
| val | [`f12aa`](../sig/NAG_F12.md#val-f12aa) | `eigsh_options` |
| val | [`f12ab`](../sig/NAG_F12.md#val-f12ab) | `eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result` |
| val | [`f12ac`](../sig/NAG_F12.md#val-f12ac) | `arnoldi_options -> 'a TensorDtype.dtype -> 'a SparseEigen.arnoldi_action` |
| val | [`f12ad`](../sig/NAG_F12.md#val-f12ad) | `'a SparseEigen.arnoldi_state -> 'a SparseEigen.arnoldi_response -> 'a SparseEigen.arnoldi_action` |
| val | [`f12fa`](../sig/NAG_F12.md#val-f12fa) | `eigs_options` |
| val | [`f12fb`](../sig/NAG_F12.md#val-f12fb) | `eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> unit eigs_result` |
| val | [`f12fc`](../sig/NAG_F12.md#val-f12fc) | `arnoldi_options -> 'a TensorDtype.dtype -> 'a SparseEigen.arnoldi_action` |
| val | [`f12fd`](../sig/NAG_F12.md#val-f12fd) | `'a SparseEigen.arnoldi_state -> 'a SparseEigen.arnoldi_response -> 'a SparseEigen.arnoldi_action` |
| val | [`f12fe`](../sig/NAG_F12.md#val-f12fe) | `svds_options -> 'a SparseMat.t -> 'a svds_result` |
| val | [`f12ja`](../sig/NAG_F12.md#val-f12ja) | `feast_options` |
| val | [`f12jb`](../sig/NAG_F12.md#val-f12jb) | `feast_options -> {a : 'a SparseMat.t, emax : real, emin : real} -> 'a feast_hermitian_result` |
| val | [`f12jc`](../sig/NAG_F12.md#val-f12jc) | `feast_options -> {contour : SparseEigen.feast_contour, generalized : bool, hermitian : bool, n : int} -> SparseEigen.feast_action` |
| val | [`f12jd`](../sig/NAG_F12.md#val-f12jd) | `SparseEigen.feast_state -> SparseEigen.feast_response -> SparseEigen.feast_action` |
| val | [`f12je`](../sig/NAG_F12.md#val-f12je) | `feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emax : real, emin : real} -> 'a feast_hermitian_result` |
| val | [`f12jf`](../sig/NAG_F12.md#val-f12jf) | `feast_options -> {a : 'a SparseMat.t, contour : SparseEigen.feast_contour} -> feast_general_result` |
| val | [`f12jg`](../sig/NAG_F12.md#val-f12jg) | `feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : SparseEigen.feast_contour} -> feast_general_result` |
| val | [`f12ka`](../sig/NAG_F12.md#val-f12ka) | `pep_options -> {c : 'a SparseMat.t, k : 'a SparseMat.t, m : 'a SparseMat.t} -> pep_result` |
| val | [`f12kb`](../sig/NAG_F12.md#val-f12kb) | `pep_options -> 'a SparseMat.t list -> pep_result` |
| val | [`nag_feast_default_opts`](../sig/NAG_F12.md#val-nag_feast_default_opts) | `feast_options` |
| val | [`nag_feast_gen_general`](../sig/NAG_F12.md#val-nag_feast_gen_general) | `feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : SparseEigen.feast_contour} -> feast_general_result` |
| val | [`nag_feast_gen_hermitian`](../sig/NAG_F12.md#val-nag_feast_gen_hermitian) | `feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emax : real, emin : real} -> 'a feast_hermitian_result` |
| val | [`nag_feast_general`](../sig/NAG_F12.md#val-nag_feast_general) | `feast_options -> {a : 'a SparseMat.t, contour : SparseEigen.feast_contour} -> feast_general_result` |
| val | [`nag_feast_hermitian`](../sig/NAG_F12.md#val-nag_feast_hermitian) | `feast_options -> {a : 'a SparseMat.t, emax : real, emin : real} -> 'a feast_hermitian_result` |
| val | [`nag_feast_rev_init`](../sig/NAG_F12.md#val-nag_feast_rev_init) | `feast_options -> {contour : SparseEigen.feast_contour, generalized : bool, hermitian : bool, n : int} -> SparseEigen.feast_action` |
| val | [`nag_feast_rev_step`](../sig/NAG_F12.md#val-nag_feast_rev_step) | `SparseEigen.feast_state -> SparseEigen.feast_response -> SparseEigen.feast_action` |
| val | [`nag_sparse_gen_arnoldi_init`](../sig/NAG_F12.md#val-nag_sparse_gen_arnoldi_init) | `arnoldi_options -> 'a TensorDtype.dtype -> 'a SparseEigen.arnoldi_action` |
| val | [`nag_sparse_gen_arnoldi_step`](../sig/NAG_F12.md#val-nag_sparse_gen_arnoldi_step) | `'a SparseEigen.arnoldi_state -> 'a SparseEigen.arnoldi_response -> 'a SparseEigen.arnoldi_action` |
| val | [`nag_sparse_gen_eig_opts`](../sig/NAG_F12.md#val-nag_sparse_gen_eig_opts) | `eigs_options` |
| val | [`nag_sparse_gen_eig_solve`](../sig/NAG_F12.md#val-nag_sparse_gen_eig_solve) | `eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> unit eigs_result` |
| val | [`nag_sparse_pep`](../sig/NAG_F12.md#val-nag_sparse_pep) | `pep_options -> 'a SparseMat.t list -> pep_result` |
| val | [`nag_sparse_qep`](../sig/NAG_F12.md#val-nag_sparse_qep) | `pep_options -> {c : 'a SparseMat.t, k : 'a SparseMat.t, m : 'a SparseMat.t} -> pep_result` |
| val | [`nag_sparse_svd`](../sig/NAG_F12.md#val-nag_sparse_svd) | `svds_options -> 'a SparseMat.t -> 'a svds_result` |
| val | [`nag_sparse_sym_arnoldi_init`](../sig/NAG_F12.md#val-nag_sparse_sym_arnoldi_init) | `arnoldi_options -> 'a TensorDtype.dtype -> 'a SparseEigen.arnoldi_action` |
| val | [`nag_sparse_sym_arnoldi_step`](../sig/NAG_F12.md#val-nag_sparse_sym_arnoldi_step) | `'a SparseEigen.arnoldi_state -> 'a SparseEigen.arnoldi_response -> 'a SparseEigen.arnoldi_action` |
| val | [`nag_sparse_sym_eig_opts`](../sig/NAG_F12.md#val-nag_sparse_sym_eig_opts) | `eigsh_options` |
| val | [`nag_sparse_sym_eig_solve`](../sig/NAG_F12.md#val-nag_sparse_sym_eig_solve) | `eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result` |

---

<sub>Generated by runedoc from lib/compat/nag/sparsefft/nag\_f12.sml; do not edit.</sub>
