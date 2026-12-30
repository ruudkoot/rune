# structure NagF16

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NagF16**

|  |  |
| --- | --- |
| Signature | [`NAG_F16`](../sig/NAG_F16.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f16.sml](../../../../../lib/compat/nag/linalg/nag_f16.sml) |

## Synopsis

```sml
structure NagF16 :> NAG_F16
```

NAG Mark 31.1 Chapter F16 compatibility facade.

## Members

What each means is on [`NAG_F16`](../sig/NAG_F16.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`acc_prec`](../sig/NAG_F16.md#type-acc_prec) | `Blas.acc_prec` |
| type | [`mat_norm_kind`](../sig/NAG_F16.md#type-mat_norm_kind) | `Blas.mat_norm_kind` |
| type | [`side`](../sig/NAG_F16.md#type-side) | `Blas.side` |
| type | [`trans`](../sig/NAG_F16.md#type-trans) | `Blas.trans` |
| val | [`f16da`](../sig/NAG_F16.md#val-f16da) | `{a : 'a Tensor.t, d : 'a Tensor.t, side : Blas.side} -> 'a Tensor.t` |
| val | [`f16db`](../sig/NAG_F16.md#val-f16db) | `Int64.int Tensor.t -> Int64.int` |
| val | [`f16dc`](../sig/NAG_F16.md#val-f16dc) | `Int64.int Tensor.t -> Int64.int` |
| val | [`f16dn`](../sig/NAG_F16.md#val-f16dn) | `Int64.int Tensor.t -> {index : int, value : Int64.int}` |
| val | [`f16dp`](../sig/NAG_F16.md#val-f16dp) | `Int64.int Tensor.t -> {index : int, value : Int64.int}` |
| val | [`f16dq`](../sig/NAG_F16.md#val-f16dq) | `Int64.int Tensor.t -> int` |
| val | [`f16dr`](../sig/NAG_F16.md#val-f16dr) | `Int64.int Tensor.t * Int64.int Tensor.t -> Int64.int` |
| val | [`f16ds`](../sig/NAG_F16.md#val-f16ds) | `{alpha : Int64.int, x : Int64.int Tensor.t, y : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | [`f16dt`](../sig/NAG_F16.md#val-f16dt) | `Int64.int * Int64.int Tensor.t -> Int64.int Tensor.t` |
| val | [`f16ea`](../sig/NAG_F16.md#val-f16ea) | `{prec : Blas.acc_prec} -> real Tensor.t * real Tensor.t -> real` |
| val | [`f16ga`](../sig/NAG_F16.md#val-f16ga) | `{conj : bool, prec : Blas.acc_prec} -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real}` |
| val | [`f16pa`](../sig/NAG_F16.md#val-f16pa) | `{a : real Tensor.t, alpha : real, beta : real, prec : Blas.acc_prec, trans : Blas.trans, x : real Tensor.t, y : real Tensor.t option} -> real Tensor.t` |
| val | [`f16qa`](../sig/NAG_F16.md#val-f16qa) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t option, beta : 'a} -> 'a Tensor.t` |
| val | [`f16ra`](../sig/NAG_F16.md#val-f16ra) | `Blas.mat_norm_kind -> 'a Tensor.t -> real` |
| val | [`f16sa`](../sig/NAG_F16.md#val-f16sa) | `{a : {im : real, re : real} Tensor.t, alpha : {im : real, re : real}, beta : {im : real, re : real}, prec : Blas.acc_prec, trans : Blas.trans, x : {im : real, re : real} Tensor.t, y : {im : real, re : real} Tensor.t option} -> {im : real, re : real} Tensor.t` |
| val | [`nag_ddot_ex`](../sig/NAG_F16.md#val-nag_ddot_ex) | `{prec : Blas.acc_prec} -> real Tensor.t * real Tensor.t -> real` |
| val | [`nag_dgemv_ex`](../sig/NAG_F16.md#val-nag_dgemv_ex) | `{a : real Tensor.t, alpha : real, beta : real, prec : Blas.acc_prec, trans : Blas.trans, x : real Tensor.t, y : real Tensor.t option} -> real Tensor.t` |
| val | [`nag_ge_norm`](../sig/NAG_F16.md#val-nag_ge_norm) | `Blas.mat_norm_kind -> 'a Tensor.t -> real` |
| val | [`nag_ge_scale`](../sig/NAG_F16.md#val-nag_ge_scale) | `{a : 'a Tensor.t, alpha : 'a, b : 'a Tensor.t option, beta : 'a} -> 'a Tensor.t` |
| val | [`nag_ge_scale_diag`](../sig/NAG_F16.md#val-nag_ge_scale_diag) | `{a : 'a Tensor.t, d : 'a Tensor.t, side : Blas.side} -> 'a Tensor.t` |
| val | [`nag_int_asum`](../sig/NAG_F16.md#val-nag_int_asum) | `Int64.int Tensor.t -> Int64.int` |
| val | [`nag_int_axpy`](../sig/NAG_F16.md#val-nag_int_axpy) | `{alpha : Int64.int, x : Int64.int Tensor.t, y : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | [`nag_int_dot`](../sig/NAG_F16.md#val-nag_int_dot) | `Int64.int Tensor.t * Int64.int Tensor.t -> Int64.int` |
| val | [`nag_int_iamax`](../sig/NAG_F16.md#val-nag_int_iamax) | `Int64.int Tensor.t -> int` |
| val | [`nag_int_max_val`](../sig/NAG_F16.md#val-nag_int_max_val) | `Int64.int Tensor.t -> {index : int, value : Int64.int}` |
| val | [`nag_int_min_val`](../sig/NAG_F16.md#val-nag_int_min_val) | `Int64.int Tensor.t -> {index : int, value : Int64.int}` |
| val | [`nag_int_scal`](../sig/NAG_F16.md#val-nag_int_scal) | `Int64.int * Int64.int Tensor.t -> Int64.int Tensor.t` |
| val | [`nag_int_sum`](../sig/NAG_F16.md#val-nag_int_sum) | `Int64.int Tensor.t -> Int64.int` |
| val | [`nag_zdot_ex`](../sig/NAG_F16.md#val-nag_zdot_ex) | `{conj : bool, prec : Blas.acc_prec} -> {im : real, re : real} Tensor.t * {im : real, re : real} Tensor.t -> {im : real, re : real}` |
| val | [`nag_zgemv_ex`](../sig/NAG_F16.md#val-nag_zgemv_ex) | `{a : {im : real, re : real} Tensor.t, alpha : {im : real, re : real}, beta : {im : real, re : real}, prec : Blas.acc_prec, trans : Blas.trans, x : {im : real, re : real} Tensor.t, y : {im : real, re : real} Tensor.t option} -> {im : real, re : real} Tensor.t` |

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f16.sml; do not edit.</sub>
