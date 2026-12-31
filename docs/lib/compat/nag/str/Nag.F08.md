# structure Nag.F08

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.F08**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 60 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | `eig_range` | `Lapack.eig_range` |
| type | `qr_mode` | `Lapack.qr_mode` |
| type | `svd_algo` | `Lapack.svd_algo` |
| type | `svd_mode` | `Lapack.svd_mode` |
| type | `sym_banded` | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo}` |
| type | `uplo` | `Lapack.uplo` |
| val | `f08ae` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | `f08ah` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}` |
| val | `f08aj` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | `f08be` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {perm : Int64.int Tensor.t, q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | `f08fa` | `{uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `f08fb` | `{abstol : real option, range : Lapack.eig_range, uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `f08fc` | `{abstol : real option, range : Lapack.eig_range, uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `f08ha` | `'a sym_banded -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `f08jc` | `{abstol : real option, range : Lapack.eig_range} -> {diag : real Tensor.t, offDiag : real Tensor.t} -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | `f08kb` | `{algo : Lapack.svd_algo, mode : Lapack.svd_mode} -> 'a Tensor.t -> {s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |
| val | `f08na` | `real Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
| val | `f08pa` | `real Tensor.t -> {t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}` |
| val | `f08qa` | `{select : {im : real, re : real} -> bool, t : real Tensor.t, z : real Tensor.t} -> {m : int, s : real, sep : real, t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}` |
| val | `f08qb` | `{t : real Tensor.t, z : real Tensor.t} -> {s : real Tensor.t, sep : real Tensor.t}` |
| val | `f08qd` | `{col : int, q : real Tensor.t, r : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | `f08qi` | `{col : int, q : real Tensor.t, r : real Tensor.t, v : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | `f08qu` | `{q : real Tensor.t, r : real Tensor.t, u : real Tensor.t, v : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | `f08ua` | `{select : {im : real, re : real} -> bool, t : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t} -> {m : int, s : real, sep : real, t : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | `f08ub` | `{t : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t} -> {s : real Tensor.t, sep : real Tensor.t}` |
| val | `f08va` | `real Tensor.t * real Tensor.t -> {c : real Tensor.t, k : int, l : int, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t, u : real Tensor.t, v : real Tensor.t}` |
| val | `f08wa` | `real Tensor.t * real Tensor.t -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, q : real Tensor.t, z : real Tensor.t}` |
| val | `f08ya` | `{aa : real Tensor.t, bb : real Tensor.t, q : real Tensor.t, select : {im : real, re : real} * real -> bool, z : real Tensor.t} -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, m : int, pl : real, pr : real, q : real Tensor.t, z : real Tensor.t}` |
| val | `f08yb` | `{aa : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, q : {im : real, re : real} Tensor.t, select : {im : real, re : real} * {im : real, re : real} -> bool, z : {im : real, re : real} Tensor.t} -> {aa : {im : real, re : real} Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, m : int, pl : real, pr : real, q : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | `f08za` | `{a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t` |
| val | `f08zb` | `{a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}` |
| val | `f08ze` | `'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, t : 'a Tensor.t, z : 'a Tensor.t}` |
| val | `f08zh` | `'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, t : 'a Tensor.t, z : 'a Tensor.t}` |
| val | `nag_dgees` | `real Tensor.t -> {t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}` |
| val | `nag_dgeev` | `real Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
| val | `nag_dgelqf` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}` |
| val | `nag_dgeqp3` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {perm : Int64.int Tensor.t, q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | `nag_dgeqrf` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | `nag_dgerqf` | `{mode : Lapack.qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}` |
| val | `nag_dgesvd` | `{algo : Lapack.svd_algo, mode : Lapack.svd_mode} -> 'a Tensor.t -> {s : real Tensor.t, u : 'a Tensor.t, vh : 'a Tensor.t}` |
| val | `nag_dgges` | `real Tensor.t * real Tensor.t -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, q : real Tensor.t, z : real Tensor.t}` |
| val | `nag_dggglm` | `{a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}` |
| val | `nag_dgglse` | `{a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t` |
| val | `nag_dggqrf` | `'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, t : 'a Tensor.t, z : 'a Tensor.t}` |
| val | `nag_dggrqf` | `'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, t : 'a Tensor.t, z : 'a Tensor.t}` |
| val | `nag_dggsvd3` | `real Tensor.t * real Tensor.t -> {c : real Tensor.t, k : int, l : int, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t, u : real Tensor.t, v : real Tensor.t}` |
| val | `nag_dsbev` | `'a sym_banded -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `nag_dstevr` | `{abstol : real option, range : Lapack.eig_range} -> {diag : real Tensor.t, offDiag : real Tensor.t} -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | `nag_dsyev` | `{uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `nag_dsyevr` | `{abstol : real option, range : Lapack.eig_range, uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `nag_dsyevx` | `{abstol : real option, range : Lapack.eig_range, uplo : Lapack.uplo} -> 'a Tensor.t -> {values : real Tensor.t, vectors : 'a Tensor.t}` |
| val | `nag_dtgsen` | `{aa : real Tensor.t, bb : real Tensor.t, q : real Tensor.t, select : {im : real, re : real} * real -> bool, z : real Tensor.t} -> {aa : real Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : real Tensor.t, beta : real Tensor.t, m : int, pl : real, pr : real, q : real Tensor.t, z : real Tensor.t}` |
| val | `nag_dtrsen` | `{select : {im : real, re : real} -> bool, t : real Tensor.t, z : real Tensor.t} -> {m : int, s : real, sep : real, t : real Tensor.t, values : {im : real, re : real} Tensor.t, z : real Tensor.t}` |
| val | `nag_dtrsna` | `{t : real Tensor.t, z : real Tensor.t} -> {s : real Tensor.t, sep : real Tensor.t}` |
| val | `nag_qr_delete_col` | `{col : int, q : real Tensor.t, r : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | `nag_qr_insert_col` | `{col : int, q : real Tensor.t, r : real Tensor.t, v : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | `nag_qr_update` | `{q : real Tensor.t, r : real Tensor.t, u : real Tensor.t, v : real Tensor.t} -> {q : real Tensor.t, r : real Tensor.t}` |
| val | `nag_ztgsen` | `{aa : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, q : {im : real, re : real} Tensor.t, select : {im : real, re : real} * {im : real, re : real} -> bool, z : {im : real, re : real} Tensor.t} -> {aa : {im : real, re : real} Tensor.t, alpha : {im : real, re : real} Tensor.t, bb : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, m : int, pl : real, pr : real, q : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | `nag_ztrsen` | `{select : {im : real, re : real} -> bool, t : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t} -> {m : int, s : real, sep : real, t : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t}` |
| val | `nag_ztrsna` | `{t : {im : real, re : real} Tensor.t, z : {im : real, re : real} Tensor.t} -> {s : real Tensor.t, sep : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
