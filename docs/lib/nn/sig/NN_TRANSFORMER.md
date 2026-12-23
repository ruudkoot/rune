# signature NN_TRANSFORMER

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_TRANSFORMER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_transformer\_sig.sml](../../../../lib/nn/nn_transformer_sig.sml) |

## Synopsis

```sml
signature NN_TRANSFORMER
structure NnTransformer :> NN_TRANSFORMER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnTransformer`](../str/NnTransformer.md) | Transformer encoder/decoder layers and multi-layer stacks with Pre/Post-Norm, LayerNorm/RMSNorm, GQA/MQA, RoPE/ALiBi, SwiGLU/GeGLU FFN, and KV-cache. | [lib/nn/nn\_transformer.sml](../../../../lib/nn/nn_transformer.sml) |

Transformer encoder/decoder layers and multi-layer stacks with Pre/Post-Norm,
LayerNorm/RMSNorm, GQA/MQA, RoPE/ALiBi, SwiGLU/GeGLU FFN, and KV-cache.

External equivalents: PyTorch torch.nn.TransformerEncoderLayer /
TransformerDecoderLayer, HuggingFace Llama/Qwen/GPT decoder stacks.

## Interface

<pre>
signature NN_TRANSFORMER =
sig
  datatype <a href="#type-norm_kind">norm_kind</a> =
      <a href="#con-normlayer">NormLayer</a>
    | <a href="#con-normrms">NormRms</a>
  datatype <a href="#type-ffn_activation">ffn_activation</a> =
      <a href="#con-ffnrelu">FfnRelu</a>
    | <a href="#con-ffngelu">FfnGelu</a>
    | <a href="#con-ffnsilu">FfnSilu</a>
    | <a href="#con-ffnswiglu">FfnSwiglu</a>
    | <a href="#con-ffngeglu">FfnGeglu</a>
  type <a href="#type-layer_config">layer_config</a> = {
    <a href="#fld-layer_config.dmodel">dModel</a> : int,
    <a href="#fld-layer_config.nhead">nHead</a> : int,
    <a href="#fld-layer_config.nkvhead">nKvHead</a> : int,
    <a href="#fld-layer_config.dimfeedforward">dimFeedforward</a> : int,
    <a href="#fld-layer_config.dropout">dropout</a> : real,
    <a href="#fld-layer_config.normkind">normKind</a> : norm_kind,
    <a href="#fld-layer_config.activation">activation</a> : ffn_activation,
    <a href="#fld-layer_config.prenorm">preNorm</a> : bool,
    <a href="#fld-layer_config.bias">bias</a> : bool,
    <a href="#fld-layer_config.eps">eps</a> : real,
    <a href="#fld-layer_config.causal">causal</a> : bool,
    <a href="#fld-layer_config.slidingwindow">slidingWindow</a> : int option,
    <a href="#fld-layer_config.rope">rope</a> : NnAttention.rope_cache option,
    <a href="#fld-layer_config.usealibi">useAlibi</a> : bool
  }
  val <a href="#val-transformerencoderlayer">transformerEncoderLayer</a> :
    layer_config
    -&gt; {<a href="#fld-transformerencoderlayer.init">init</a> : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        <a href="#fld-transformerencoderlayer.apply">apply</a> : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option
                * NnContext.t
                * {src : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int}
                -&gt; 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}
  val <a href="#val-transformerencoderlayermodule">transformerEncoderLayerModule</a> :
    layer_config -&gt; ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module
  val <a href="#val-transformerdecoderlayer">transformerDecoderLayer</a> :
    layer_config
    -&gt; {<a href="#fld-transformerdecoderlayer.init">init</a> : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        <a href="#fld-transformerdecoderlayer.apply">apply</a> : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option
                * NnContext.t
                * {tgt : 'a Autograd.var,
                   memory : 'a Autograd.var,
                   tgtMask : 'a Tensor.t option,
                   memoryMask : 'a Tensor.t option,
                   posOffset : int}
                -&gt; 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}
  val <a href="#val-transformerencoder">transformerEncoder</a> :
    {<a href="#fld-transformerencoder.numlayers">numLayers</a> : int, <a href="#fld-transformerencoder.finalnorm">finalNorm</a> : bool, <a href="#fld-transformerencoder.layer">layer</a> : layer_config}
    -&gt; {init : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option list option
                * NnContext.t
                * {src : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int}
                -&gt; 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option list * NnContext.t}
  val <a href="#val-transformerdecoder">transformerDecoder</a> :
    {<a href="#fld-transformerdecoder.numlayers">numLayers</a> : int, <a href="#fld-transformerdecoder.finalnorm">finalNorm</a> : bool, <a href="#fld-transformerdecoder.layer">layer</a> : layer_config}
    -&gt; {init : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        apply : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option list option
                * NnContext.t
                * {tgt : 'a Autograd.var,
                   memory : 'a Autograd.var,
                   tgtMask : 'a Tensor.t option,
                   memoryMask : 'a Tensor.t option,
                   posOffset : int}
                -&gt; 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option list * NnContext.t}
end
</pre>

### <a name="type-norm_kind"></a>`norm_kind`

```sml
datatype norm_kind =
    NormLayer
  | NormRms
```

Normalization kind used at attention and FFN residual boundaries.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normlayer"></a>`NormLayer` |  | Standard `LayerNorm`. |
| <a name="con-normrms"></a>`NormRms` |  | Root-mean-square `RMSNorm`. |

### <a name="type-ffn_activation"></a>`ffn_activation`

```sml
datatype ffn_activation =
    FfnRelu
  | FfnGelu
  | FfnSilu
  | FfnSwiglu
  | FfnGeglu
```

Feedforward hidden activation or gated linear unit variant.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ffnrelu"></a>`FfnRelu` |  | Rectified linear unit. |
| <a name="con-ffngelu"></a>`FfnGelu` |  | Exact Gaussian Error Linear Unit. |
| <a name="con-ffnsilu"></a>`FfnSilu` |  | Sigmoid Linear Unit (`Swish`). |
| <a name="con-ffnswiglu"></a>`FfnSwiglu` |  | Gated SwiGLU (`silu(x1) * x2`, doubling projection width). |
| <a name="con-ffngeglu"></a>`FfnGeglu` |  | Gated GeGLU (`gelu(x1) * x2`, doubling projection width). |

### <a name="type-layer_config"></a>`layer_config`

```sml
type layer_config = {
  dModel : int,
  nHead : int,
  nKvHead : int,
  dimFeedforward : int,
  dropout : real,
  normKind : norm_kind,
  activation : ffn_activation,
  preNorm : bool,
  bias : bool,
  eps : real,
  causal : bool,
  slidingWindow : int option,
  rope : NnAttention.rope_cache option,
  useAlibi : bool
}
```

Configuration record for a single Transformer encoder or decoder block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layer_config.dmodel"></a>`dModel` | `int` |  |
| <a name="fld-layer_config.nhead"></a>`nHead` | `int` |  |
| <a name="fld-layer_config.nkvhead"></a>`nKvHead` | `int` |  |
| <a name="fld-layer_config.dimfeedforward"></a>`dimFeedforward` | `int` |  |
| <a name="fld-layer_config.dropout"></a>`dropout` | `real` |  |
| <a name="fld-layer_config.normkind"></a>`normKind` | `norm_kind` |  |
| <a name="fld-layer_config.activation"></a>`activation` | `ffn_activation` |  |
| <a name="fld-layer_config.prenorm"></a>`preNorm` | `bool` |  |
| <a name="fld-layer_config.bias"></a>`bias` | `bool` |  |
| <a name="fld-layer_config.eps"></a>`eps` | `real` |  |
| <a name="fld-layer_config.causal"></a>`causal` | `bool` |  |
| <a name="fld-layer_config.slidingwindow"></a>`slidingWindow` | `int option` |  |
| <a name="fld-layer_config.rope"></a>`rope` | `NnAttention.rope_cache option` |  |
| <a name="fld-layer_config.usealibi"></a>`useAlibi` | `bool` |  |

### <a name="val-transformerencoderlayer"></a>`transformerEncoderLayer`

```sml
val transformerEncoderLayer :
  layer_config
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      apply : 'a ParamTree.var_tree
              * ('a Tensor.t * 'a Tensor.t) option
              * NnContext.t
              * {src : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int}
              -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}
```

`transformerEncoderLayer cfg` builds a Transformer encoder layer with self-attention and FFN.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid dimensions or hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformerencoderlayer.init"></a>`init` | `'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen` |  |
| <a name="fld-transformerencoderlayer.apply"></a>`apply` | `'a ParamTree.var_tree * ('a Tensor.t * 'a Tensor.t) option * NnContext.t * {src : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int} -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t` |  |

### <a name="val-transformerencoderlayermodule"></a>`transformerEncoderLayerModule`

```sml
val transformerEncoderLayerModule :
  layer_config -> ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module
```

`transformerEncoderLayerModule cfg` wraps `transformerEncoderLayer cfg` as an [`NnLayer.module`](../sig/NN_LAYER.md#type-module).

### <a name="val-transformerdecoderlayer"></a>`transformerDecoderLayer`

```sml
val transformerDecoderLayer :
  layer_config
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      apply : 'a ParamTree.var_tree
              * ('a Tensor.t * 'a Tensor.t) option
              * NnContext.t
              * {tgt : 'a Autograd.var,
                 memory : 'a Autograd.var,
                 tgtMask : 'a Tensor.t option,
                 memoryMask : 'a Tensor.t option,
                 posOffset : int}
              -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}
```

`transformerDecoderLayer cfg` builds a decoder layer with self-attention, cross-attention, and FFN.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid dimensions or hyperparameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformerdecoderlayer.init"></a>`init` | `'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen` |  |
| <a name="fld-transformerdecoderlayer.apply"></a>`apply` | `'a ParamTree.var_tree * ('a Tensor.t * 'a Tensor.t) option * NnContext.t * {tgt : 'a Autograd.var, memory : 'a Autograd.var, tgtMask : 'a Tensor.t option, memoryMask : 'a Tensor.t option, posOffset : int} -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t` |  |

### <a name="val-transformerencoder"></a>`transformerEncoder`

```sml
val transformerEncoder :
  {numLayers : int, finalNorm : bool, layer : layer_config}
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      apply : 'a ParamTree.var_tree
              * ('a Tensor.t * 'a Tensor.t) option list option
              * NnContext.t
              * {src : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int}
              -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option list * NnContext.t}
```

`transformerEncoder cfg` stacks `numLayers` encoder layers with optional final norm.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `numLayers <= 0` or layer config is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformerencoder.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-transformerencoder.finalnorm"></a>`finalNorm` | `bool` |  |
| <a name="fld-transformerencoder.layer"></a>`layer` | `layer_config` |  |

### <a name="val-transformerdecoder"></a>`transformerDecoder`

```sml
val transformerDecoder :
  {numLayers : int, finalNorm : bool, layer : layer_config}
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      apply : 'a ParamTree.var_tree
              * ('a Tensor.t * 'a Tensor.t) option list option
              * NnContext.t
              * {tgt : 'a Autograd.var,
                 memory : 'a Autograd.var,
                 tgtMask : 'a Tensor.t option,
                 memoryMask : 'a Tensor.t option,
                 posOffset : int}
              -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option list * NnContext.t}
```

`transformerDecoder cfg` stacks `numLayers` decoder layers with optional final norm.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `numLayers <= 0` or layer config is invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformerdecoder.numlayers"></a>`numLayers` | `int` |  |
| <a name="fld-transformerdecoder.finalnorm"></a>`finalNorm` | `bool` |  |
| <a name="fld-transformerdecoder.layer"></a>`layer` | `layer_config` |  |

---

<sub>Generated by runedoc from lib/nn/nn\_transformer\_sig.sml; do not edit.</sub>
