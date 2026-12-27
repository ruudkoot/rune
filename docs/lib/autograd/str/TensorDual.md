# structure TensorDual

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **TensorDual**

|  |  |
| --- | --- |
| Signature | [`TENSOR_DUAL`](../sig/TENSOR_DUAL.md) |
| Status | required |
| Members | 68 |
| Tests | not listed |
| Source | [lib/autograd/tensor\_dual.sml](../../../../lib/autograd/tensor_dual.sml) |

## Synopsis

```sml
structure TensorDual :> TENSOR_DUAL
```

Forward-mode dual tensors pairing primal and tangent `'a Tensor.t` values
for exact Jacobian-vector products ([`jvp`](../sig/TENSOR_DUAL.md#val-jvp)) and forward-mode Jacobians ([`jacfwd`](../sig/TENSOR_DUAL.md#val-jacfwd)).

## Members

What each means is on [`TENSOR_DUAL`](../sig/TENSOR_DUAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bf16`](../sig/TENSOR_DUAL.md#type-bf16) | `TensorDtype.BFloat16.t t` |
| type | [`f16`](../sig/TENSOR_DUAL.md#type-f16) | `TensorDtype.Float16.t t` |
| type | [`f32`](../sig/TENSOR_DUAL.md#type-f32) | `Real32.real t` |
| type | [`f64`](../sig/TENSOR_DUAL.md#type-f64) | `real t` |
| type | [`t`](../sig/TENSOR_DUAL.md#type-t) | *a type of its own* |
| val | [`abs`](../sig/TENSOR_DUAL.md#val-abs) | `'a t -> 'a t` |
| val | [`acos`](../sig/TENSOR_DUAL.md#val-acos) | `'a t -> 'a t` |
| val | [`add`](../sig/TENSOR_DUAL.md#val-add) | `'a t * 'a t -> 'a t` |
| val | [`asin`](../sig/TENSOR_DUAL.md#val-asin) | `'a t -> 'a t` |
| val | [`atan`](../sig/TENSOR_DUAL.md#val-atan) | `'a t -> 'a t` |
| val | [`bmm`](../sig/TENSOR_DUAL.md#val-bmm) | `'a t * 'a t -> 'a t` |
| val | [`broadcastTo`](../sig/TENSOR_DUAL.md#val-broadcastto) | `'a t * int list -> 'a t` |
| val | [`cast`](../sig/TENSOR_DUAL.md#val-cast) | `'a TensorDtype.dtype -> 'b t -> 'a t` |
| val | [`clip`](../sig/TENSOR_DUAL.md#val-clip) | `{max : 'a option, min : 'a option} -> 'a t -> 'a t` |
| val | [`concat`](../sig/TENSOR_DUAL.md#val-concat) | `{axis : int} -> 'a t list -> 'a t` |
| val | [`const`](../sig/TENSOR_DUAL.md#val-const) | `'a Tensor.t -> 'a t` |
| val | [`cos`](../sig/TENSOR_DUAL.md#val-cos) | `'a t -> 'a t` |
| val | [`cosh`](../sig/TENSOR_DUAL.md#val-cosh) | `'a t -> 'a t` |
| val | [`customJvp`](../sig/TENSOR_DUAL.md#val-customjvp) | `{forward : 'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t} -> 'a t -> 'b t` |
| val | [`customJvpList`](../sig/TENSOR_DUAL.md#val-customjvplist) | `{forward : 'a Tensor.t list * 'a Tensor.t list -> 'b Tensor.t list * 'b Tensor.t list} -> 'a t list -> 'b t list` |
| val | [`divOp`](../sig/TENSOR_DUAL.md#val-divop) | `'a t * 'a t -> 'a t` |
| val | [`dtype`](../sig/TENSOR_DUAL.md#val-dtype) | `'a t -> 'a TensorDtype.dtype` |
| val | [`einsum`](../sig/TENSOR_DUAL.md#val-einsum) | `string * 'a t list -> 'a t` |
| val | [`erf`](../sig/TENSOR_DUAL.md#val-erf) | `'a t -> 'a t` |
| val | [`exp`](../sig/TENSOR_DUAL.md#val-exp) | `'a t -> 'a t` |
| val | [`expm1`](../sig/TENSOR_DUAL.md#val-expm1) | `'a t -> 'a t` |
| val | [`flip`](../sig/TENSOR_DUAL.md#val-flip) | `'a t * int list -> 'a t` |
| val | [`gelu`](../sig/TENSOR_DUAL.md#val-gelu) | `'a t -> 'a t` |
| val | [`jacfwd`](../sig/TENSOR_DUAL.md#val-jacfwd) | `('a t -> 'b t) -> 'a Tensor.t -> 'b Tensor.t` |
| val | [`jvp`](../sig/TENSOR_DUAL.md#val-jvp) | `('a t -> 'b t) -> 'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t` |
| val | [`jvpList`](../sig/TENSOR_DUAL.md#val-jvplist) | `('a t list -> 'b t list) -> ('a Tensor.t * 'a Tensor.t) list -> ('b Tensor.t * 'b Tensor.t) list` |
| val | [`ln`](../sig/TENSOR_DUAL.md#val-ln) | `'a t -> 'a t` |
| val | [`log1p`](../sig/TENSOR_DUAL.md#val-log1p) | `'a t -> 'a t` |
| val | [`logSoftmax`](../sig/TENSOR_DUAL.md#val-logsoftmax) | `{axis : int} -> 'a t -> 'a t` |
| val | [`logsumexp`](../sig/TENSOR_DUAL.md#val-logsumexp) | `{axes : int list option, keepdims : bool} -> 'a t -> 'a t` |
| val | [`make`](../sig/TENSOR_DUAL.md#val-make) | `'a Tensor.t * 'a Tensor.t -> 'a t` |
| val | [`matmul`](../sig/TENSOR_DUAL.md#val-matmul) | `'a t * 'a t -> 'a t` |
| val | [`maximum`](../sig/TENSOR_DUAL.md#val-maximum) | `'a t * 'a t -> 'a t` |
| val | [`mean`](../sig/TENSOR_DUAL.md#val-mean) | `{axes : int list option, keepdims : bool} -> 'a t -> 'a t` |
| val | [`minimum`](../sig/TENSOR_DUAL.md#val-minimum) | `'a t * 'a t -> 'a t` |
| val | [`mul`](../sig/TENSOR_DUAL.md#val-mul) | `'a t * 'a t -> 'a t` |
| val | [`neg`](../sig/TENSOR_DUAL.md#val-neg) | `'a t -> 'a t` |
| val | [`permute`](../sig/TENSOR_DUAL.md#val-permute) | `'a t * int list -> 'a t` |
| val | [`pow`](../sig/TENSOR_DUAL.md#val-pow) | `'a t * 'a t -> 'a t` |
| val | [`primal`](../sig/TENSOR_DUAL.md#val-primal) | `'a t -> 'a Tensor.t` |
| val | [`relu`](../sig/TENSOR_DUAL.md#val-relu) | `'a t -> 'a t` |
| val | [`reshape`](../sig/TENSOR_DUAL.md#val-reshape) | `'a t * int list -> 'a t` |
| val | [`scale`](../sig/TENSOR_DUAL.md#val-scale) | `'a * 'a t -> 'a t` |
| val | [`shape`](../sig/TENSOR_DUAL.md#val-shape) | `'a t -> int list` |
| val | [`sigmoid`](../sig/TENSOR_DUAL.md#val-sigmoid) | `'a t -> 'a t` |
| val | [`silu`](../sig/TENSOR_DUAL.md#val-silu) | `'a t -> 'a t` |
| val | [`sin`](../sig/TENSOR_DUAL.md#val-sin) | `'a t -> 'a t` |
| val | [`sinh`](../sig/TENSOR_DUAL.md#val-sinh) | `'a t -> 'a t` |
| val | [`slice`](../sig/TENSOR_DUAL.md#val-slice) | `'a t * Tensor.slice_item list -> 'a t` |
| val | [`softmax`](../sig/TENSOR_DUAL.md#val-softmax) | `{axis : int} -> 'a t -> 'a t` |
| val | [`softplus`](../sig/TENSOR_DUAL.md#val-softplus) | `'a t -> 'a t` |
| val | [`sqrt`](../sig/TENSOR_DUAL.md#val-sqrt) | `'a t -> 'a t` |
| val | [`squeeze`](../sig/TENSOR_DUAL.md#val-squeeze) | `'a t * int list option -> 'a t` |
| val | [`stack`](../sig/TENSOR_DUAL.md#val-stack) | `{axis : int} -> 'a t list -> 'a t` |
| val | [`sub`](../sig/TENSOR_DUAL.md#val-sub) | `'a t * 'a t -> 'a t` |
| val | [`sum`](../sig/TENSOR_DUAL.md#val-sum) | `{axes : int list option, keepdims : bool} -> 'a t -> 'a t` |
| val | [`tan`](../sig/TENSOR_DUAL.md#val-tan) | `'a t -> 'a t` |
| val | [`tangent`](../sig/TENSOR_DUAL.md#val-tangent) | `'a t -> 'a Tensor.t` |
| val | [`tanh`](../sig/TENSOR_DUAL.md#val-tanh) | `'a t -> 'a t` |
| val | [`transpose`](../sig/TENSOR_DUAL.md#val-transpose) | `'a t -> 'a t` |
| val | [`transpose2d`](../sig/TENSOR_DUAL.md#val-transpose2d) | `'a t -> 'a t` |
| val | [`unsqueeze`](../sig/TENSOR_DUAL.md#val-unsqueeze) | `'a t * int -> 'a t` |
| val | [`whereOp`](../sig/TENSOR_DUAL.md#val-whereop) | `bool Tensor.t * 'a t * 'a t -> 'a t` |

---

<sub>Generated by runedoc from lib/autograd/tensor\_dual.sml; do not edit.</sub>
