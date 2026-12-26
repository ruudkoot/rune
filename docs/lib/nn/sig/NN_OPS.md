# signature NN_OPS

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_OPS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_ops\_sig.sml](../../../../lib/nn/nn_ops_sig.sml) |

## Synopsis

```sml
signature NN_OPS
structure NnOps :> NN_OPS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnOps`](../str/NnOps.md) | Pure tensor-level neural network forward kernels dispatched through [`NnBackend`](../str/NnBackend.md), shared by [`NnLayer`](../str/NnLayer.md), `OnnxRuntime`, `LlmRuntime`, and `SpeechWhisper`. | [lib/nn/nn\_ops.sml](../../../../lib/nn/nn_ops.sml) |

Pure tensor-level neural network forward kernels dispatched through
[`NnBackend`](../str/NnBackend.md), shared by [`NnLayer`](../str/NnLayer.md), `OnnxRuntime`, `LlmRuntime`, and `SpeechWhisper`.

**Equivalents** PyTorch `torch.nn.functional`; Flax/JAX `jax.nn`;
ONNX Runtime operator kernels; ggml forward ops.

## Contents

[Activations](#activations) &middot;
[Linear, embedding, and convolution kernels](#linear-embedding-and-convolution-kernels) &middot;
[Normalization](#normalization) &middot;
[Positional encodings and attention](#positional-encodings-and-attention)

## Interface

<pre>
signature NN_OPS =
sig
  val <a href="#val-relu">relu</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-gelu">gelu</a> : {<a href="#fld-gelu.approximate">approximate</a> : bool} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-silu">silu</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-sigmoid">sigmoid</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-softmax">softmax</a> : {<a href="#fld-softmax.axis">axis</a> : int} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-linear">linear</a> : {<a href="#fld-linear.weight">weight</a> : 'a Tensor.t, <a href="#fld-linear.bias">bias</a> : 'a Tensor.t option} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-embedding">embedding</a> : {<a href="#fld-embedding.paddingidx">paddingIdx</a> : int option} -&gt; 'a Tensor.t * Tensor.i64 -&gt; 'a Tensor.t
  val <a href="#val-conv1d">conv1d</a> : {
    <a href="#fld-conv1d.stride">stride</a> : int,
    <a href="#fld-conv1d.padding">padding</a> : int,
    <a href="#fld-conv1d.dilation">dilation</a> : int,
    <a href="#fld-conv1d.groups">groups</a> : int
  } -&gt; 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -&gt; 'a Tensor.t
  val <a href="#val-conv2d">conv2d</a> : {
    <a href="#fld-conv2d.stride">stride</a> : int * int,
    <a href="#fld-conv2d.padding">padding</a> : int * int,
    <a href="#fld-conv2d.dilation">dilation</a> : int * int,
    <a href="#fld-conv2d.groups">groups</a> : int
  } -&gt; 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -&gt; 'a Tensor.t
  val <a href="#val-layernorm">layerNorm</a> : {
    <a href="#fld-layernorm.eps">eps</a> : real,
    <a href="#fld-layernorm.weight">weight</a> : 'a Tensor.t option,
    <a href="#fld-layernorm.bias">bias</a> : 'a Tensor.t option
  } -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-rmsnorm">rmsNorm</a> : {<a href="#fld-rmsnorm.eps">eps</a> : real, <a href="#fld-rmsnorm.weight">weight</a> : 'a Tensor.t option} -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-groupnorm">groupNorm</a> : {
    <a href="#fld-groupnorm.numgroups">numGroups</a> : int,
    <a href="#fld-groupnorm.eps">eps</a> : real,
    <a href="#fld-groupnorm.weight">weight</a> : 'a Tensor.t option,
    <a href="#fld-groupnorm.bias">bias</a> : 'a Tensor.t option
  } -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-rotaryembedding">rotaryEmbedding</a> : {
    <a href="#fld-rotaryembedding.theta">theta</a> : real,
    <a href="#fld-rotaryembedding.positionoffset">positionOffset</a> : int,
    <a href="#fld-rotaryembedding.interleaved">interleaved</a> : bool
  } -&gt; 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-sinusoidalposemb">sinusoidalPosEmb</a> : {
    <a href="#fld-sinusoidalposemb.maxlen">maxLen</a> : int,
    <a href="#fld-sinusoidalposemb.dim">dim</a> : int,
    <a href="#fld-sinusoidalposemb.dtype">dtype</a> : 'a TensorDtype.dtype
  } -&gt; 'a Tensor.t
  val <a href="#val-scaleddotproductattention">scaledDotProductAttention</a> : {
    <a href="#fld-scaleddotproductattention.scale">scale</a> : real option,
    <a href="#fld-scaleddotproductattention.mask">mask</a> : 'a Tensor.t option,
    <a href="#fld-scaleddotproductattention.causal">causal</a> : bool
  } -&gt; 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -&gt; 'a Tensor.t
end
</pre>

## Activations

### <a name="val-relu"></a>`relu`

```sml
val relu : 'a Tensor.t -> 'a Tensor.t
```

`relu x` computes elementwise `max(0, x)` over floating-point tensor `x`.

### <a name="val-gelu"></a>`gelu`

```sml
val gelu : {approximate : bool} -> 'a Tensor.t -> 'a Tensor.t
```

`gelu {approximate} x` computes exact (`erf`) or tanh-approximate GELU activation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gelu.approximate"></a>`approximate` | `bool` |  |

### <a name="val-silu"></a>`silu`

```sml
val silu : 'a Tensor.t -> 'a Tensor.t
```

`silu x` computes SiLU / Swish activation `x * sigmoid(x)`.

### <a name="val-sigmoid"></a>`sigmoid`

```sml
val sigmoid : 'a Tensor.t -> 'a Tensor.t
```

`sigmoid x` computes elementwise logistic sigmoid `1 / (1 + exp(-x))`.

### <a name="val-softmax"></a>`softmax`

```sml
val softmax : {axis : int} -> 'a Tensor.t -> 'a Tensor.t
```

`softmax {axis} x` computes numerically stable log-sum-exp softmax along `axis`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `axis` is out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-softmax.axis"></a>`axis` | `int` |  |

## Linear, embedding, and convolution kernels

### <a name="val-linear"></a>`linear`

```sml
val linear : {weight : 'a Tensor.t, bias : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t
```

`linear {weight, bias} x` computes affine projection `x W^T + bias` via [`Blas.gemm`](../../tensor/sig/BLAS.md#val-gemm).

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` on incompatible trailing dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linear.weight"></a>`weight` | `'a Tensor.t` |  |
| <a name="fld-linear.bias"></a>`bias` | `'a Tensor.t option` |  |

### <a name="val-embedding"></a>`embedding`

```sml
val embedding : {paddingIdx : int option} -> 'a Tensor.t * Tensor.i64 -> 'a Tensor.t
```

`embedding {paddingIdx} (weight, indices)` gathers rows of `weight` at `indices`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument` on out-of-range indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-embedding.paddingidx"></a>`paddingIdx` | `int option` |  |

### <a name="val-conv1d"></a>`conv1d`

```sml
val conv1d : {
  stride : int,
  padding : int,
  dilation : int,
  groups : int
} -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -> 'a Tensor.t
```

`conv1d cfg (input, weight, bias)` computes 1-D convolution `(N, C_in, L) -> (N, C_out, L_out)`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv1d.stride"></a>`stride` | `int` |  |
| <a name="fld-conv1d.padding"></a>`padding` | `int` |  |
| <a name="fld-conv1d.dilation"></a>`dilation` | `int` |  |
| <a name="fld-conv1d.groups"></a>`groups` | `int` |  |

### <a name="val-conv2d"></a>`conv2d`

```sml
val conv2d : {
  stride : int * int,
  padding : int * int,
  dilation : int * int,
  groups : int
} -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t option -> 'a Tensor.t
```

`conv2d cfg (input, weight, bias)` computes 2-D convolution via `NnBackend.currentBackend ()`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conv2d.stride"></a>`stride` | `int * int` |  |
| <a name="fld-conv2d.padding"></a>`padding` | `int * int` |  |
| <a name="fld-conv2d.dilation"></a>`dilation` | `int * int` |  |
| <a name="fld-conv2d.groups"></a>`groups` | `int` |  |

## Normalization

### <a name="val-layernorm"></a>`layerNorm`

```sml
val layerNorm : {
  eps : real,
  weight : 'a Tensor.t option,
  bias : 'a Tensor.t option
} -> 'a Tensor.t -> 'a Tensor.t
```

`layerNorm {eps, weight, bias} x` normalizes over trailing axes matching `weight` (or last axis).

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layernorm.eps"></a>`eps` | `real` |  |
| <a name="fld-layernorm.weight"></a>`weight` | `'a Tensor.t option` |  |
| <a name="fld-layernorm.bias"></a>`bias` | `'a Tensor.t option` |  |

### <a name="val-rmsnorm"></a>`rmsNorm`

```sml
val rmsNorm : {eps : real, weight : 'a Tensor.t option} -> 'a Tensor.t -> 'a Tensor.t
```

`rmsNorm {eps, weight} x` applies Root-Mean-Square normalization along trailing axes.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rmsnorm.eps"></a>`eps` | `real` |  |
| <a name="fld-rmsnorm.weight"></a>`weight` | `'a Tensor.t option` |  |

### <a name="val-groupnorm"></a>`groupNorm`

```sml
val groupNorm : {
  numGroups : int,
  eps : real,
  weight : 'a Tensor.t option,
  bias : 'a Tensor.t option
} -> 'a Tensor.t -> 'a Tensor.t
```

`groupNorm {numGroups, eps, weight, bias} x` applies Group Normalization over channel axis 1.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groupnorm.numgroups"></a>`numGroups` | `int` |  |
| <a name="fld-groupnorm.eps"></a>`eps` | `real` |  |
| <a name="fld-groupnorm.weight"></a>`weight` | `'a Tensor.t option` |  |
| <a name="fld-groupnorm.bias"></a>`bias` | `'a Tensor.t option` |  |

## Positional encodings and attention

### <a name="val-rotaryembedding"></a>`rotaryEmbedding`

```sml
val rotaryEmbedding : {
  theta : real,
  positionOffset : int,
  interleaved : bool
} -> 'a Tensor.t -> 'a Tensor.t
```

`rotaryEmbedding {theta, positionOffset, interleaved} x` applies RoPE to `(..., seqLen, headDim)` `x`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` if `headDim` is odd.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rotaryembedding.theta"></a>`theta` | `real` |  |
| <a name="fld-rotaryembedding.positionoffset"></a>`positionOffset` | `int` |  |
| <a name="fld-rotaryembedding.interleaved"></a>`interleaved` | `bool` |  |

### <a name="val-sinusoidalposemb"></a>`sinusoidalPosEmb`

```sml
val sinusoidalPosEmb : {
  maxLen : int,
  dim : int,
  dtype : 'a TensorDtype.dtype
} -> 'a Tensor.t
```

`sinusoidalPosEmb {maxLen, dim, dtype}` builds sinusoidal positional embeddings `[maxLen, dim]`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `maxLen <= 0` or `dim` is odd.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sinusoidalposemb.maxlen"></a>`maxLen` | `int` |  |
| <a name="fld-sinusoidalposemb.dim"></a>`dim` | `int` |  |
| <a name="fld-sinusoidalposemb.dtype"></a>`dtype` | `'a TensorDtype.dtype` |  |

### <a name="val-scaleddotproductattention"></a>`scaledDotProductAttention`

```sml
val scaledDotProductAttention : {
  scale : real option,
  mask : 'a Tensor.t option,
  causal : bool
} -> 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
```

`scaledDotProductAttention {scale, mask, causal} (q, k, v)` computes SDPA via [`NnBackend`](../str/NnBackend.md).

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` on incompatible `(q, k, v)` shapes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scaleddotproductattention.scale"></a>`scale` | `real option` |  |
| <a name="fld-scaleddotproductattention.mask"></a>`mask` | `'a Tensor.t option` |  |
| <a name="fld-scaleddotproductattention.causal"></a>`causal` | `bool` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_ops\_sig.sml; do not edit.</sub>
