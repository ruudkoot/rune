# structure SparseEigen

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **SparseEigen**

|  |  |
| --- | --- |
| Signature | [`SPARSE_EIGEN`](../sig/SPARSE_EIGEN.md) |
| Status | required |
| Members | 55 |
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
| datatype | [`arnoldi_action`](../sig/SPARSE_EIGEN.md#type-arnoldi_action) | `ArnoldiNeedOp` &#124; `ArnoldiNeedB` &#124; `ArnoldiDone` |
| type | [`arnoldi_options`](../sig/SPARSE_EIGEN.md#type-arnoldi_options) | `{generalized : bool, k : int, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, maxIter : int, n : int, ncv : int option, seed : Word64.word, sigma : {im : real, re : real} option, symmetric : bool, tol : real, which : which_gen}` |
| datatype | [`arnoldi_response`](../sig/SPARSE_EIGEN.md#type-arnoldi_response) | `ArnoldiOpResult` &#124; `ArnoldiBResult` |
| type | [`arnoldi_state`](../sig/SPARSE_EIGEN.md#type-arnoldi_state) | *a type of its own* |
| type | [`eigs_options`](../sig/SPARSE_EIGEN.md#type-eigs_options) | `{k : int, maxIter : int, ncv : int option, seed : Word64.word, sigma : {im : real, re : real} option, tol : real, which : which_gen}` |
| type | [`eigs_result`](../sig/SPARSE_EIGEN.md#type-eigs_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| type | [`eigsh_options`](../sig/SPARSE_EIGEN.md#type-eigsh_options) | `{k : int, maxIter : int, mode : gen_mode, ncv : int option, seed : Word64.word, tol : real, which : which_sym}` |
| type | [`eigsh_result`](../sig/SPARSE_EIGEN.md#type-eigsh_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : real Tensor.t, vectors : 'a Tensor.t}` |
| datatype | [`feast_action`](../sig/SPARSE_EIGEN.md#type-feast_action) | `FeastNeedFactorize` &#124; `FeastNeedSolve` &#124; `FeastNeedMatMulA` &#124; `FeastNeedMatMulB` &#124; `FeastDone` |
| datatype | [`feast_contour`](../sig/SPARSE_EIGEN.md#type-feast_contour) | `FeastInterval` &#124; `FeastEllipse` &#124; `FeastPolygon` |
| type | [`feast_general_result`](../sig/SPARSE_EIGEN.md#type-feast_general_result) | `{converged : bool, count : int, iterations : int, residuals : real Tensor.t, subspaceDim : int, values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| type | [`feast_hermitian_result`](../sig/SPARSE_EIGEN.md#type-feast_hermitian_result) | `{converged : bool, count : int, iterations : int, residuals : real Tensor.t, subspaceDim : int, values : real Tensor.t, vectors : 'a Tensor.t}` |
| datatype | [`feast_linear_solver`](../sig/SPARSE_EIGEN.md#type-feast_linear_solver) | `FeastDirectLu` &#124; `FeastDirectLdlt` &#124; `FeastIterative` |
| type | [`feast_options`](../sig/SPARSE_EIGEN.md#type-feast_options) | `{adaptive : bool, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, linearSolver : feast_linear_solver, m0 : int, maxIter : int, numNodes : int, quadrature : feast_quadrature, seed : Word64.word, tol : real}` |
| datatype | [`feast_quadrature`](../sig/SPARSE_EIGEN.md#type-feast_quadrature) | `FeastGaussLegendre` &#124; `FeastTrapezoidal` &#124; `FeastZolotarev` |
| datatype | [`feast_response`](../sig/SPARSE_EIGEN.md#type-feast_response) | `FeastFactorized` &#124; `FeastSolved` &#124; `FeastMatMulResult` |
| type | [`feast_state`](../sig/SPARSE_EIGEN.md#type-feast_state) | *a type of its own* |
| datatype | [`gen_mode`](../sig/SPARSE_EIGEN.md#type-gen_mode) | `ModeRegular` &#124; `ModeShiftInvert` &#124; `ModeBuckling` &#124; `ModeCayley` |
| type | [`lobpcg_options`](../sig/SPARSE_EIGEN.md#type-lobpcg_options) | `{k : int, largest : bool, maxIter : int, seed : Word64.word, tol : real}` |
| type | [`pep_options`](../sig/SPARSE_EIGEN.md#type-pep_options) | `{k : int, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, maxIter : int, ncv : int option, seed : Word64.word, solver : pep_solver, tol : real, which : which_gen}` |
| type | [`pep_result`](../sig/SPARSE_EIGEN.md#type-pep_result) | `{backwardErrors : real Tensor.t, converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, values : {im : real, re : real} Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| datatype | [`pep_solver`](../sig/SPARSE_EIGEN.md#type-pep_solver) | `PepShiftInvert` &#124; `PepFeast` |
| datatype | [`svd_which`](../sig/SPARSE_EIGEN.md#type-svd_which) | `SvdLargest` &#124; `SvdSmallest` |
| type | [`svds_options`](../sig/SPARSE_EIGEN.md#type-svds_options) | `{k : int, maxIter : int, ncv : int option, seed : Word64.word, tol : real, which : svd_which}` |
| type | [`svds_result`](../sig/SPARSE_EIGEN.md#type-svds_result) | `{converged : bool, iterations : int, nconv : int, residuals : real Tensor.t, s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |
| datatype | [`which_gen`](../sig/SPARSE_EIGEN.md#type-which_gen) | `LM` &#124; `SM` &#124; `LR` &#124; `SR` &#124; `LI` &#124; `SI` |
| datatype | [`which_sym`](../sig/SPARSE_EIGEN.md#type-which_sym) | `LargestMag` &#124; `SmallestMag` &#124; `LargestAlg` &#124; `SmallestAlg` &#124; `BothEnds` |
| val | [`arnoldiInit`](../sig/SPARSE_EIGEN.md#val-arnoldiinit) | `arnoldi_options -> 'a TensorDtype.dtype -> 'a arnoldi_action` |
| val | [`arnoldiStep`](../sig/SPARSE_EIGEN.md#val-arnoldistep) | `'a arnoldi_state -> 'a arnoldi_response -> 'a arnoldi_action` |
| val | [`defaultArnoldiOptions`](../sig/SPARSE_EIGEN.md#val-defaultarnoldioptions) | `int -> arnoldi_options` |
| val | [`defaultEigsOptions`](../sig/SPARSE_EIGEN.md#val-defaulteigsoptions) | `eigs_options` |
| val | [`defaultEigshOptions`](../sig/SPARSE_EIGEN.md#val-defaulteigshoptions) | `eigsh_options` |
| val | [`defaultFeastOptions`](../sig/SPARSE_EIGEN.md#val-defaultfeastoptions) | `feast_options` |
| val | [`defaultLobpcgOptions`](../sig/SPARSE_EIGEN.md#val-defaultlobpcgoptions) | `lobpcg_options` |
| val | [`defaultPepOptions`](../sig/SPARSE_EIGEN.md#val-defaultpepoptions) | `pep_options` |
| val | [`defaultSvdsOptions`](../sig/SPARSE_EIGEN.md#val-defaultsvdsoptions) | `svds_options` |
| val | [`eigs`](../sig/SPARSE_EIGEN.md#val-eigs) | `eigs_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> unit eigs_result` |
| val | [`eigsOp`](../sig/SPARSE_EIGEN.md#val-eigsop) | `eigs_options -> {a : 'a LinearOp.t} -> unit eigs_result` |
| val | [`eigsh`](../sig/SPARSE_EIGEN.md#val-eigsh) | `eigsh_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t option} -> 'a eigsh_result` |
| val | [`eigshOp`](../sig/SPARSE_EIGEN.md#val-eigshop) | `eigsh_options -> {a : 'a LinearOp.t, bOp : 'a LinearOp.t option} -> 'a eigsh_result` |
| val | [`feastGenGeneral`](../sig/SPARSE_EIGEN.md#val-feastgengeneral) | `feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, contour : feast_contour} -> feast_general_result` |
| val | [`feastGenHermitian`](../sig/SPARSE_EIGEN.md#val-feastgenhermitian) | `feast_options -> {a : 'a SparseMat.t, b : 'a SparseMat.t, emax : real, emin : real} -> 'a feast_hermitian_result` |
| val | [`feastGeneral`](../sig/SPARSE_EIGEN.md#val-feastgeneral) | `feast_options -> {a : 'a SparseMat.t, contour : feast_contour} -> feast_general_result` |
| val | [`feastHermitian`](../sig/SPARSE_EIGEN.md#val-feasthermitian) | `feast_options -> {a : 'a SparseMat.t, emax : real, emin : real} -> 'a feast_hermitian_result` |
| val | [`feastInit`](../sig/SPARSE_EIGEN.md#val-feastinit) | `feast_options -> {contour : feast_contour, generalized : bool, hermitian : bool, n : int} -> feast_action` |
| val | [`feastStep`](../sig/SPARSE_EIGEN.md#val-feaststep) | `feast_state -> feast_response -> feast_action` |
| val | [`inverseIteration`](../sig/SPARSE_EIGEN.md#val-inverseiteration) | `{maxIter : int, seed : Word64.word, shift : real, tol : real} -> 'a SparseMat.t -> {converged : bool, iterations : int, value : real, vector : 'a Tensor.t}` |
| val | [`lobpcg`](../sig/SPARSE_EIGEN.md#val-lobpcg) | `lobpcg_options -> {a : 'a LinearOp.t, b : 'a LinearOp.t option, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a eigsh_result` |
| val | [`powerIteration`](../sig/SPARSE_EIGEN.md#val-poweriteration) | `{maxIter : int, seed : Word64.word, tol : real} -> 'a LinearOp.t -> {converged : bool, iterations : int, value : real, vector : 'a Tensor.t}` |
| val | [`sparsePep`](../sig/SPARSE_EIGEN.md#val-sparsepep) | `pep_options -> 'a SparseMat.t list -> pep_result` |
| val | [`sparseQep`](../sig/SPARSE_EIGEN.md#val-sparseqep) | `pep_options -> {c : 'a SparseMat.t, k : 'a SparseMat.t, m : 'a SparseMat.t} -> pep_result` |
| val | [`subspaceIteration`](../sig/SPARSE_EIGEN.md#val-subspaceiteration) | `{k : int, maxIter : int, seed : Word64.word, tol : real} -> 'a LinearOp.t -> 'a eigsh_result` |
| val | [`svds`](../sig/SPARSE_EIGEN.md#val-svds) | `svds_options -> 'a SparseMat.t -> 'a svds_result` |
| val | [`svdsOp`](../sig/SPARSE_EIGEN.md#val-svdsop) | `svds_options -> 'a LinearOp.t -> 'a svds_result` |
| val | [`svdsRandomized`](../sig/SPARSE_EIGEN.md#val-svdsrandomized) | `{k : int, nPowerIter : int, oversampling : int, seed : Word64.word} -> 'a SparseMat.t -> {s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |

---

<sub>Generated by runedoc from lib/sparse/sparse\_eigen.sml; do not edit.</sub>
