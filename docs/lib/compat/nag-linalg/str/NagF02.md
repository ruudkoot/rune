# structure NagF02

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagF02**

|  |  |
| --- | --- |
| Signature | [`NAG_F02`](../sig/NAG_F02.md) |
| Status | required |
| Members | 26 |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f02.sml](../../../../../lib/compat/nag/linalg/nag_f02.sml) |

## Synopsis

```sml
structure NagF02 :> NAG_F02
```

NAG Mark 31.1 Chapter F02 compatibility facade.

## Members

What each means is on [`NAG_F02`](../sig/NAG_F02.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`gen_eig_type`](../sig/NAG_F02.md#type-gen_eig_type) | `Lapack.gen_eig_type` |
| type | [`svd_algo`](../sig/NAG_F02.md#type-svd_algo) | `Lapack.svd_algo` |
| type | [`svd_mode`](../sig/NAG_F02.md#type-svd_mode) | `Lapack.svd_mode` |
| type | [`uplo`](../sig/NAG_F02.md#type-uplo) | `Lapack.uplo` |
| val | [`f02bj`](../sig/NAG_F02.md#val-f02bj) | `real Tensor.t * real Tensor.t -> {alpha : {im : real, re : real} Tensor.t, beta : real Tensor.t, leftVectors : {im : real, re : real} Tensor.t option, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`f02ea`](../sig/NAG_F02.md#val-f02ea) | `real Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
| val | [`f02fa`](../sig/NAG_F02.md#val-f02fa) | `{uplo : Lapack.uplo} -> real Tensor.t -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | [`f02fd`](../sig/NAG_F02.md#val-f02fd) | `{itype : Lapack.gen_eig_type, uplo : Lapack.uplo} -> real Tensor.t * real Tensor.t -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | [`f02ga`](../sig/NAG_F02.md#val-f02ga) | `{im : real, re : real} Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
| val | [`f02gj`](../sig/NAG_F02.md#val-f02gj) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {alpha : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, leftVectors : {im : real, re : real} Tensor.t option, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`f02ha`](../sig/NAG_F02.md#val-f02ha) | `{uplo : Lapack.uplo} -> {im : real, re : real} Tensor.t -> {values : real Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| val | [`f02jc`](../sig/NAG_F02.md#val-f02jc) | `{c : real Tensor.t, k : real Tensor.t, m : real Tensor.t} -> {alpha : {im : real, re : real} Tensor.t, backwardErrors : real Tensor.t, beta : real Tensor.t, leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`f02jd`](../sig/NAG_F02.md#val-f02jd) | `real Tensor.t list -> {alpha : {im : real, re : real} Tensor.t, backwardErrors : real Tensor.t, beta : real Tensor.t, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`f02we`](../sig/NAG_F02.md#val-f02we) | `{algo : Lapack.svd_algo, mode : Lapack.svd_mode} -> real Tensor.t -> {s : real Tensor.t, u : real Tensor.t, vh : real Tensor.t}` |
| val | [`f02xe`](../sig/NAG_F02.md#val-f02xe) | `{algo : Lapack.svd_algo, mode : Lapack.svd_mode} -> {im : real, re : real} Tensor.t -> {s : real Tensor.t, u : {im : real, re : real} Tensor.t, vh : {im : real, re : real} Tensor.t}` |
| val | [`nag_complex_gen_eigenvalues`](../sig/NAG_F02.md#val-nag_complex_gen_eigenvalues) | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {alpha : {im : real, re : real} Tensor.t, beta : {im : real, re : real} Tensor.t, leftVectors : {im : real, re : real} Tensor.t option, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`nag_complex_general_eigenvalues`](../sig/NAG_F02.md#val-nag_complex_general_eigenvalues) | `{im : real, re : real} Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
| val | [`nag_complex_svd`](../sig/NAG_F02.md#val-nag_complex_svd) | `{algo : Lapack.svd_algo, mode : Lapack.svd_mode} -> {im : real, re : real} Tensor.t -> {s : real Tensor.t, u : {im : real, re : real} Tensor.t, vh : {im : real, re : real} Tensor.t}` |
| val | [`nag_hermitian_all_eigenvalues`](../sig/NAG_F02.md#val-nag_hermitian_all_eigenvalues) | `{uplo : Lapack.uplo} -> {im : real, re : real} Tensor.t -> {values : real Tensor.t, vectors : {im : real, re : real} Tensor.t}` |
| val | [`nag_real_gen_eigenvalues`](../sig/NAG_F02.md#val-nag_real_gen_eigenvalues) | `real Tensor.t * real Tensor.t -> {alpha : {im : real, re : real} Tensor.t, beta : real Tensor.t, leftVectors : {im : real, re : real} Tensor.t option, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`nag_real_general_eigenvalues`](../sig/NAG_F02.md#val-nag_real_general_eigenvalues) | `real Tensor.t -> {leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t, values : {im : real, re : real} Tensor.t}` |
| val | [`nag_real_poly_eigenproblem`](../sig/NAG_F02.md#val-nag_real_poly_eigenproblem) | `real Tensor.t list -> {alpha : {im : real, re : real} Tensor.t, backwardErrors : real Tensor.t, beta : real Tensor.t, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`nag_real_quad_eigenproblem`](../sig/NAG_F02.md#val-nag_real_quad_eigenproblem) | `{c : real Tensor.t, k : real Tensor.t, m : real Tensor.t} -> {alpha : {im : real, re : real} Tensor.t, backwardErrors : real Tensor.t, beta : real Tensor.t, leftVectors : {im : real, re : real} Tensor.t, rightVectors : {im : real, re : real} Tensor.t}` |
| val | [`nag_real_svd`](../sig/NAG_F02.md#val-nag_real_svd) | `{algo : Lapack.svd_algo, mode : Lapack.svd_mode} -> real Tensor.t -> {s : real Tensor.t, u : real Tensor.t, vh : real Tensor.t}` |
| val | [`nag_real_symm_all_eigenvalues`](../sig/NAG_F02.md#val-nag_real_symm_all_eigenvalues) | `{uplo : Lapack.uplo} -> real Tensor.t -> {values : real Tensor.t, vectors : real Tensor.t}` |
| val | [`nag_real_symm_gen_eigenvalues`](../sig/NAG_F02.md#val-nag_real_symm_gen_eigenvalues) | `{itype : Lapack.gen_eig_type, uplo : Lapack.uplo} -> real Tensor.t * real Tensor.t -> {values : real Tensor.t, vectors : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f02.sml; do not edit.</sub>
