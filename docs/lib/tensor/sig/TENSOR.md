# signature TENSOR

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **TENSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 256 of 256 entries documented |
| Tests | not listed |
| Source | [lib/tensor/tensor\_sig.sml](../../../../lib/tensor/tensor_sig.sml) |

## Synopsis

```sml
signature TENSOR
structure Tensor : TENSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Tensor`](../str/Tensor.md) | Immutable N-dimensional strided unboxed/boxed tensors (`'a t`), explicit mutable tensor buffers (`'a Mut.t`), NumPy Array API indexing/broadcasting, elementwise ufuncs, pairwise-compensated reductions, sorting, random initializers, and shared numerical/ML helpers. | [lib/tensor/tensor.sml](../../../../lib/tensor/tensor.sml) |

Immutable N-dimensional strided unboxed/boxed tensors (`'a t`), explicit
mutable tensor buffers (`'a Mut.t`), NumPy Array API indexing/broadcasting,
elementwise ufuncs, pairwise-compensated reductions, sorting, random
initializers, and shared numerical/ML helpers.

External equivalents: NumPy `ndarray`, PyTorch torch.Tensor,
Julia `AbstractArray`/[`Array`](../../basis/str/Array.md), Rust `ndarray::ArrayBase`.

## Contents

[Explicit Mutable Tensor Handles](#explicit-mutable-tensor-handles) &middot;
[Metadata &amp; Memory Layout Queries](#metadata--memory-layout-queries) &middot;
[Constructors &amp; Zero-Copy Storage Bridges](#constructors--zero-copy-storage-bridges) &middot;
[Random &amp; Neural-Network Initializers (via \`lib/random\`)](#random--neural-network-initializers-via-librandom) &middot;
[Element Access &amp; Extraction](#element-access--extraction) &middot;
[O(1) Zero-Copy Views, Reshaping &amp; Broadcasting](#o1-zero-copy-views-reshaping--broadcasting) &middot;
[Structural Composition, Advanced Indexing &amp; Convolution Patching](#structural-composition-advanced-indexing--convolution-patching) &middot;
[Casting &amp; Higher-Order Maps](#casting--higher-order-maps) &middot;
[Elementwise Arithmetic, Comparisons &amp; Bitwise/Logical Ufuncs](#elementwise-arithmetic-comparisons--bitwiselogical-ufuncs) &middot;
[Elementary Float/Complex Math &amp; Shared ML Helpers](#elementary-floatcomplex-math--shared-ml-helpers) &middot;
[Pairwise/Kahan Compensated Reductions, Scans &amp; NaN-Aware Reductions](#pairwisekahan-compensated-reductions-scans--nan-aware-reductions) &middot;
[Sorting, Selection &amp; Set Operations](#sorting-selection--set-operations) &middot;
[Pairwise Distances](#pairwise-distances)

## Interface

<pre>
signature TENSOR =
sig
  type 'a <a href="#type-t">t</a>
  type 'a <a href="#type-tensor">tensor</a> = 'a t
  type <a href="#type-f64">f64</a> = real t
  type <a href="#type-f32">f32</a> = Real32.real t
  type <a href="#type-f16">f16</a> = TensorDtype.Float16.t t
  type <a href="#type-bf16">bf16</a> = TensorDtype.BFloat16.t t
  type <a href="#type-c128">c128</a> = TensorDtype.complex128 t
  type <a href="#type-c64">c64</a> = TensorDtype.complex64 t
  type <a href="#type-i64">i64</a> = Int64.int t
  type <a href="#type-i32">i32</a> = Int32.int t
  type <a href="#type-u8">u8</a> = Word8.word t
  type <a href="#type-mask">mask</a> = bool t
  type <a href="#type-z_t">z_t</a> = IntInf.int t
  type <a href="#type-q_t">q_t</a> = Rational.t t
  datatype <a href="#type-order">order</a> =
      <a href="#con-corder">COrder</a>
    | <a href="#con-forder">FOrder</a>
  datatype <a href="#type-slice_item">slice_item</a> =
      <a href="#con-all">All</a>
    | <a href="#con-idx">Idx</a> of int
    | <a href="#con-range">Range</a> of {<a href="#fld-range.start">start</a> : int option, <a href="#fld-range.stop">stop</a> : int option, <a href="#fld-range.step">step</a> : int option}
    | <a href="#con-newaxis">NewAxis</a>
    | <a href="#con-ellipsis">Ellipsis</a>
  datatype <a href="#type-search_side">search_side</a> =
      <a href="#con-searchleft">SearchLeft</a>
    | <a href="#con-searchright">SearchRight</a>
  datatype <a href="#type-norm_kind">norm_kind</a> =
      <a href="#con-norml1">NormL1</a>
    | <a href="#con-norml2">NormL2</a>
    | <a href="#con-norminf">NormInf</a>
    | <a href="#con-normneginf">NormNegInf</a>
    | <a href="#con-normfrobenius">NormFrobenius</a>
    | <a href="#con-normlp">NormLp</a> of real
  datatype <a href="#type-dist_metric">dist_metric</a> =
      <a href="#con-disteuclidean">DistEuclidean</a>
    | <a href="#con-distsqeuclidean">DistSqEuclidean</a>
    | <a href="#con-distmanhattan">DistManhattan</a>
    | <a href="#con-distchebyshev">DistChebyshev</a>
    | <a href="#con-distcosine">DistCosine</a>
    | <a href="#con-distminkowski">DistMinkowski</a> of real
  type <a href="#type-reduce_opts">reduce_opts</a> = {<a href="#fld-reduce_opts.axes">axes</a> : int list option, <a href="#fld-reduce_opts.keepdims">keepdims</a> : bool}
  structure <a href="#str-mut">Mut</a> :
  sig
    type 'a <a href="#type-mut.t">t</a>
    val <a href="#val-mut.zeros">zeros</a> : 'a TensorDtype.dtype -&gt; int list -&gt; 'a t
    val <a href="#val-mut.full">full</a> : 'a TensorDtype.dtype -&gt; int list * 'a -&gt; 'a t
    val <a href="#val-mut.empty">empty</a> : 'a TensorDtype.dtype -&gt; int list -&gt; 'a t
    val <a href="#val-mut.thaw">thaw</a> : 'a tensor -&gt; 'a t
    val <a href="#val-mut.freeze">freeze</a> : 'a t -&gt; 'a tensor
    val <a href="#val-mut.withmut">withMut</a> : 'a TensorDtype.dtype -&gt; int list -&gt; ('a t -&gt; unit) -&gt; 'a tensor
    val <a href="#val-mut.shape">shape</a> : 'a t -&gt; int list
    val <a href="#val-mut.strides">strides</a> : 'a t -&gt; int list
    val <a href="#val-mut.rank">rank</a> : 'a t -&gt; int
    val <a href="#val-mut.size">size</a> : 'a t -&gt; int
    val <a href="#val-mut.dtype">dtype</a> : 'a t -&gt; 'a TensorDtype.dtype
    val <a href="#val-mut.get">get</a> : 'a t * int list -&gt; 'a
    val <a href="#val-mut.set">set</a> : 'a t * int list * 'a -&gt; unit
    val <a href="#val-mut.fill">fill</a> : 'a t * 'a -&gt; unit
    val <a href="#val-mut.sliceview">sliceView</a> : 'a t * slice_item list -&gt; 'a t
    val <a href="#val-mut.transposeview">transposeView</a> : 'a t * int list -&gt; 'a t
    val <a href="#val-mut.copyinto">copyInto</a> : {<a href="#fld-mut.copyinto.src">src</a> : 'a tensor, <a href="#fld-mut.copyinto.dst">dst</a> : 'a t} -&gt; unit
    val <a href="#val-mut.addinto">addInto</a> : {<a href="#fld-mut.addinto.a">a</a> : 'a tensor, <a href="#fld-mut.addinto.b">b</a> : 'a tensor, <a href="#fld-mut.addinto.dst">dst</a> : 'a t} -&gt; unit
    val <a href="#val-mut.mulinto">mulInto</a> : {<a href="#fld-mut.mulinto.a">a</a> : 'a tensor, <a href="#fld-mut.mulinto.b">b</a> : 'a tensor, <a href="#fld-mut.mulinto.dst">dst</a> : 'a t} -&gt; unit
    val <a href="#val-mut.scaleinto">scaleInto</a> : {<a href="#fld-mut.scaleinto.alpha">alpha</a> : 'a, <a href="#fld-mut.scaleinto.x">x</a> : 'a tensor, <a href="#fld-mut.scaleinto.dst">dst</a> : 'a t} -&gt; unit
  end
  val <a href="#val-dtype">dtype</a> : 'a t -&gt; 'a TensorDtype.dtype
  val <a href="#val-dtypeid">dtypeId</a> : 'a t -&gt; TensorDtype.dtype_id
  val <a href="#val-shape">shape</a> : 'a t -&gt; int list
  val <a href="#val-shapevec">shapeVec</a> : 'a t -&gt; int vector
  val <a href="#val-strides">strides</a> : 'a t -&gt; int list
  val <a href="#val-rank">rank</a> : 'a t -&gt; int
  val <a href="#val-dim">dim</a> : 'a t * int -&gt; int
  val <a href="#val-size">size</a> : 'a t -&gt; int
  val <a href="#val-offset">offset</a> : 'a t -&gt; int
  val <a href="#val-isscalar">isScalar</a> : 'a t -&gt; bool
  val <a href="#val-isempty">isEmpty</a> : 'a t -&gt; bool
  val <a href="#val-isccontiguous">isCContiguous</a> : 'a t -&gt; bool
  val <a href="#val-isfcontiguous">isFContiguous</a> : 'a t -&gt; bool
  val <a href="#val-iscontiguous">isContiguous</a> : 'a t -&gt; bool
  val <a href="#val-contiguous">contiguous</a> : 'a t -&gt; 'a t
  val <a href="#val-asorder">asOrder</a> : order -&gt; 'a t -&gt; 'a t
  val <a href="#val-copy">copy</a> : 'a t -&gt; 'a t
  val <a href="#val-scalar">scalar</a> : 'a TensorDtype.dtype -&gt; 'a -&gt; 'a t
  val <a href="#val-zeros">zeros</a> : 'a TensorDtype.dtype -&gt; int list -&gt; 'a t
  val <a href="#val-zeroslike">zerosLike</a> : 'a t -&gt; 'a t
  val <a href="#val-ones">ones</a> : 'a TensorDtype.dtype -&gt; int list -&gt; 'a t
  val <a href="#val-oneslike">onesLike</a> : 'a t -&gt; 'a t
  val <a href="#val-full">full</a> : 'a TensorDtype.dtype -&gt; int list * 'a -&gt; 'a t
  val <a href="#val-fulllike">fullLike</a> : 'a t * 'a -&gt; 'a t
  val <a href="#val-fromlist">fromList</a> : 'a TensorDtype.dtype -&gt; int list * 'a list -&gt; 'a t
  val <a href="#val-fromvector">fromVector</a> : 'a TensorDtype.dtype -&gt; int list * 'a vector -&gt; 'a t
  val <a href="#val-fromrealvector">fromRealVector</a> : int list * RealVector.vector -&gt; f64
  val <a href="#val-torealvector">toRealVector</a> : f64 -&gt; RealVector.vector
  val <a href="#val-fromcomplex128realvector">fromComplex128RealVector</a> : int list * RealVector.vector -&gt; c128
  val <a href="#val-tocomplex128realvector">toComplex128RealVector</a> : c128 -&gt; RealVector.vector
  val <a href="#val-frombytes">fromBytes</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-frombytes.shape">shape</a> : int list, <a href="#fld-frombytes.order">order</a> : order, <a href="#fld-frombytes.bytes">bytes</a> : Word8Vector.vector} -&gt; 'a t
  val <a href="#val-tocompactbytes">toCompactBytes</a> : 'a t -&gt; Word8Vector.vector
  val <a href="#val-tabulate">tabulate</a> : 'a TensorDtype.dtype -&gt; int list * (int list -&gt; 'a) -&gt; 'a t
  val <a href="#val-arange">arange</a> : {<a href="#fld-arange.start">start</a> : real, <a href="#fld-arange.stop">stop</a> : real, <a href="#fld-arange.step">step</a> : real} -&gt; f64
  val <a href="#val-arangeint">arangeInt</a> : {<a href="#fld-arangeint.start">start</a> : int, <a href="#fld-arangeint.stop">stop</a> : int, <a href="#fld-arangeint.step">step</a> : int} -&gt; i64
  val <a href="#val-linspace">linspace</a> : {<a href="#fld-linspace.start">start</a> : real, <a href="#fld-linspace.stop">stop</a> : real, <a href="#fld-linspace.num">num</a> : int, <a href="#fld-linspace.endpoint">endpoint</a> : bool} -&gt; f64
  val <a href="#val-logspace">logspace</a> : {<a href="#fld-logspace.start">start</a> : real, <a href="#fld-logspace.stop">stop</a> : real, <a href="#fld-logspace.num">num</a> : int, <a href="#fld-logspace.base">base</a> : real, <a href="#fld-logspace.endpoint">endpoint</a> : bool} -&gt; f64
  val <a href="#val-eye">eye</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-eye.rows">rows</a> : int, <a href="#fld-eye.cols">cols</a> : int, <a href="#fld-eye.k">k</a> : int} -&gt; 'a t
  val <a href="#val-identity">identity</a> : 'a TensorDtype.dtype -&gt; int -&gt; 'a t
  val <a href="#val-diag">diag</a> : 'a t * int -&gt; 'a t
  val <a href="#val-meshgrid">meshgrid</a> : {<a href="#fld-meshgrid.indexing">indexing</a> : order} -&gt; 'a t list -&gt; 'a t list
  val <a href="#val-randuniform">randUniform</a> : {<a href="#fld-randuniform.low">low</a> : real, <a href="#fld-randuniform.high">high</a> : real} -&gt; int list -&gt; Random.gen -&gt; f64 * Random.gen
  val <a href="#val-randnormal">randNormal</a> : {<a href="#fld-randnormal.mean">mean</a> : real, <a href="#fld-randnormal.std">std</a> : real} -&gt; int list -&gt; Random.gen -&gt; f64 * Random.gen
  val <a href="#val-randint">randInt</a> : {<a href="#fld-randint.low">low</a> : int, <a href="#fld-randint.high">high</a> : int} -&gt; int list -&gt; Random.gen -&gt; i64 * Random.gen
  val <a href="#val-randperm">randPerm</a> : int -&gt; Random.gen -&gt; i64 * Random.gen
  val <a href="#val-randchoice">randChoice</a> : {<a href="#fld-randchoice.n">n</a> : int, <a href="#fld-randchoice.k">k</a> : int, <a href="#fld-randchoice.replace">replace</a> : bool, <a href="#fld-randchoice.weights">weights</a> : f64 option} -&gt; Random.gen -&gt; i64 * Random.gen
  val <a href="#val-xavieruniform">xavierUniform</a> : {<a href="#fld-xavieruniform.fanin">fanIn</a> : int, <a href="#fld-xavieruniform.fanout">fanOut</a> : int, <a href="#fld-xavieruniform.gain">gain</a> : real} -&gt; int list -&gt; Random.gen -&gt; f64 * Random.gen
  val <a href="#val-xaviernormal">xavierNormal</a> : {<a href="#fld-xaviernormal.fanin">fanIn</a> : int, <a href="#fld-xaviernormal.fanout">fanOut</a> : int, <a href="#fld-xaviernormal.gain">gain</a> : real} -&gt; int list -&gt; Random.gen -&gt; f64 * Random.gen
  val <a href="#val-kaiminguniform">kaimingUniform</a> : {<a href="#fld-kaiminguniform.fanin">fanIn</a> : int, <a href="#fld-kaiminguniform.negativeslope">negativeSlope</a> : real} -&gt; int list -&gt; Random.gen -&gt; f64 * Random.gen
  val <a href="#val-kaimingnormal">kaimingNormal</a> : {<a href="#fld-kaimingnormal.fanin">fanIn</a> : int, <a href="#fld-kaimingnormal.negativeslope">negativeSlope</a> : real} -&gt; int list -&gt; Random.gen -&gt; f64 * Random.gen
  val <a href="#val-item">item</a> : 'a t -&gt; 'a
  val <a href="#val-get">get</a> : 'a t * int list -&gt; 'a
  val <a href="#val-tolist">toList</a> : 'a t -&gt; 'a list
  val <a href="#val-tovector">toVector</a> : 'a t -&gt; 'a vector
  val <a href="#val-reshape">reshape</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-flatten">flatten</a> : 'a t -&gt; 'a t
  val <a href="#val-ravel">ravel</a> : 'a t -&gt; 'a t
  val <a href="#val-transpose">transpose</a> : 'a t -&gt; 'a t
  val <a href="#val-transpose2d">transpose2d</a> : 'a t -&gt; 'a t
  val <a href="#val-permute">permute</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-swapaxes">swapAxes</a> : 'a t * int * int -&gt; 'a t
  val <a href="#val-moveaxis">moveAxis</a> : 'a t * int * int -&gt; 'a t
  val <a href="#val-squeeze">squeeze</a> : 'a t * int list option -&gt; 'a t
  val <a href="#val-unsqueeze">unsqueeze</a> : 'a t * int -&gt; 'a t
  val <a href="#val-broadcastshapes">broadcastShapes</a> : int list * int list -&gt; int list
  val <a href="#val-broadcastto">broadcastTo</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-broadcastarrays">broadcastArrays</a> : 'a t list -&gt; 'a t list
  val <a href="#val-slice">slice</a> : 'a t * slice_item list -&gt; 'a t
  val <a href="#val-flip">flip</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-diagonal">diagonal</a> : {<a href="#fld-diagonal.offset">offset</a> : int, <a href="#fld-diagonal.axis1">axis1</a> : int, <a href="#fld-diagonal.axis2">axis2</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-asstrided">asStrided</a> : {<a href="#fld-asstrided.shape">shape</a> : int list, <a href="#fld-asstrided.strides">strides</a> : int list, <a href="#fld-asstrided.offset">offset</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-unfold">unfold</a> : {<a href="#fld-unfold.axis">axis</a> : int, <a href="#fld-unfold.size">size</a> : int, <a href="#fld-unfold.step">step</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-concat">concat</a> : {<a href="#fld-concat.axis">axis</a> : int} -&gt; 'a t list -&gt; 'a t
  val <a href="#val-stack">stack</a> : {<a href="#fld-stack.axis">axis</a> : int} -&gt; 'a t list -&gt; 'a t
  val <a href="#val-vstack">vstack</a> : 'a t list -&gt; 'a t
  val <a href="#val-hstack">hstack</a> : 'a t list -&gt; 'a t
  val <a href="#val-split">split</a> : {<a href="#fld-split.axis">axis</a> : int, <a href="#fld-split.sizes">sizes</a> : int list} -&gt; 'a t -&gt; 'a t list
  val <a href="#val-chunk">chunk</a> : {<a href="#fld-chunk.axis">axis</a> : int, <a href="#fld-chunk.chunks">chunks</a> : int} -&gt; 'a t -&gt; 'a t list
  val <a href="#val-tile">tile</a> : 'a t * int list -&gt; 'a t
  val <a href="#val-repeat">repeat</a> : {<a href="#fld-repeat.axis">axis</a> : int option, <a href="#fld-repeat.repeats">repeats</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-roll">roll</a> : {<a href="#fld-roll.shifts">shifts</a> : int list, <a href="#fld-roll.axes">axes</a> : int list} -&gt; 'a t -&gt; 'a t
  val <a href="#val-padconstant">padConstant</a> : {<a href="#fld-padconstant.widths">widths</a> : (int * int) list, <a href="#fld-padconstant.value">value</a> : 'a} -&gt; 'a t -&gt; 'a t
  val <a href="#val-padreflect">padReflect</a> : {<a href="#fld-padreflect.widths">widths</a> : (int * int) list} -&gt; 'a t -&gt; 'a t
  val <a href="#val-padsymmetric">padSymmetric</a> : {<a href="#fld-padsymmetric.widths">widths</a> : (int * int) list} -&gt; 'a t -&gt; 'a t
  val <a href="#val-padedge">padEdge</a> : {<a href="#fld-padedge.widths">widths</a> : (int * int) list} -&gt; 'a t -&gt; 'a t
  val <a href="#val-padwrap">padWrap</a> : {<a href="#fld-padwrap.widths">widths</a> : (int * int) list} -&gt; 'a t -&gt; 'a t
  val <a href="#val-triu">triu</a> : 'a t * int -&gt; 'a t
  val <a href="#val-tril">tril</a> : 'a t * int -&gt; 'a t
  val <a href="#val-take">take</a> : {<a href="#fld-take.axis">axis</a> : int option} -&gt; 'a t * i64 -&gt; 'a t
  val <a href="#val-takealongaxis">takeAlongAxis</a> : {<a href="#fld-takealongaxis.axis">axis</a> : int} -&gt; 'a t * i64 -&gt; 'a t
  val <a href="#val-gather">gather</a> : {<a href="#fld-gather.axis">axis</a> : int} -&gt; 'a t * i64 -&gt; 'a t
  val <a href="#val-scatter">scatter</a> : {<a href="#fld-scatter.axis">axis</a> : int} -&gt; {dst : 'a t, index : i64, src : 'a t} -&gt; 'a t
  val <a href="#val-scatteradd">scatterAdd</a> : {<a href="#fld-scatteradd.axis">axis</a> : int} -&gt; {dst : 'a t, index : i64, src : 'a t} -&gt; 'a t
  val <a href="#val-indexselect">indexSelect</a> : {<a href="#fld-indexselect.axis">axis</a> : int} -&gt; 'a t * int vector -&gt; 'a t
  val <a href="#val-booleanmask">booleanMask</a> : 'a t * mask -&gt; 'a t
  val <a href="#val-where-prime">where'</a> : mask * 'a t * 'a t -&gt; 'a t
  val <a href="#val-nonzero">nonzero</a> : 'a t -&gt; i64 list
  val <a href="#val-argwhere">argwhere</a> : 'a t -&gt; i64
  val <a href="#val-im2col1d">im2col1d</a> : {<a href="#fld-im2col1d.kernel">kernel</a> : int, <a href="#fld-im2col1d.stride">stride</a> : int, <a href="#fld-im2col1d.padding">padding</a> : int, <a href="#fld-im2col1d.dilation">dilation</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-col2im1d">col2im1d</a> : {<a href="#fld-col2im1d.outputlen">outputLen</a> : int, <a href="#fld-col2im1d.kernel">kernel</a> : int, <a href="#fld-col2im1d.stride">stride</a> : int, <a href="#fld-col2im1d.padding">padding</a> : int, <a href="#fld-col2im1d.dilation">dilation</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-im2col">im2col</a> : {<a href="#fld-im2col.kernel">kernel</a> : int * int, <a href="#fld-im2col.stride">stride</a> : int * int, <a href="#fld-im2col.padding">padding</a> : int * int, <a href="#fld-im2col.dilation">dilation</a> : int * int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-col2im">col2im</a> : {<a href="#fld-col2im.outputsize">outputSize</a> : int * int, <a href="#fld-col2im.kernel">kernel</a> : int * int, <a href="#fld-col2im.stride">stride</a> : int * int, <a href="#fld-col2im.padding">padding</a> : int * int, <a href="#fld-col2im.dilation">dilation</a> : int * int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-im2col3d">im2col3d</a> : {<a href="#fld-im2col3d.kernel">kernel</a> : int * int * int, <a href="#fld-im2col3d.stride">stride</a> : int * int * int, <a href="#fld-im2col3d.padding">padding</a> : int * int * int, <a href="#fld-im2col3d.dilation">dilation</a> : int * int * int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-col2im3d">col2im3d</a> : {<a href="#fld-col2im3d.outputsize">outputSize</a> : int * int * int, <a href="#fld-col2im3d.kernel">kernel</a> : int * int * int, <a href="#fld-col2im3d.stride">stride</a> : int * int * int, <a href="#fld-col2im3d.padding">padding</a> : int * int * int, <a href="#fld-col2im3d.dilation">dilation</a> : int * int * int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-cast">cast</a> : 'b TensorDtype.dtype -&gt; 'a t -&gt; 'b t
  val <a href="#val-map">map</a> : 'b TensorDtype.dtype -&gt; ('a -&gt; 'b) -&gt; 'a t -&gt; 'b t
  val <a href="#val-map2">map2</a> : 'c TensorDtype.dtype -&gt; ('a * 'b -&gt; 'c) -&gt; 'a t * 'b t -&gt; 'c t
  val <a href="#val-add">add</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-sub">sub</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-mul">mul</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-div">div</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-floordiv">floorDiv</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-rem">rem</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-pow">pow</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-neg">neg</a> : 'a t -&gt; 'a t
  val <a href="#val-abs">abs</a> : 'a t -&gt; 'a t
  val <a href="#val-sign">sign</a> : 'a t -&gt; 'a t
  val <a href="#val-clip">clip</a> : {<a href="#fld-clip.min">min</a> : 'a option, <a href="#fld-clip.max">max</a> : 'a option} -&gt; 'a t -&gt; 'a t
  val <a href="#val-fma">fma</a> : 'a t * 'a t * 'a t -&gt; 'a t
  val <a href="#val-maximum">maximum</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-minimum">minimum</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-eq">eq</a> : 'a t * 'a t -&gt; mask
  val <a href="#val-ne">ne</a> : 'a t * 'a t -&gt; mask
  val <a href="#val-lt">lt</a> : 'a t * 'a t -&gt; mask
  val <a href="#val-le">le</a> : 'a t * 'a t -&gt; mask
  val <a href="#val-gt">gt</a> : 'a t * 'a t -&gt; mask
  val <a href="#val-ge">ge</a> : 'a t * 'a t -&gt; mask
  val <a href="#val-isclose">isClose</a> : {<a href="#fld-isclose.rtol">rtol</a> : real, <a href="#fld-isclose.atol">atol</a> : real, <a href="#fld-isclose.equalnan">equalNan</a> : bool} -&gt; 'a t * 'a t -&gt; mask
  val <a href="#val-allclose">allClose</a> : {<a href="#fld-allclose.rtol">rtol</a> : real, <a href="#fld-allclose.atol">atol</a> : real, <a href="#fld-allclose.equalnan">equalNan</a> : bool} -&gt; 'a t * 'a t -&gt; bool
  val <a href="#val-isnan">isNan</a> : 'a t -&gt; mask
  val <a href="#val-isinf">isInf</a> : 'a t -&gt; mask
  val <a href="#val-isfinite">isFinite</a> : 'a t -&gt; mask
  val <a href="#val-logicaland">logicalAnd</a> : mask * mask -&gt; mask
  val <a href="#val-logicalor">logicalOr</a> : mask * mask -&gt; mask
  val <a href="#val-logicalxor">logicalXor</a> : mask * mask -&gt; mask
  val <a href="#val-logicalnot">logicalNot</a> : mask -&gt; mask
  val <a href="#val-bitand">bitAnd</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-bitor">bitOr</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-bitxor">bitXor</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-bitnot">bitNot</a> : 'a t -&gt; 'a t
  val <a href="#val-shiftl">shiftL</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-shiftr">shiftR</a> : 'a t * 'a t -&gt; 'a t
  val <a href="#val-exp">exp</a> : 'a t -&gt; 'a t
  val <a href="#val-exp2">exp2</a> : 'a t -&gt; 'a t
  val <a href="#val-expm1">expm1</a> : 'a t -&gt; 'a t
  val <a href="#val-ln">ln</a> : 'a t -&gt; 'a t
  val <a href="#val-log2">log2</a> : 'a t -&gt; 'a t
  val <a href="#val-log10">log10</a> : 'a t -&gt; 'a t
  val <a href="#val-log1p">log1p</a> : 'a t -&gt; 'a t
  val <a href="#val-sqrt">sqrt</a> : 'a t -&gt; 'a t
  val <a href="#val-cbrt">cbrt</a> : 'a t -&gt; 'a t
  val <a href="#val-sin">sin</a> : 'a t -&gt; 'a t
  val <a href="#val-cos">cos</a> : 'a t -&gt; 'a t
  val <a href="#val-tan">tan</a> : 'a t -&gt; 'a t
  val <a href="#val-asin">asin</a> : 'a t -&gt; 'a t
  val <a href="#val-acos">acos</a> : 'a t -&gt; 'a t
  val <a href="#val-atan">atan</a> : 'a t -&gt; 'a t
  val <a href="#val-atan2">atan2</a> : f64 * f64 -&gt; f64
  val <a href="#val-sinh">sinh</a> : 'a t -&gt; 'a t
  val <a href="#val-cosh">cosh</a> : 'a t -&gt; 'a t
  val <a href="#val-tanh">tanh</a> : 'a t -&gt; 'a t
  val <a href="#val-asinh">asinh</a> : 'a t -&gt; 'a t
  val <a href="#val-acosh">acosh</a> : 'a t -&gt; 'a t
  val <a href="#val-atanh">atanh</a> : 'a t -&gt; 'a t
  val <a href="#val-floor">floor</a> : 'a t -&gt; 'a t
  val <a href="#val-ceil">ceil</a> : 'a t -&gt; 'a t
  val <a href="#val-round">round</a> : 'a t -&gt; 'a t
  val <a href="#val-trunc">trunc</a> : 'a t -&gt; 'a t
  val <a href="#val-conj">conj</a> : 'a t -&gt; 'a t
  val <a href="#val-realpartc128">realPartC128</a> : c128 -&gt; f64
  val <a href="#val-imagpartc128">imagPartC128</a> : c128 -&gt; f64
  val <a href="#val-realpartc64">realPartC64</a> : c64 -&gt; f32
  val <a href="#val-imagpartc64">imagPartC64</a> : c64 -&gt; f32
  val <a href="#val-makecomplex128">makeComplex128</a> : f64 * f64 -&gt; c128
  val <a href="#val-makecomplex64">makeComplex64</a> : f32 * f32 -&gt; c64
  val <a href="#val-anglec128">angleC128</a> : c128 -&gt; f64
  val <a href="#val-anglec64">angleC64</a> : c64 -&gt; f32
  val <a href="#val-absc128">absC128</a> : c128 -&gt; f64
  val <a href="#val-absc64">absC64</a> : c64 -&gt; f32
  val <a href="#val-logsumexp">logsumexp</a> : {<a href="#fld-logsumexp.axes">axes</a> : int list option, <a href="#fld-logsumexp.keepdims">keepdims</a> : bool} -&gt; 'a t -&gt; 'a t
  val <a href="#val-softmax">softmax</a> : {<a href="#fld-softmax.axis">axis</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-logsoftmax">logSoftmax</a> : {<a href="#fld-logsoftmax.axis">axis</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-sum">sum</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-prod">prod</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-mean">mean</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-variance">variance</a> : {<a href="#fld-variance.axes">axes</a> : int list option, <a href="#fld-variance.keepdims">keepdims</a> : bool, <a href="#fld-variance.ddof">ddof</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-std">std</a> : {<a href="#fld-std.axes">axes</a> : int list option, <a href="#fld-std.keepdims">keepdims</a> : bool, <a href="#fld-std.ddof">ddof</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-min">min</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-max">max</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-argmin">argmin</a> : {<a href="#fld-argmin.axis">axis</a> : int option, <a href="#fld-argmin.keepdims">keepdims</a> : bool} -&gt; 'a t -&gt; i64
  val <a href="#val-argmax">argmax</a> : {<a href="#fld-argmax.axis">axis</a> : int option, <a href="#fld-argmax.keepdims">keepdims</a> : bool} -&gt; 'a t -&gt; i64
  val <a href="#val-all">all</a> : reduce_opts -&gt; mask -&gt; mask
  val <a href="#val-any">any</a> : reduce_opts -&gt; mask -&gt; mask
  val <a href="#val-nansum">nanSum</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-nanmean">nanMean</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-nanmin">nanMin</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-nanmax">nanMax</a> : reduce_opts -&gt; 'a t -&gt; 'a t
  val <a href="#val-nanvar">nanVar</a> : {<a href="#fld-nanvar.axes">axes</a> : int list option, <a href="#fld-nanvar.keepdims">keepdims</a> : bool, <a href="#fld-nanvar.ddof">ddof</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-nanstd">nanStd</a> : {<a href="#fld-nanstd.axes">axes</a> : int list option, <a href="#fld-nanstd.keepdims">keepdims</a> : bool, <a href="#fld-nanstd.ddof">ddof</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-cumsum">cumsum</a> : {<a href="#fld-cumsum.axis">axis</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-cumprod">cumprod</a> : {<a href="#fld-cumprod.axis">axis</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-diff">diff</a> : {<a href="#fld-diff.axis">axis</a> : int, <a href="#fld-diff.n">n</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-norm">norm</a> : {<a href="#fld-norm.kind">kind</a> : norm_kind, <a href="#fld-norm.axes">axes</a> : int list option, <a href="#fld-norm.keepdims">keepdims</a> : bool} -&gt; 'a t -&gt; f64
  val <a href="#val-quantile">quantile</a> : {<a href="#fld-quantile.q">q</a> : real, <a href="#fld-quantile.axis">axis</a> : int option, <a href="#fld-quantile.keepdims">keepdims</a> : bool} -&gt; 'a t -&gt; f64
  val <a href="#val-trace">trace</a> : {<a href="#fld-trace.offset">offset</a> : int, <a href="#fld-trace.axis1">axis1</a> : int, <a href="#fld-trace.axis2">axis2</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-sort">sort</a> : {<a href="#fld-sort.axis">axis</a> : int, <a href="#fld-sort.descending">descending</a> : bool} -&gt; 'a t -&gt; 'a t
  val <a href="#val-argsort">argsort</a> : {<a href="#fld-argsort.axis">axis</a> : int, <a href="#fld-argsort.descending">descending</a> : bool} -&gt; 'a t -&gt; i64
  val <a href="#val-topk">topk</a> : {<a href="#fld-topk.axis">axis</a> : int, <a href="#fld-topk.k">k</a> : int, <a href="#fld-topk.largest">largest</a> : bool, <a href="#fld-topk.sorted">sorted</a> : bool} -&gt; 'a t -&gt; {values : 'a t, indices : i64}
  val <a href="#val-partition">partition</a> : {<a href="#fld-partition.axis">axis</a> : int, <a href="#fld-partition.kth">kth</a> : int} -&gt; 'a t -&gt; 'a t
  val <a href="#val-searchsorted">searchsorted</a> : {<a href="#fld-searchsorted.side">side</a> : search_side} -&gt; 'a t * 'a t -&gt; i64
  val <a href="#val-unique">unique</a> : 'a t -&gt; {<a href="#fld-unique.values">values</a> : 'a t, <a href="#fld-unique.inverse">inverse</a> : i64, <a href="#fld-unique.counts">counts</a> : i64}
  val <a href="#val-bincount">bincount</a> : {<a href="#fld-bincount.minlength">minlength</a> : int} -&gt; i64 -&gt; i64
  val <a href="#val-cdist">cdist</a> : dist_metric -&gt; f64 * f64 -&gt; f64
  val <a href="#val-pdist">pdist</a> : dist_metric -&gt; f64 -&gt; f64
end
</pre>

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Immutable strided N-dimensional tensor of element type `'a`.

### <a name="type-tensor"></a>`tensor`

```sml
type 'a tensor = 'a t
```

Alias for `'a t` used inside nested signatures such as [`Mut`](#str-mut).

### <a name="type-f64"></a>`f64`

```sml
type f64 = real t
```

64-bit IEEE binary64 tensor backed by unboxed [`RealVector`](../../basis/str/RealVector.md)/[`RealArray`](../../basis/str/RealArray.md).

### <a name="type-f32"></a>`f32`

```sml
type f32 = Real32.real t
```

32-bit IEEE binary32 tensor packed in little-endian bytes.

### <a name="type-f16"></a>`f16`

```sml
type f16 = TensorDtype.Float16.t t
```

16-bit IEEE binary16 tensor packed in little-endian bytes.

### <a name="type-bf16"></a>`bf16`

```sml
type bf16 = TensorDtype.BFloat16.t t
```

16-bit bfloat16 tensor packed in little-endian bytes.

### <a name="type-c128"></a>`c128`

```sml
type c128 = TensorDtype.complex128 t
```

128-bit complex tensor stored as interleaved [`RealVector`](../../basis/str/RealVector.md)/[`RealArray`](../../basis/str/RealArray.md) pairs.

### <a name="type-c64"></a>`c64`

```sml
type c64 = TensorDtype.complex64 t
```

64-bit single-precision complex tensor packed in little-endian bytes.

### <a name="type-i64"></a>`i64`

```sml
type i64 = Int64.int t
```

64-bit signed integer tensor.

### <a name="type-i32"></a>`i32`

```sml
type i32 = Int32.int t
```

32-bit signed integer tensor.

### <a name="type-u8"></a>`u8`

```sml
type u8 = Word8.word t
```

8-bit unsigned byte tensor.

### <a name="type-mask"></a>`mask`

```sml
type mask = bool t
```

Boolean mask tensor stored at one byte per element.

### <a name="type-z_t"></a>`z_t`

```sml
type z_t = IntInf.int t
```

Exact arbitrary-precision integer tensor.

### <a name="type-q_t"></a>`q_t`

```sml
type q_t = Rational.t t
```

Canonical exact rational tensor.

### <a name="type-order"></a>`order`

```sml
datatype order =
    COrder
  | FOrder
```

Memory layout order for contiguous tensor construction and conversion.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-corder"></a>`COrder` |  | Row-major (last axis contiguous) memory layout. |
| <a name="con-forder"></a>`FOrder` |  | Column-major (first axis contiguous) memory layout. |

### <a name="type-slice_item"></a>`slice_item`

```sml
datatype slice_item =
    All
  | Idx of int
  | Range of {start : int option, stop : int option, step : int option}
  | NewAxis
  | Ellipsis
```

Basic strided slice descriptor along one or more axes in O(1) zero-copy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-all"></a>`All` |  | Keep full extent of the axis (`:`). |
| <a name="con-idx"></a>`Idx` | `int` | Select single element (supports negative indexing) and drop axis. |
| <a name="con-range"></a>`Range` | `{start : int option, stop : int option, step : int option}` | Strided slice `start:stop:step` with Python clamping. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-range.start"></a>`start` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-range.stop"></a>`stop` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-range.step"></a>`step` | `int option` |  |
| <a name="con-newaxis"></a>`NewAxis` |  | Insert a singleton dimension (`1`) with zero stride. |
| <a name="con-ellipsis"></a>`Ellipsis` |  | Expand to zero or more [`All`](#con-all) items to fill tensor rank. |

### <a name="type-search_side"></a>`search_side`

```sml
datatype search_side =
    SearchLeft
  | SearchRight
```

Tie-breaking side for [`searchsorted`](#val-searchsorted) binary search on sorted 1-D sequences.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-searchleft"></a>`SearchLeft` |  | Return smallest index `i` where `sorted[i] >= value`. |
| <a name="con-searchright"></a>`SearchRight` |  | Return smallest index `i` where `sorted[i] > value`. |

### <a name="type-norm_kind"></a>`norm_kind`

```sml
datatype norm_kind =
    NormL1
  | NormL2
  | NormInf
  | NormNegInf
  | NormFrobenius
  | NormLp of real
```

Vector or matrix norm kind for [`norm`](#val-norm).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-norml1"></a>`NormL1` |  | Sum of absolute values (`\|\|x\|\|_1`). |
| <a name="con-norml2"></a>`NormL2` |  | Overflow-safe Euclidean 2-norm (`\|\|x\|\|_2`). |
| <a name="con-norminf"></a>`NormInf` |  | Maximum absolute value (`max \|x_i\|`). |
| <a name="con-normneginf"></a>`NormNegInf` |  | Minimum absolute value (`min \|x_i\|`). |
| <a name="con-normfrobenius"></a>`NormFrobenius` |  | Overflow-safe Frobenius root-sum-of-squares norm. |
| <a name="con-normlp"></a>`NormLp` | `real` | General `p`\-norm (`(sum \|x_i\|^p)^(1/p)`). |

### <a name="type-dist_metric"></a>`dist_metric`

```sml
datatype dist_metric =
    DistEuclidean
  | DistSqEuclidean
  | DistManhattan
  | DistChebyshev
  | DistCosine
  | DistMinkowski of real
```

Distance metric selector for pairwise distance matrices ([`cdist`](#val-cdist), [`pdist`](#val-pdist)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-disteuclidean"></a>`DistEuclidean` |  | Euclidean L2 distance `sqrt(sum (x_k - y_k)^2)`. |
| <a name="con-distsqeuclidean"></a>`DistSqEuclidean` |  | Squared Euclidean distance `sum (x_k - y_k)^2`. |
| <a name="con-distmanhattan"></a>`DistManhattan` |  | Manhattan L1 distance `sum \|x_k - y_k\|`. |
| <a name="con-distchebyshev"></a>`DistChebyshev` |  | Chebyshev L-inf distance `max \|x_k - y_k\|`. |
| <a name="con-distcosine"></a>`DistCosine` |  | Cosine distance `1 - (x . y) / (\|\|x\|\|_2 * \|\|y\|\|_2)`. |
| <a name="con-distminkowski"></a>`DistMinkowski` | `real` | Minkowski Lp distance `(sum \|x_k - y_k\|^p)^(1/p)` for `p > 0`. |

### <a name="type-reduce_opts"></a>`reduce_opts`

```sml
type reduce_opts = {axes : int list option, keepdims : bool}
```

Axis reduction options controlling reduced axes and rank preservation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reduce_opts.axes"></a>`axes` | `int list option` |  |
| <a name="fld-reduce_opts.keepdims"></a>`keepdims` | `bool` |  |

## Explicit Mutable Tensor Handles

### <a name="str-mut"></a>`Mut`

Mutable strided tensor buffers for in-place accumulation and workspaces.

#### <a name="type-mut.t"></a>`t`

```sml
type 'a t
```

Mutable strided N-dimensional tensor buffer of element type `'a`.

#### <a name="val-mut.zeros"></a>`zeros`

```sml
val zeros : 'a TensorDtype.dtype -> int list -> 'a t
```

`zeros dt shape` allocates a mutable zero-filled tensor of dtype `dt` and shape `shape`.

#### <a name="val-mut.full"></a>`full`

```sml
val full : 'a TensorDtype.dtype -> int list * 'a -> 'a t
```

`full dt (shape, value)` allocates a mutable tensor filled with `value`.

#### <a name="val-mut.empty"></a>`empty`

```sml
val empty : 'a TensorDtype.dtype -> int list -> 'a t
```

`empty dt shape` allocates an initialized mutable tensor buffer of shape `shape`.

#### <a name="val-mut.thaw"></a>`thaw`

```sml
val thaw : 'a tensor -> 'a t
```

`thaw x` copies immutable tensor `x` into a fresh contiguous mutable buffer.

#### <a name="val-mut.freeze"></a>`freeze`

```sml
val freeze : 'a t -> 'a tensor
```

`freeze m` returns a safe immutable C-contiguous snapshot copy of `m`.

#### <a name="val-mut.withmut"></a>`withMut`

```sml
val withMut : 'a TensorDtype.dtype -> int list -> ('a t -> unit) -> 'a tensor
```

`withMut dt shape f` allocates a mutable buffer, runs `f`, and freezes the result.

#### <a name="val-mut.shape"></a>`shape`

```sml
val shape : 'a t -> int list
```

`shape m` returns the dimension sizes of `m`.

#### <a name="val-mut.strides"></a>`strides`

```sml
val strides : 'a t -> int list
```

`strides m` returns the element strides of `m`.

#### <a name="val-mut.rank"></a>`rank`

```sml
val rank : 'a t -> int
```

`rank m` returns the number of axes of `m`.

#### <a name="val-mut.size"></a>`size`

```sml
val size : 'a t -> int
```

`size m` returns the total logical element count of `m`.

#### <a name="val-mut.dtype"></a>`dtype`

```sml
val dtype : 'a t -> 'a TensorDtype.dtype
```

`dtype m` returns the element witness of `m`.

#### <a name="val-mut.get"></a>`get`

```sml
val get : 'a t * int list -> 'a
```

`get (m, coords)` reads the element at multi-index `coords` (supports negative indices).

#### <a name="val-mut.set"></a>`set`

```sml
val set : 'a t * int list * 'a -> unit
```

`set (m, coords, value)` writes `value` at multi-index `coords`.

#### <a name="val-mut.fill"></a>`fill`

```sml
val fill : 'a t * 'a -> unit
```

`fill (m, value)` sets every element reachable through `m`'s view to `value`.

#### <a name="val-mut.sliceview"></a>`sliceView`

```sml
val sliceView : 'a t * slice_item list -> 'a t
```

`sliceView (m, items)` returns an aliasing mutable view sliced by `items`.

#### <a name="val-mut.transposeview"></a>`transposeView`

```sml
val transposeView : 'a t * int list -> 'a t
```

`transposeView (m, axes)` returns an aliasing mutable view permuted by `axes`.

#### <a name="val-mut.copyinto"></a>`copyInto`

```sml
val copyInto : {src : 'a tensor, dst : 'a t} -> unit
```

`copyInto {src, dst}` copies (broadcasting `src` if needed) into `dst`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mut.copyinto.src"></a>`src` | `'a tensor` |  |
| <a name="fld-mut.copyinto.dst"></a>`dst` | `'a t` |  |

#### <a name="val-mut.addinto"></a>`addInto`

```sml
val addInto : {a : 'a tensor, b : 'a tensor, dst : 'a t} -> unit
```

`addInto {a, b, dst}` computes elementwise `a + b` into `dst` with broadcasting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mut.addinto.a"></a>`a` | `'a tensor` |  |
| <a name="fld-mut.addinto.b"></a>`b` | `'a tensor` |  |
| <a name="fld-mut.addinto.dst"></a>`dst` | `'a t` |  |

#### <a name="val-mut.mulinto"></a>`mulInto`

```sml
val mulInto : {a : 'a tensor, b : 'a tensor, dst : 'a t} -> unit
```

`mulInto {a, b, dst}` computes elementwise `a * b` into `dst` with broadcasting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mut.mulinto.a"></a>`a` | `'a tensor` |  |
| <a name="fld-mut.mulinto.b"></a>`b` | `'a tensor` |  |
| <a name="fld-mut.mulinto.dst"></a>`dst` | `'a t` |  |

#### <a name="val-mut.scaleinto"></a>`scaleInto`

```sml
val scaleInto : {alpha : 'a, x : 'a tensor, dst : 'a t} -> unit
```

`scaleInto {alpha, x, dst}` computes `alpha * x` into `dst`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mut.scaleinto.alpha"></a>`alpha` | `'a` |  |
| <a name="fld-mut.scaleinto.x"></a>`x` | `'a tensor` |  |
| <a name="fld-mut.scaleinto.dst"></a>`dst` | `'a t` |  |

## Metadata &amp; Memory Layout Queries

### <a name="val-dtype"></a>`dtype`

```sml
val dtype : 'a t -> 'a TensorDtype.dtype
```

`dtype x` returns the element dtype witness of `x`.

### <a name="val-dtypeid"></a>`dtypeId`

```sml
val dtypeId : 'a t -> TensorDtype.dtype_id
```

`dtypeId x` returns the runtime `dtype_id` of `x`.

### <a name="val-shape"></a>`shape`

```sml
val shape : 'a t -> int list
```

`shape x` returns the dimension sizes of `x` (`[]` for 0-D scalars).

### <a name="val-shapevec"></a>`shapeVec`

```sml
val shapeVec : 'a t -> int vector
```

`shapeVec x` returns the dimension sizes of `x` as an `int vector`.

### <a name="val-strides"></a>`strides`

```sml
val strides : 'a t -> int list
```

`strides x` returns the element strides along each axis of `x`.

### <a name="val-rank"></a>`rank`

```sml
val rank : 'a t -> int
```

`rank x` returns the number of dimensions of `x` (`ndim` in NumPy).

### <a name="val-dim"></a>`dim`

```sml
val dim : 'a t * int -> int
```

`dim (x, axis)` returns the extent of `axis` (supports negative axis indexing).

### <a name="val-size"></a>`size`

```sml
val size : 'a t -> int
```

`size x` returns the total number of elements (`1` for 0-D scalars, `0` if empty).

### <a name="val-offset"></a>`offset`

```sml
val offset : 'a t -> int
```

`offset x` returns the base element offset into `x`'s backing store.

### <a name="val-isscalar"></a>`isScalar`

```sml
val isScalar : 'a t -> bool
```

`isScalar x` returns `true` iff `x` has rank `0`.

### <a name="val-isempty"></a>`isEmpty`

```sml
val isEmpty : 'a t -> bool
```

`isEmpty x` returns `true` iff `size x = 0`.

### <a name="val-isccontiguous"></a>`isCContiguous`

```sml
val isCContiguous : 'a t -> bool
```

`isCContiguous x` returns `true` iff `x` is C-order (row-major) contiguous.

### <a name="val-isfcontiguous"></a>`isFContiguous`

```sml
val isFContiguous : 'a t -> bool
```

`isFContiguous x` returns `true` iff `x` is Fortran-order (column-major) contiguous.

### <a name="val-iscontiguous"></a>`isContiguous`

```sml
val isContiguous : 'a t -> bool
```

`isContiguous x` returns `true` iff `x` is C-order contiguous.

### <a name="val-contiguous"></a>`contiguous`

```sml
val contiguous : 'a t -> 'a t
```

`contiguous x` returns `x` in O(1) if already compact C-contiguous, else copies.

### <a name="val-asorder"></a>`asOrder`

```sml
val asOrder : order -> 'a t -> 'a t
```

`asOrder ord x` returns `x` in memory layout `ord`, avoiding copy if already matching.

### <a name="val-copy"></a>`copy`

```sml
val copy : 'a t -> 'a t
```

`copy x` allocates a fresh owned C-contiguous copy of `x`.

## Constructors &amp; Zero-Copy Storage Bridges

### <a name="val-scalar"></a>`scalar`

```sml
val scalar : 'a TensorDtype.dtype -> 'a -> 'a t
```

`scalar dt v` constructs a 0-D scalar tensor (`shape = []`) holding `v`.

### <a name="val-zeros"></a>`zeros`

```sml
val zeros : 'a TensorDtype.dtype -> int list -> 'a t
```

`zeros dt shape` constructs a C-contiguous tensor filled with zero.

### <a name="val-zeroslike"></a>`zerosLike`

```sml
val zerosLike : 'a t -> 'a t
```

`zerosLike x` constructs a zero-filled tensor matching `x`'s dtype and shape.

### <a name="val-ones"></a>`ones`

```sml
val ones : 'a TensorDtype.dtype -> int list -> 'a t
```

`ones dt shape` constructs a C-contiguous tensor filled with multiplicative identity `1`.

### <a name="val-oneslike"></a>`onesLike`

```sml
val onesLike : 'a t -> 'a t
```

`onesLike x` constructs a one-filled tensor matching `x`'s dtype and shape.

### <a name="val-full"></a>`full`

```sml
val full : 'a TensorDtype.dtype -> int list * 'a -> 'a t
```

`full dt (shape, v)` constructs a C-contiguous tensor filled with `v`.

### <a name="val-fulllike"></a>`fullLike`

```sml
val fullLike : 'a t * 'a -> 'a t
```

`fullLike (x, v)` constructs a tensor matching `x`'s dtype and shape filled with `v`.

### <a name="val-fromlist"></a>`fromList`

```sml
val fromList : 'a TensorDtype.dtype -> int list * 'a list -> 'a t
```

`fromList dt (shape, xs)` constructs a C-contiguous tensor from flat row-major list `xs`.

### <a name="val-fromvector"></a>`fromVector`

```sml
val fromVector : 'a TensorDtype.dtype -> int list * 'a vector -> 'a t
```

`fromVector dt (shape, v)` constructs a C-contiguous tensor from flat row-major vector `v`.

### <a name="val-fromrealvector"></a>`fromRealVector`

```sml
val fromRealVector : int list * RealVector.vector -> f64
```

`fromRealVector (shape, v)` wraps unboxed [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) in O(1) zero-copy as [`f64`](#type-f64).

### <a name="val-torealvector"></a>`toRealVector`

```sml
val toRealVector : f64 -> RealVector.vector
```

`toRealVector x` returns [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) in O(1) if compact C-contiguous, else copies.

### <a name="val-fromcomplex128realvector"></a>`fromComplex128RealVector`

```sml
val fromComplex128RealVector : int list * RealVector.vector -> c128
```

`fromComplex128RealVector (shape, v)` wraps interleaved `[re, im, ...]` [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) in O(1) zero-copy as [`c128`](#type-c128).

### <a name="val-tocomplex128realvector"></a>`toComplex128RealVector`

```sml
val toComplex128RealVector : c128 -> RealVector.vector
```

`toComplex128RealVector x` returns interleaved `[re, im, ...]` [`RealVector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) in O(1) if compact C-contiguous, else copies.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : 'a TensorDtype.dtype -> {shape : int list, order : order, bytes : Word8Vector.vector} -> 'a t
```

`fromBytes dt {shape, order, bytes}` constructs an unboxed tensor from little-endian bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombytes.shape"></a>`shape` | `int list` |  |
| <a name="fld-frombytes.order"></a>`order` | `order` |  |
| <a name="fld-frombytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-tocompactbytes"></a>`toCompactBytes`

```sml
val toCompactBytes : 'a t -> Word8Vector.vector
```

`toCompactBytes x` returns packed C-order little-endian bytes for unboxed tensors.

### <a name="val-tabulate"></a>`tabulate`

```sml
val tabulate : 'a TensorDtype.dtype -> int list * (int list -> 'a) -> 'a t
```

`tabulate dt (shape, f)` builds a tensor where element at coordinate `idx` is `f idx`.

### <a name="val-arange"></a>`arange`

```sml
val arange : {start : real, stop : real, step : real} -> f64
```

`arange {start, stop, step}` builds 1-D [`f64`](#type-f64) values in `[start, stop)` stepping by `step`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arange.start"></a>`start` | `real` |  |
| <a name="fld-arange.stop"></a>`stop` | `real` |  |
| <a name="fld-arange.step"></a>`step` | `real` |  |

### <a name="val-arangeint"></a>`arangeInt`

```sml
val arangeInt : {start : int, stop : int, step : int} -> i64
```

`arangeInt {start, stop, step}` builds 1-D [`i64`](#type-i64) values in `[start, stop)` stepping by `step`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-arangeint.start"></a>`start` | `int` |  |
| <a name="fld-arangeint.stop"></a>`stop` | `int` |  |
| <a name="fld-arangeint.step"></a>`step` | `int` |  |

### <a name="val-linspace"></a>`linspace`

```sml
val linspace : {start : real, stop : real, num : int, endpoint : bool} -> f64
```

`linspace {start, stop, num, endpoint}` builds `num` evenly spaced [`f64`](#type-f64) samples.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linspace.start"></a>`start` | `real` |  |
| <a name="fld-linspace.stop"></a>`stop` | `real` |  |
| <a name="fld-linspace.num"></a>`num` | `int` |  |
| <a name="fld-linspace.endpoint"></a>`endpoint` | `bool` |  |

### <a name="val-logspace"></a>`logspace`

```sml
val logspace : {start : real, stop : real, num : int, base : real, endpoint : bool} -> f64
```

`logspace {start, stop, num, base, endpoint}` builds `num` logarithmically spaced [`f64`](#type-f64) samples.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logspace.start"></a>`start` | `real` |  |
| <a name="fld-logspace.stop"></a>`stop` | `real` |  |
| <a name="fld-logspace.num"></a>`num` | `int` |  |
| <a name="fld-logspace.base"></a>`base` | `real` |  |
| <a name="fld-logspace.endpoint"></a>`endpoint` | `bool` |  |

### <a name="val-eye"></a>`eye`

```sml
val eye : 'a TensorDtype.dtype -> {rows : int, cols : int, k : int} -> 'a t
```

`eye dt {rows, cols, k}` constructs a `rows x cols` matrix with ones on the `k`\-th diagonal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eye.rows"></a>`rows` | `int` |  |
| <a name="fld-eye.cols"></a>`cols` | `int` |  |
| <a name="fld-eye.k"></a>`k` | `int` |  |

### <a name="val-identity"></a>`identity`

```sml
val identity : 'a TensorDtype.dtype -> int -> 'a t
```

`identity dt n` constructs the `n x n` identity matrix of dtype `dt`.

### <a name="val-diag"></a>`diag`

```sml
val diag : 'a t * int -> 'a t
```

`diag (x, k)` constructs a 2-D diagonal matrix from 1-D `x`, or views the `k`\-th diagonal of 2-D `x`.

### <a name="val-meshgrid"></a>`meshgrid`

```sml
val meshgrid : {indexing : order} -> 'a t list -> 'a t list
```

`meshgrid {indexing}` broadcasts 1-D coordinate vectors into N-D grids ([`COrder`](#con-corder) \= `"ij"`, [`FOrder`](#con-forder) \= `"xy"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meshgrid.indexing"></a>`indexing` | `order` |  |

## Random &amp; Neural-Network Initializers (via \`lib/random\`)

### <a name="val-randuniform"></a>`randUniform`

```sml
val randUniform : {low : real, high : real} -> int list -> Random.gen -> f64 * Random.gen
```

`randUniform {low, high} shape gen` draws uniform [`f64`](#type-f64) samples in `[low, high)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randuniform.low"></a>`low` | `real` |  |
| <a name="fld-randuniform.high"></a>`high` | `real` |  |

### <a name="val-randnormal"></a>`randNormal`

```sml
val randNormal : {mean : real, std : real} -> int list -> Random.gen -> f64 * Random.gen
```

`randNormal {mean, std} shape gen` draws normal [`f64`](#type-f64) samples via Box-Muller over [`Random.real`](../../random/sig/RANDOM.md#val-real).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randnormal.mean"></a>`mean` | `real` |  |
| <a name="fld-randnormal.std"></a>`std` | `real` |  |

### <a name="val-randint"></a>`randInt`

```sml
val randInt : {low : int, high : int} -> int list -> Random.gen -> i64 * Random.gen
```

`randInt {low, high} shape gen` draws uniform [`i64`](#type-i64) integers in `[low, high)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randint.low"></a>`low` | `int` |  |
| <a name="fld-randint.high"></a>`high` | `int` |  |

### <a name="val-randperm"></a>`randPerm`

```sml
val randPerm : int -> Random.gen -> i64 * Random.gen
```

`randPerm n gen` returns a uniformly random permutation of `0 .. n-1` as 1-D [`i64`](#type-i64).

### <a name="val-randchoice"></a>`randChoice`

```sml
val randChoice : {n : int, k : int, replace : bool, weights : f64 option} -> Random.gen -> i64 * Random.gen
```

`randChoice spec gen` draws `k` indices in `[0, n)` with or without replacement as 1-D [`i64`](#type-i64).

Supports unweighted and weighted sampling (`replace = true` or `false`), using Floyd's sparse algorithm for large unweighted draws without replacement and Efraimidis-Spirakis exponential keys for weighted draws without replacement.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) ([`TensorError.InvalidShape`](../sig/TENSOR_ERROR.md#con-invalidshape), [`TensorError.ShapeMismatch`](../sig/TENSOR_ERROR.md#con-shapemismatch), or [`TensorError.NonFiniteInput`](../sig/TENSOR_ERROR.md#con-nonfiniteinput)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-randchoice.n"></a>`n` | `int` |  |
| <a name="fld-randchoice.k"></a>`k` | `int` |  |
| <a name="fld-randchoice.replace"></a>`replace` | `bool` |  |
| <a name="fld-randchoice.weights"></a>`weights` | `f64 option` |  |

### <a name="val-xavieruniform"></a>`xavierUniform`

```sml
val xavierUniform : {fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen
```

`xavierUniform {fanIn, fanOut, gain} shape gen` draws Glorot uniform weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xavieruniform.fanin"></a>`fanIn` | `int` |  |
| <a name="fld-xavieruniform.fanout"></a>`fanOut` | `int` |  |
| <a name="fld-xavieruniform.gain"></a>`gain` | `real` |  |

### <a name="val-xaviernormal"></a>`xavierNormal`

```sml
val xavierNormal : {fanIn : int, fanOut : int, gain : real} -> int list -> Random.gen -> f64 * Random.gen
```

`xavierNormal {fanIn, fanOut, gain} shape gen` draws Glorot normal weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xaviernormal.fanin"></a>`fanIn` | `int` |  |
| <a name="fld-xaviernormal.fanout"></a>`fanOut` | `int` |  |
| <a name="fld-xaviernormal.gain"></a>`gain` | `real` |  |

### <a name="val-kaiminguniform"></a>`kaimingUniform`

```sml
val kaimingUniform : {fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen
```

`kaimingUniform {fanIn, negativeSlope} shape gen` draws He uniform weights for ReLU/LeakyReLU.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kaiminguniform.fanin"></a>`fanIn` | `int` |  |
| <a name="fld-kaiminguniform.negativeslope"></a>`negativeSlope` | `real` |  |

### <a name="val-kaimingnormal"></a>`kaimingNormal`

```sml
val kaimingNormal : {fanIn : int, negativeSlope : real} -> int list -> Random.gen -> f64 * Random.gen
```

`kaimingNormal {fanIn, negativeSlope} shape gen` draws He normal weights for ReLU/LeakyReLU.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kaimingnormal.fanin"></a>`fanIn` | `int` |  |
| <a name="fld-kaimingnormal.negativeslope"></a>`negativeSlope` | `real` |  |

## Element Access &amp; Extraction

### <a name="val-item"></a>`item`

```sml
val item : 'a t -> 'a
```

`item x` extracts the single scalar value from a size-1 tensor.

### <a name="val-get"></a>`get`

```sml
val get : 'a t * int list -> 'a
```

`get (x, coords)` reads the element at multi-index `coords` (supports negative indices).

### <a name="val-tolist"></a>`toList`

```sml
val toList : 'a t -> 'a list
```

`toList x` returns the elements of `x` as a flat row-major list.

### <a name="val-tovector"></a>`toVector`

```sml
val toVector : 'a t -> 'a vector
```

`toVector x` returns the elements of `x` as a flat row-major vector.

## O(1) Zero-Copy Views, Reshaping &amp; Broadcasting

### <a name="val-reshape"></a>`reshape`

```sml
val reshape : 'a t * int list -> 'a t
```

`reshape (x, shape)` reshapes `x` (supporting one `~1` inferred axis), zero-copy when compatible.

### <a name="val-flatten"></a>`flatten`

```sml
val flatten : 'a t -> 'a t
```

`flatten x` returns a fresh 1-D C-contiguous copy of `x`.

### <a name="val-ravel"></a>`ravel`

```sml
val ravel : 'a t -> 'a t
```

`ravel x` returns a 1-D tensor view (zero-copy when possible) of `x`.

### <a name="val-transpose"></a>`transpose`

```sml
val transpose : 'a t -> 'a t
```

`transpose x` reverses all axes of `x` in O(1) zero-copy.

### <a name="val-transpose2d"></a>`transpose2d`

```sml
val transpose2d : 'a t -> 'a t
```

`transpose2d x` swaps the last two axes (`...ij -> ...ji`) in O(1) zero-copy.

### <a name="val-permute"></a>`permute`

```sml
val permute : 'a t * int list -> 'a t
```

`permute (x, axes)` reorders the axes of `x` according to `axes` in O(1) zero-copy.

### <a name="val-swapaxes"></a>`swapAxes`

```sml
val swapAxes : 'a t * int * int -> 'a t
```

`swapAxes (x, a, b)` exchanges axes `a` and `b` in O(1) zero-copy.

### <a name="val-moveaxis"></a>`moveAxis`

```sml
val moveAxis : 'a t * int * int -> 'a t
```

`moveAxis (x, src, dst)` moves axis `src` to position `dst` in O(1) zero-copy.

### <a name="val-squeeze"></a>`squeeze`

```sml
val squeeze : 'a t * int list option -> 'a t
```

`squeeze (x, axesOpt)` drops all size-1 axes (or specified `axesOpt`) in O(1) zero-copy.

### <a name="val-unsqueeze"></a>`unsqueeze`

```sml
val unsqueeze : 'a t * int -> 'a t
```

`unsqueeze (x, axis)` inserts a size-1 dimension at `axis` in O(1) zero-copy.

### <a name="val-broadcastshapes"></a>`broadcastShapes`

```sml
val broadcastShapes : int list * int list -> int list
```

`broadcastShapes (s1, s2)` computes the NumPy-broadcast shape of `s1` and `s2`.

### <a name="val-broadcastto"></a>`broadcastTo`

```sml
val broadcastTo : 'a t * int list -> 'a t
```

`broadcastTo (x, shape)` returns an O(1) zero-stride broadcast view of `x` with shape `shape`.

### <a name="val-broadcastarrays"></a>`broadcastArrays`

```sml
val broadcastArrays : 'a t list -> 'a t list
```

`broadcastArrays xs` broadcasts all tensors in `xs` to their common shape in O(1) zero-copy.

### <a name="val-slice"></a>`slice`

```sml
val slice : 'a t * slice_item list -> 'a t
```

`slice (x, items)` returns an O(1) zero-copy strided slice of `x`.

### <a name="val-flip"></a>`flip`

```sml
val flip : 'a t * int list -> 'a t
```

`flip (x, axes)` reverses elements along `axes` via O(1) negative-stride views.

### <a name="val-diagonal"></a>`diagonal`

```sml
val diagonal : {offset : int, axis1 : int, axis2 : int} -> 'a t -> 'a t
```

`diagonal {offset, axis1, axis2} x` returns an O(1) view along the `offset` diagonal.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diagonal.offset"></a>`offset` | `int` |  |
| <a name="fld-diagonal.axis1"></a>`axis1` | `int` |  |
| <a name="fld-diagonal.axis2"></a>`axis2` | `int` |  |

### <a name="val-asstrided"></a>`asStrided`

```sml
val asStrided : {shape : int list, strides : int list, offset : int} -> 'a t -> 'a t
```

`asStrided {shape, strides, offset} x` creates an [`IntInf`](../../basis/str/IntInf.md)\-bounds-checked strided view of `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asstrided.shape"></a>`shape` | `int list` |  |
| <a name="fld-asstrided.strides"></a>`strides` | `int list` |  |
| <a name="fld-asstrided.offset"></a>`offset` | `int` |  |

### <a name="val-unfold"></a>`unfold`

```sml
val unfold : {axis : int, size : int, step : int} -> 'a t -> 'a t
```

`unfold {axis, size, step} x` returns an O(1) sliding-window view along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unfold.axis"></a>`axis` | `int` |  |
| <a name="fld-unfold.size"></a>`size` | `int` |  |
| <a name="fld-unfold.step"></a>`step` | `int` |  |

## Structural Composition, Advanced Indexing &amp; Convolution Patching

### <a name="val-concat"></a>`concat`

```sml
val concat : {axis : int} -> 'a t list -> 'a t
```

`concat {axis} xs` concatenates tensors `xs` along existing axis `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-concat.axis"></a>`axis` | `int` |  |

### <a name="val-stack"></a>`stack`

```sml
val stack : {axis : int} -> 'a t list -> 'a t
```

`stack {axis} xs` joins equal-shape tensors `xs` along a newly inserted axis `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stack.axis"></a>`axis` | `int` |  |

### <a name="val-vstack"></a>`vstack`

```sml
val vstack : 'a t list -> 'a t
```

`vstack xs` stacks tensors vertically along axis `0` (promoting 1-D `[n]` to `[1, n]`).

### <a name="val-hstack"></a>`hstack`

```sml
val hstack : 'a t list -> 'a t
```

`hstack xs` stacks tensors horizontally along axis `1` (or axis `0` for 1-D tensors).

### <a name="val-split"></a>`split`

```sml
val split : {axis : int, sizes : int list} -> 'a t -> 'a t list
```

`split {axis, sizes} x` splits `x` into O(1) zero-copy slices of lengths `sizes` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-split.axis"></a>`axis` | `int` |  |
| <a name="fld-split.sizes"></a>`sizes` | `int list` |  |

### <a name="val-chunk"></a>`chunk`

```sml
val chunk : {axis : int, chunks : int} -> 'a t -> 'a t list
```

`chunk {axis, chunks} x` splits `x` into up to `chunks` O(1) zero-copy pieces along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chunk.axis"></a>`axis` | `int` |  |
| <a name="fld-chunk.chunks"></a>`chunks` | `int` |  |

### <a name="val-tile"></a>`tile`

```sml
val tile : 'a t * int list -> 'a t
```

`tile (x, reps)` constructs a tensor by repeating `x` `reps` times along each axis.

### <a name="val-repeat"></a>`repeat`

```sml
val repeat : {axis : int option, repeats : int} -> 'a t -> 'a t
```

`repeat {axis, repeats} x` repeats each element or slice of `x` `repeats` times.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-repeat.axis"></a>`axis` | `int option` |  |
| <a name="fld-repeat.repeats"></a>`repeats` | `int` |  |

### <a name="val-roll"></a>`roll`

```sml
val roll : {shifts : int list, axes : int list} -> 'a t -> 'a t
```

`roll {shifts, axes} x` cyclically shifts elements of `x` along `axes` by `shifts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-roll.shifts"></a>`shifts` | `int list` |  |
| <a name="fld-roll.axes"></a>`axes` | `int list` |  |

### <a name="val-padconstant"></a>`padConstant`

```sml
val padConstant : {widths : (int * int) list, value : 'a} -> 'a t -> 'a t
```

`padConstant {widths, value} x` pads `x` with constant `value` according to `widths`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padconstant.widths"></a>`widths` | `(int * int) list` |  |
| <a name="fld-padconstant.value"></a>`value` | `'a` |  |

### <a name="val-padreflect"></a>`padReflect`

```sml
val padReflect : {widths : (int * int) list} -> 'a t -> 'a t
```

`padReflect {widths} x` pads `x` by reflecting across boundaries without repeating edge values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padreflect.widths"></a>`widths` | `(int * int) list` |  |

### <a name="val-padsymmetric"></a>`padSymmetric`

```sml
val padSymmetric : {widths : (int * int) list} -> 'a t -> 'a t
```

`padSymmetric {widths} x` pads `x` by mirroring across boundaries repeating edge values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padsymmetric.widths"></a>`widths` | `(int * int) list` |  |

### <a name="val-padedge"></a>`padEdge`

```sml
val padEdge : {widths : (int * int) list} -> 'a t -> 'a t
```

`padEdge {widths} x` pads `x` by replicating boundary values along each axis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padedge.widths"></a>`widths` | `(int * int) list` |  |

### <a name="val-padwrap"></a>`padWrap`

```sml
val padWrap : {widths : (int * int) list} -> 'a t -> 'a t
```

`padWrap {widths} x` pads `x` periodically by wrapping around each axis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-padwrap.widths"></a>`widths` | `(int * int) list` |  |

### <a name="val-triu"></a>`triu`

```sml
val triu : 'a t * int -> 'a t
```

`triu (x, k)` zeros elements below the `k`\-th diagonal of the last two axes.

### <a name="val-tril"></a>`tril`

```sml
val tril : 'a t * int -> 'a t
```

`tril (x, k)` zeros elements above the `k`\-th diagonal of the last two axes.

### <a name="val-take"></a>`take`

```sml
val take : {axis : int option} -> 'a t * i64 -> 'a t
```

`take {axis} (x, indices)` gathers elements at `indices` along `axis` (or flattened if `NONE`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-take.axis"></a>`axis` | `int option` |  |

### <a name="val-takealongaxis"></a>`takeAlongAxis`

```sml
val takeAlongAxis : {axis : int} -> 'a t * i64 -> 'a t
```

`takeAlongAxis {axis} (x, indices)` gathers values matching `indices` along `axis` with broadcasting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-takealongaxis.axis"></a>`axis` | `int` |  |

### <a name="val-gather"></a>`gather`

```sml
val gather : {axis : int} -> 'a t * i64 -> 'a t
```

`gather {axis} (x, indices)` collects elements along `axis` at positions given by `indices`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gather.axis"></a>`axis` | `int` |  |

### <a name="val-scatter"></a>`scatter`

```sml
val scatter : {axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t
```

`scatter {axis} {dst, index, src}` returns a copy of `dst` with `src` written at `index` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scatter.axis"></a>`axis` | `int` |  |

### <a name="val-scatteradd"></a>`scatterAdd`

```sml
val scatterAdd : {axis : int} -> {dst : 'a t, index : i64, src : 'a t} -> 'a t
```

`scatterAdd {axis} {dst, index, src}` returns a copy of `dst` with `src` added at `index` along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scatteradd.axis"></a>`axis` | `int` |  |

### <a name="val-indexselect"></a>`indexSelect`

```sml
val indexSelect : {axis : int} -> 'a t * int vector -> 'a t
```

`indexSelect {axis} (x, indices)` selects slices along `axis` at integer vector `indices`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-indexselect.axis"></a>`axis` | `int` |  |

### <a name="val-booleanmask"></a>`booleanMask`

```sml
val booleanMask : 'a t * mask -> 'a t
```

`booleanMask (x, m)` packs elements or slices of `x` where boolean mask `m` is `true`.

### <a name="val-where-prime"></a>`where'`

```sml
val where' : mask * 'a t * 'a t -> 'a t
```

`where' (cond, x, y)` broadcasts and selects `x` where `cond` is `true`, else `y`.

### <a name="val-nonzero"></a>`nonzero`

```sml
val nonzero : 'a t -> i64 list
```

`nonzero x` returns per-axis 1-D [`i64`](#type-i64) coordinate tensors of non-zero elements in `x`.

### <a name="val-argwhere"></a>`argwhere`

```sml
val argwhere : 'a t -> i64
```

`argwhere x` returns an `[nnz, rank]` [`i64`](#type-i64) matrix of non-zero element coordinates.

### <a name="val-im2col1d"></a>`im2col1d`

```sml
val im2col1d : {kernel : int, stride : int, padding : int, dilation : int} -> 'a t -> 'a t
```

`im2col1d params x` unfolds 2-D `[C, L]` or 3-D `[N, C, L]` input into `[C*kernel, L_out]` or `[N, C*kernel, L_out]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-im2col1d.kernel"></a>`kernel` | `int` |  |
| <a name="fld-im2col1d.stride"></a>`stride` | `int` |  |
| <a name="fld-im2col1d.padding"></a>`padding` | `int` |  |
| <a name="fld-im2col1d.dilation"></a>`dilation` | `int` |  |

### <a name="val-col2im1d"></a>`col2im1d`

```sml
val col2im1d : {outputLen : int, kernel : int, stride : int, padding : int, dilation : int} -> 'a t -> 'a t
```

`col2im1d params col` folds 1-D patch columns back into `[C, outputLen]` or `[N, C, outputLen]` (exact [`im2col1d`](#val-im2col1d) adjoint).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-col2im1d.outputlen"></a>`outputLen` | `int` |  |
| <a name="fld-col2im1d.kernel"></a>`kernel` | `int` |  |
| <a name="fld-col2im1d.stride"></a>`stride` | `int` |  |
| <a name="fld-col2im1d.padding"></a>`padding` | `int` |  |
| <a name="fld-col2im1d.dilation"></a>`dilation` | `int` |  |

### <a name="val-im2col"></a>`im2col`

```sml
val im2col : {kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a t -> 'a t
```

`im2col {kernel, stride, padding, dilation} x` unfolds 3-D/4-D image patches into columns for GEMM.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-im2col.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-im2col.stride"></a>`stride` | `int * int` |  |
| <a name="fld-im2col.padding"></a>`padding` | `int * int` |  |
| <a name="fld-im2col.dilation"></a>`dilation` | `int * int` |  |

### <a name="val-col2im"></a>`col2im`

```sml
val col2im : {outputSize : int * int, kernel : int * int, stride : int * int, padding : int * int, dilation : int * int} -> 'a t -> 'a t
```

`col2im {outputSize, kernel, stride, padding, dilation} col` folds columns back (exact [`im2col`](#val-im2col) adjoint).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-col2im.outputsize"></a>`outputSize` | `int * int` |  |
| <a name="fld-col2im.kernel"></a>`kernel` | `int * int` |  |
| <a name="fld-col2im.stride"></a>`stride` | `int * int` |  |
| <a name="fld-col2im.padding"></a>`padding` | `int * int` |  |
| <a name="fld-col2im.dilation"></a>`dilation` | `int * int` |  |

### <a name="val-im2col3d"></a>`im2col3d`

```sml
val im2col3d : {kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a t -> 'a t
```

`im2col3d params x` unfolds 4-D `[C, D, H, W]` or 5-D `[N, C, D, H, W]` input into `[C*kD*kH*kW, L_out]` or `[N, C*kD*kH*kW, L_out]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-im2col3d.kernel"></a>`kernel` | `int * int * int` |  |
| <a name="fld-im2col3d.stride"></a>`stride` | `int * int * int` |  |
| <a name="fld-im2col3d.padding"></a>`padding` | `int * int * int` |  |
| <a name="fld-im2col3d.dilation"></a>`dilation` | `int * int * int` |  |

### <a name="val-col2im3d"></a>`col2im3d`

```sml
val col2im3d : {outputSize : int * int * int, kernel : int * int * int, stride : int * int * int, padding : int * int * int, dilation : int * int * int} -> 'a t -> 'a t
```

`col2im3d params col` folds 3-D patch columns back into `[C, oD, oH, oW]` or `[N, C, oD, oH, oW]` (exact [`im2col3d`](#val-im2col3d) adjoint).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-col2im3d.outputsize"></a>`outputSize` | `int * int * int` |  |
| <a name="fld-col2im3d.kernel"></a>`kernel` | `int * int * int` |  |
| <a name="fld-col2im3d.stride"></a>`stride` | `int * int * int` |  |
| <a name="fld-col2im3d.padding"></a>`padding` | `int * int * int` |  |
| <a name="fld-col2im3d.dilation"></a>`dilation` | `int * int * int` |  |

## Casting &amp; Higher-Order Maps

### <a name="val-cast"></a>`cast`

```sml
val cast : 'b TensorDtype.dtype -> 'a t -> 'b t
```

`cast dt x` converts elements of `x` to target dtype `dt`.

### <a name="val-map"></a>`map`

```sml
val map : 'b TensorDtype.dtype -> ('a -> 'b) -> 'a t -> 'b t
```

`map dt f x` applies scalar function `f` elementwise producing a tensor of dtype `dt`.

### <a name="val-map2"></a>`map2`

```sml
val map2 : 'c TensorDtype.dtype -> ('a * 'b -> 'c) -> 'a t * 'b t -> 'c t
```

`map2 dt f (a, b)` broadcasts `a` and `b` and applies `f` elementwise producing dtype `dt`.

## Elementwise Arithmetic, Comparisons &amp; Bitwise/Logical Ufuncs

### <a name="val-add"></a>`add`

```sml
val add : 'a t * 'a t -> 'a t
```

`add (a, b)` computes elementwise `a + b` with NumPy broadcasting.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'a t * 'a t -> 'a t
```

`sub (a, b)` computes elementwise `a - b` with NumPy broadcasting.

### <a name="val-mul"></a>`mul`

```sml
val mul : 'a t * 'a t -> 'a t
```

`mul (a, b)` computes elementwise `a * b` with NumPy broadcasting.

### <a name="val-div"></a>`div`

```sml
val div : 'a t * 'a t -> 'a t
```

`a div b` computes elementwise `a / b` with NumPy broadcasting.

### <a name="val-floordiv"></a>`floorDiv`

```sml
val floorDiv : 'a t * 'a t -> 'a t
```

`floorDiv (a, b)` computes elementwise floor division `floor(a / b)` with broadcasting.

### <a name="val-rem"></a>`rem`

```sml
val rem : 'a t * 'a t -> 'a t
```

`rem (a, b)` computes elementwise remainder `a - floor(a / b) * b` with broadcasting.

### <a name="val-pow"></a>`pow`

```sml
val pow : 'a t * 'a t -> 'a t
```

`pow (a, b)` computes elementwise `a^b` with broadcasting.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'a t -> 'a t
```

`neg x` computes elementwise additive negation `-x`.

### <a name="val-abs"></a>`abs`

```sml
val abs : 'a t -> 'a t
```

`abs x` computes elementwise absolute value `|x|`.

### <a name="val-sign"></a>`sign`

```sml
val sign : 'a t -> 'a t
```

`sign x` computes elementwise sign (`-1`, `0`, `1`, propagating `NaN`).

### <a name="val-clip"></a>`clip`

```sml
val clip : {min : 'a option, max : 'a option} -> 'a t -> 'a t
```

`clip {min, max} x` clamps elements of `x` to `[min, max]` while propagating `NaN`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clip.min"></a>`min` | `'a option` |  |
| <a name="fld-clip.max"></a>`max` | `'a option` |  |

### <a name="val-fma"></a>`fma`

```sml
val fma : 'a t * 'a t * 'a t -> 'a t
```

`fma (a, b, c)` broadcasts `(a, b, c)` and computes elementwise `a * b + c`.

### <a name="val-maximum"></a>`maximum`

```sml
val maximum : 'a t * 'a t -> 'a t
```

`maximum (a, b)` computes elementwise maximum with broadcasting, propagating `NaN`.

### <a name="val-minimum"></a>`minimum`

```sml
val minimum : 'a t * 'a t -> 'a t
```

`minimum (a, b)` computes elementwise minimum with broadcasting, propagating `NaN`.

### <a name="val-eq"></a>`eq`

```sml
val eq : 'a t * 'a t -> mask
```

`eq (a, b)` computes elementwise equality mask with broadcasting.

### <a name="val-ne"></a>`ne`

```sml
val ne : 'a t * 'a t -> mask
```

`ne (a, b)` computes elementwise inequality mask with broadcasting.

### <a name="val-lt"></a>`lt`

```sml
val lt : 'a t * 'a t -> mask
```

`lt (a, b)` computes elementwise `<` comparison mask with broadcasting.

### <a name="val-le"></a>`le`

```sml
val le : 'a t * 'a t -> mask
```

`le (a, b)` computes elementwise `<=` comparison mask with broadcasting.

### <a name="val-gt"></a>`gt`

```sml
val gt : 'a t * 'a t -> mask
```

`gt (a, b)` computes elementwise `>` comparison mask with broadcasting.

### <a name="val-ge"></a>`ge`

```sml
val ge : 'a t * 'a t -> mask
```

`ge (a, b)` computes elementwise `>=` comparison mask with broadcasting.

### <a name="val-isclose"></a>`isClose`

```sml
val isClose : {rtol : real, atol : real, equalNan : bool} -> 'a t * 'a t -> mask
```

`isClose {rtol, atol, equalNan} (a, b)` tests `|a - b| <= atol + rtol * |b|` elementwise.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isclose.rtol"></a>`rtol` | `real` |  |
| <a name="fld-isclose.atol"></a>`atol` | `real` |  |
| <a name="fld-isclose.equalnan"></a>`equalNan` | `bool` |  |

### <a name="val-allclose"></a>`allClose`

```sml
val allClose : {rtol : real, atol : real, equalNan : bool} -> 'a t * 'a t -> bool
```

`allClose {rtol, atol, equalNan} (a, b)` returns `true` iff all elements satisfy [`isClose`](#val-isclose).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-allclose.rtol"></a>`rtol` | `real` |  |
| <a name="fld-allclose.atol"></a>`atol` | `real` |  |
| <a name="fld-allclose.equalnan"></a>`equalNan` | `bool` |  |

### <a name="val-isnan"></a>`isNan`

```sml
val isNan : 'a t -> mask
```

`isNan x` returns a boolean mask identifying IEEE `NaN` elements.

### <a name="val-isinf"></a>`isInf`

```sml
val isInf : 'a t -> mask
```

`isInf x` returns a boolean mask identifying `+/-Inf` elements.

### <a name="val-isfinite"></a>`isFinite`

```sml
val isFinite : 'a t -> mask
```

`isFinite x` returns a boolean mask identifying finite elements.

### <a name="val-logicaland"></a>`logicalAnd`

```sml
val logicalAnd : mask * mask -> mask
```

`logicalAnd (a, b)` computes elementwise logical conjunction with broadcasting.

### <a name="val-logicalor"></a>`logicalOr`

```sml
val logicalOr : mask * mask -> mask
```

`logicalOr (a, b)` computes elementwise logical disjunction with broadcasting.

### <a name="val-logicalxor"></a>`logicalXor`

```sml
val logicalXor : mask * mask -> mask
```

`logicalXor (a, b)` computes elementwise logical exclusive-or with broadcasting.

### <a name="val-logicalnot"></a>`logicalNot`

```sml
val logicalNot : mask -> mask
```

`logicalNot x` computes elementwise logical negation.

### <a name="val-bitand"></a>`bitAnd`

```sml
val bitAnd : 'a t * 'a t -> 'a t
```

`bitAnd (a, b)` computes elementwise bitwise AND on integer/word/bool tensors.

### <a name="val-bitor"></a>`bitOr`

```sml
val bitOr : 'a t * 'a t -> 'a t
```

`bitOr (a, b)` computes elementwise bitwise OR on integer/word/bool tensors.

### <a name="val-bitxor"></a>`bitXor`

```sml
val bitXor : 'a t * 'a t -> 'a t
```

`bitXor (a, b)` computes elementwise bitwise XOR on integer/word/bool tensors.

### <a name="val-bitnot"></a>`bitNot`

```sml
val bitNot : 'a t -> 'a t
```

`bitNot x` computes elementwise bitwise complement on integer/word/bool tensors.

### <a name="val-shiftl"></a>`shiftL`

```sml
val shiftL : 'a t * 'a t -> 'a t
```

`shiftL (a, b)` computes elementwise bitwise left shift `a << b` with broadcasting.

### <a name="val-shiftr"></a>`shiftR`

```sml
val shiftR : 'a t * 'a t -> 'a t
```

`shiftR (a, b)` computes elementwise arithmetic/logical right shift `a >> b` with broadcasting.

## Elementary Float/Complex Math &amp; Shared ML Helpers

### <a name="val-exp"></a>`exp`

```sml
val exp : 'a t -> 'a t
```

`exp x` computes elementwise `e^x` for float and complex tensors.

### <a name="val-exp2"></a>`exp2`

```sml
val exp2 : 'a t -> 'a t
```

`exp2 x` computes elementwise `2^x` for float and complex tensors.

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : 'a t -> 'a t
```

`expm1 x` computes elementwise `e^x - 1` accurately near zero.

### <a name="val-ln"></a>`ln`

```sml
val ln : 'a t -> 'a t
```

`ln x` computes elementwise natural logarithm `ln x` for float and complex tensors.

### <a name="val-log2"></a>`log2`

```sml
val log2 : 'a t -> 'a t
```

`log2 x` computes elementwise base-2 logarithm for float and complex tensors.

### <a name="val-log10"></a>`log10`

```sml
val log10 : 'a t -> 'a t
```

`log10 x` computes elementwise base-10 logarithm for float and complex tensors.

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : 'a t -> 'a t
```

`log1p x` computes elementwise `ln(1 + x)` accurately near zero.

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : 'a t -> 'a t
```

`sqrt x` computes elementwise principal square root for float and complex tensors.

### <a name="val-cbrt"></a>`cbrt`

```sml
val cbrt : 'a t -> 'a t
```

`cbrt x` computes elementwise real cube root for float tensors.

### <a name="val-sin"></a>`sin`

```sml
val sin : 'a t -> 'a t
```

`sin x` computes elementwise sine for float and complex tensors.

### <a name="val-cos"></a>`cos`

```sml
val cos : 'a t -> 'a t
```

`cos x` computes elementwise cosine for float and complex tensors.

### <a name="val-tan"></a>`tan`

```sml
val tan : 'a t -> 'a t
```

`tan x` computes elementwise tangent for float and complex tensors.

### <a name="val-asin"></a>`asin`

```sml
val asin : 'a t -> 'a t
```

`asin x` computes elementwise principal arc sine for float and complex tensors.

### <a name="val-acos"></a>`acos`

```sml
val acos : 'a t -> 'a t
```

`acos x` computes elementwise principal arc cosine for float and complex tensors.

### <a name="val-atan"></a>`atan`

```sml
val atan : 'a t -> 'a t
```

`atan x` computes elementwise principal arc tangent for float and complex tensors.

### <a name="val-atan2"></a>`atan2`

```sml
val atan2 : f64 * f64 -> f64
```

`atan2 (y, x)` computes elementwise four-quadrant arc tangent `atan2(y, x)` with broadcasting.

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : 'a t -> 'a t
```

`sinh x` computes elementwise hyperbolic sine for float and complex tensors.

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : 'a t -> 'a t
```

`cosh x` computes elementwise hyperbolic cosine for float and complex tensors.

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : 'a t -> 'a t
```

`tanh x` computes elementwise hyperbolic tangent for float and complex tensors.

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : 'a t -> 'a t
```

`asinh x` computes elementwise inverse hyperbolic sine for float and complex tensors.

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : 'a t -> 'a t
```

`acosh x` computes elementwise inverse hyperbolic cosine for float and complex tensors.

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : 'a t -> 'a t
```

`atanh x` computes elementwise inverse hyperbolic tangent for float and complex tensors.

### <a name="val-floor"></a>`floor`

```sml
val floor : 'a t -> 'a t
```

`floor x` computes elementwise floor `floor(x)` on float tensors.

### <a name="val-ceil"></a>`ceil`

```sml
val ceil : 'a t -> 'a t
```

`ceil x` computes elementwise ceiling `ceil(x)` on float tensors.

### <a name="val-round"></a>`round`

```sml
val round : 'a t -> 'a t
```

`round x` computes elementwise round-to-nearest-even on float tensors.

### <a name="val-trunc"></a>`trunc`

```sml
val trunc : 'a t -> 'a t
```

`trunc x` computes elementwise truncation toward zero on float tensors.

### <a name="val-conj"></a>`conj`

```sml
val conj : 'a t -> 'a t
```

`conj x` returns the complex conjugate (or copy for real/integer tensors).

### <a name="val-realpartc128"></a>`realPartC128`

```sml
val realPartC128 : c128 -> f64
```

`realPartC128 z` extracts the real part of [`c128`](#type-c128) as [`f64`](#type-f64).

### <a name="val-imagpartc128"></a>`imagPartC128`

```sml
val imagPartC128 : c128 -> f64
```

`imagPartC128 z` extracts the imaginary part of [`c128`](#type-c128) as [`f64`](#type-f64).

### <a name="val-realpartc64"></a>`realPartC64`

```sml
val realPartC64 : c64 -> f32
```

`realPartC64 z` extracts the real part of [`c64`](#type-c64) as [`f32`](#type-f32).

### <a name="val-imagpartc64"></a>`imagPartC64`

```sml
val imagPartC64 : c64 -> f32
```

`imagPartC64 z` extracts the imaginary part of [`c64`](#type-c64) as [`f32`](#type-f32).

### <a name="val-makecomplex128"></a>`makeComplex128`

```sml
val makeComplex128 : f64 * f64 -> c128
```

`makeComplex128 (re, im)` combines broadcast [`f64`](#type-f64) real and imaginary tensors into [`c128`](#type-c128).

### <a name="val-makecomplex64"></a>`makeComplex64`

```sml
val makeComplex64 : f32 * f32 -> c64
```

`makeComplex64 (re, im)` combines broadcast [`f32`](#type-f32) real and imaginary tensors into [`c64`](#type-c64).

### <a name="val-anglec128"></a>`angleC128`

```sml
val angleC128 : c128 -> f64
```

`angleC128 z` computes the principal phase angle `atan2(im, re)` of [`c128`](#type-c128) as [`f64`](#type-f64).

### <a name="val-anglec64"></a>`angleC64`

```sml
val angleC64 : c64 -> f32
```

`angleC64 z` computes the principal phase angle `atan2(im, re)` of [`c64`](#type-c64) as [`f32`](#type-f32).

### <a name="val-absc128"></a>`absC128`

```sml
val absC128 : c128 -> f64
```

`absC128 z` computes overflow-safe complex modulus `|z|` of [`c128`](#type-c128) as [`f64`](#type-f64).

### <a name="val-absc64"></a>`absC64`

```sml
val absC64 : c64 -> f32
```

`absC64 z` computes overflow-safe complex modulus `|z|` of [`c64`](#type-c64) as [`f32`](#type-f32).

### <a name="val-logsumexp"></a>`logsumexp`

```sml
val logsumexp : {axes : int list option, keepdims : bool} -> 'a t -> 'a t
```

`logsumexp {axes, keepdims} x` computes overflow-safe `ln(sum(exp(x)))` along `axes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logsumexp.axes"></a>`axes` | `int list option` |  |
| <a name="fld-logsumexp.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-softmax"></a>`softmax`

```sml
val softmax : {axis : int} -> 'a t -> 'a t
```

`softmax {axis} x` computes `exp(x) / sum(exp(x))` shifted by max along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-softmax.axis"></a>`axis` | `int` |  |

### <a name="val-logsoftmax"></a>`logSoftmax`

```sml
val logSoftmax : {axis : int} -> 'a t -> 'a t
```

`logSoftmax {axis} x` computes `x - logsumexp(x)` along `axis` without cancellation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logsoftmax.axis"></a>`axis` | `int` |  |

## Pairwise/Kahan Compensated Reductions, Scans &amp; NaN-Aware Reductions

### <a name="val-sum"></a>`sum`

```sml
val sum : reduce_opts -> 'a t -> 'a t
```

`sum opts x` sums elements along `opts` using block-128 pairwise summation for floats.

### <a name="val-prod"></a>`prod`

```sml
val prod : reduce_opts -> 'a t -> 'a t
```

`prod opts x` multiplies elements along `opts`.

### <a name="val-mean"></a>`mean`

```sml
val mean : reduce_opts -> 'a t -> 'a t
```

`mean opts x` computes arithmetic mean along `opts` via pairwise summation.

### <a name="val-variance"></a>`variance`

```sml
val variance : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
```

`variance {axes, keepdims, ddof} x` computes two-pass pairwise variance with `ddof`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-variance.axes"></a>`axes` | `int list option` |  |
| <a name="fld-variance.keepdims"></a>`keepdims` | `bool` |  |
| <a name="fld-variance.ddof"></a>`ddof` | `int` |  |

### <a name="val-std"></a>`std`

```sml
val std : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
```

`std {axes, keepdims, ddof} x` computes two-pass pairwise standard deviation with `ddof`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-std.axes"></a>`axes` | `int list option` |  |
| <a name="fld-std.keepdims"></a>`keepdims` | `bool` |  |
| <a name="fld-std.ddof"></a>`ddof` | `int` |  |

### <a name="val-min"></a>`min`

```sml
val min : reduce_opts -> 'a t -> 'a t
```

`min opts x` finds the minimum element along `opts`, propagating `NaN`.

### <a name="val-max"></a>`max`

```sml
val max : reduce_opts -> 'a t -> 'a t
```

`max opts x` finds the maximum element along `opts`, propagating `NaN`.

### <a name="val-argmin"></a>`argmin`

```sml
val argmin : {axis : int option, keepdims : bool} -> 'a t -> i64
```

`argmin {axis, keepdims} x` returns [`i64`](#type-i64) indices of minimum elements along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-argmin.axis"></a>`axis` | `int option` |  |
| <a name="fld-argmin.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-argmax"></a>`argmax`

```sml
val argmax : {axis : int option, keepdims : bool} -> 'a t -> i64
```

`argmax {axis, keepdims} x` returns [`i64`](#type-i64) indices of maximum elements along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-argmax.axis"></a>`axis` | `int option` |  |
| <a name="fld-argmax.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-all"></a>`all`

```sml
val all : reduce_opts -> mask -> mask
```

`all opts m` reduces boolean mask `m` by logical conjunction along `opts`.

### <a name="val-any"></a>`any`

```sml
val any : reduce_opts -> mask -> mask
```

`any opts m` reduces boolean mask `m` by logical disjunction along `opts`.

### <a name="val-nansum"></a>`nanSum`

```sml
val nanSum : reduce_opts -> 'a t -> 'a t
```

`nanSum opts x` sums elements along `opts` treating `NaN` as zero.

### <a name="val-nanmean"></a>`nanMean`

```sml
val nanMean : reduce_opts -> 'a t -> 'a t
```

`nanMean opts x` computes the mean along `opts` ignoring `NaN` elements.

### <a name="val-nanmin"></a>`nanMin`

```sml
val nanMin : reduce_opts -> 'a t -> 'a t
```

`nanMin opts x` finds the minimum along `opts` ignoring `NaN` elements.

### <a name="val-nanmax"></a>`nanMax`

```sml
val nanMax : reduce_opts -> 'a t -> 'a t
```

`nanMax opts x` finds the maximum along `opts` ignoring `NaN` elements.

### <a name="val-nanvar"></a>`nanVar`

```sml
val nanVar : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
```

`nanVar {axes, keepdims, ddof} x` computes variance along `opts` ignoring `NaN` elements.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nanvar.axes"></a>`axes` | `int list option` |  |
| <a name="fld-nanvar.keepdims"></a>`keepdims` | `bool` |  |
| <a name="fld-nanvar.ddof"></a>`ddof` | `int` |  |

### <a name="val-nanstd"></a>`nanStd`

```sml
val nanStd : {axes : int list option, keepdims : bool, ddof : int} -> 'a t -> 'a t
```

`nanStd {axes, keepdims, ddof} x` computes standard deviation along `opts` ignoring `NaN`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nanstd.axes"></a>`axes` | `int list option` |  |
| <a name="fld-nanstd.keepdims"></a>`keepdims` | `bool` |  |
| <a name="fld-nanstd.ddof"></a>`ddof` | `int` |  |

### <a name="val-cumsum"></a>`cumsum`

```sml
val cumsum : {axis : int} -> 'a t -> 'a t
```

`cumsum {axis} x` computes Neumaier-compensated cumulative sums along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cumsum.axis"></a>`axis` | `int` |  |

### <a name="val-cumprod"></a>`cumprod`

```sml
val cumprod : {axis : int} -> 'a t -> 'a t
```

`cumprod {axis} x` computes cumulative products along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cumprod.axis"></a>`axis` | `int` |  |

### <a name="val-diff"></a>`diff`

```sml
val diff : {axis : int, n : int} -> 'a t -> 'a t
```

`diff {axis, n} x` computes the `n`\-th discrete forward difference along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diff.axis"></a>`axis` | `int` |  |
| <a name="fld-diff.n"></a>`n` | `int` |  |

### <a name="val-norm"></a>`norm`

```sml
val norm : {kind : norm_kind, axes : int list option, keepdims : bool} -> 'a t -> f64
```

`norm {kind, axes, keepdims} x` computes overflow-safe [`f64`](#type-f64) vector/Frobenius norms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-norm.kind"></a>`kind` | `norm_kind` |  |
| <a name="fld-norm.axes"></a>`axes` | `int list option` |  |
| <a name="fld-norm.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-quantile"></a>`quantile`

```sml
val quantile : {q : real, axis : int option, keepdims : bool} -> 'a t -> f64
```

`quantile {q, axis, keepdims} x` computes the linear-interpolated `q`\-quantile in `[0, 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-quantile.q"></a>`q` | `real` |  |
| <a name="fld-quantile.axis"></a>`axis` | `int option` |  |
| <a name="fld-quantile.keepdims"></a>`keepdims` | `bool` |  |

### <a name="val-trace"></a>`trace`

```sml
val trace : {offset : int, axis1 : int, axis2 : int} -> 'a t -> 'a t
```

`trace {offset, axis1, axis2} x` sums elements along the `offset` diagonal of `(axis1, axis2)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trace.offset"></a>`offset` | `int` |  |
| <a name="fld-trace.axis1"></a>`axis1` | `int` |  |
| <a name="fld-trace.axis2"></a>`axis2` | `int` |  |

## Sorting, Selection &amp; Set Operations

### <a name="val-sort"></a>`sort`

```sml
val sort : {axis : int, descending : bool} -> 'a t -> 'a t
```

`sort {axis, descending} x` sorts slices along `axis` (`NaN` placed at the end).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sort.axis"></a>`axis` | `int` |  |
| <a name="fld-sort.descending"></a>`descending` | `bool` |  |

### <a name="val-argsort"></a>`argsort`

```sml
val argsort : {axis : int, descending : bool} -> 'a t -> i64
```

`argsort {axis, descending} x` returns [`i64`](#type-i64) sorting indices along `axis`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-argsort.axis"></a>`axis` | `int` |  |
| <a name="fld-argsort.descending"></a>`descending` | `bool` |  |

### <a name="val-topk"></a>`topk`

```sml
val topk : {axis : int, k : int, largest : bool, sorted : bool} -> 'a t -> {values : 'a t, indices : i64}
```

`topk {axis, k, largest, sorted} x` returns the `k` largest/smallest values and [`i64`](#type-i64) indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topk.axis"></a>`axis` | `int` |  |
| <a name="fld-topk.k"></a>`k` | `int` |  |
| <a name="fld-topk.largest"></a>`largest` | `bool` |  |
| <a name="fld-topk.sorted"></a>`sorted` | `bool` |  |

### <a name="val-partition"></a>`partition`

```sml
val partition : {axis : int, kth : int} -> 'a t -> 'a t
```

`partition {axis, kth} x` partitions slices along `axis` around element `kth`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partition.axis"></a>`axis` | `int` |  |
| <a name="fld-partition.kth"></a>`kth` | `int` |  |

### <a name="val-searchsorted"></a>`searchsorted`

```sml
val searchsorted : {side : search_side} -> 'a t * 'a t -> i64
```

`searchsorted {side} (sorted, values)` finds insertion indices for `values` in 1-D `sorted`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-searchsorted.side"></a>`side` | `search_side` |  |

### <a name="val-unique"></a>`unique`

```sml
val unique : 'a t -> {values : 'a t, inverse : i64, counts : i64}
```

`unique x` returns sorted unique 1-D `values`, flat `inverse` indices, and `counts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unique.values"></a>`values` | `'a t` |  |
| <a name="fld-unique.inverse"></a>`inverse` | `i64` |  |
| <a name="fld-unique.counts"></a>`counts` | `i64` |  |

### <a name="val-bincount"></a>`bincount`

```sml
val bincount : {minlength : int} -> i64 -> i64
```

`bincount {minlength} ids` counts occurrences of non-negative 1-D [`i64`](#type-i64) integer IDs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bincount.minlength"></a>`minlength` | `int` |  |

## Pairwise Distances

### <a name="val-cdist"></a>`cdist`

```sml
val cdist : dist_metric -> f64 * f64 -> f64
```

`cdist metric (x, y)` computes the `[m, n]` pairwise distance matrix between rows of `x` (`[m, d]`) and `y` (`[n, d]`).

Uses the BLAS `dgemm` Gram trick with a direct-difference relative cancellation guard for Euclidean/SquaredEuclidean and L2 row normalization plus `dgemm` for Cosine.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) ([`TensorError.ShapeMismatch`](../sig/TENSOR_ERROR.md#con-shapemismatch), [`TensorError.InvalidShape`](../sig/TENSOR_ERROR.md#con-invalidshape), or [`TensorError.NonFiniteInput`](../sig/TENSOR_ERROR.md#con-nonfiniteinput)).

### <a name="val-pdist"></a>`pdist`

```sml
val pdist : dist_metric -> f64 -> f64
```

`pdist metric x` computes the symmetric `[n, n]` pairwise distance matrix among rows of `x` (`[n, d]`) with exact `0.0` diagonal.

**Raises** [`TensorError.TensorError`](../sig/TENSOR_ERROR.md#exn-tensorerror) ([`TensorError.ShapeMismatch`](../sig/TENSOR_ERROR.md#con-shapemismatch), [`TensorError.InvalidShape`](../sig/TENSOR_ERROR.md#con-invalidshape), or [`TensorError.NonFiniteInput`](../sig/TENSOR_ERROR.md#con-nonfiniteinput)).

---

<sub>Generated by runedoc from lib/tensor/tensor\_sig.sml; do not edit.</sub>
