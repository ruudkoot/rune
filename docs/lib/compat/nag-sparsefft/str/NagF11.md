# structure NagF11

[NAG Compatibility: Sparse Linear Algebra, FFT &amp; Wavelets](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagF11**

|  |  |
| --- | --- |
| Signature | [`NAG_F11`](../sig/NAG_F11.md) |
| Status | required |
| Members | 60 |
| Tests | not listed |
| Source | [lib/compat/nag/sparsefft/nag\_f11.sml](../../../../../lib/compat/nag/sparsefft/nag_f11.sml) |

## Synopsis

```sml
structure NagF11 :> NAG_F11
```

NAG Mark 31.1 Chapter F11 compatibility facade.

## Members

What each means is on [`NAG_F11`](../sig/NAG_F11.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`chol_factor`](../sig/NAG_F11.md#type-chol_factor) | `'a SparseChol.factor` |
| type | [`chol_options`](../sig/NAG_F11.md#type-chol_options) | `{limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, ordering : SparseOrder.ordering, refineSteps : int, relaxMerge : int, supernodal : bool}` |
| type | [`krylov_options`](../sig/NAG_F11.md#type-krylov_options) | `{atol : real, btol : real, callback : (int * real -> unit) option, conlim : real, damp : real, ell : int, maxIter : int, outerK : int, precondSide : SparseKrylov.precond_side, restart : int, rtol : real, s : int}` |
| type | [`lu_factor`](../sig/NAG_F11.md#type-lu_factor) | `'a SparseLu.factor` |
| type | [`lu_options`](../sig/NAG_F11.md#type-lu_options) | `{btf : bool, equilibrate : bool, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, ordering : SparseOrder.ordering, pivTol : real, refineSteps : int}` |
| type | [`precond_spec`](../sig/NAG_F11.md#type-precond_spec) | `SparsePrecond.precond_spec` |
| type | [`rev_action`](../sig/NAG_F11.md#type-rev_action) | `'a SparseKrylovRev.action` |
| type | [`rev_method`](../sig/NAG_F11.md#type-rev_method) | `SparseKrylovRev.method` |
| type | [`rev_options`](../sig/NAG_F11.md#type-rev_options) | `{anorm : real option, atol : real, ell : int, maxIter : int, method : SparseKrylovRev.method, monitor : bool, normType : SparseKrylovRev.norm_type, precondSide : SparseKrylov.precond_side, restart : int, rtol : real, usePrecond : bool}` |
| type | [`rev_response`](../sig/NAG_F11.md#type-rev_response) | `'a SparseKrylovRev.response` |
| type | [`rev_state`](../sig/NAG_F11.md#type-rev_state) | `'a SparseKrylovRev.state` |
| type | [`schwarz_options`](../sig/NAG_F11.md#type-schwarz_options) | `{coarseCorrection : bool, limits : {maxBlockSize : int, maxDenseBytes : IntInf.int, maxDim : int, maxFactorNnz : int, maxFormatBytes : IntInf.int, maxNnz : int, maxTensorRank : int}, localSolver : SparsePrecond.schwarz_local_solver, numSubdomains : int, overlap : int, variant : SparsePrecond.schwarz_variant}` |
| type | [`schwarz_precond`](../sig/NAG_F11.md#type-schwarz_precond) | `'a SparsePrecond.schwarz_precond` |
| type | [`solve_result`](../sig/NAG_F11.md#type-solve_result) | `{converged : bool, history : real vector, iterations : int, reason : SparseKrylov.stop_reason, relativeResidual : real, residualNorm : real, solution : 'a Tensor.t}` |
| val | [`f11bd`](../sig/NAG_F11.md#val-f11bd) | `rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a SparseKrylovRev.action` |
| val | [`f11be`](../sig/NAG_F11.md#val-f11be) | `'a SparseKrylovRev.state -> 'a SparseKrylovRev.response -> 'a SparseKrylovRev.action` |
| val | [`f11bf`](../sig/NAG_F11.md#val-f11bf) | `'a SparseKrylovRev.state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}` |
| val | [`f11da`](../sig/NAG_F11.md#val-f11da) | `SparsePrecond.precond_spec -> 'a SparseMat.t -> 'a LinearOp.t` |
| val | [`f11db`](../sig/NAG_F11.md#val-f11db) | `krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a solve_result` |
| val | [`f11dc`](../sig/NAG_F11.md#val-f11dc) | `krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a solve_result` |
| val | [`f11dd`](../sig/NAG_F11.md#val-f11dd) | `schwarz_options -> 'a SparseMat.t -> 'a SparsePrecond.schwarz_precond` |
| val | [`f11de`](../sig/NAG_F11.md#val-f11de) | `'a SparsePrecond.schwarz_precond * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f11gd`](../sig/NAG_F11.md#val-f11gd) | `rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a SparseKrylovRev.action` |
| val | [`f11ge`](../sig/NAG_F11.md#val-f11ge) | `'a SparseKrylovRev.state -> 'a SparseKrylovRev.response -> 'a SparseKrylovRev.action` |
| val | [`f11gf`](../sig/NAG_F11.md#val-f11gf) | `'a SparseKrylovRev.state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}` |
| val | [`f11ja`](../sig/NAG_F11.md#val-f11ja) | `chol_options -> 'a SparseMat.t -> 'a SparseChol.factor` |
| val | [`f11jb`](../sig/NAG_F11.md#val-f11jb) | `chol_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f11jc`](../sig/NAG_F11.md#val-f11jc) | `krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a solve_result` |
| val | [`f11md`](../sig/NAG_F11.md#val-f11md) | `lu_options -> 'a SparseMat.t -> 'a SparseLu.factor` |
| val | [`f11me`](../sig/NAG_F11.md#val-f11me) | `lu_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f11mf`](../sig/NAG_F11.md#val-f11mf) | `'a SparseLu.factor * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f11mg`](../sig/NAG_F11.md#val-f11mg) | `'a SparseMat.t -> real` |
| val | [`f11xa`](../sig/NAG_F11.md#val-f11xa) | `'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f11xb`](../sig/NAG_F11.md#val-f11xb) | `'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f11xe`](../sig/NAG_F11.md#val-f11xe) | `{uplo : Lapack.uplo} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f11za`](../sig/NAG_F11.md#val-f11za) | `'a SparseMat.t -> 'a SparseMat.t` |
| val | [`f11zb`](../sig/NAG_F11.md#val-f11zb) | `{uplo : Lapack.uplo} -> 'a SparseMat.t -> 'a SparseMat.t` |
| val | [`nag_sparse_bicgstabl`](../sig/NAG_F11.md#val-nag_sparse_bicgstabl) | `krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a solve_result` |
| val | [`nag_sparse_cg`](../sig/NAG_F11.md#val-nag_sparse_cg) | `krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a solve_result` |
| val | [`nag_sparse_chol_factor`](../sig/NAG_F11.md#val-nag_sparse_chol_factor) | `chol_options -> 'a SparseMat.t -> 'a SparseChol.factor` |
| val | [`nag_sparse_chol_solve`](../sig/NAG_F11.md#val-nag_sparse_chol_solve) | `chol_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_sparse_condest`](../sig/NAG_F11.md#val-nag_sparse_condest) | `'a SparseMat.t -> real` |
| val | [`nag_sparse_gmres`](../sig/NAG_F11.md#val-nag_sparse_gmres) | `krylov_options -> {a : 'a LinearOp.t, b : 'a Tensor.t, precond : 'a LinearOp.t option, x0 : 'a Tensor.t option} -> 'a solve_result` |
| val | [`nag_sparse_lu_factor`](../sig/NAG_F11.md#val-nag_sparse_lu_factor) | `lu_options -> 'a SparseMat.t -> 'a SparseLu.factor` |
| val | [`nag_sparse_lu_solve`](../sig/NAG_F11.md#val-nag_sparse_lu_solve) | `lu_options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_sparse_lu_solve_with`](../sig/NAG_F11.md#val-nag_sparse_lu_solve_with) | `'a SparseLu.factor * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_sparse_matvec`](../sig/NAG_F11.md#val-nag_sparse_matvec) | `'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_sparse_matvec_t`](../sig/NAG_F11.md#val-nag_sparse_matvec_t) | `'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_sparse_nonsym_rev_init`](../sig/NAG_F11.md#val-nag_sparse_nonsym_rev_init) | `rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a SparseKrylovRev.action` |
| val | [`nag_sparse_nonsym_rev_monitor`](../sig/NAG_F11.md#val-nag_sparse_nonsym_rev_monitor) | `'a SparseKrylovRev.state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}` |
| val | [`nag_sparse_nonsym_rev_step`](../sig/NAG_F11.md#val-nag_sparse_nonsym_rev_step) | `'a SparseKrylovRev.state -> 'a SparseKrylovRev.response -> 'a SparseKrylovRev.action` |
| val | [`nag_sparse_precond_build`](../sig/NAG_F11.md#val-nag_sparse_precond_build) | `SparsePrecond.precond_spec -> 'a SparseMat.t -> 'a LinearOp.t` |
| val | [`nag_sparse_schwarz_setup`](../sig/NAG_F11.md#val-nag_sparse_schwarz_setup) | `schwarz_options -> 'a SparseMat.t -> 'a SparsePrecond.schwarz_precond` |
| val | [`nag_sparse_schwarz_solve`](../sig/NAG_F11.md#val-nag_sparse_schwarz_solve) | `'a SparsePrecond.schwarz_precond * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_sparse_sort_canonical`](../sig/NAG_F11.md#val-nag_sparse_sort_canonical) | `'a SparseMat.t -> 'a SparseMat.t` |
| val | [`nag_sparse_sym_matvec`](../sig/NAG_F11.md#val-nag_sparse_sym_matvec) | `{uplo : Lapack.uplo} -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_sparse_sym_rev_init`](../sig/NAG_F11.md#val-nag_sparse_sym_rev_init) | `rev_options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a SparseKrylovRev.action` |
| val | [`nag_sparse_sym_rev_monitor`](../sig/NAG_F11.md#val-nag_sparse_sym_rev_monitor) | `'a SparseKrylovRev.state -> {iteration : int, residualNorm : real, solution : 'a Tensor.t}` |
| val | [`nag_sparse_sym_rev_step`](../sig/NAG_F11.md#val-nag_sparse_sym_rev_step) | `'a SparseKrylovRev.state -> 'a SparseKrylovRev.response -> 'a SparseKrylovRev.action` |
| val | [`nag_sparse_sym_sort`](../sig/NAG_F11.md#val-nag_sparse_sym_sort) | `{uplo : Lapack.uplo} -> 'a SparseMat.t -> 'a SparseMat.t` |

---

<sub>Generated by runedoc from lib/compat/nag/sparsefft/nag\_f11.sml; do not edit.</sub>
