# signature NN_LAYER

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_LAYER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_layer\_sig.sml](../../../../lib/nn/nn_layer_sig.sml) |

## Synopsis

```sml
signature NN_LAYER
structure NnLayer :> NN_LAYER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnLayer`](../str/NnLayer.md) | Core composable neural-network module abstraction (`('a, 's) module`), dense/embedding/dropout/flatten layers, structural combinators, activation checkpointing, and parameter summaries. | [lib/nn/nn\_layer.sml](../../../../lib/nn/nn_layer.sml) |

Core composable neural-network module abstraction (`('a, 's) module`),
dense/embedding/dropout/flatten layers, structural combinators, activation
checkpointing, and parameter summaries.

**Equivalents** Equinox `Module`, Flax `nnx.Module`, PyTorch `nn.Module` /
`Sequential` / `Linear` / `Embedding` / `Dropout`.

## Contents

[Core Parameterized &amp; Stateless Layers](#core-parameterized--stateless-layers) &middot;
[Combinators, Checkpointing &amp; Inspection](#combinators-checkpointing--inspection)

## Interface

<pre>
signature NN_LAYER =
sig
  type ('a, 's) <a href="#type-module">module</a> = {
    <a href="#fld-module.init">init</a> : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * 's * Random.gen,
    <a href="#fld-module.apply">apply</a> : 'a ParamTree.var_tree * 's * NnContext.t * 'a Autograd.var
            -&gt; 'a Autograd.var * 's * NnContext.t
  }
  val <a href="#val-linear">linear</a> : {<a href="#fld-linear.infeatures">inFeatures</a> : int, <a href="#fld-linear.outfeatures">outFeatures</a> : int, <a href="#fld-linear.bias">bias</a> : bool} -&gt; ('a, unit) module
  val <a href="#val-bilinearapply">bilinearApply</a> :
    'a ParamTree.var_tree * 'a Autograd.var * 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-bilinear">bilinear</a> :
    {<a href="#fld-bilinear.in1features">in1Features</a> : int, <a href="#fld-bilinear.in2features">in2Features</a> : int, <a href="#fld-bilinear.outfeatures">outFeatures</a> : int, <a href="#fld-bilinear.bias">bias</a> : bool}
    -&gt; {init : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree * NnContext.t * ('a Autograd.var * 'a Autograd.var)
                -&gt; 'a Autograd.var * NnContext.t}
  val <a href="#val-embeddinglookup">embeddingLookup</a> :
    {<a href="#fld-embeddinglookup.paddingidx">paddingIdx</a> : int option} -&gt; 'a Autograd.var * Tensor.i64 -&gt; 'a Autograd.var
  val <a href="#val-embedding">embedding</a> :
    {<a href="#fld-embedding.numembeddings">numEmbeddings</a> : int, <a href="#fld-embedding.embeddingdim">embeddingDim</a> : int, <a href="#fld-embedding.paddingidx">paddingIdx</a> : int option}
    -&gt; {init : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        lookup : 'a ParamTree.var_tree * Tensor.i64 -&gt; 'a Autograd.var}
  val <a href="#val-dropoutfn">dropoutFn</a> : real -&gt; NnContext.t * 'a Autograd.var -&gt; 'a Autograd.var * NnContext.t
  val <a href="#val-dropout">dropout</a> : real -&gt; ('a, unit) module
  val <a href="#val-dropout2dfn">dropout2dFn</a> : real -&gt; NnContext.t * 'a Autograd.var -&gt; 'a Autograd.var * NnContext.t
  val <a href="#val-dropout2d">dropout2d</a> : real -&gt; ('a, unit) module
  val <a href="#val-flattenfn">flattenFn</a> : {<a href="#fld-flattenfn.startaxis">startAxis</a> : int, <a href="#fld-flattenfn.endaxis">endAxis</a> : int} -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-flatten">flatten</a> : {<a href="#fld-flatten.startaxis">startAxis</a> : int, <a href="#fld-flatten.endaxis">endAxis</a> : int} -&gt; ('a, unit) module
  val <a href="#val-identity">identity</a> : ('a, unit) module
  val <a href="#val-lambda">lambda</a> : ('a Autograd.var -&gt; 'a Autograd.var) -&gt; ('a, unit) module
  val <a href="#val-sequential">sequential</a> : ('a, unit) module list -&gt; ('a, unit) module
  val <a href="#val-pair">pair</a> : ('a, 's1) module * ('a, 's2) module -&gt; ('a, 's1 * 's2) module
  val <a href="#val-liftunit">liftUnit</a> : ('a, unit) module -&gt; ('a, 'a ParamTree.t) module
  val <a href="#val-sequentialstate">sequentialState</a> : ('a, 'a ParamTree.t) module list -&gt; ('a, 'a ParamTree.t list) module
  val <a href="#val-residual">residual</a> : ('a, 's) module -&gt; ('a, 's) module
  val <a href="#val-paralleladd">parallelAdd</a> : ('a, 's1) module * ('a, 's2) module -&gt; ('a, 's1 * 's2) module
  val <a href="#val-parallelconcat">parallelConcat</a> : int -&gt; ('a, 's1) module * ('a, 's2) module -&gt; ('a, 's1 * 's2) module
  val <a href="#val-checkpointed">checkpointed</a> : ('a, unit) module -&gt; ('a, unit) module
  val <a href="#val-summary">summary</a> : 'a ParamTree.t -&gt; unit Pretty.doc
end
</pre>

### <a name="type-module"></a>`module`

```sml
type ('a, 's) module = {
  init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * 's * Random.gen,
  apply : 'a ParamTree.var_tree * 's * NnContext.t * 'a Autograd.var
          -> 'a Autograd.var * 's * NnContext.t
}
```

Composable pure-functional layer threading explicit parameters and state.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-module.init"></a>`init` | `'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * 's * Random.gen` |  |
| <a name="fld-module.apply"></a>`apply` | `'a ParamTree.var_tree * 's * NnContext.t * 'a Autograd.var -> 'a Autograd.var * 's * NnContext.t` |  |

## Core Parameterized &amp; Stateless Layers

### <a name="val-linear"></a>`linear`

```sml
val linear : {inFeatures : int, outFeatures : int, bias : bool} -> ('a, unit) module
```

`linear {inFeatures, outFeatures, bias}` builds an affine layer `x W^T + b`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if feature dimensions are \<= 0.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linear.infeatures"></a>`inFeatures` | `int` |  |
| <a name="fld-linear.outfeatures"></a>`outFeatures` | `int` |  |
| <a name="fld-linear.bias"></a>`bias` | `bool` |  |

### <a name="val-bilinearapply"></a>`bilinearApply`

```sml
val bilinearApply :
  'a ParamTree.var_tree * 'a Autograd.var * 'a Autograd.var -> 'a Autograd.var
```

`bilinearApply (vt, x1, x2)` applies bilinear weights from `vt` to `(x1, x2)`.

**Raises** [`NnError`](../str/NnError.md) with `MissingParameter` or `ShapeMismatch`.

### <a name="val-bilinear"></a>`bilinear`

```sml
val bilinear :
  {in1Features : int, in2Features : int, outFeatures : int, bias : bool}
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      apply : 'a ParamTree.var_tree * NnContext.t * ('a Autograd.var * 'a Autograd.var)
              -> 'a Autograd.var * NnContext.t}
```

`bilinear {in1Features, in2Features, outFeatures, bias}` builds a bilinear layer.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if feature dimensions are \<= 0.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bilinear.in1features"></a>`in1Features` | `int` |  |
| <a name="fld-bilinear.in2features"></a>`in2Features` | `int` |  |
| <a name="fld-bilinear.outfeatures"></a>`outFeatures` | `int` |  |
| <a name="fld-bilinear.bias"></a>`bias` | `bool` |  |

### <a name="val-embeddinglookup"></a>`embeddingLookup`

```sml
val embeddingLookup :
  {paddingIdx : int option} -> 'a Autograd.var * Tensor.i64 -> 'a Autograd.var
```

`embeddingLookup {paddingIdx} (weight, indices)` gathers rows of `weight` at `indices`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument` on bad indices or shape.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-embeddinglookup.paddingidx"></a>`paddingIdx` | `int option` |  |

### <a name="val-embedding"></a>`embedding`

```sml
val embedding :
  {numEmbeddings : int, embeddingDim : int, paddingIdx : int option}
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      lookup : 'a ParamTree.var_tree * Tensor.i64 -> 'a Autograd.var}
```

`embedding {numEmbeddings, embeddingDim, paddingIdx}` builds a lookup table layer.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if dimensions or `paddingIdx` are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-embedding.numembeddings"></a>`numEmbeddings` | `int` |  |
| <a name="fld-embedding.embeddingdim"></a>`embeddingDim` | `int` |  |
| <a name="fld-embedding.paddingidx"></a>`paddingIdx` | `int option` |  |

### <a name="val-dropoutfn"></a>`dropoutFn`

```sml
val dropoutFn : real -> NnContext.t * 'a Autograd.var -> 'a Autograd.var * NnContext.t
```

`dropoutFn p (ctx, x)` applies inverted dropout with drop probability `p` in `Train` mode.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `p` is outside `[0.0, 1.0]`.

### <a name="val-dropout"></a>`dropout`

```sml
val dropout : real -> ('a, unit) module
```

`dropout p` wraps `dropoutFn p` as a stateless module.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `p` is outside `[0.0, 1.0]`.

### <a name="val-dropout2dfn"></a>`dropout2dFn`

```sml
val dropout2dFn : real -> NnContext.t * 'a Autograd.var -> 'a Autograd.var * NnContext.t
```

`dropout2dFn p (ctx, x)` drops entire 2-D feature channels with probability `p`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch`.

### <a name="val-dropout2d"></a>`dropout2d`

```sml
val dropout2d : real -> ('a, unit) module
```

`dropout2d p` wraps `dropout2dFn p` as a stateless module.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `p` is outside `[0.0, 1.0]`.

### <a name="val-flattenfn"></a>`flattenFn`

```sml
val flattenFn : {startAxis : int, endAxis : int} -> 'a Autograd.var -> 'a Autograd.var
```

`flattenFn {startAxis, endAxis} x` collapses axes `startAxis .. endAxis` into one axis.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `ShapeMismatch` if axes are out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flattenfn.startaxis"></a>`startAxis` | `int` |  |
| <a name="fld-flattenfn.endaxis"></a>`endAxis` | `int` |  |

### <a name="val-flatten"></a>`flatten`

```sml
val flatten : {startAxis : int, endAxis : int} -> ('a, unit) module
```

`flatten {startAxis, endAxis}` wraps [`flattenFn`](#val-flattenfn) as a stateless module.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flatten.startaxis"></a>`startAxis` | `int` |  |
| <a name="fld-flatten.endaxis"></a>`endAxis` | `int` |  |

### <a name="val-identity"></a>`identity`

```sml
val identity : ('a, unit) module
```

Stateless identity module returning its input unchanged.

### <a name="val-lambda"></a>`lambda`

```sml
val lambda : ('a Autograd.var -> 'a Autograd.var) -> ('a, unit) module
```

`lambda f` wraps an arbitrary [`Autograd.var`](../../autograd/sig/AUTOGRAD.md#type-var) transformation as a stateless module.

## Combinators, Checkpointing &amp; Inspection

### <a name="val-sequential"></a>`sequential`

```sml
val sequential : ('a, unit) module list -> ('a, unit) module
```

`sequential ms` composes stateless modules under `"0"`, `"1"`, ... key prefixes.

### <a name="val-pair"></a>`pair`

```sml
val pair : ('a, 's1) module * ('a, 's2) module -> ('a, 's1 * 's2) module
```

`pair (m1, m2)` composes two modules sequentially under `"0"` and `"1"`, pairing states.

### <a name="val-liftunit"></a>`liftUnit`

```sml
val liftUnit : ('a, unit) module -> ('a, 'a ParamTree.t) module
```

`liftUnit m` lifts a stateless module to carry an empty `'a ParamTree.t` state.

### <a name="val-sequentialstate"></a>`sequentialState`

```sml
val sequentialState : ('a, 'a ParamTree.t) module list -> ('a, 'a ParamTree.t list) module
```

`sequentialState ms` composes stateful modules under `"0"`, `"1"`, ... threading state list.

### <a name="val-residual"></a>`residual`

```sml
val residual : ('a, 's) module -> ('a, 's) module
```

`residual m` wraps `m` with a skip connection returning `x + m(x)`.

### <a name="val-paralleladd"></a>`parallelAdd`

```sml
val parallelAdd : ('a, 's1) module * ('a, 's2) module -> ('a, 's1 * 's2) module
```

`parallelAdd (m1, m2)` runs `m1` and `m2` on `x` under `"0"`/`"1"` and returns `y1 + y2`.

### <a name="val-parallelconcat"></a>`parallelConcat`

```sml
val parallelConcat : int -> ('a, 's1) module * ('a, 's2) module -> ('a, 's1 * 's2) module
```

`parallelConcat axis (m1, m2)` runs `m1` and `m2` on `x` and concatenates along `axis`.

### <a name="val-checkpointed"></a>`checkpointed`

```sml
val checkpointed : ('a, unit) module -> ('a, unit) module
```

`checkpointed m` wraps `m` with [`Autograd.checkpoint`](../../autograd/sig/AUTOGRAD.md#val-checkpoint) and deterministic PRNG replay.

### <a name="val-summary"></a>`summary`

```sml
val summary : 'a ParamTree.t -> unit Pretty.doc
```

`summary tree` renders a pretty-printed table of parameter keys, shapes, dtypes, and totals.

---

<sub>Generated by runedoc from lib/nn/nn\_layer\_sig.sml; do not edit.</sub>
