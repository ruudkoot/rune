# signature AUTOGRAD

[Automatic Differentiation](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **AUTOGRAD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 138 of 138 entries documented |
| Tests | not listed |
| Source | [lib/autograd/autograd\_sig.sml](../../../../lib/autograd/autograd_sig.sml) |

## Synopsis

```sml
signature AUTOGRAD
structure Autograd :> AUTOGRAD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Autograd`](../str/Autograd.md) | Witness-typed dynamic reverse-mode automatic differentiation (`'a var`) over lexically scoped [`tape`](#type-tape) graphs with broadcasting adjoints and custom VJPs. | [lib/autograd/autograd.sml](../../../../lib/autograd/autograd.sml) |

Witness-typed dynamic reverse-mode automatic differentiation (`'a var`)
over lexically scoped [`tape`](#type-tape) graphs with broadcasting adjoints and custom VJPs.

**Equivalents** PyTorch `torch.autograd`, JAX `jax.grad` / `jax.vjp`,
TensorFlow `tf.GradientTape`.

## Contents

[Tape Lifecycle &amp; Gradient Context](#tape-lifecycle--gradient-context) &middot;
[Variable Construction &amp; Queries](#variable-construction--queries) &middot;
[Reverse-Mode Differentiation Drivers](#reverse-mode-differentiation-drivers) &middot;
[Elementwise Arithmetic &amp; Comparisons](#elementwise-arithmetic--comparisons) &middot;
[Complex Wirtinger Primitives](#complex-wirtinger-primitives) &middot;
[Elementary Transcendentals &amp; Activations](#elementary-transcendentals--activations) &middot;
[Differentiable Reductions](#differentiable-reductions) &middot;
[Linear Algebra &amp; Tensor Contractions](#linear-algebra--tensor-contractions) &middot;
[Shape, Indexing, Casting &amp; Convolution Patching](#shape-indexing-casting--convolution-patching)

## Interface

<pre>
signature AUTOGRAD =
sig
  type 'a <a href="#type-var">var</a>
  type <a href="#type-f64">f64</a> = real var
  type <a href="#type-f32">f32</a> = Real32.real var
  type <a href="#type-f16">f16</a> = TensorDtype.Float16.t var
  type <a href="#type-bf16">bf16</a> = TensorDtype.BFloat16.t var
  type <a href="#type-c128">c128</a> = TensorDtype.complex128 var
  type <a href="#type-c64">c64</a> = TensorDtype.complex64 var
  type <a href="#type-tape">tape</a>
  val <a href="#val-withtape">withTape</a> : (tape -&gt; 'a) -&gt; 'a
  val <a href="#val-newtape">newTape</a> : unit -&gt; tape
  val <a href="#val-closetape">closeTape</a> : tape -&gt; unit
  val <a href="#val-isclosed">isClosed</a> : tape -&gt; bool
  val <a href="#val-nodecount">nodeCount</a> : tape -&gt; int
  val <a href="#val-isgradenabled">isGradEnabled</a> : unit -&gt; bool
  val <a href="#val-nograd">noGrad</a> : (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-enablegrad">enableGrad</a> : (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-withcreategraph">withCreateGraph</a> : bool -&gt; (unit -&gt; 'a) -&gt; 'a
  val <a href="#val-iscreategraph">isCreateGraph</a> : unit -&gt; bool
  val <a href="#val-const">const</a> : 'a Tensor.t -&gt; 'a var
  val <a href="#val-variable">variable</a> : tape -&gt; 'a Tensor.t -&gt; 'a var
  val <a href="#val-nestedvar">nestedVar</a> : tape -&gt; 'a var -&gt; 'a var
  val <a href="#val-primal">primal</a> : 'a var -&gt; 'a Tensor.t
  val <a href="#val-dtype">dtype</a> : 'a var -&gt; 'a TensorDtype.dtype
  val <a href="#val-shape">shape</a> : 'a var -&gt; int list
  val <a href="#val-rank">rank</a> : 'a var -&gt; int
  val <a href="#val-size">size</a> : 'a var -&gt; int
  val <a href="#val-istracked">isTracked</a> : 'a var -&gt; bool
  val <a href="#val-stopgradient">stopGradient</a> : 'a var -&gt; 'a var
  val <a href="#val-backward">backward</a> : tape -&gt; 'a var -&gt; unit
  val <a href="#val-backwardwith">backwardWith</a> : tape -&gt; 'a var * 'a Tensor.t -&gt; unit
  val <a href="#val-backwardvar">backwardVar</a> : tape -&gt; 'a var -&gt; unit
  val <a href="#val-backwardvarwith">backwardVarWith</a> : tape -&gt; 'a var * 'a var -&gt; unit
  val <a href="#val-gradof">gradOf</a> : tape -&gt; 'a var -&gt; 'a Tensor.t
  val <a href="#val-gradvarof">gradVarOf</a> : tape -&gt; 'a var -&gt; 'a var
  val <a href="#val-valueandgrad">valueAndGrad</a> : ('a var -&gt; 'b var) -&gt; 'a Tensor.t -&gt; 'b Tensor.t * 'a Tensor.t
  val <a href="#val-grad">grad</a> : ('a var -&gt; 'b var) -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-valueandgradlist">valueAndGradList</a> : ('a var list -&gt; 'b var) -&gt; 'a Tensor.t list -&gt; 'b Tensor.t * 'a Tensor.t list
  val <a href="#val-gradlist">gradList</a> : ('a var list -&gt; 'b var) -&gt; 'a Tensor.t list -&gt; 'a Tensor.t list
  val <a href="#val-vjp">vjp</a> : ('a var -&gt; 'b var) -&gt; 'a Tensor.t -&gt; 'b Tensor.t * ('b Tensor.t -&gt; 'a Tensor.t)
  val <a href="#val-vjplist">vjpList</a> : ('a var list -&gt; 'b var list) -&gt; 'a Tensor.t list -&gt; 'b Tensor.t list * ('b Tensor.t list -&gt; 'a Tensor.t list)
  val <a href="#val-gradwithgraph">gradWithGraph</a> : ('a var -&gt; 'b var) -&gt; 'a var -&gt; 'a var
  val <a href="#val-vjpwithgraph">vjpWithGraph</a> : ('a var list -&gt; 'b var list) -&gt; 'a var list -&gt; 'b var list * ('b var list -&gt; 'a var list)
  val <a href="#val-jacrev">jacrev</a> : ('a var -&gt; 'a var) -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-hvp">hvp</a> : ('a var -&gt; 'b var) -&gt; 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-hessian">hessian</a> : ('a var -&gt; 'b var) -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-checkpoint">checkpoint</a> : ('a var list -&gt; Random.gen -&gt; 'a var list) -&gt; 'a var list -&gt; Random.gen -&gt; 'a var list
  val <a href="#val-customvjp">customVjp</a> :
    {<a href="#fld-customvjp.forward">forward</a> : 'a Tensor.t list -&gt; 'b Tensor.t * ('b Tensor.t -&gt; 'a Tensor.t list)}
    -&gt; 'a var list -&gt; 'b var
  val <a href="#val-customvjpmulti">customVjpMulti</a> :
    {<a href="#fld-customvjpmulti.forward">forward</a> : 'a Tensor.t list -&gt; 'b Tensor.t list * ('b Tensor.t list -&gt; 'a Tensor.t list)}
    -&gt; 'a var list -&gt; 'b var list
  val <a href="#val-customvjphigherorder">customVjpHigherOrder</a> :
    {<a href="#fld-customvjphigherorder.forward">forward</a> : 'a Tensor.t list -&gt; 'b Tensor.t * ('b Tensor.t -&gt; 'a Tensor.t list),
     <a href="#fld-customvjphigherorder.forwardvar">forwardVar</a> : ('a var list -&gt; 'b var * ('b var -&gt; 'a var list)) option}
    -&gt; 'a var list -&gt; 'b var
  val <a href="#val-customvjpmultihigherorder">customVjpMultiHigherOrder</a> :
    {<a href="#fld-customvjpmultihigherorder.forward">forward</a> : 'a Tensor.t list -&gt; 'b Tensor.t list * ('b Tensor.t list -&gt; 'a Tensor.t list),
     <a href="#fld-customvjpmultihigherorder.forwardvar">forwardVar</a> : ('a var list -&gt; 'b var list * ('b var list -&gt; 'a var list)) option}
    -&gt; 'a var list -&gt; 'b var list
  val <a href="#val-add">add</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-sub">sub</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-mul">mul</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-divop">divOp</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-neg">neg</a> : 'a var -&gt; 'a var
  val <a href="#val-abs">abs</a> : 'a var -&gt; 'a var
  val <a href="#val-scale">scale</a> : 'a * 'a var -&gt; 'a var
  val <a href="#val-pow">pow</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-clip">clip</a> : {<a href="#fld-clip.min">min</a> : 'a option, <a href="#fld-clip.max">max</a> : 'a option} -&gt; 'a var -&gt; 'a var
  val <a href="#val-maximum">maximum</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-minimum">minimum</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-whereop">whereOp</a> : Tensor.mask * 'a var * 'a var -&gt; 'a var
  val <a href="#val-conj">conj</a> : 'a var -&gt; 'a var
  val <a href="#val-realpartc128">realPartC128</a> : c128 -&gt; f64
  val <a href="#val-realpartc64">realPartC64</a> : c64 -&gt; f32
  val <a href="#val-imagpartc128">imagPartC128</a> : c128 -&gt; f64
  val <a href="#val-imagpartc64">imagPartC64</a> : c64 -&gt; f32
  val <a href="#val-makecomplex128">makeComplex128</a> : f64 * f64 -&gt; c128
  val <a href="#val-makecomplex64">makeComplex64</a> : f32 * f32 -&gt; c64
  val <a href="#val-absc128">absC128</a> : c128 -&gt; f64
  val <a href="#val-abssqc128">absSqC128</a> : c128 -&gt; f64
  val <a href="#val-anglec128">angleC128</a> : c128 -&gt; f64
  val <a href="#val-absc64">absC64</a> : c64 -&gt; f32
  val <a href="#val-abssqc64">absSqC64</a> : c64 -&gt; f32
  val <a href="#val-anglec64">angleC64</a> : c64 -&gt; f32
  val <a href="#val-exp">exp</a> : 'a var -&gt; 'a var
  val <a href="#val-expm1">expm1</a> : 'a var -&gt; 'a var
  val <a href="#val-ln">ln</a> : 'a var -&gt; 'a var
  val <a href="#val-log1p">log1p</a> : 'a var -&gt; 'a var
  val <a href="#val-sqrt">sqrt</a> : 'a var -&gt; 'a var
  val <a href="#val-sin">sin</a> : 'a var -&gt; 'a var
  val <a href="#val-cos">cos</a> : 'a var -&gt; 'a var
  val <a href="#val-tan">tan</a> : 'a var -&gt; 'a var
  val <a href="#val-tanh">tanh</a> : 'a var -&gt; 'a var
  val <a href="#val-sinh">sinh</a> : 'a var -&gt; 'a var
  val <a href="#val-cosh">cosh</a> : 'a var -&gt; 'a var
  val <a href="#val-erf">erf</a> : 'a var -&gt; 'a var
  val <a href="#val-erfc">erfc</a> : 'a var -&gt; 'a var
  val <a href="#val-lgamma">lgamma</a> : 'a var -&gt; 'a var
  val <a href="#val-digamma">digamma</a> : 'a var -&gt; 'a var
  val <a href="#val-lbeta">lbeta</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-logit">logit</a> : 'a var -&gt; 'a var
  val <a href="#val-logndtr">logNdtr</a> : 'a var -&gt; 'a var
  val <a href="#val-sigmoid">sigmoid</a> : 'a var -&gt; 'a var
  val <a href="#val-softplus">softplus</a> : 'a var -&gt; 'a var
  val <a href="#val-relu">relu</a> : 'a var -&gt; 'a var
  val <a href="#val-gelu">gelu</a> : 'a var -&gt; 'a var
  val <a href="#val-silu">silu</a> : 'a var -&gt; 'a var
  val <a href="#val-logsumexp">logsumexp</a> : {<a href="#fld-logsumexp.axes">axes</a> : int list option, <a href="#fld-logsumexp.keepdims">keepdims</a> : bool} -&gt; 'a var -&gt; 'a var
  val <a href="#val-softmax">softmax</a> : {<a href="#fld-softmax.axis">axis</a> : int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-logsoftmax">logSoftmax</a> : {<a href="#fld-logsoftmax.axis">axis</a> : int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-sum">sum</a> : Tensor.reduce_opts -&gt; 'a var -&gt; 'a var
  val <a href="#val-mean">mean</a> : Tensor.reduce_opts -&gt; 'a var -&gt; 'a var
  val <a href="#val-variance">variance</a> : {<a href="#fld-variance.axes">axes</a> : int list option, <a href="#fld-variance.keepdims">keepdims</a> : bool, <a href="#fld-variance.ddof">ddof</a> : int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-std">std</a> : {<a href="#fld-std.axes">axes</a> : int list option, <a href="#fld-std.keepdims">keepdims</a> : bool, <a href="#fld-std.ddof">ddof</a> : int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-norm">norm</a> : {<a href="#fld-norm.kind">kind</a> : Tensor.norm_kind, <a href="#fld-norm.axes">axes</a> : int list option, <a href="#fld-norm.keepdims">keepdims</a> : bool} -&gt; 'a var -&gt; 'a var
  val <a href="#val-max">max</a> : Tensor.reduce_opts -&gt; 'a var -&gt; 'a var
  val <a href="#val-min">min</a> : Tensor.reduce_opts -&gt; 'a var -&gt; 'a var
  val <a href="#val-matmul">matmul</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-bmm">bmm</a> : 'a var * 'a var -&gt; 'a var
  val <a href="#val-gemm">gemm</a> :
    {<a href="#fld-gemm.transa">transA</a> : Blas.trans, <a href="#fld-gemm.transb">transB</a> : Blas.trans, <a href="#fld-gemm.alpha">alpha</a> : 'a,
     <a href="#fld-gemm.a">a</a> : 'a var, <a href="#fld-gemm.b">b</a> : 'a var, <a href="#fld-gemm.beta">beta</a> : 'a, <a href="#fld-gemm.c">c</a> : 'a var option} -&gt; 'a var
  val <a href="#val-einsum">einsum</a> : string * 'a var list -&gt; 'a var
  val <a href="#val-reshape">reshape</a> : 'a var * int list -&gt; 'a var
  val <a href="#val-transpose">transpose</a> : 'a var -&gt; 'a var
  val <a href="#val-transpose2d">transpose2d</a> : 'a var -&gt; 'a var
  val <a href="#val-permute">permute</a> : 'a var * int list -&gt; 'a var
  val <a href="#val-squeeze">squeeze</a> : 'a var * int list option -&gt; 'a var
  val <a href="#val-unsqueeze">unsqueeze</a> : 'a var * int -&gt; 'a var
  val <a href="#val-broadcastto">broadcastTo</a> : 'a var * int list -&gt; 'a var
  val <a href="#val-slice">slice</a> : 'a var * Tensor.slice_item list -&gt; 'a var
  val <a href="#val-flip">flip</a> : 'a var * int list -&gt; 'a var
  val <a href="#val-concat">concat</a> : {<a href="#fld-concat.axis">axis</a> : int} -&gt; 'a var list -&gt; 'a var
  val <a href="#val-stack">stack</a> : {<a href="#fld-stack.axis">axis</a> : int} -&gt; 'a var list -&gt; 'a var
  val <a href="#val-split">split</a> : {<a href="#fld-split.axis">axis</a> : int, <a href="#fld-split.sizes">sizes</a> : int list} -&gt; 'a var -&gt; 'a var list
  val <a href="#val-chunk">chunk</a> : {<a href="#fld-chunk.axis">axis</a> : int, <a href="#fld-chunk.chunks">chunks</a> : int} -&gt; 'a var -&gt; 'a var list
  val <a href="#val-padconstant">padConstant</a> : {<a href="#fld-padconstant.widths">widths</a> : (int * int) list, <a href="#fld-padconstant.value">value</a> : 'a} -&gt; 'a var -&gt; 'a var
  val <a href="#val-gather">gather</a> : {<a href="#fld-gather.axis">axis</a> : int} -&gt; 'a var * Tensor.i64 -&gt; 'a var
  val <a href="#val-indexselect">indexSelect</a> : {<a href="#fld-indexselect.axis">axis</a> : int} -&gt; 'a var * int vector -&gt; 'a var
  val <a href="#val-scatteradd">scatterAdd</a> : {<a href="#fld-scatteradd.axis">axis</a> : int} -&gt; {dst : 'a var, index : Tensor.i64, src : 'a var} -&gt; 'a var
  val <a href="#val-triu">triu</a> : 'a var * int -&gt; 'a var
  val <a href="#val-tril">tril</a> : 'a var * int -&gt; 'a var
  val <a href="#val-cast">cast</a> : 'b TensorDtype.dtype -&gt; 'a var -&gt; 'b var
  val <a href="#val-im2col1d">im2col1d</a> : {<a href="#fld-im2col1d.kernel">kernel</a> : int, <a href="#fld-im2col1d.stride">stride</a> : int, <a href="#fld-im2col1d.padding">padding</a> : int, <a href="#fld-im2col1d.dilation">dilation</a> : int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-im2col">im2col</a> : {<a href="#fld-im2col.kernel">kernel</a> : int * int, <a href="#fld-im2col.stride">stride</a> : int * int, <a href="#fld-im2col.padding">padding</a> : int * int, <a href="#fld-im2col.dilation">dilation</a> : int * int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-im2col3d">im2col3d</a> : {<a href="#fld-im2col3d.kernel">kernel</a> : int * int * int, <a href="#fld-im2col3d.stride">stride</a> : int * int * int, <a href="#fld-im2col3d.padding">padding</a> : int * int * int, <a href="#fld-im2col3d.dilation">dilation</a> : int * int * int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-col2im1d">col2im1d</a> : {<a href="#fld-col2im1d.outputlen">outputLen</a> : int, <a href="#fld-col2im1d.kernel">kernel</a> : int, <a href="#fld-col2im1d.stride">stride</a> : int, <a href="#fld-col2im1d.padding">padding</a> : int, <a href="#fld-col2im1d.dilation">dilation</a> : int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-col2im">col2im</a> : {<a href="#fld-col2im.outputsize">outputSize</a> : int * int, <a href="#fld-col2im.kernel">kernel</a> : int * int, <a href="#fld-col2im.stride">stride</a> : int * int, <a href="#fld-col2im.padding">padding</a> : int * int, <a href="#fld-col2im.dilation">dilation</a> : int * int} -&gt; 'a var -&gt; 'a var
  val <a href="#val-col2im3d">col2im3d</a> : {<a href="#fld-col2im3d.outputsize">outputSize</a> : int * int * int, <a href="#fld-col2im3d.kernel">kernel</a> : int * int * int, <a href="#fld-col2im3d.stride">stride</a> : int * int * int, <a href="#fld-col2im3d.padding">padding</a> : int * int * int, <a href="#fld-col2im3d.dilation">dilation</a> : int * int * int} -&gt; 'a var -&gt; 'a var
end
</pre>

### <a name="type-var"></a>`var`

```sml
type 'a var
```

Abstract traced or constant tensor variable of floating-point type `'a`.

### <a name="type-f64"></a>`f64`

```sml
type f64 = real var
```

64-bit IEEE binary64 traced variable.

### <a name="type-f32"></a>`f32`

```sml
type f32 = Real32.real var
```

32-bit IEEE binary32 traced variable.

### <a name="type-f16"></a>`f16`

```sml
type f16 = TensorDtype.Float16.t var
```

16-bit IEEE binary16 traced variable.

### <a name="type-bf16"></a>`bf16`

```sml
type bf16 = TensorDtype.BFloat16.t var
```

16-bit bfloat16 traced variable.

### <a name="type-c128"></a>`c128`

```sml
type c128 = TensorDtype.complex128 var
```

128-bit double-precision complex traced variable.

### <a name="type-c64"></a>`c64`

```sml
type c64 = TensorDtype.complex64 var
```

64-bit single-precision complex traced variable.

### <a name="type-tape"></a>`tape`

```sml
type tape
```

Dynamic reverse-mode Wengert tape recording operations in forward order.

## Tape Lifecycle &amp; Gradient Context

### <a name="val-withtape"></a>`withTape`

```sml
val withTape : (tape -> 'a) -> 'a
```

`withTape f` allocates a fresh [`tape`](#type-tape), runs `f tape`, and closes [`tape`](#type-tape) on exit.

### <a name="val-newtape"></a>`newTape`

```sml
val newTape : unit -> tape
```

`newTape ()` creates an open reverse-mode tape.

### <a name="val-closetape"></a>`closeTape`

```sml
val closeTape : tape -> unit
```

`closeTape t` marks `t` as closed and releases its recorded entries.

### <a name="val-isclosed"></a>`isClosed`

```sml
val isClosed : tape -> bool
```

`isClosed t` returns `true` iff `t` has been closed.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : tape -> int
```

`nodeCount t` returns the number of recorded operation nodes on `t`.

### <a name="val-isgradenabled"></a>`isGradEnabled`

```sml
val isGradEnabled : unit -> bool
```

`isGradEnabled ()` returns `true` iff reverse-mode tape recording is active.

### <a name="val-nograd"></a>`noGrad`

```sml
val noGrad : (unit -> 'a) -> 'a
```

`noGrad f` runs `f ()` with tape recording disabled so zero nodes are recorded.

### <a name="val-enablegrad"></a>`enableGrad`

```sml
val enableGrad : (unit -> 'a) -> 'a
```

`enableGrad f` runs `f ()` with tape recording enabled, even inside [`noGrad`](#val-nograd).

### <a name="val-withcreategraph"></a>`withCreateGraph`

```sml
val withCreateGraph : bool -> (unit -> 'a) -> 'a
```

`withCreateGraph flag f` sets higher-order graph creation mode while running `f ()`.

### <a name="val-iscreategraph"></a>`isCreateGraph`

```sml
val isCreateGraph : unit -> bool
```

`isCreateGraph ()` returns `true` iff higher-order graph creation is enabled.

## Variable Construction &amp; Queries

### <a name="val-const"></a>`const`

```sml
val const : 'a Tensor.t -> 'a var
```

`const x` wraps tensor `x` as an untracked constant variable.

### <a name="val-variable"></a>`variable`

```sml
val variable : tape -> 'a Tensor.t -> 'a var
```

`variable t x` registers floating-point tensor `x` as a tracked leaf on `t`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `TapeClosed` or `UnsupportedDtype`.

### <a name="val-nestedvar"></a>`nestedVar`

```sml
val nestedVar : tape -> 'a var -> 'a var
```

`nestedVar t v` wraps an outer variable `v` as a leaf on nested tape `t`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `TapeClosed` or `UnsupportedDtype`.

### <a name="val-primal"></a>`primal`

```sml
val primal : 'a var -> 'a Tensor.t
```

`primal v` extracts the underlying `'a Tensor.t` value from `v`.

### <a name="val-dtype"></a>`dtype`

```sml
val dtype : 'a var -> 'a TensorDtype.dtype
```

`dtype v` returns the element dtype witness of `v`.

### <a name="val-shape"></a>`shape`

```sml
val shape : 'a var -> int list
```

`shape v` returns the dimension sizes of `v`.

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a var -> int
```

`rank v` returns the number of dimensions of `v`.

### <a name="val-size"></a>`size`

```sml
val size : 'a var -> int
```

`size v` returns the total element count of `v`.

### <a name="val-istracked"></a>`isTracked`

```sml
val isTracked : 'a var -> bool
```

`isTracked v` returns `true` iff `v` is attached to a tape.

### <a name="val-stopgradient"></a>`stopGradient`

```sml
val stopGradient : 'a var -> 'a var
```

`stopGradient v` detaches `v` from any tape, returning a constant variable.

## Reverse-Mode Differentiation Drivers

### <a name="val-backward"></a>`backward`

```sml
val backward : tape -> 'a var -> unit
```

`backward t loss` runs reverse-mode backpropagation from scalar `loss` on `t`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `TapeClosed`.

### <a name="val-backwardwith"></a>`backwardWith`

```sml
val backwardWith : tape -> 'a var * 'a Tensor.t -> unit
```

`backwardWith t (out, cotangent)` backpropagates `cotangent` from `out` on `t`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `TapeClosed`, `ShapeMismatch`, or `DtypeMismatch`.

### <a name="val-backwardvar"></a>`backwardVar`

```sml
val backwardVar : tape -> 'a var -> unit
```

`backwardVar t loss` backpropagates scalar `loss` on `t` in higher-order graph mode.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `TapeClosed`.

### <a name="val-backwardvarwith"></a>`backwardVarWith`

```sml
val backwardVarWith : tape -> 'a var * 'a var -> unit
```

`backwardVarWith t (out, cotangent)` backpropagates `cotangent` variable on `t`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `TapeClosed`, `ShapeMismatch`, or `DtypeMismatch`.

### <a name="val-gradof"></a>`gradOf`

```sml
val gradOf : tape -> 'a var -> 'a Tensor.t
```

`gradOf t v` returns the accumulated tensor gradient for `v` on `t`.

### <a name="val-gradvarof"></a>`gradVarOf`

```sml
val gradVarOf : tape -> 'a var -> 'a var
```

`gradVarOf t v` returns the accumulated graph-mode gradient variable for `v`.

### <a name="val-valueandgrad"></a>`valueAndGrad`

```sml
val valueAndGrad : ('a var -> 'b var) -> 'a Tensor.t -> 'b Tensor.t * 'a Tensor.t
```

`valueAndGrad f x` returns `(f(x), grad f(x))` for scalar-valued `f`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `UnsupportedDtype`.

### <a name="val-grad"></a>`grad`

```sml
val grad : ('a var -> 'b var) -> 'a Tensor.t -> 'a Tensor.t
```

`grad f x` returns the gradient tensor of scalar-valued `f` at `x`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `UnsupportedDtype`.

### <a name="val-valueandgradlist"></a>`valueAndGradList`

```sml
val valueAndGradList : ('a var list -> 'b var) -> 'a Tensor.t list -> 'b Tensor.t * 'a Tensor.t list
```

`valueAndGradList f xs` returns `(f(xs), grads)` over a list of inputs.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `UnsupportedDtype`.

### <a name="val-gradlist"></a>`gradList`

```sml
val gradList : ('a var list -> 'b var) -> 'a Tensor.t list -> 'a Tensor.t list
```

`gradList f xs` returns the list of gradient tensors of `f` at `xs`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `UnsupportedDtype`.

### <a name="val-vjp"></a>`vjp`

```sml
val vjp : ('a var -> 'b var) -> 'a Tensor.t -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t)
```

`vjp f x` evaluates `f(x)` and returns `(primal, pullback)` for cotangent maps.

### <a name="val-vjplist"></a>`vjpList`

```sml
val vjpList : ('a var list -> 'b var list) -> 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)
```

`vjpList f xs` evaluates `f(xs)` and returns `(primals, pullback)`.

### <a name="val-gradwithgraph"></a>`gradWithGraph`

```sml
val gradWithGraph : ('a var -> 'b var) -> 'a var -> 'a var
```

`gradWithGraph f x` differentiates `f` at `x`, recording gradient ops on the outer tape.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `UnsupportedDtype`.

### <a name="val-vjpwithgraph"></a>`vjpWithGraph`

```sml
val vjpWithGraph : ('a var list -> 'b var list) -> 'a var list -> 'b var list * ('b var list -> 'a var list)
```

`vjpWithGraph f xs` evaluates `f(xs)` and returns a graph-recordable pullback.

### <a name="val-jacrev"></a>`jacrev`

```sml
val jacrev : ('a var -> 'a var) -> 'a Tensor.t -> 'a Tensor.t
```

`jacrev f x` computes the reverse-mode Jacobian `J_f(x)` of shape `outShape @ inShape`.

### <a name="val-hvp"></a>`hvp`

```sml
val hvp : ('a var -> 'b var) -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`hvp f (x, v)` computes the exact Hessian-vector product `H_f(x) v` for scalar `f`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss`, `ShapeMismatch`, or `DtypeMismatch`.

### <a name="val-hessian"></a>`hessian`

```sml
val hessian : ('a var -> 'b var) -> 'a Tensor.t -> 'a Tensor.t
```

`hessian f x` computes the exact Hessian matrix `H_f(x)` of shape `shape @ shape`.

**Raises** [`AutogradError`](../str/AutogradError.md) with `NotScalarLoss` or `UnsupportedDtype`.

### <a name="val-checkpoint"></a>`checkpoint`

```sml
val checkpoint : ('a var list -> Random.gen -> 'a var list) -> 'a var list -> Random.gen -> 'a var list
```

`checkpoint f xs gen` rematerializes `f` on backward using deterministic PRNG `gen`.

### <a name="val-customvjp"></a>`customVjp`

```sml
val customVjp :
  {forward : 'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list)}
  -> 'a var list -> 'b var
```

`customVjp {forward} xs` applies a single-output primitive with custom pullback.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customvjp.forward"></a>`forward` | `'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list)` |  |

### <a name="val-customvjpmulti"></a>`customVjpMulti`

```sml
val customVjpMulti :
  {forward : 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)}
  -> 'a var list -> 'b var list
```

`customVjpMulti {forward} xs` applies a multi-output primitive with custom pullback.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customvjpmulti.forward"></a>`forward` | `'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)` |  |

### <a name="val-customvjphigherorder"></a>`customVjpHigherOrder`

```sml
val customVjpHigherOrder :
  {forward : 'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list),
   forwardVar : ('a var list -> 'b var * ('b var -> 'a var list)) option}
  -> 'a var list -> 'b var
```

`customVjpHigherOrder {forward, forwardVar} xs` applies a higher-order custom VJP.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customvjphigherorder.forward"></a>`forward` | `'a Tensor.t list -> 'b Tensor.t * ('b Tensor.t -> 'a Tensor.t list)` |  |
| <a name="fld-customvjphigherorder.forwardvar"></a>`forwardVar` | `('a var list -> 'b var * ('b var -> 'a var list)) option` |  |

### <a name="val-customvjpmultihigherorder"></a>`customVjpMultiHigherOrder`

```sml
val customVjpMultiHigherOrder :
  {forward : 'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list),
   forwardVar : ('a var list -> 'b var list * ('b var list -> 'a var list)) option}
  -> 'a var list -> 'b var list
```

`customVjpMultiHigherOrder {forward, forwardVar} xs` applies a multi-output graph VJP.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customvjpmultihigherorder.forward"></a>`forward` | `'a Tensor.t list -> 'b Tensor.t list * ('b Tensor.t list -> 'a Tensor.t list)` |  |
| <a name="fld-customvjpmultihigherorder.forwardvar"></a>`forwardVar` | `('a var list -> 'b var list * ('b var list -> 'a var list)) option` |  |

## Elementwise Arithmetic &amp; Comparisons

### <a name="val-add"></a>`add`

```sml
val add : 'a var * 'a var -> 'a var
```

`add (a, b)` computes `a + b` with NumPy broadcasting.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a var * 'a var -> 'a var
```

`sub (a, b)` computes `a - b` with NumPy broadcasting.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a var * 'a var -> 'a var
```

`mul (a, b)` computes `a * b` with NumPy broadcasting.

### <a name="val-divop"></a>`divOp`

```sml
val divOp : 'a var * 'a var -> 'a var
```

`divOp (a, b)` computes `a / b` with NumPy broadcasting.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a var -> 'a var
```

`neg a` computes elementwise `-a`.

### <a name="val-abs"></a>`abs`

```sml
val abs : 'a var -> 'a var
```

`abs a` computes elementwise `|a|`.

### <a name="val-scale"></a>`scale`

```sml
val scale : 'a * 'a var -> 'a var
```

`scale (c, a)` multiplies `a` by constant scalar `c`.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a var * 'a var -> 'a var
```

`pow (a, b)` computes `a^b` with NumPy broadcasting.

### <a name="val-clip"></a>`clip`

```sml
val clip : {min : 'a option, max : 'a option} -> 'a var -> 'a var
```

`clip {min, max} a` clamps elements of `a` to `[min, max]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clip.min"></a>`min` | `'a option` |  |
| <a name="fld-clip.max"></a>`max` | `'a option` |  |

### <a name="val-maximum"></a>`maximum`

```sml
val maximum : 'a var * 'a var -> 'a var
```

`maximum (a, b)` computes elementwise maximum with broadcasting and 0.5 tie split.

### <a name="val-minimum"></a>`minimum`

```sml
val minimum : 'a var * 'a var -> 'a var
```

`minimum (a, b)` computes elementwise minimum with broadcasting and 0.5 tie split.

### <a name="val-whereop"></a>`whereOp`

```sml
val whereOp : Tensor.mask * 'a var * 'a var -> 'a var
```

`whereOp (cond, a, b)` selects `a` where `cond` is `true`, else `b`.

## Complex Wirtinger Primitives

### <a name="val-conj"></a>`conj`

```sml
val conj : 'a var -> 'a var
```

`conj z` computes the complex conjugate of `z` (identity on real variables).

### <a name="val-realpartc128"></a>`realPartC128`

```sml
val realPartC128 : c128 -> f64
```

`realPartC128 z` extracts the real part of [`c128`](#type-c128) variable `z` as [`f64`](#type-f64).

### <a name="val-realpartc64"></a>`realPartC64`

```sml
val realPartC64 : c64 -> f32
```

`realPartC64 z` extracts the real part of [`c64`](#type-c64) variable `z` as [`f32`](#type-f32).

### <a name="val-imagpartc128"></a>`imagPartC128`

```sml
val imagPartC128 : c128 -> f64
```

`imagPartC128 z` extracts the imaginary part of [`c128`](#type-c128) variable `z` as [`f64`](#type-f64).

### <a name="val-imagpartc64"></a>`imagPartC64`

```sml
val imagPartC64 : c64 -> f32
```

`imagPartC64 z` extracts the imaginary part of [`c64`](#type-c64) variable `z` as [`f32`](#type-f32).

### <a name="val-makecomplex128"></a>`makeComplex128`

```sml
val makeComplex128 : f64 * f64 -> c128
```

`makeComplex128 (re, im)` combines broadcast [`f64`](#type-f64) parts into a [`c128`](#type-c128) variable.

### <a name="val-makecomplex64"></a>`makeComplex64`

```sml
val makeComplex64 : f32 * f32 -> c64
```

`makeComplex64 (re, im)` combines broadcast [`f32`](#type-f32) parts into a [`c64`](#type-c64) variable.

### <a name="val-absc128"></a>`absC128`

```sml
val absC128 : c128 -> f64
```

`absC128 z` computes elementwise complex modulus `|z|` of [`c128`](#type-c128) as [`f64`](#type-f64).

### <a name="val-abssqc128"></a>`absSqC128`

```sml
val absSqC128 : c128 -> f64
```

`absSqC128 z` computes elementwise squared modulus `|z|^2` of [`c128`](#type-c128) as [`f64`](#type-f64).

### <a name="val-anglec128"></a>`angleC128`

```sml
val angleC128 : c128 -> f64
```

`angleC128 z` computes elementwise phase angle `atan2(im, re)` of [`c128`](#type-c128) as [`f64`](#type-f64).

### <a name="val-absc64"></a>`absC64`

```sml
val absC64 : c64 -> f32
```

`absC64 z` computes elementwise complex modulus `|z|` of [`c64`](#type-c64) as [`f32`](#type-f32).

### <a name="val-abssqc64"></a>`absSqC64`

```sml
val absSqC64 : c64 -> f32
```

`absSqC64 z` computes elementwise squared modulus `|z|^2` of [`c64`](#type-c64) as [`f32`](#type-f32).

### <a name="val-anglec64"></a>`angleC64`

```sml
val angleC64 : c64 -> f32
```

`angleC64 z` computes elementwise phase angle `atan2(im, re)` of [`c64`](#type-c64) as [`f32`](#type-f32).

## Elementary Transcendentals &amp; Activations

### <a name="val-exp"></a>`exp`

```sml
val exp : 'a var -> 'a var
```

`exp a` computes elementwise `exp(a)`.

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : 'a var -> 'a var
```

`expm1 a` computes elementwise `exp(a) - 1`.

### <a name="val-ln"></a>`ln`

```sml
val ln : 'a var -> 'a var
```

`ln a` computes elementwise natural logarithm `ln(a)`.

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : 'a var -> 'a var
```

`log1p a` computes elementwise `ln(1 + a)`.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : 'a var -> 'a var
```

`sqrt a` computes elementwise principal square root.

### <a name="val-sin"></a>`sin`

```sml
val sin : 'a var -> 'a var
```

`sin a` computes elementwise sine.

### <a name="val-cos"></a>`cos`

```sml
val cos : 'a var -> 'a var
```

`cos a` computes elementwise cosine.

### <a name="val-tan"></a>`tan`

```sml
val tan : 'a var -> 'a var
```

`tan a` computes elementwise tangent.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : 'a var -> 'a var
```

`tanh a` computes elementwise hyperbolic tangent.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : 'a var -> 'a var
```

`sinh a` computes elementwise hyperbolic sine.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : 'a var -> 'a var
```

`cosh a` computes elementwise hyperbolic cosine.

### <a name="val-erf"></a>`erf`

```sml
val erf : 'a var -> 'a var
```

`erf a` computes elementwise Gauss error function using [`Special.erf`](../../math/float/sig/SPECIAL.md#val-erf).

### <a name="val-erfc"></a>`erfc`

```sml
val erfc : 'a var -> 'a var
```

`erfc a` computes elementwise complementary error function `1 - erf(a)` using [`Special.erfc`](../../math/float/sig/SPECIAL.md#val-erfc).

### <a name="val-lgamma"></a>`lgamma`

```sml
val lgamma : 'a var -> 'a var
```

`lgamma a` computes elementwise log-gamma `ln |Gamma(a)|` using [`Special.lgamma`](../../math/float/sig/SPECIAL.md#val-lgamma).

### <a name="val-digamma"></a>`digamma`

```sml
val digamma : 'a var -> 'a var
```

`digamma a` computes elementwise digamma `psi(a)` using [`Special.digamma`](../../math/float/sig/SPECIAL.md#val-digamma).

### <a name="val-lbeta"></a>`lbeta`

```sml
val lbeta : 'a var * 'a var -> 'a var
```

`lbeta (a, b)` computes elementwise log-beta `ln B(a, b)` with NumPy broadcasting.

### <a name="val-logit"></a>`logit`

```sml
val logit : 'a var -> 'a var
```

`logit a` computes elementwise log-odds `ln(a / (1 - a))` using [`Special.logit`](../../math/float/sig/SPECIAL.md#val-logit).

### <a name="val-logndtr"></a>`logNdtr`

```sml
val logNdtr : 'a var -> 'a var
```

`logNdtr a` computes elementwise log standard normal CDF `ln Phi(a)` using [`Special.logNdtr`](../../math/float/sig/SPECIAL.md#val-logndtr).

### <a name="val-sigmoid"></a>`sigmoid`

```sml
val sigmoid : 'a var -> 'a var
```

`sigmoid a` computes elementwise logistic sigmoid `1 / (1 + exp(-a))`.

### <a name="val-softplus"></a>`softplus`

```sml
val softplus : 'a var -> 'a var
```

`softplus a` computes elementwise `ln(1 + exp(a))`.

### <a name="val-relu"></a>`relu`

```sml
val relu : 'a var -> 'a var
```

`relu a` computes elementwise rectified linear unit `max(0, a)`.

### <a name="val-gelu"></a>`gelu`

```sml
val gelu : 'a var -> 'a var
```

`gelu a` computes exact Gaussian Error Linear Unit `a * Phi(a)`.

### <a name="val-silu"></a>`silu`

```sml
val silu : 'a var -> 'a var
```

`silu a` computes elementwise Swish/SiLU `a * sigmoid(a)`.

### <a name="val-logsumexp"></a>`logsumexp`

```sml
val logsumexp : {axes : int list option, keepdims : bool} -> 'a var -> 'a var
```

`logsumexp opts a` computes overflow-safe `ln(sum(exp(a)))` along `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logsumexp.axes"></a>`axes` | `int list option` |  |
| <a name="fld-logsumexp.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-softmax"></a>`softmax`

```sml
val softmax : {axis : int} -> 'a var -> 'a var
```

`softmax opts a` computes normalized exponential probabilities along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-softmax.axis"></a>`axis` | `int` |  |

### <a name="val-logsoftmax"></a>`logSoftmax`

```sml
val logSoftmax : {axis : int} -> 'a var -> 'a var
```

`logSoftmax opts a` computes `a - logsumexp(a)` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logsoftmax.axis"></a>`axis` | `int` |  |

## Differentiable Reductions

### <a name="val-sum"></a>`sum`

```sml
val sum : Tensor.reduce_opts -> 'a var -> 'a var
```

`sum opts a` sums elements of `a` along `opts`.

### <a name="val-mean"></a>`mean`

```sml
val mean : Tensor.reduce_opts -> 'a var -> 'a var
```

`mean opts a` computes arithmetic mean of `a` along `opts`.

### <a name="val-variance"></a>`variance`

```sml
val variance : {axes : int list option, keepdims : bool, ddof : int} -> 'a var -> 'a var
```

`variance opts a` computes variance of `a` along `opts` with `ddof`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-variance.axes"></a>`axes` | `int list option` |  |
| <a name="fld-variance.keepdims"></a>`keepdims` | `bool` |  |
| <a name="fld-variance.ddof"></a>`ddof` | `int` |  |

### <a name="val-std"></a>`std`

```sml
val std : {axes : int list option, keepdims : bool, ddof : int} -> 'a var -> 'a var
```

`std opts a` computes standard deviation of `a` along `opts` with `ddof`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-std.axes"></a>`axes` | `int list option` |  |
| <a name="fld-std.keepdims"></a>`keepdims` | `bool` |  |
| <a name="fld-std.ddof"></a>`ddof` | `int` |  |

### <a name="val-norm"></a>`norm`

```sml
val norm : {kind : Tensor.norm_kind, axes : int list option, keepdims : bool} -> 'a var -> 'a var
```

`norm opts a` computes vector or Frobenius norm of `a` along `opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-norm.kind"></a>`kind` | `Tensor.norm_kind` |  |
| <a name="fld-norm.axes"></a>`axes` | `int list option` |  |
| <a name="fld-norm.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-max"></a>`max`

```sml
val max : Tensor.reduce_opts -> 'a var -> 'a var
```

`max opts a` computes slice-wise maximum of `a` with tie-splitting subgradients.

### <a name="val-min"></a>`min`

```sml
val min : Tensor.reduce_opts -> 'a var -> 'a var
```

`min opts a` computes slice-wise minimum of `a` with tie-splitting subgradients.

## Linear Algebra &amp; Tensor Contractions

### <a name="val-matmul"></a>`matmul`

```sml
val matmul : 'a var * 'a var -> 'a var
```

`matmul (a, b)` computes batched matrix multiplication via [`Blas.matmul`](../../tensor/sig/BLAS.md#val-matmul).

### <a name="val-bmm"></a>`bmm`

```sml
val bmm : 'a var * 'a var -> 'a var
```

`bmm (a, b)` computes 3-D batched matrix multiplication via [`Blas.bmm`](../../tensor/sig/BLAS.md#val-bmm).

### <a name="val-gemm"></a>`gemm`

```sml
val gemm :
  {transA : Blas.trans, transB : Blas.trans, alpha : 'a,
   a : 'a var, b : 'a var, beta : 'a, c : 'a var option} -> 'a var
```

`gemm args` computes `alpha * op(A) * op(B) + beta * C` via [`Blas.gemm`](../../tensor/sig/BLAS.md#val-gemm).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gemm.transa"></a>`transA` | `Blas.trans` |  |
| <a name="fld-gemm.transb"></a>`transB` | `Blas.trans` |  |
| <a name="fld-gemm.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-gemm.a"></a>`a` | `'a var` |  |
| <a name="fld-gemm.b"></a>`b` | `'a var` |  |
| <a name="fld-gemm.beta"></a>`beta` | `'a` |  |
| <a name="fld-gemm.c"></a>`c` | `'a var option` |  |

### <a name="val-einsum"></a>`einsum`

```sml
val einsum : string * 'a var list -> 'a var
```

`einsum (expr, xs)` contracts variables `xs` according to `expr`.

## Shape, Indexing, Casting &amp; Convolution Patching

### <a name="val-reshape"></a>`reshape`

```sml
val reshape : 'a var * int list -> 'a var
```

`reshape (a, shape)` reshapes `a` to `shape` (supporting one `~1` axis).

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a var -> 'a var
```

`transpose a` reverses all axes of `a`.

### <a name="val-transpose2d"></a>`transpose2d`

```sml
val transpose2d : 'a var -> 'a var
```

`transpose2d a` swaps the last two axes of `a`.

### <a name="val-permute"></a>`permute`

```sml
val permute : 'a var * int list -> 'a var
```

`permute (a, axes)` reorders the axes of `a` according to `axes`.

### <a name="val-squeeze"></a>`squeeze`

```sml
val squeeze : 'a var * int list option -> 'a var
```

`squeeze (a, axesOpt)` drops size-1 axes of `a`.

### <a name="val-unsqueeze"></a>`unsqueeze`

```sml
val unsqueeze : 'a var * int -> 'a var
```

`unsqueeze (a, axis)` inserts a size-1 axis at `axis`.

### <a name="val-broadcastto"></a>`broadcastTo`

```sml
val broadcastTo : 'a var * int list -> 'a var
```

`broadcastTo (a, shape)` broadcasts `a` to `shape`.

### <a name="val-slice"></a>`slice`

```sml
val slice : 'a var * Tensor.slice_item list -> 'a var
```

`slice (a, items)` takes a strided slice of `a` according to `items`.

### <a name="val-flip"></a>`flip`

```sml
val flip : 'a var * int list -> 'a var
```

`flip (a, axes)` reverses elements of `a` along `axes`.

### <a name="val-concat"></a>`concat`

```sml
val concat : {axis : int} -> 'a var list -> 'a var
```

`concat {axis} xs` concatenates variables `xs` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-concat.axis"></a>`axis` | `int` |  |

### <a name="val-stack"></a>`stack`

```sml
val stack : {axis : int} -> 'a var list -> 'a var
```

`stack {axis} xs` stacks equal-shape variables `xs` along new `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stack.axis"></a>`axis` | `int` |  |

### <a name="val-split"></a>`split`

```sml
val split : {axis : int, sizes : int list} -> 'a var -> 'a var list
```

`split {axis, sizes} a` splits `a` into chunks of `sizes` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-split.axis"></a>`axis` | `int` |  |
| <a name="fld-split.sizes"></a>`sizes` | `int list` |  |

### <a name="val-chunk"></a>`chunk`

```sml
val chunk : {axis : int, chunks : int} -> 'a var -> 'a var list
```

`chunk {axis, chunks} a` splits `a` into up to `chunks` pieces along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chunk.axis"></a>`axis` | `int` |  |
| <a name="fld-chunk.chunks"></a>`chunks` | `int` |  |

### <a name="val-padconstant"></a>`padConstant`

```sml
val padConstant : {widths : (int * int) list, value : 'a} -> 'a var -> 'a var
```

`padConstant {widths, value} a` pads `a` with constant `value`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padconstant.widths"></a>`widths` | `(int * int) list` |  |
| <a name="fld-padconstant.value"></a>`value` | `'a` |  |

### <a name="val-gather"></a>`gather`

```sml
val gather : {axis : int} -> 'a var * Tensor.i64 -> 'a var
```

`gather {axis} (a, indices)` gathers elements along `axis` at `indices`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gather.axis"></a>`axis` | `int` |  |

### <a name="val-indexselect"></a>`indexSelect`

```sml
val indexSelect : {axis : int} -> 'a var * int vector -> 'a var
```

`indexSelect {axis} (a, indices)` selects slices along `axis` at `indices`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-indexselect.axis"></a>`axis` | `int` |  |

### <a name="val-scatteradd"></a>`scatterAdd`

```sml
val scatterAdd : {axis : int} -> {dst : 'a var, index : Tensor.i64, src : 'a var} -> 'a var
```

`scatterAdd {axis} {dst, index, src}` adds `src` into `dst` at `index` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scatteradd.axis"></a>`axis` | `int` |  |

### <a name="val-triu"></a>`triu`

```sml
val triu : 'a var * int -> 'a var
```

`triu (a, k)` zeros elements below the `k`\-th diagonal of the last two axes.

### <a name="val-tril"></a>`tril`

```sml
val tril : 'a var * int -> 'a var
```

`tril (a, k)` zeros elements above the `k`\-th diagonal of the last two axes.

### <a name="val-cast"></a>`cast`

```sml
val cast : 'b TensorDtype.dtype -> 'a var -> 'b var
```

`cast dt a` converts `a` to target dtype `dt`.

### <a name="val-im2col1d"></a>`im2col1d`

```sml
val im2col1d : {kernel : int, stride : int, padding : int, dilation : int} -> 'a var -> 'a var
```

`im2col1d params a` unfolds 1-D convolution patches from `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-im2col1d.kernel"></a>`kernel` | `int` |  |
| <a name="fld-im2col1d.stride"></a>`stride` | `int` |  |
| <a name="fld-im2col1d.padding"></a>`padding` | `int` |  |
| <a name="fld-im2col1d.dilation"></a>`dilation` | `int` |  |

### <a name="val-im2col"></a>`im2col`

```sml
val im2col : {kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a var -> 'a var
```

`im2col params a` unfolds 2-D convolution patches from `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-im2col.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-im2col.stride"></a>`stride` | `int * int` |  |
| <a name="fld-im2col.padding"></a>`padding` | `int * int` |  |
| <a name="fld-im2col.dilation"></a>`dilation` | `int * int` |  |

### <a name="val-im2col3d"></a>`im2col3d`

```sml
val im2col3d : {kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a var -> 'a var
```

`im2col3d params a` unfolds 3-D convolution patches from `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-im2col3d.kernel"></a>`kernel` | `int * int * int` |  |
| <a name="fld-im2col3d.stride"></a>`stride` | `int * int * int` |  |
| <a name="fld-im2col3d.padding"></a>`padding` | `int * int * int` |  |
| <a name="fld-im2col3d.dilation"></a>`dilation` | `int * int * int` |  |

### <a name="val-col2im1d"></a>`col2im1d`

```sml
val col2im1d : {outputLen : int, kernel : int, stride : int, padding : int, dilation : int} -> 'a var -> 'a var
```

`col2im1d params col` folds 1-D patch columns back into a signal tensor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-col2im1d.outputlen"></a>`outputLen` | `int` |  |
| <a name="fld-col2im1d.kernel"></a>`kernel` | `int` |  |
| <a name="fld-col2im1d.stride"></a>`stride` | `int` |  |
| <a name="fld-col2im1d.padding"></a>`padding` | `int` |  |
| <a name="fld-col2im1d.dilation"></a>`dilation` | `int` |  |

### <a name="val-col2im"></a>`col2im`

```sml
val col2im : {outputSize : int * int, kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a var -> 'a var
```

`col2im params col` folds 2-D patch columns back into an image tensor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-col2im.outputsize"></a>`outputSize` | `int * int` |  |
| <a name="fld-col2im.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-col2im.stride"></a>`stride` | `int * int` |  |
| <a name="fld-col2im.padding"></a>`padding` | `int * int` |  |
| <a name="fld-col2im.dilation"></a>`dilation` | `int * int` |  |

### <a name="val-col2im3d"></a>`col2im3d`

```sml
val col2im3d : {outputSize : int * int * int, kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a var -> 'a var
```

`col2im3d params col` folds 3-D patch columns back into a volume tensor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-col2im3d.outputsize"></a>`outputSize` | `int * int * int` |  |
| <a name="fld-col2im3d.kernel"></a>`kernel` | `int * int * int` |  |
| <a name="fld-col2im3d.stride"></a>`stride` | `int * int * int` |  |
| <a name="fld-col2im3d.padding"></a>`padding` | `int * int * int` |  |
| <a name="fld-col2im3d.dilation"></a>`dilation` | `int * int * int` |  |

---

<sub>Generated by runedoc from lib/autograd/autograd\_sig.sml; do not edit.</sub>
