# signature TENSOR_DUAL

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **TENSOR_DUAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 68 of 68 entries documented |
| Tests | not listed |
| Source | [lib/autograd/tensor\_dual\_sig.sml](../../../../lib/autograd/tensor_dual_sig.sml) |

## Synopsis

```sml
signature TENSOR_DUAL
structure TensorDual :> TENSOR_DUAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorDual`](../str/TensorDual.md) | Forward-mode dual tensors pairing primal and tangent `'a Tensor.t` values for exact Jacobian-vector products ([`jvp`](#val-jvp)) and forward-mode Jacobians ([`jacfwd`](#val-jacfwd)). | [lib/autograd/tensor\_dual.sml](../../../../lib/autograd/tensor_dual.sml) |

Forward-mode dual tensors pairing primal and tangent `'a Tensor.t` values
for exact Jacobian-vector products ([`jvp`](#val-jvp)) and forward-mode Jacobians ([`jacfwd`](#val-jacfwd)).

**Equivalents** JAX `jax.jvp` / `jax.jacfwd` / `custom_jvp`,
PyTorch `torch.func.jvp` / `torch.func.jacfwd`.

## Contents

[Constructors &amp; Accessors](#constructors--accessors) &middot;
[Elementwise Arithmetic &amp; Comparisons](#elementwise-arithmetic--comparisons) &middot;
[Elementary Transcendentals &amp; Activations](#elementary-transcendentals--activations) &middot;
[Linear Algebra, Reductions &amp; Views](#linear-algebra-reductions--views) &middot;
[Forward-Mode Differentiation Drivers](#forward-mode-differentiation-drivers)

## Interface

<pre>
signature TENSOR_DUAL =
sig
  type 'a <a href="#type-t">t</a>
  type <a href="#type-f64">f64</a> = real t
  type <a href="#type-f32">f32</a> = Real32.real t
  type <a href="#type-f16">f16</a> = TensorDtype.Float16.t t
  type <a href="#type-bf16">bf16</a> = TensorDtype.BFloat16.t t
  val <a href="#val-const">const</a> : 'a Tensor.t -&gt; 'a t
  val <a href="#val-make">make</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'a t
  val <a href="#val-primal">primal</a> : 'a t -&gt; 'a Tensor.t
  val <a href="#val-tangent">tangent</a> : 'a t -&gt; 'a Tensor.t
  val <a href="#val-dtype">dtype</a> : 'a t -&gt; 'a TensorDtype.dtype
  val <a href="#val-shape">shape</a> : 'a t -&gt; int list
  val <a href="#val-add">add</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-sub">sub</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-mul">mul</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-divop">divOp</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-neg">neg</a> : 'a t -&gt; 'a t
  val <a href="#val-abs">abs</a> : 'a t -&gt; 'a t
  val <a href="#val-scale">scale</a> : 'a * 'a t -&gt; 'a t
  val <a href="#val-pow">pow</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-clip">clip</a> : {<a href="#fld-clip.min">min</a> : 'a option, <a href="#fld-clip.max">max</a> : 'a option} -&gt; 'a t -&gt; 'a t
  val <a href="#val-maximum">maximum</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-minimum">minimum</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-whereop">whereOp</a> : Tensor.mask * 'a t * 'a t -&gt; 'a t
  val <a href="#val-exp">exp</a> : 'a t -&gt; 'a t
  val <a href="#val-expm1">expm1</a> : 'a t -&gt; 'a t
  val <a href="#val-ln">ln</a> : 'a t -&gt; 'a t
  val <a href="#val-log1p">log1p</a> : 'a t -&gt; 'a t
  val <a href="#val-sqrt">sqrt</a> : 'a t -&gt; 'a t
  val <a href="#val-sin">sin</a> : 'a t -&gt; 'a t
  val <a href="#val-cos">cos</a> : 'a t -&gt; 'a t
  val <a href="#val-tan">tan</a> : 'a t -&gt; 'a t
  val <a href="#val-asin">asin</a> : 'a t -&gt; 'a t
  val <a href="#val-acos">acos</a> : 'a t -&gt; 'a t
  val <a href="#val-atan">atan</a> : 'a t -&gt; 'a t
  val <a href="#val-sinh">sinh</a> : 'a t -&gt; 'a t
  val <a href="#val-cosh">cosh</a> : 'a t -&gt; 'a t
  val <a href="#val-tanh">tanh</a> : 'a t -&gt; 'a t
  val <a href="#val-erf">erf</a> : 'a t -&gt; 'a t
  val <a href="#val-sigmoid">sigmoid</a> : 'a t -&gt; 'a t
  val <a href="#val-softplus">softplus</a> : 'a t -&gt; 'a t
  val <a href="#val-relu">relu</a> : 'a t -&gt; 'a t
  val <a href="#val-gelu">gelu</a> : 'a t -&gt; 'a t
  val <a href="#val-silu">silu</a> : 'a t -&gt; 'a t
  val <a href="#val-matmul">matmul</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-bmm">bmm</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-einsum">einsum</a> : string * 'a t list -&gt; 'a t
  val <a href="#val-sum">sum</a> : Tensor.reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-mean">mean</a> : Tensor.reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-logsumexp">logsumexp</a> : {<a href="#fld-logsumexp.axes">axes</a> : int list option, <a href="#fld-logsumexp.keepdims">keepdims</a> : bool} -&gt; 'a t -&gt; 'a t
  val <a href="#val-softmax">softmax</a> : {<a href="#fld-softmax.axis">axis</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-logsoftmax">logSoftmax</a> : {<a href="#fld-logsoftmax.axis">axis</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-reshape">reshape</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-transpose">transpose</a> : 'a t -&gt; 'a t
  val <a href="#val-transpose2d">transpose2d</a> : 'a t -&gt; 'a t
  val <a href="#val-permute">permute</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-squeeze">squeeze</a> : 'a t * int list option -&gt; 'a t
  val <a href="#val-unsqueeze">unsqueeze</a> : 'a t * int -&gt; 'a t
  val <a href="#val-broadcastto">broadcastTo</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-slice">slice</a> : 'a t * Tensor.slice_item list -&gt; 'a t
  val <a href="#val-flip">flip</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-concat">concat</a> : {<a href="#fld-concat.axis">axis</a> : int} -&gt; 'a t list -&gt; 'a t
  val <a href="#val-stack">stack</a> : {<a href="#fld-stack.axis">axis</a> : int} -&gt; 'a t list -&gt; 'a t
  val <a href="#val-cast">cast</a> : 'b TensorDtype.dtype -&gt; 'a t -&gt; 'b t
  val <a href="#val-jvp">jvp</a> : ('a t -&gt; 'b t) -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'b Tensor.t * 'b Tensor.t
  val <a href="#val-jvplist">jvpList</a> : ('a t list -&gt; 'b t list) -&gt; ('a Tensor.t * 'a Tensor.t) list -&gt; ('b Tensor.t * 'b Tensor.t) list
  val <a href="#val-jacfwd">jacfwd</a> : ('a t -&gt; 'b t) -&gt; 'a Tensor.t -&gt; 'b Tensor.t
  val <a href="#val-customjvp">customJvp</a> : {<a href="#fld-customjvp.forward">forward</a> : 'a Tensor.t * 'a Tensor.t -&gt; 'b Tensor.t * 'b Tensor.t} -&gt; 'a t -&gt; 'b t
  val <a href="#val-customjvplist">customJvpList</a> : {<a href="#fld-customjvplist.forward">forward</a> : 'a Tensor.t list * 'a Tensor.t list -&gt; 'b Tensor.t list * 'b Tensor.t list} -&gt; 'a t list -&gt; 'b t list
end
</pre>

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Forward-mode dual tensor pairing primal and tangent tensors of element type `'a`.

### <a name="type-f64"></a>`f64`

```sml
type f64 = real t
```

64-bit IEEE binary64 dual tensor.

### <a name="type-f32"></a>`f32`

```sml
type f32 = Real32.real t
```

32-bit IEEE binary32 dual tensor.

### <a name="type-f16"></a>`f16`

```sml
type f16 = TensorDtype.Float16.t t
```

16-bit IEEE binary16 dual tensor.

### <a name="type-bf16"></a>`bf16`

```sml
type bf16 = TensorDtype.BFloat16.t t
```

16-bit bfloat16 dual tensor.

## Constructors &amp; Accessors

### <a name="val-const"></a>`const`

```sml
val const : 'a Tensor.t -> 'a t
```

`const x` constructs a dual tensor with primal `x` and zero tangent.

**Raises** [`AutogradError`](../str/AutogradError.md) with `UnsupportedDtype` if `x` is not a floating-point tensor.

### <a name="val-make"></a>`make`

```sml
val make : 'a Tensor.t * 'a Tensor.t -> 'a t
```

`make (p, t)` constructs a dual tensor with primal `p` and tangent `t`.

**Raises** [`AutogradError`](../str/AutogradError.md) on non-float dtype, dtype mismatch, or shape mismatch.

### <a name="val-primal"></a>`primal`

```sml
val primal : 'a t -> 'a Tensor.t
```

`primal d` returns the primal tensor of `d`.

### <a name="val-tangent"></a>`tangent`

```sml
val tangent : 'a t -> 'a Tensor.t
```

`tangent d` returns the tangent tensor of `d`.

### <a name="val-dtype"></a>`dtype`

```sml
val dtype : 'a t -> 'a TensorDtype.dtype
```

`dtype d` returns the element dtype witness of `d`.

### <a name="val-shape"></a>`shape`

```sml
val shape : 'a t -> int list
```

`shape d` returns the shape of `d`.

## Elementwise Arithmetic &amp; Comparisons

### <a name="val-add"></a>`add`

```sml
val add : 'a t * 'a t -> 'a t
```

`add (a, b)` computes `a + b` with broadcasting.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a t * 'a t -> 'a t
```

`sub (a, b)` computes `a - b` with broadcasting.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a t * 'a t -> 'a t
```

`mul (a, b)` computes `a * b` with broadcasting.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : 'a t * 'a t -> 'a t
```

`divOp (a, b)` computes `a / b` with broadcasting.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a t -> 'a t
```

`neg a` computes `-a`.

### <a name="val-abs"></a>`abs`

```sml
val abs : 'a t -> 'a t
```

`abs a` computes elementwise `|a|`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a * 'a t -> 'a t
```

`scale (c, a)` multiplies dual tensor `a` by constant scalar `c`.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a t * 'a t -> 'a t
```

`pow (a, b)` computes `a^b` with broadcasting.

### <a name="val-clip"></a>`clip`

```sml
val clip : {min : 'a option, max : 'a option} -> 'a t -> 'a t
```

`clip {min, max} a` clamps elements of `a` to `[min, max]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clip.min"></a>`min` | `'a option` |  |
| <a name="fld-clip.max"></a>`max` | `'a option` |  |

### <a name="val-maximum"></a>`maximum`

```sml
val maximum : 'a t * 'a t -> 'a t
```

`maximum (a, b)` computes elementwise maximum with broadcasting and 0.5 tie split.

### <a name="val-minimum"></a>`minimum`

```sml
val minimum : 'a t * 'a t -> 'a t
```

`minimum (a, b)` computes elementwise minimum with broadcasting and 0.5 tie split.

### <a name="val-whereop"></a>`whereOp`

```sml
val whereOp : Tensor.mask * 'a t * 'a t -> 'a t
```

`whereOp (cond, a, b)` selects `a` where `cond` is `true`, else `b`.

## Elementary Transcendentals &amp; Activations

### <a name="val-exp"></a>`exp`

```sml
val exp : 'a t -> 'a t
```

`exp a` computes elementwise `exp(a)`.

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : 'a t -> 'a t
```

`expm1 a` computes elementwise `exp(a) - 1`.

### <a name="val-ln"></a>`ln`

```sml
val ln : 'a t -> 'a t
```

`ln a` computes elementwise natural logarithm `ln(a)`.

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : 'a t -> 'a t
```

`log1p a` computes elementwise `ln(1 + a)`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : 'a t -> 'a t
```

`sqrt a` computes elementwise square root.

### <a name="val-sin"></a>`sin`

```sml
val sin : 'a t -> 'a t
```

`sin a` computes elementwise sine.

### <a name="val-cos"></a>`cos`

```sml
val cos : 'a t -> 'a t
```

`cos a` computes elementwise cosine.

### <a name="val-tan"></a>`tan`

```sml
val tan : 'a t -> 'a t
```

`tan a` computes elementwise tangent.

### <a name="val-asin"></a>`asin`

```sml
val asin : 'a t -> 'a t
```

`asin a` computes elementwise arc sine.

### <a name="val-acos"></a>`acos`

```sml
val acos : 'a t -> 'a t
```

`acos a` computes elementwise arc cosine.

### <a name="val-atan"></a>`atan`

```sml
val atan : 'a t -> 'a t
```

`atan a` computes elementwise arc tangent.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : 'a t -> 'a t
```

`sinh a` computes elementwise hyperbolic sine.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : 'a t -> 'a t
```

`cosh a` computes elementwise hyperbolic cosine.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : 'a t -> 'a t
```

`tanh a` computes elementwise hyperbolic tangent.

### <a name="val-erf"></a>`erf`

```sml
val erf : 'a t -> 'a t
```

`erf a` computes elementwise Gauss error function using [`Special.erf`](../../math/float/sig/SPECIAL.md#val-erf).

### <a name="val-sigmoid"></a>`sigmoid`

```sml
val sigmoid : 'a t -> 'a t
```

`sigmoid a` computes elementwise logistic sigmoid.

### <a name="val-softplus"></a>`softplus`

```sml
val softplus : 'a t -> 'a t
```

`softplus a` computes elementwise `ln(1 + exp(a))`.

### <a name="val-relu"></a>`relu`

```sml
val relu : 'a t -> 'a t
```

`relu a` computes elementwise rectified linear unit `max(0, a)`.

### <a name="val-gelu"></a>`gelu`

```sml
val gelu : 'a t -> 'a t
```

`gelu a` computes exact Gaussian Error Linear Unit `a * Phi(a)`.

### <a name="val-silu"></a>`silu`

```sml
val silu : 'a t -> 'a t
```

`silu a` computes elementwise `a * sigmoid(a)`.

## Linear Algebra, Reductions &amp; Views

### <a name="val-matmul"></a>`matmul`

```sml
val matmul : 'a t * 'a t -> 'a t
```

`matmul (a, b)` computes batched matrix multiplication with [`Blas.matmul`](../../tensor/sig/BLAS.md#val-matmul).

### <a name="val-bmm"></a>`bmm`

```sml
val bmm : 'a t * 'a t -> 'a t
```

`bmm (a, b)` computes strict 3-D batched matrix multiplication with [`Blas.bmm`](../../tensor/sig/BLAS.md#val-bmm).

### <a name="val-einsum"></a>`einsum`

```sml
val einsum : string * 'a t list -> 'a t
```

`einsum (expr, xs)` evaluates Einstein summation `expr` over dual tensors `xs`.

### <a name="val-sum"></a>`sum`

```sml
val sum : Tensor.reduce_opts -> 'a t -> 'a t
```

`sum opts a` sums `a` according to `opts`.

### <a name="val-mean"></a>`mean`

```sml
val mean : Tensor.reduce_opts -> 'a t -> 'a t
```

`mean opts a` computes arithmetic mean of `a` according to `opts`.

### <a name="val-logsumexp"></a>`logsumexp`

```sml
val logsumexp : {axes : int list option, keepdims : bool} -> 'a t -> 'a t
```

`logsumexp opts a` computes overflow-safe `ln(sum(exp(a)))` along `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logsumexp.axes"></a>`axes` | `int list option` |  |
| <a name="fld-logsumexp.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-softmax"></a>`softmax`

```sml
val softmax : {axis : int} -> 'a t -> 'a t
```

`softmax opts a` computes normalized exponential probabilities along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-softmax.axis"></a>`axis` | `int` |  |

### <a name="val-logsoftmax"></a>`logSoftmax`

```sml
val logSoftmax : {axis : int} -> 'a t -> 'a t
```

`logSoftmax opts a` computes `a - logsumexp(a)` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logsoftmax.axis"></a>`axis` | `int` |  |

### <a name="val-reshape"></a>`reshape`

```sml
val reshape : 'a t * int list -> 'a t
```

`reshape (a, shape)` reshapes `a` to `shape`.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a t -> 'a t
```

`transpose a` reverses all axes of `a`.

### <a name="val-transpose2d"></a>`transpose2d`

```sml
val transpose2d : 'a t -> 'a t
```

`transpose2d a` swaps the last two axes of `a`.

### <a name="val-permute"></a>`permute`

```sml
val permute : 'a t * int list -> 'a t
```

`permute (a, axes)` reorders axes of `a` according to `axes`.

### <a name="val-squeeze"></a>`squeeze`

```sml
val squeeze : 'a t * int list option -> 'a t
```

`squeeze (a, axesOpt)` drops size-1 dimensions of `a`.

### <a name="val-unsqueeze"></a>`unsqueeze`

```sml
val unsqueeze : 'a t * int -> 'a t
```

`unsqueeze (a, axis)` inserts a size-1 dimension at `axis`.

### <a name="val-broadcastto"></a>`broadcastTo`

```sml
val broadcastTo : 'a t * int list -> 'a t
```

`broadcastTo (a, shape)` broadcasts `a` to `shape`.

### <a name="val-slice"></a>`slice`

```sml
val slice : 'a t * Tensor.slice_item list -> 'a t
```

`slice (a, items)` slices `a` according to `items`.

### <a name="val-flip"></a>`flip`

```sml
val flip : 'a t * int list -> 'a t
```

`flip (a, axes)` reverses elements of `a` along `axes`.

### <a name="val-concat"></a>`concat`

```sml
val concat : {axis : int} -> 'a t list -> 'a t
```

`concat {axis} xs` concatenates dual tensors `xs` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-concat.axis"></a>`axis` | `int` |  |

### <a name="val-stack"></a>`stack`

```sml
val stack : {axis : int} -> 'a t list -> 'a t
```

`stack {axis} xs` stacks equal-shape dual tensors `xs` along a new `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stack.axis"></a>`axis` | `int` |  |

### <a name="val-cast"></a>`cast`

```sml
val cast : 'b TensorDtype.dtype -> 'a t -> 'b t
```

`cast dt a` converts dual tensor `a` to target float dtype `dt`.

## Forward-Mode Differentiation Drivers

### <a name="val-jvp"></a>`jvp`

```sml
val jvp : ('a t -> 'b t) -> 'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t
```

`jvp f (x, v)` evaluates `(f(x), J_f(x) v)` in a single forward pass.

### <a name="val-jvplist"></a>`jvpList`

```sml
val jvpList : ('a t list -> 'b t list) -> ('a Tensor.t * 'a Tensor.t) list -> ('b Tensor.t * 'b Tensor.t) list
```

`jvpList f pairs` evaluates multi-input, multi-output Jacobian-vector products.

### <a name="val-jacfwd"></a>`jacfwd`

```sml
val jacfwd : ('a t -> 'b t) -> 'a Tensor.t -> 'b Tensor.t
```

`jacfwd f x` computes the full Jacobian `J_f(x)` of shape `outShape @ inShape`.

### <a name="val-customjvp"></a>`customJvp`

```sml
val customJvp : {forward : 'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t} -> 'a t -> 'b t
```

`customJvp {forward} x` applies a custom forward-mode JVP rule to `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customjvp.forward"></a>`forward` | `'a Tensor.t * 'a Tensor.t -> 'b Tensor.t * 'b Tensor.t` |  |

### <a name="val-customjvplist"></a>`customJvpList`

```sml
val customJvpList : {forward : 'a Tensor.t list * 'a Tensor.t list -> 'b Tensor.t list * 'b Tensor.t list} -> 'a t list -> 'b t list
```

`customJvpList {forward} xs` applies a custom multi-input/output JVP rule.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customjvplist.forward"></a>`forward` | `'a Tensor.t list * 'a Tensor.t list -> 'b Tensor.t list * 'b Tensor.t list` |  |

---

<sub>Generated by runedoc from lib/autograd/tensor\_dual\_sig.sml; do not edit.</sub>
