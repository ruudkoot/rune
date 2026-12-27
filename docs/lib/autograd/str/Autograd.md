# structure Autograd

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **Autograd**

|  |  |
| --- | --- |
| Signature | [`AUTOGRAD`](../sig/AUTOGRAD.md) |
| Status | required |
| Members | 138 |
| Tests | not listed |
| Source | [lib/autograd/autograd.sml](../../../../lib/autograd/autograd.sml) |

## Synopsis

```sml
structure Autograd :> AUTOGRAD
```

Witness-typed dynamic reverse-mode automatic differentiation (`'a var`)
over lexically scoped [`tape`](../sig/AUTOGRAD.md#type-tape) graphs with broadcasting adjoints and custom VJPs.

## Members

What each means is on [`AUTOGRAD`](../sig/AUTOGRAD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bf16`](../sig/AUTOGRAD.md#type-bf16) | `TensorDtype.BFloat16.t var` |
| type | [`c128`](../sig/AUTOGRAD.md#type-c128) | `{im : real, re : real} var` |
| type | [`c64`](../sig/AUTOGRAD.md#type-c64) | `{im : Real32.real, re : Real32.real} var` |
| type | [`f16`](../sig/AUTOGRAD.md#type-f16) | `TensorDtype.Float16.t var` |
| type | [`f32`](../sig/AUTOGRAD.md#type-f32) | `Real32.real var` |
| type | [`f64`](../sig/AUTOGRAD.md#type-f64) | `real var` |
| type | [`tape`](../sig/AUTOGRAD.md#type-tape) | *a type of its own* |
| type | [`var`](../sig/AUTOGRAD.md#type-var) | *a type of its own* |
| val | [`abs`](../sig/AUTOGRAD.md#val-abs) | `'a var -> 'a var` |
| val | [`absC128`](../sig/AUTOGRAD.md#val-absc128) | `c128 -> f64` |
| val | [`absC64`](../sig/AUTOGRAD.md#val-absc64) | `c64 -> f32` |
| val | [`absSqC128`](../sig/AUTOGRAD.md#val-abssqc128) | `c128 -> f64` |
| val | [`absSqC64`](../sig/AUTOGRAD.md#val-abssqc64) | `c64 -> f32` |
| val | [`add`](../sig/AUTOGRAD.md#val-add) | `'a var * 'a var -> 'a var` |
| val | [`angleC128`](../sig/AUTOGRAD.md#val-anglec128) | `c128 -> f64` |
| val | [`angleC64`](../sig/AUTOGRAD.md#val-anglec64) | `c64 -> f32` |
| val | [`backward`](../sig/AUTOGRAD.md#val-backward) | `tape -> 'a var -> unit` |
| val | [`backwardVar`](../sig/AUTOGRAD.md#val-backwardvar) | `tape -> 'a var -> unit` |
| val | [`backwardVarWith`](../sig/AUTOGRAD.md#val-backwardvarwith) | `tape -> 'a var * 'a var -> unit` |
| val | [`backwardWith`](../sig/AUTOGRAD.md#val-backwardwith) | `tape -> 'a var * 'a Tensor.t -> unit` |
| val | [`bmm`](../sig/AUTOGRAD.md#val-bmm) | `'a var * 'a var -> 'a var` |
| val | [`broadcastTo`](../sig/AUTOGRAD.md#val-broadcastto) | `'a var * int list -> 'a var` |
| val | [`cast`](../sig/AUTOGRAD.md#val-cast) | `'a TensorDtype.dtype -> 'b var -> 'a var` |
| val | [`checkpoint`](../sig/AUTOGRAD.md#val-checkpoint) | `('a var list -> Random.gen -> 'a var list) -> 'a var list -> Random.gen -> 'a var list` |
| val | [`chunk`](../sig/AUTOGRAD.md#val-chunk) | `{axis : int, chunks : int} -> 'a var -> 'a var list` |
| val | [`clip`](../sig/AUTOGRAD.md#val-clip) | `{max : 'a option, min : 'a option} -> 'a var -> 'a var` |
| val | [`closeTape`](../sig/AUTOGRAD.md#val-closetape) | `tape -> unit` |
| val | [`col2im`](../sig/AUTOGRAD.md#val-col2im) | `{dilation : int * int, kernel : int * int, outputSize : int * int, padding : int * int, stride : int * int} -> 'a var -> 'a var` |
| val | [`col2im1d`](../sig/AUTOGRAD.md#val-col2im1d) | `{dilation : int, kernel : int, outputLen : int, padding : int, stride : int} -> 'a var -> 'a var` |
| val | [`col2im3d`](../sig/AUTOGRAD.md#val-col2im3d) | `{dilation : int * int * int, kernel : int * int * int, outputSize : int * int * int, padding : int * int * int, stride : int * int * int} -> 'a var -> 'a var` |
| val | [`concat`](../sig/AUTOGRAD.md#val-concat) | `{axis : int} -> 'a var list -> 'a var` |
| val | [`conj`](../sig/AUTOGRAD.md#val-conj) | `'a var -> 'a var` |
| val | [`const`](../sig/AUTOGRAD.md#val-const) | `'a Tensor.t -> 'a var` |
| val | [`cos`](../sig/AUTOGRAD.md#val-cos) | `'a var -> 'a var` |
| val | [`cosh`](../sig/AUTOGRAD.md#val-cosh) | `'a var -> 'a var` |
| val | [`customVjp`](../sig/AUTOGRAD.md#val-customvjp) | `{forward : 'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list)} -> 'a var list -> 'b var` |
| val | [`customVjpHigherOrder`](../sig/AUTOGRAD.md#val-customvjphigherorder) | `{forward : 'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list), forwardVar : ('a var list -> 'b var * ('b var -> 'a var list)) option} -> 'a var list -> 'b var` |
| val | [`customVjpMulti`](../sig/AUTOGRAD.md#val-customvjpmulti) | `{forward : 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)} -> 'a var list -> 'b var list` |
| val | [`customVjpMultiHigherOrder`](../sig/AUTOGRAD.md#val-customvjpmultihigherorder) | `{forward : 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list), forwardVar : ('a var list -> 'b var list * ('b var list -> 'a var list)) option} -> 'a var list -> 'b var list` |
| val | [`digamma`](../sig/AUTOGRAD.md#val-digamma) | `'a var -> 'a var` |
| val | [`divOp`](../sig/AUTOGRAD.md#val-divop) | `'a var * 'a var -> 'a var` |
| val | [`dtype`](../sig/AUTOGRAD.md#val-dtype) | `'a var -> 'a TensorDtype.dtype` |
| val | [`einsum`](../sig/AUTOGRAD.md#val-einsum) | `string * 'a var list -> 'a var` |
| val | [`enableGrad`](../sig/AUTOGRAD.md#val-enablegrad) | `(unit -> 'a) -> 'a` |
| val | [`erf`](../sig/AUTOGRAD.md#val-erf) | `'a var -> 'a var` |
| val | [`erfc`](../sig/AUTOGRAD.md#val-erfc) | `'a var -> 'a var` |
| val | [`exp`](../sig/AUTOGRAD.md#val-exp) | `'a var -> 'a var` |
| val | [`expm1`](../sig/AUTOGRAD.md#val-expm1) | `'a var -> 'a var` |
| val | [`flip`](../sig/AUTOGRAD.md#val-flip) | `'a var * int list -> 'a var` |
| val | [`gather`](../sig/AUTOGRAD.md#val-gather) | `{axis : int} -> 'a var * Int64.int Tensor.t -> 'a var` |
| val | [`gelu`](../sig/AUTOGRAD.md#val-gelu) | `'a var -> 'a var` |
| val | [`gemm`](../sig/AUTOGRAD.md#val-gemm) | `{a : 'a var, alpha : 'a, b : 'a var, beta : 'a, c : 'a var option, transA : Blas.trans, transB : Blas.trans} -> 'a var` |
| val | [`grad`](../sig/AUTOGRAD.md#val-grad) | `('a var -> 'b var) -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`gradList`](../sig/AUTOGRAD.md#val-gradlist) | `('a var list -> 'b var) -> 'a Tensor.t list -> 'a Tensor.t list` |
| val | [`gradOf`](../sig/AUTOGRAD.md#val-gradof) | `tape -> 'a var -> 'a Tensor.t` |
| val | [`gradVarOf`](../sig/AUTOGRAD.md#val-gradvarof) | `tape -> 'a var -> 'a var` |
| val | [`gradWithGraph`](../sig/AUTOGRAD.md#val-gradwithgraph) | `('a var -> 'b var) -> 'a var -> 'a var` |
| val | [`hessian`](../sig/AUTOGRAD.md#val-hessian) | `('a var -> 'b var) -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`hvp`](../sig/AUTOGRAD.md#val-hvp) | `('a var -> 'b var) -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t` |
| val | [`im2col`](../sig/AUTOGRAD.md#val-im2col) | `{dilation : int * int, kernel : int * int, padding : int * int, stride : int * int} -> 'a var -> 'a var` |
| val | [`im2col1d`](../sig/AUTOGRAD.md#val-im2col1d) | `{dilation : int, kernel : int, padding : int, stride : int} -> 'a var -> 'a var` |
| val | [`im2col3d`](../sig/AUTOGRAD.md#val-im2col3d) | `{dilation : int * int * int, kernel : int * int * int, padding : int * int * int, stride : int * int * int} -> 'a var -> 'a var` |
| val | [`imagPartC128`](../sig/AUTOGRAD.md#val-imagpartc128) | `c128 -> f64` |
| val | [`imagPartC64`](../sig/AUTOGRAD.md#val-imagpartc64) | `c64 -> f32` |
| val | [`indexSelect`](../sig/AUTOGRAD.md#val-indexselect) | `{axis : int} -> 'a var * int vector -> 'a var` |
| val | [`isClosed`](../sig/AUTOGRAD.md#val-isclosed) | `tape -> bool` |
| val | [`isCreateGraph`](../sig/AUTOGRAD.md#val-iscreategraph) | `unit -> bool` |
| val | [`isGradEnabled`](../sig/AUTOGRAD.md#val-isgradenabled) | `unit -> bool` |
| val | [`isTracked`](../sig/AUTOGRAD.md#val-istracked) | `'a var -> bool` |
| val | [`jacrev`](../sig/AUTOGRAD.md#val-jacrev) | `('a var -> 'a var) -> 'a Tensor.t -> 'a Tensor.t` |
| val | [`lbeta`](../sig/AUTOGRAD.md#val-lbeta) | `'a var * 'a var -> 'a var` |
| val | [`lgamma`](../sig/AUTOGRAD.md#val-lgamma) | `'a var -> 'a var` |
| val | [`ln`](../sig/AUTOGRAD.md#val-ln) | `'a var -> 'a var` |
| val | [`log1p`](../sig/AUTOGRAD.md#val-log1p) | `'a var -> 'a var` |
| val | [`logNdtr`](../sig/AUTOGRAD.md#val-logndtr) | `'a var -> 'a var` |
| val | [`logSoftmax`](../sig/AUTOGRAD.md#val-logsoftmax) | `{axis : int} -> 'a var -> 'a var` |
| val | [`logit`](../sig/AUTOGRAD.md#val-logit) | `'a var -> 'a var` |
| val | [`logsumexp`](../sig/AUTOGRAD.md#val-logsumexp) | `{axes : int list option, keepdims : bool} -> 'a var -> 'a var` |
| val | [`makeComplex128`](../sig/AUTOGRAD.md#val-makecomplex128) | `f64 * f64 -> c128` |
| val | [`makeComplex64`](../sig/AUTOGRAD.md#val-makecomplex64) | `f32 * f32 -> c64` |
| val | [`matmul`](../sig/AUTOGRAD.md#val-matmul) | `'a var * 'a var -> 'a var` |
| val | [`max`](../sig/AUTOGRAD.md#val-max) | `{axes : int list option, keepdims : bool} -> 'a var -> 'a var` |
| val | [`maximum`](../sig/AUTOGRAD.md#val-maximum) | `'a var * 'a var -> 'a var` |
| val | [`mean`](../sig/AUTOGRAD.md#val-mean) | `{axes : int list option, keepdims : bool} -> 'a var -> 'a var` |
| val | [`min`](../sig/AUTOGRAD.md#val-min) | `{axes : int list option, keepdims : bool} -> 'a var -> 'a var` |
| val | [`minimum`](../sig/AUTOGRAD.md#val-minimum) | `'a var * 'a var -> 'a var` |
| val | [`mul`](../sig/AUTOGRAD.md#val-mul) | `'a var * 'a var -> 'a var` |
| val | [`neg`](../sig/AUTOGRAD.md#val-neg) | `'a var -> 'a var` |
| val | [`nestedVar`](../sig/AUTOGRAD.md#val-nestedvar) | `tape -> 'a var -> 'a var` |
| val | [`newTape`](../sig/AUTOGRAD.md#val-newtape) | `unit -> tape` |
| val | [`noGrad`](../sig/AUTOGRAD.md#val-nograd) | `(unit -> 'a) -> 'a` |
| val | [`nodeCount`](../sig/AUTOGRAD.md#val-nodecount) | `tape -> int` |
| val | [`norm`](../sig/AUTOGRAD.md#val-norm) | `{axes : int list option, keepdims : bool, kind : Tensor.norm_kind} -> 'a var -> 'a var` |
| val | [`padConstant`](../sig/AUTOGRAD.md#val-padconstant) | `{value : 'a, widths : (int * int) list} -> 'a var -> 'a var` |
| val | [`permute`](../sig/AUTOGRAD.md#val-permute) | `'a var * int list -> 'a var` |
| val | [`pow`](../sig/AUTOGRAD.md#val-pow) | `'a var * 'a var -> 'a var` |
| val | [`primal`](../sig/AUTOGRAD.md#val-primal) | `'a var -> 'a Tensor.t` |
| val | [`rank`](../sig/AUTOGRAD.md#val-rank) | `'a var -> int` |
| val | [`realPartC128`](../sig/AUTOGRAD.md#val-realpartc128) | `c128 -> f64` |
| val | [`realPartC64`](../sig/AUTOGRAD.md#val-realpartc64) | `c64 -> f32` |
| val | [`relu`](../sig/AUTOGRAD.md#val-relu) | `'a var -> 'a var` |
| val | [`reshape`](../sig/AUTOGRAD.md#val-reshape) | `'a var * int list -> 'a var` |
| val | [`scale`](../sig/AUTOGRAD.md#val-scale) | `'a * 'a var -> 'a var` |
| val | [`scatterAdd`](../sig/AUTOGRAD.md#val-scatteradd) | `{axis : int} -> {dst : 'a var, index : Int64.int Tensor.t, src : 'a var} -> 'a var` |
| val | [`shape`](../sig/AUTOGRAD.md#val-shape) | `'a var -> int list` |
| val | [`sigmoid`](../sig/AUTOGRAD.md#val-sigmoid) | `'a var -> 'a var` |
| val | [`silu`](../sig/AUTOGRAD.md#val-silu) | `'a var -> 'a var` |
| val | [`sin`](../sig/AUTOGRAD.md#val-sin) | `'a var -> 'a var` |
| val | [`sinh`](../sig/AUTOGRAD.md#val-sinh) | `'a var -> 'a var` |
| val | [`size`](../sig/AUTOGRAD.md#val-size) | `'a var -> int` |
| val | [`slice`](../sig/AUTOGRAD.md#val-slice) | `'a var * Tensor.slice_item list -> 'a var` |
| val | [`softmax`](../sig/AUTOGRAD.md#val-softmax) | `{axis : int} -> 'a var -> 'a var` |
| val | [`softplus`](../sig/AUTOGRAD.md#val-softplus) | `'a var -> 'a var` |
| val | [`split`](../sig/AUTOGRAD.md#val-split) | `{axis : int, sizes : int list} -> 'a var -> 'a var list` |
| val | [`sqrt`](../sig/AUTOGRAD.md#val-sqrt) | `'a var -> 'a var` |
| val | [`squeeze`](../sig/AUTOGRAD.md#val-squeeze) | `'a var * int list option -> 'a var` |
| val | [`stack`](../sig/AUTOGRAD.md#val-stack) | `{axis : int} -> 'a var list -> 'a var` |
| val | [`std`](../sig/AUTOGRAD.md#val-std) | `{axes : int list option, ddof : int, keepdims : bool} -> 'a var -> 'a var` |
| val | [`stopGradient`](../sig/AUTOGRAD.md#val-stopgradient) | `'a var -> 'a var` |
| val | [`sub`](../sig/AUTOGRAD.md#val-sub) | `'a var * 'a var -> 'a var` |
| val | [`sum`](../sig/AUTOGRAD.md#val-sum) | `{axes : int list option, keepdims : bool} -> 'a var -> 'a var` |
| val | [`tan`](../sig/AUTOGRAD.md#val-tan) | `'a var -> 'a var` |
| val | [`tanh`](../sig/AUTOGRAD.md#val-tanh) | `'a var -> 'a var` |
| val | [`transpose`](../sig/AUTOGRAD.md#val-transpose) | `'a var -> 'a var` |
| val | [`transpose2d`](../sig/AUTOGRAD.md#val-transpose2d) | `'a var -> 'a var` |
| val | [`tril`](../sig/AUTOGRAD.md#val-tril) | `'a var * int -> 'a var` |
| val | [`triu`](../sig/AUTOGRAD.md#val-triu) | `'a var * int -> 'a var` |
| val | [`unsqueeze`](../sig/AUTOGRAD.md#val-unsqueeze) | `'a var * int -> 'a var` |
| val | [`valueAndGrad`](../sig/AUTOGRAD.md#val-valueandgrad) | `('a var -> 'b var) -> 'a Tensor.t -> 'b Tensor.t * 'a Tensor.t` |
| val | [`valueAndGradList`](../sig/AUTOGRAD.md#val-valueandgradlist) | `('a var list -> 'b var) -> 'a Tensor.t list -> 'b Tensor.t * 'a Tensor.t list` |
| val | [`variable`](../sig/AUTOGRAD.md#val-variable) | `tape -> 'a Tensor.t -> 'a var` |
| val | [`variance`](../sig/AUTOGRAD.md#val-variance) | `{axes : int list option, ddof : int, keepdims : bool} -> 'a var -> 'a var` |
| val | [`vjp`](../sig/AUTOGRAD.md#val-vjp) | `('a var -> 'b var) -> 'a Tensor.t -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t)` |
| val | [`vjpList`](../sig/AUTOGRAD.md#val-vjplist) | `('a var list -> 'b var list) -> 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)` |
| val | [`vjpWithGraph`](../sig/AUTOGRAD.md#val-vjpwithgraph) | `('a var list -> 'b var list) -> 'a var list -> 'b var list * ('b var list -> 'a var list)` |
| val | [`whereOp`](../sig/AUTOGRAD.md#val-whereop) | `bool Tensor.t * 'a var * 'a var -> 'a var` |
| val | [`withCreateGraph`](../sig/AUTOGRAD.md#val-withcreategraph) | `bool -> (unit -> 'a) -> 'a` |
| val | [`withTape`](../sig/AUTOGRAD.md#val-withtape) | `(tape -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/autograd/autograd.sml; do not edit.</sub>
