# structure NagF07

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagF07**

|  |  |
| --- | --- |
| Signature | [`NAG_F07`](../sig/NAG_F07.md) |
| Status | required |
| Members | 54 |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f07.sml](../../../../../lib/compat/nag/linalg/nag_f07.sml) |

## Synopsis

```sml
structure NagF07 :> NAG_F07
```

NAG Mark 31.1 Chapter F07 compatibility facade.

## Members

What each means is on [`NAG_F07`](../sig/NAG_F07.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`expert_solve_result`](../sig/NAG_F07.md#type-expert_solve_result) | `{berr : real Tensor.t, equilibrated : bool, ferr : real Tensor.t, rcond : real, solution : 'a Tensor.t}` |
| type | [`matrix_norm`](../sig/NAG_F07.md#type-matrix_norm) | `Lapack.matrix_norm` |
| type | [`packed`](../sig/NAG_F07.md#type-packed) | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo}` |
| type | [`packed_ldlt`](../sig/NAG_F07.md#type-packed_ldlt) | `{data : 'a Tensor.t, ipiv : Int64.int Tensor.t, n : int, uplo : Lapack.uplo}` |
| type | [`sym_banded`](../sig/NAG_F07.md#type-sym_banded) | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo}` |
| type | [`uplo`](../sig/NAG_F07.md#type-uplo) | `Lapack.uplo` |
| val | [`f07aa`](../sig/NAG_F07.md#val-f07aa) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07ab`](../sig/NAG_F07.md#val-f07ab) | `{equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`f07ad`](../sig/NAG_F07.md#val-f07ad) | `'a Tensor.t -> {l : 'a Tensor.t, p : Int64.int Tensor.t, u : 'a Tensor.t}` |
| val | [`f07ag`](../sig/NAG_F07.md#val-f07ag) | `{norm : Lapack.matrix_norm} -> 'a Tensor.t -> real` |
| val | [`f07aq`](../sig/NAG_F07.md#val-f07aq) | `'a Tensor.t -> {amax : real, c : real Tensor.t, colcnd : real, r : real Tensor.t, rowcnd : real}` |
| val | [`f07cd`](../sig/NAG_F07.md#val-f07cd) | `{uplo : Lapack.uplo} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`f07cu`](../sig/NAG_F07.md#val-f07cu) | `{uplo : Lapack.uplo} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`f07fb`](../sig/NAG_F07.md#val-f07fb) | `{equilibrate : bool, uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`f07fd`](../sig/NAG_F07.md#val-f07fd) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07fe`](../sig/NAG_F07.md#val-f07fe) | `{uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07fg`](../sig/NAG_F07.md#val-f07fg) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> real` |
| val | [`f07fj`](../sig/NAG_F07.md#val-f07fj) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07fq`](../sig/NAG_F07.md#val-f07fq) | `'a Tensor.t -> {amax : real, s : real Tensor.t, scond : real}` |
| val | [`f07gd`](../sig/NAG_F07.md#val-f07gd) | `'a packed -> 'a packed` |
| val | [`f07ge`](../sig/NAG_F07.md#val-f07ge) | `'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07hd`](../sig/NAG_F07.md#val-f07hd) | `'a sym_banded -> 'a sym_banded` |
| val | [`f07he`](../sig/NAG_F07.md#val-f07he) | `'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07mb`](../sig/NAG_F07.md#val-f07mb) | `{uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`f07md`](../sig/NAG_F07.md#val-f07md) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> {d : 'a Tensor.t, l : 'a Tensor.t, perm : Int64.int Tensor.t}` |
| val | [`f07pd`](../sig/NAG_F07.md#val-f07pd) | `'a packed -> 'a packed_ldlt` |
| val | [`f07pe`](../sig/NAG_F07.md#val-f07pe) | `'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07qd`](../sig/NAG_F07.md#val-f07qd) | `'a packed -> 'a packed_ldlt` |
| val | [`f07qe`](../sig/NAG_F07.md#val-f07qe) | `'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f07te`](../sig/NAG_F07.md#val-f07te) | `{trans : Blas.trans, unitDiag : bool, uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_chol_downdate`](../sig/NAG_F07.md#val-nag_chol_downdate) | `{uplo : Lapack.uplo} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`nag_chol_update`](../sig/NAG_F07.md#val-nag_chol_update) | `{uplo : Lapack.uplo} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`nag_dgecon`](../sig/NAG_F07.md#val-nag_dgecon) | `{norm : Lapack.matrix_norm} -> 'a Tensor.t -> real` |
| val | [`nag_dgeequ`](../sig/NAG_F07.md#val-nag_dgeequ) | `'a Tensor.t -> {amax : real, c : real Tensor.t, colcnd : real, r : real Tensor.t, rowcnd : real}` |
| val | [`nag_dgesv`](../sig/NAG_F07.md#val-nag_dgesv) | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dgesvx`](../sig/NAG_F07.md#val-nag_dgesvx) | `{equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`nag_dgetrf`](../sig/NAG_F07.md#val-nag_dgetrf) | `'a Tensor.t -> {l : 'a Tensor.t, p : Int64.int Tensor.t, u : 'a Tensor.t}` |
| val | [`nag_dpbtrf`](../sig/NAG_F07.md#val-nag_dpbtrf) | `'a sym_banded -> 'a sym_banded` |
| val | [`nag_dpbtrs`](../sig/NAG_F07.md#val-nag_dpbtrs) | `'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dpocon`](../sig/NAG_F07.md#val-nag_dpocon) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> real` |
| val | [`nag_dpoequ`](../sig/NAG_F07.md#val-nag_dpoequ) | `'a Tensor.t -> {amax : real, s : real Tensor.t, scond : real}` |
| val | [`nag_dposvx`](../sig/NAG_F07.md#val-nag_dposvx) | `{equilibrate : bool, uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`nag_dpotrf`](../sig/NAG_F07.md#val-nag_dpotrf) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dpotri`](../sig/NAG_F07.md#val-nag_dpotri) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dpotrs`](../sig/NAG_F07.md#val-nag_dpotrs) | `{uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dpptrf`](../sig/NAG_F07.md#val-nag_dpptrf) | `'a packed -> 'a packed` |
| val | [`nag_dpptrs`](../sig/NAG_F07.md#val-nag_dpptrs) | `'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dsptrf`](../sig/NAG_F07.md#val-nag_dsptrf) | `'a packed -> 'a packed_ldlt` |
| val | [`nag_dsptrs`](../sig/NAG_F07.md#val-nag_dsptrs) | `'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dsysvx`](../sig/NAG_F07.md#val-nag_dsysvx) | `{uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result` |
| val | [`nag_dsytrf`](../sig/NAG_F07.md#val-nag_dsytrf) | `{uplo : Lapack.uplo} -> 'a Tensor.t -> {d : 'a Tensor.t, l : 'a Tensor.t, perm : Int64.int Tensor.t}` |
| val | [`nag_dtrtrs`](../sig/NAG_F07.md#val-nag_dtrtrs) | `{trans : Blas.trans, unitDiag : bool, uplo : Lapack.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_zhptrf`](../sig/NAG_F07.md#val-nag_zhptrf) | `'a packed -> 'a packed_ldlt` |
| val | [`nag_zhptrs`](../sig/NAG_F07.md#val-nag_zhptrs) | `'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t` |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f07.sml; do not edit.</sub>
