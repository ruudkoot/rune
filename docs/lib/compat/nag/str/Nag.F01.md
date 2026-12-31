# structure Nag.F01

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.F01**

|  |  |
| --- | --- |
| Signatures | none: [`NAG`](../sig/NAG.md) specifies it inside [`Nag`](../str/Nag.md) |
| Status | required |
| Members | 77 |
| Tests | not listed |
| Source | [lib/compat/nag/nag.sml](../../../../../lib/compat/nag/nag.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | `banded` | `{data : 'a Tensor.t, kl : int, ku : int, m : int, n : int}` |
| type | `pack_kind` | `Lapack.pack_kind` |
| type | `packed` | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo}` |
| type | `rfp` | `{data : 'a Tensor.t, n : int, transr : Blas.trans, uplo : Lapack.uplo}` |
| type | `side` | `Blas.side` |
| type | `trans` | `Blas.trans` |
| type | `uplo` | `Lapack.uplo` |
| val | `f01ab` | `{a : real Tensor.t, b : real Tensor.t, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t option} -> real Tensor.t` |
| val | `f01ac` | `{a : real Tensor.t, b : real Tensor.t, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t option} -> real Tensor.t` |
| val | `f01ag` | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | `f01ah` | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | `f01ec` | `real Tensor.t -> real Tensor.t` |
| val | `f01ef` | `{deriv : (int * {im : real, re : real} -> {im : real, re : real}) option, f : {im : real, re : real} -> {im : real, re : real}} -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `f01eh` | `real Tensor.t -> real Tensor.t` |
| val | `f01ej` | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `f01ek` | `real Tensor.t -> real Tensor.t` |
| val | `f01el` | `real Tensor.t -> real Tensor.t` |
| val | `f01em` | `real Tensor.t -> real Tensor.t` |
| val | `f01en` | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `f01eq` | `real Tensor.t * real -> {im : real, re : real} Tensor.t` |
| val | `f01fa` | `{side : Blas.side} -> 'a Tensor.t -> {p : 'a Tensor.t, u : 'a Tensor.t}` |
| val | `f01fb` | `'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | `f01fc` | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `f01ff` | `{deriv : (int * {im : real, re : real} -> {im : real, re : real}) option, f : {im : real, re : real} -> {im : real, re : real}} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `f01fj` | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `f01fn` | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `f01fq` | `{im : real, re : real} Tensor.t * real -> {im : real, re : real} Tensor.t` |
| val | `f01ga` | `real Tensor.t -> real` |
| val | `f01gb` | `real Tensor.t * real Tensor.t -> {frechet : real Tensor.t, value : real Tensor.t}` |
| val | `f01hb` | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `f01jc` | `{im : real, re : real} Tensor.t -> real` |
| val | `f01jd` | `real Tensor.t * real Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `f01je` | `{im : real, re : real} Tensor.t -> real` |
| val | `f01jf` | `real Tensor.t * real Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `f01kd` | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `f01kf` | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `f01za` | `{uplo : Lapack.uplo} -> 'a Tensor.t -> 'a packed` |
| val | `f01zb` | `{kind : Lapack.pack_kind} -> 'a packed -> 'a Tensor.t` |
| val | `f01zc` | `{kl : int, ku : int} -> 'a Tensor.t -> 'a banded` |
| val | `f01zd` | `'a banded -> 'a Tensor.t` |
| val | `f01ze` | `{transr : Blas.trans, uplo : Lapack.uplo} -> 'a Tensor.t -> 'a rfp` |
| val | `f01zf` | `{kind : Lapack.pack_kind} -> 'a rfp -> 'a Tensor.t` |
| val | `nag_banded_to_full` | `'a banded -> 'a Tensor.t` |
| val | `nag_care` | `{a : real Tensor.t, b : real Tensor.t, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t option} -> real Tensor.t` |
| val | `nag_complex_mat_exp` | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `nag_complex_mat_exp_frechet` | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `nag_complex_mat_fun` | `{deriv : (int * {im : real, re : real} -> {im : real, re : real}) option, f : {im : real, re : real} -> {im : real, re : real}} -> {im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `nag_complex_mat_log` | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `nag_complex_mat_log_cond` | `{im : real, re : real} Tensor.t -> real` |
| val | `nag_complex_mat_log_frechet` | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `nag_complex_mat_pow` | `{im : real, re : real} Tensor.t * real -> {im : real, re : real} Tensor.t` |
| val | `nag_complex_mat_sqrt` | `{im : real, re : real} Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `nag_complex_mat_sqrt_cond` | `{im : real, re : real} Tensor.t -> real` |
| val | `nag_complex_mat_sqrt_frechet` | `{im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `nag_dare` | `{a : real Tensor.t, b : real Tensor.t, q : real Tensor.t, r : real Tensor.t, s : real Tensor.t option} -> real Tensor.t` |
| val | `nag_full_to_banded` | `{kl : int, ku : int} -> 'a Tensor.t -> 'a banded` |
| val | `nag_full_to_packed` | `{uplo : Lapack.uplo} -> 'a Tensor.t -> 'a packed` |
| val | `nag_full_to_rfp` | `{transr : Blas.trans, uplo : Lapack.uplo} -> 'a Tensor.t -> 'a rfp` |
| val | `nag_lyapunov_continuous` | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_lyapunov_discrete` | `'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_packed_to_full` | `{kind : Lapack.pack_kind} -> 'a packed -> 'a Tensor.t` |
| val | `nag_polar` | `{side : Blas.side} -> 'a Tensor.t -> {p : 'a Tensor.t, u : 'a Tensor.t}` |
| val | `nag_real_mat_cos` | `real Tensor.t -> real Tensor.t` |
| val | `nag_real_mat_cosh` | `real Tensor.t -> real Tensor.t` |
| val | `nag_real_mat_exp` | `real Tensor.t -> real Tensor.t` |
| val | `nag_real_mat_exp_cond` | `real Tensor.t -> real` |
| val | `nag_real_mat_exp_frechet` | `real Tensor.t * real Tensor.t -> {frechet : real Tensor.t, value : real Tensor.t}` |
| val | `nag_real_mat_fun` | `{deriv : (int * {im : real, re : real} -> {im : real, re : real}) option, f : {im : real, re : real} -> {im : real, re : real}} -> real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `nag_real_mat_log` | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `nag_real_mat_log_frechet` | `real Tensor.t * real Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `nag_real_mat_pow` | `real Tensor.t * real -> {im : real, re : real} Tensor.t` |
| val | `nag_real_mat_sin` | `real Tensor.t -> real Tensor.t` |
| val | `nag_real_mat_sinh` | `real Tensor.t -> real Tensor.t` |
| val | `nag_real_mat_sqrt` | `real Tensor.t -> {im : real, re : real} Tensor.t` |
| val | `nag_real_mat_sqrt_frechet` | `real Tensor.t * real Tensor.t -> {frechet : {im : real, re : real} Tensor.t, value : {im : real, re : real} Tensor.t}` |
| val | `nag_rfp_to_full` | `{kind : Lapack.pack_kind} -> 'a rfp -> 'a Tensor.t` |
| val | `nag_sylvester` | `'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
