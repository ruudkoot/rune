# structure NagF06

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagF06**

|  |  |
| --- | --- |
| Signature | [`NAG_F06`](../sig/NAG_F06.md) |
| Status | required |
| Members | 60 |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f06.sml](../../../../../lib/compat/nag/linalg/nag_f06.sml) |

## Synopsis

```sml
structure NagF06 :> NAG_F06
```

NAG Mark 31.1 Chapter F06 compatibility facade.

## Members

What each means is on [`NAG_F06`](../sig/NAG_F06.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`banded`](../sig/NAG_F06.md#type-banded) | `{data : 'a Tensor.t, kl : int, ku : int, m : int, n : int}` |
| type | [`diag`](../sig/NAG_F06.md#type-diag) | `Blas.diag` |
| type | [`packed`](../sig/NAG_F06.md#type-packed) | `{data : 'a Tensor.t, n : int, uplo : Blas.uplo}` |
| type | [`rotm_params`](../sig/NAG_F06.md#type-rotm_params) | `{flag : Blas.rotm_flag, h11 : real, h12 : real, h21 : real, h22 : real}` |
| type | [`side`](../sig/NAG_F06.md#type-side) | `Blas.side` |
| type | [`sym_banded`](../sig/NAG_F06.md#type-sym_banded) | `{data : 'a Tensor.t, k : int, n : int, uplo : Blas.uplo}` |
| type | [`trans`](../sig/NAG_F06.md#type-trans) | `Blas.trans` |
| type | [`uplo`](../sig/NAG_F06.md#type-uplo) | `Blas.uplo` |
| val | [`f06ba`](../sig/NAG_F06.md#val-f06ba) | `real * real -> {c : real, r : real, s : real, z : real}` |
| val | [`f06bc`](../sig/NAG_F06.md#val-f06bc) | `{d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, params : rotm_params, x1 : real}` |
| val | [`f06ea`](../sig/NAG_F06.md#val-f06ea) | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | [`f06ec`](../sig/NAG_F06.md#val-f06ec) | `{alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`f06ed`](../sig/NAG_F06.md#val-f06ed) | `'a * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f06ej`](../sig/NAG_F06.md#val-f06ej) | `'a Tensor.t -> real` |
| val | [`f06ek`](../sig/NAG_F06.md#val-f06ek) | `'a Tensor.t -> real` |
| val | [`f06ep`](../sig/NAG_F06.md#val-f06ep) | `{c : real, s : real, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | [`f06eq`](../sig/NAG_F06.md#val-f06eq) | `{params : rotm_params, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | [`f06jl`](../sig/NAG_F06.md#val-f06jl) | `'a Tensor.t -> int` |
| val | [`f06pa`](../sig/NAG_F06.md#val-f06pa) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`f06pb`](../sig/NAG_F06.md#val-f06pb) | `{a : 'a banded, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`f06pd`](../sig/NAG_F06.md#val-f06pd) | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`f06pe`](../sig/NAG_F06.md#val-f06pe) | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`f06pg`](../sig/NAG_F06.md#val-f06pg) | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f06ph`](../sig/NAG_F06.md#val-f06ph) | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f06pk`](../sig/NAG_F06.md#val-f06pk) | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f06pl`](../sig/NAG_F06.md#val-f06pl) | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`f06pq`](../sig/NAG_F06.md#val-f06pq) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | [`f06ps`](../sig/NAG_F06.md#val-f06ps) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | [`f06sd`](../sig/NAG_F06.md#val-f06sd) | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`f06se`](../sig/NAG_F06.md#val-f06se) | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`f06sq`](../sig/NAG_F06.md#val-f06sq) | `{alpha : real, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | [`f06ss`](../sig/NAG_F06.md#val-f06ss) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | [`f06ya`](../sig/NAG_F06.md#val-f06ya) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, transA : Blas.trans, transB : Blas.trans} -> 'a Tensor.t` |
| val | [`f06yg`](../sig/NAG_F06.md#val-f06yg) | `{alpha : 'a, diag : Blas.diag, side : Blas.side, trans : Blas.trans, uplo : Blas.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dasum`](../sig/NAG_F06.md#val-nag_dasum) | `'a Tensor.t -> real` |
| val | [`nag_daxpy`](../sig/NAG_F06.md#val-nag_daxpy) | `{alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t` |
| val | [`nag_ddot`](../sig/NAG_F06.md#val-nag_ddot) | `'a Tensor.t * 'a Tensor.t -> 'a` |
| val | [`nag_dgbmv`](../sig/NAG_F06.md#val-nag_dgbmv) | `{a : 'a banded, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`nag_dgemm`](../sig/NAG_F06.md#val-nag_dgemm) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option, transA : Blas.trans, transB : Blas.trans} -> 'a Tensor.t` |
| val | [`nag_dgemv`](../sig/NAG_F06.md#val-nag_dgemv) | `{a : 'a Tensor.t, alpha : 'a, beta : 'a, trans : Blas.trans, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`nag_dnrm2`](../sig/NAG_F06.md#val-nag_dnrm2) | `'a Tensor.t -> real` |
| val | [`nag_drot`](../sig/NAG_F06.md#val-nag_drot) | `{c : real, s : real, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | [`nag_drotg`](../sig/NAG_F06.md#val-nag_drotg) | `real * real -> {c : real, r : real, s : real, z : real}` |
| val | [`nag_drotm`](../sig/NAG_F06.md#val-nag_drotm) | `{params : rotm_params, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t * real Tensor.t` |
| val | [`nag_drotmg`](../sig/NAG_F06.md#val-nag_drotmg) | `{d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, params : rotm_params, x1 : real}` |
| val | [`nag_dsbmv`](../sig/NAG_F06.md#val-nag_dsbmv) | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`nag_dscal`](../sig/NAG_F06.md#val-nag_dscal) | `'a * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dspmv`](../sig/NAG_F06.md#val-nag_dspmv) | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`nag_dspr`](../sig/NAG_F06.md#val-nag_dspr) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | [`nag_dspr2`](../sig/NAG_F06.md#val-nag_dspr2) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |
| val | [`nag_dtbmv`](../sig/NAG_F06.md#val-nag_dtbmv) | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dtbsv`](../sig/NAG_F06.md#val-nag_dtbsv) | `{diag : Blas.diag, trans : Blas.trans} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dtpmv`](../sig/NAG_F06.md#val-nag_dtpmv) | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dtpsv`](../sig/NAG_F06.md#val-nag_dtpsv) | `{diag : Blas.diag, trans : Blas.trans} -> 'a packed * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_dtrsm`](../sig/NAG_F06.md#val-nag_dtrsm) | `{alpha : 'a, diag : Blas.diag, side : Blas.side, trans : Blas.trans, uplo : Blas.uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`nag_idamax`](../sig/NAG_F06.md#val-nag_idamax) | `'a Tensor.t -> int` |
| val | [`nag_zhbmv`](../sig/NAG_F06.md#val-nag_zhbmv) | `{a : 'a sym_banded, alpha : 'a, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`nag_zhpmv`](../sig/NAG_F06.md#val-nag_zhpmv) | `{alpha : 'a, ap : 'a packed, beta : 'a, x : 'a Tensor.t, y : 'a Tensor.t option} -> 'a Tensor.t` |
| val | [`nag_zhpr`](../sig/NAG_F06.md#val-nag_zhpr) | `{alpha : real, ap : 'a packed, x : 'a Tensor.t} -> 'a packed` |
| val | [`nag_zhpr2`](../sig/NAG_F06.md#val-nag_zhpr2) | `{alpha : 'a, ap : 'a packed, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a packed` |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f06.sml; do not edit.</sub>
