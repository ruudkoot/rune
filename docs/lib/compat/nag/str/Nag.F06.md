# structure Nag.F06

[NAG Mark 31.1 Compatibility Facade](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **Nag.F06**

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
| type | `banded` | `{data : 'a Tensor.t, kl : int, ku : int, m : int, n : int}` |
| type | `diag` | `Blas.diag` |
| type | `packed` | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo}` |
| type | `rotm_params` | `{flag : Blas.rotm_flag, h11 : real, h12 : real, h21 : real, h22 : real}` |
| type | `side` | `Blas.side` |
| type | `sym_banded` | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo}` |
| type | `trans` | `Blas.trans` |
| type | `uplo` | `Blas.uplo` |
| val | `f06ba` | `real * real -> {c : real, r : real, s : real, z : real}` |
| val | `f06bc` | `{d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, params : rotm_params, x1 : real}` |
| val | `f06ea` | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | `f06ec` | `{alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | `f06ed` | `'a * 'a Tensor.t -> 'a Tensor.t` |
| val | `f06ej` | `'a Tensor.t -> real` |
| val | `f06ek` | `'a Tensor.t -> real` |
| val | `f06ep` | `{c : real, s : real, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | `f06eq` | `{params : rotm_params, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | `f06jl` | `'a Tensor.t -> int` |
| val | `f06pa` | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `f06pb` | `{a : 'a banded, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `f06pd` | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `f06pe` | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `f06pg` | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | `f06ph` | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | `f06pk` | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | `f06pl` | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | `f06pq` | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | `f06ps` | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | `f06sd` | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `f06se` | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `f06sq` | `{alpha : real, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | `f06ss` | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | `f06ya` | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, transA : Blas.trans, transB : Blas.trans} -> 'a Tensor.t` |
| val | `f06yg` | `{alpha : 'a, diag : Blas.diag, side : Blas.side, trans : Blas.trans, uplo : Blas.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_dasum` | `'a Tensor.t -> real` |
| val | `nag_daxpy` | `{alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | `nag_ddot` | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | `nag_dgbmv` | `{a : 'a banded, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `nag_dgemm` | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, transA : Blas.trans, transB : Blas.trans} -> 'a Tensor.t` |
| val | `nag_dgemv` | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `nag_dnrm2` | `'a Tensor.t -> real` |
| val | `nag_drot` | `{c : real, s : real, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | `nag_drotg` | `real * real -> {c : real, r : real, s : real, z : real}` |
| val | `nag_drotm` | `{params : rotm_params, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | `nag_drotmg` | `{d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, params : rotm_params, x1 : real}` |
| val | `nag_dsbmv` | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `nag_dscal` | `'a * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_dspmv` | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `nag_dspr` | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | `nag_dspr2` | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | `nag_dtbmv` | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_dtbsv` | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_dtpmv` | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_dtpsv` | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_dtrsm` | `{alpha : 'a, diag : Blas.diag, side : Blas.side, trans : Blas.trans, uplo : Blas.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | `nag_idamax` | `'a Tensor.t -> int` |
| val | `nag_zhbmv` | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `nag_zhpmv` | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | `nag_zhpr` | `{alpha : real, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | `nag_zhpr2` | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |

---

<sub>Generated by runedoc from lib/compat/nag/nag.sml; do not edit.</sub>
