# signature NN_ATTENTION

[Neural Networks](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NN_ATTENTION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/nn/nn\_attention\_sig.sml](../../../../lib/nn/nn_attention_sig.sml) |

## Synopsis

```sml
signature NN_ATTENTION
structure NnAttention :> NN_ATTENTION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NnAttention`](../str/NnAttention.md) | Scaled dot-product attention (Flash-style tiled online softmax + analytic tiled backward), multi-head / grouped-query attention with KV-cache, RoPE (standard/PI/NTK/YaRN/Llama3), ALiBi, and positional encodings. | [lib/nn/nn\_attention.sml](../../../../lib/nn/nn_attention.sml) |

Scaled dot-product attention (Flash-style tiled online softmax + analytic
tiled backward), multi-head / grouped-query attention with KV-cache, RoPE
(standard/PI/NTK/YaRN/Llama3), ALiBi, and positional encodings.

External equivalents: PyTorch F.scaled\_dot\_product\_attention / MultiheadAttention,
FlashAttention (Dao et al. 2022), HuggingFace RoPE / ALiBi.

## Contents

[Scaled Dot-Product Attention (SDPA)](#scaled-dot-product-attention-sdpa) &middot;
[Rotary Position Embeddings (RoPE)](#rotary-position-embeddings-rope) &middot;
[ALiBi, Sinusoidal &amp; Learned Positional Encodings](#alibi-sinusoidal--learned-positional-encodings) &middot;
[Multi-Head &amp; Grouped-Query Attention](#multi-head--grouped-query-attention)

## Interface

<pre>
signature NN_ATTENTION =
sig
  type <a href="#type-sdpa_opts">sdpa_opts</a> = {
    <a href="#fld-sdpa_opts.scale">scale</a> : real option,
    <a href="#fld-sdpa_opts.causal">causal</a> : bool,
    <a href="#fld-sdpa_opts.slidingwindow">slidingWindow</a> : int option,
    <a href="#fld-sdpa_opts.dropoutp">dropoutP</a> : real,
    <a href="#fld-sdpa_opts.blocksizeq">blockSizeQ</a> : int option,
    <a href="#fld-sdpa_opts.blocksizekv">blockSizeKv</a> : int option
  }
  val <a href="#val-defaultsdpaopts">defaultSdpaOpts</a> : sdpa_opts
  val <a href="#val-sdpa">sdpa</a> :
    sdpa_opts
    -&gt; {<a href="#fld-sdpa.q">q</a> : 'a Autograd.var,
        <a href="#fld-sdpa.k">k</a> : 'a Autograd.var,
        <a href="#fld-sdpa.v">v</a> : 'a Autograd.var,
        <a href="#fld-sdpa.mask">mask</a> : 'a Tensor.t option}
    -&gt; 'a Autograd.var
  val <a href="#val-sdpawithctx">sdpaWithCtx</a> :
    sdpa_opts -&gt; NnContext.t
    -&gt; {<a href="#fld-sdpawithctx.q">q</a> : 'a Autograd.var,
        <a href="#fld-sdpawithctx.k">k</a> : 'a Autograd.var,
        <a href="#fld-sdpawithctx.v">v</a> : 'a Autograd.var,
        <a href="#fld-sdpawithctx.mask">mask</a> : 'a Tensor.t option}
    -&gt; 'a Autograd.var * NnContext.t
  val <a href="#val-sdpanaive">sdpaNaive</a> :
    {<a href="#fld-sdpanaive.scale">scale</a> : real option, <a href="#fld-sdpanaive.causal">causal</a> : bool, <a href="#fld-sdpanaive.slidingwindow">slidingWindow</a> : int option}
    -&gt; {q : 'a Autograd.var,
        k : 'a Autograd.var,
        v : 'a Autograd.var,
        mask : 'a Tensor.t option}
    -&gt; 'a Autograd.var
  datatype <a href="#type-rope_layout">rope_layout</a> =
      <a href="#con-interleaved">Interleaved</a>
    | <a href="#con-splithalf">SplitHalf</a>
  datatype <a href="#type-rope_scaling">rope_scaling</a> =
      <a href="#con-standard">Standard</a>
    | <a href="#con-linearpi">LinearPI</a> of real
    | <a href="#con-ntkaware">NtkAware</a> of real
    | <a href="#con-yarn">YaRN</a> of {<a href="#fld-yarn.factor">factor</a> : real, <a href="#fld-yarn.origmaxpos">origMaxPos</a> : int, <a href="#fld-yarn.betafast">betaFast</a> : real,
               <a href="#fld-yarn.betaslow">betaSlow</a> : real, <a href="#fld-yarn.mscale">mscale</a> : real}
    | <a href="#con-llama3">Llama3</a> of {<a href="#fld-llama3.factor">factor</a> : real, <a href="#fld-llama3.lowfreqfactor">lowFreqFactor</a> : real, <a href="#fld-llama3.highfreqfactor">highFreqFactor</a> : real,
                 <a href="#fld-llama3.origmaxpos">origMaxPos</a> : int}
  type <a href="#type-rope_cache">rope_cache</a>
  val <a href="#val-ropecache">ropeCache</a> :
    {<a href="#fld-ropecache.headdim">headDim</a> : int,
     <a href="#fld-ropecache.rotarydim">rotaryDim</a> : int option,
     <a href="#fld-ropecache.maxseqlen">maxSeqLen</a> : int,
     <a href="#fld-ropecache.base">base</a> : real,
     <a href="#fld-ropecache.layout">layout</a> : rope_layout,
     <a href="#fld-ropecache.scaling">scaling</a> : rope_scaling}
    -&gt; rope_cache
  val <a href="#val-ropemscale">ropeMscale</a> : rope_cache -&gt; real
  val <a href="#val-ropelayout">ropeLayout</a> : rope_cache -&gt; rope_layout
  val <a href="#val-applyrope">applyRope</a> :
    {<a href="#fld-applyrope.cache">cache</a> : rope_cache, <a href="#fld-applyrope.posoffset">posOffset</a> : int, <a href="#fld-applyrope.seqaxis">seqAxis</a> : int option}
    -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-applyropepositions">applyRopePositions</a> :
    {<a href="#fld-applyropepositions.cache">cache</a> : rope_cache, <a href="#fld-applyropepositions.positions">positions</a> : Tensor.i64, <a href="#fld-applyropepositions.seqaxis">seqAxis</a> : int option}
    -&gt; 'a Autograd.var -&gt; 'a Autograd.var
  val <a href="#val-alibislopes">alibiSlopes</a> : int -&gt; real vector
  val <a href="#val-alibibias">alibiBias</a> :
    'a TensorDtype.dtype -&gt; {<a href="#fld-alibibias.numheads">numHeads</a> : int, <a href="#fld-alibibias.seqlenq">seqLenQ</a> : int, <a href="#fld-alibibias.seqlenk">seqLenK</a> : int} -&gt; 'a Tensor.t
  val <a href="#val-sinusoidalposenc">sinusoidalPosEnc</a> : 'a TensorDtype.dtype -&gt; {<a href="#fld-sinusoidalposenc.maxlen">maxLen</a> : int, <a href="#fld-sinusoidalposenc.dmodel">dModel</a> : int} -&gt; 'a Tensor.t
  val <a href="#val-learnedposemb">learnedPosEmb</a> :
    {<a href="#fld-learnedposemb.maxlen">maxLen</a> : int, <a href="#fld-learnedposemb.dmodel">dModel</a> : int}
    -&gt; {init : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        lookup : 'a ParamTree.var_tree * Tensor.i64 -&gt; 'a Autograd.var}
  type <a href="#type-mha_config">mha_config</a> = {
    <a href="#fld-mha_config.embeddim">embedDim</a> : int,
    <a href="#fld-mha_config.numheads">numHeads</a> : int,
    <a href="#fld-mha_config.numkvheads">numKvHeads</a> : int,
    <a href="#fld-mha_config.bias">bias</a> : bool,
    <a href="#fld-mha_config.causal">causal</a> : bool,
    <a href="#fld-mha_config.dropoutp">dropoutP</a> : real,
    <a href="#fld-mha_config.slidingwindow">slidingWindow</a> : int option,
    <a href="#fld-mha_config.rope">rope</a> : rope_cache option,
    <a href="#fld-mha_config.usealibi">useAlibi</a> : bool
  }
  val <a href="#val-multiheadattention">multiHeadAttention</a> :
    mha_config
    -&gt; {<a href="#fld-multiheadattention.init">init</a> : 'a TensorDtype.dtype -&gt; Random.gen -&gt; 'a ParamTree.t * Random.gen,
        <a href="#fld-multiheadattention.apply">apply</a> : 'a ParamTree.var_tree
                * ('a Tensor.t * 'a Tensor.t) option
                * NnContext.t
                * {query : 'a Autograd.var,
                   key : 'a Autograd.var,
                   value : 'a Autograd.var,
                   mask : 'a Tensor.t option,
                   posOffset : int}
                -&gt; 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}
  val <a href="#val-selfattention">selfAttention</a> :
    mha_config -&gt; ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module
end
</pre>

## Scaled Dot-Product Attention (SDPA)

### <a name="type-sdpa_opts"></a>`sdpa_opts`

```sml
type sdpa_opts = {
  scale : real option,
  causal : bool,
  slidingWindow : int option,
  dropoutP : real,
  blockSizeQ : int option,
  blockSizeKv : int option
}
```

Configuration options for Flash-style tiled [`sdpa`](#val-sdpa).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdpa_opts.scale"></a>`scale` | `real option` | Attention scale factor (defaults to `1 / sqrt headDim`). |
| <a name="fld-sdpa_opts.causal"></a>`causal` | `bool` | Enforce lower-triangular causal masking. |
| <a name="fld-sdpa_opts.slidingwindow"></a>`slidingWindow` | `int option` | Optional local sliding-window radius `W`. |
| <a name="fld-sdpa_opts.dropoutp"></a>`dropoutP` | `real` | Attention dropout probability in `[0, 1]`. |
| <a name="fld-sdpa_opts.blocksizeq"></a>`blockSizeQ` | `int option` | Query tile height `Br` (defaults to `64`). |
| <a name="fld-sdpa_opts.blocksizekv"></a>`blockSizeKv` | `int option` | Key/value tile width `Bc` (defaults to `64`). |

### <a name="val-defaultsdpaopts"></a>`defaultSdpaOpts`

```sml
val defaultSdpaOpts : sdpa_opts
```

Default SDPA options (`scale = NONE`, `causal = false`, `dropoutP = 0.0`, 64x64 tiles).

### <a name="val-sdpa"></a>`sdpa`

```sml
val sdpa :
  sdpa_opts
  -> {q : 'a Autograd.var,
      k : 'a Autograd.var,
      v : 'a Autograd.var,
      mask : 'a Tensor.t option}
  -> 'a Autograd.var
```

`sdpa opts {q, k, v, mask}` computes memory-efficient tiled attention with GQA/MQA.

Shapes: `q` is `[..., H_q, N_q, D]`, `k` is `[..., H_kv, N_k, D]`,
`v` is `[..., H_kv, N_k, D_v]`. Consults [`NnBackend`](../str/NnBackend.md) `#sdpaForward` when available.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdpa.q"></a>`q` | `'a Autograd.var` |  |
| <a name="fld-sdpa.k"></a>`k` | `'a Autograd.var` |  |
| <a name="fld-sdpa.v"></a>`v` | `'a Autograd.var` |  |
| <a name="fld-sdpa.mask"></a>`mask` | `'a Tensor.t option` |  |

### <a name="val-sdpawithctx"></a>`sdpaWithCtx`

```sml
val sdpaWithCtx :
  sdpa_opts -> NnContext.t
  -> {q : 'a Autograd.var,
      k : 'a Autograd.var,
      v : 'a Autograd.var,
      mask : 'a Tensor.t option}
  -> 'a Autograd.var * NnContext.t
```

`sdpaWithCtx opts ctx args` runs tiled SDPA with context-controlled dropout PRNG.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdpawithctx.q"></a>`q` | `'a Autograd.var` |  |
| <a name="fld-sdpawithctx.k"></a>`k` | `'a Autograd.var` |  |
| <a name="fld-sdpawithctx.v"></a>`v` | `'a Autograd.var` |  |
| <a name="fld-sdpawithctx.mask"></a>`mask` | `'a Tensor.t option` |  |

### <a name="val-sdpanaive"></a>`sdpaNaive`

```sml
val sdpaNaive :
  {scale : real option, causal : bool, slidingWindow : int option}
  -> {q : 'a Autograd.var,
      k : 'a Autograd.var,
      v : 'a Autograd.var,
      mask : 'a Tensor.t option}
  -> 'a Autograd.var
```

`sdpaNaive opts {q, k, v, mask}` evaluates unfused attention via [`Autograd`](../../autograd/str/Autograd.md) ops.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sdpanaive.scale"></a>`scale` | `real option` |  |
| <a name="fld-sdpanaive.causal"></a>`causal` | `bool` |  |
| <a name="fld-sdpanaive.slidingwindow"></a>`slidingWindow` | `int option` |  |

## Rotary Position Embeddings (RoPE)

### <a name="type-rope_layout"></a>`rope_layout`

```sml
datatype rope_layout =
    Interleaved
  | SplitHalf
```

Pair layout convention for rotary embeddings.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-interleaved"></a>`Interleaved` |  | Adjacent pairs `(2k, 2k+1)` (Llama / GGUF). |
| <a name="con-splithalf"></a>`SplitHalf` |  | Split halves `(k, k + rotaryDim/2)` (HuggingFace / GPT-NeoX / Qwen2). |

### <a name="type-rope_scaling"></a>`rope_scaling`

```sml
datatype rope_scaling =
    Standard
  | LinearPI of real
  | NtkAware of real
  | YaRN of {factor : real, origMaxPos : int, betaFast : real,
             betaSlow : real, mscale : real}
  | Llama3 of {factor : real, lowFreqFactor : real, highFreqFactor : real,
               origMaxPos : int}
```

Context-extension frequency scaling method for RoPE.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standard"></a>`Standard` |  | Unscaled base frequencies. |
| <a name="con-linearpi"></a>`LinearPI` | `real` | Linear position interpolation by `factor`. |
| <a name="con-ntkaware"></a>`NtkAware` | `real` | NTK-aware base scaling by `alpha`. |
| <a name="con-yarn"></a>`YaRN` | `{factor : real, origMaxPos : int, betaFast : real, betaSlow : real, mscale : real}` | YaRN frequency ramp scaling. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-yarn.factor"></a>`factor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-yarn.origmaxpos"></a>`origMaxPos` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-yarn.betafast"></a>`betaFast` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-yarn.betaslow"></a>`betaSlow` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-yarn.mscale"></a>`mscale` | `real` |  |
| <a name="con-llama3"></a>`Llama3` | `{factor : real, lowFreqFactor : real, highFreqFactor : real, origMaxPos : int}` | Llama-3.1 smooth piecewise scaling. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-llama3.factor"></a>`factor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-llama3.lowfreqfactor"></a>`lowFreqFactor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-llama3.highfreqfactor"></a>`highFreqFactor` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-llama3.origmaxpos"></a>`origMaxPos` | `int` |  |

### <a name="type-rope_cache"></a>`rope_cache`

```sml
type rope_cache
```

Precomputed cosine and sine frequency tables for rotary position embeddings.

### <a name="val-ropecache"></a>`ropeCache`

```sml
val ropeCache :
  {headDim : int,
   rotaryDim : int option,
   maxSeqLen : int,
   base : real,
   layout : rope_layout,
   scaling : rope_scaling}
  -> rope_cache
```

`ropeCache cfg` precomputes trigonometric tables up to `maxSeqLen`.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid dimensions, base, or scaling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ropecache.headdim"></a>`headDim` | `int` |  |
| <a name="fld-ropecache.rotarydim"></a>`rotaryDim` | `int option` |  |
| <a name="fld-ropecache.maxseqlen"></a>`maxSeqLen` | `int` |  |
| <a name="fld-ropecache.base"></a>`base` | `real` |  |
| <a name="fld-ropecache.layout"></a>`layout` | `rope_layout` |  |
| <a name="fld-ropecache.scaling"></a>`scaling` | `rope_scaling` |  |

### <a name="val-ropemscale"></a>`ropeMscale`

```sml
val ropeMscale : rope_cache -> real
```

`ropeMscale cache` returns the YaRN attention temperature scale factor (`1.0` otherwise).

### <a name="val-ropelayout"></a>`ropeLayout`

```sml
val ropeLayout : rope_cache -> rope_layout
```

`ropeLayout cache` returns the pairing layout ([`Interleaved`](#con-interleaved) or [`SplitHalf`](#con-splithalf)) of `cache`.

### <a name="val-applyrope"></a>`applyRope`

```sml
val applyRope :
  {cache : rope_cache, posOffset : int, seqAxis : int option}
  -> 'a Autograd.var -> 'a Autograd.var
```

`applyRope {cache, posOffset, seqAxis} x` rotates `x` with contiguous offsets from `posOffset`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument` if dims or positions exceed `cache`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applyrope.cache"></a>`cache` | `rope_cache` |  |
| <a name="fld-applyrope.posoffset"></a>`posOffset` | `int` |  |
| <a name="fld-applyrope.seqaxis"></a>`seqAxis` | `int option` |  |

### <a name="val-applyropepositions"></a>`applyRopePositions`

```sml
val applyRopePositions :
  {cache : rope_cache, positions : Tensor.i64, seqAxis : int option}
  -> 'a Autograd.var -> 'a Autograd.var
```

`applyRopePositions {cache, positions, seqAxis} x` rotates `x` at explicit `positions`.

**Raises** [`NnError`](../str/NnError.md) with `ShapeMismatch` or `InvalidArgument`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-applyropepositions.cache"></a>`cache` | `rope_cache` |  |
| <a name="fld-applyropepositions.positions"></a>`positions` | `Tensor.i64` |  |
| <a name="fld-applyropepositions.seqaxis"></a>`seqAxis` | `int option` |  |

## ALiBi, Sinusoidal &amp; Learned Positional Encodings

### <a name="val-alibislopes"></a>`alibiSlopes`

```sml
val alibiSlopes : int -> real vector
```

`alibiSlopes numHeads` computes the Press et al. geometric head slopes.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `numHeads <= 0`.

### <a name="val-alibibias"></a>`alibiBias`

```sml
val alibiBias :
  'a TensorDtype.dtype -> {numHeads : int, seqLenQ : int, seqLenK : int} -> 'a Tensor.t
```

`alibiBias dt {numHeads, seqLenQ, seqLenK}` returns `[1, numHeads, seqLenQ, seqLenK]` bias.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alibibias.numheads"></a>`numHeads` | `int` |  |
| <a name="fld-alibibias.seqlenq"></a>`seqLenQ` | `int` |  |
| <a name="fld-alibibias.seqlenk"></a>`seqLenK` | `int` |  |

### <a name="val-sinusoidalposenc"></a>`sinusoidalPosEnc`

```sml
val sinusoidalPosEnc : 'a TensorDtype.dtype -> {maxLen : int, dModel : int} -> 'a Tensor.t
```

`sinusoidalPosEnc dt {maxLen, dModel}` builds `[maxLen, dModel]` sinusoidal encodings.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` or `DtypeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sinusoidalposenc.maxlen"></a>`maxLen` | `int` |  |
| <a name="fld-sinusoidalposenc.dmodel"></a>`dModel` | `int` |  |

### <a name="val-learnedposemb"></a>`learnedPosEmb`

```sml
val learnedPosEmb :
  {maxLen : int, dModel : int}
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      lookup : 'a ParamTree.var_tree * Tensor.i64 -> 'a Autograd.var}
```

`learnedPosEmb {maxLen, dModel}` builds a learnable positional embedding table.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` if `maxLen <= 0` or `dModel <= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-learnedposemb.maxlen"></a>`maxLen` | `int` |  |
| <a name="fld-learnedposemb.dmodel"></a>`dModel` | `int` |  |

## Multi-Head &amp; Grouped-Query Attention

### <a name="type-mha_config"></a>`mha_config`

```sml
type mha_config = {
  embedDim : int,
  numHeads : int,
  numKvHeads : int,
  bias : bool,
  causal : bool,
  dropoutP : real,
  slidingWindow : int option,
  rope : rope_cache option,
  useAlibi : bool
}
```

Configuration for multi-head / grouped-query attention layers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mha_config.embeddim"></a>`embedDim` | `int` | Total model embedding dimension. |
| <a name="fld-mha_config.numheads"></a>`numHeads` | `int` | Number of query attention heads. |
| <a name="fld-mha_config.numkvheads"></a>`numKvHeads` | `int` | Number of key/value heads (`numHeads mod numKvHeads = 0`). |
| <a name="fld-mha_config.bias"></a>`bias` | `bool` | Include projection biases on Q/K/V/Out. |
| <a name="fld-mha_config.causal"></a>`causal` | `bool` | Enable lower-triangular causal masking. |
| <a name="fld-mha_config.dropoutp"></a>`dropoutP` | `real` | Attention dropout probability in `[0, 1]`. |
| <a name="fld-mha_config.slidingwindow"></a>`slidingWindow` | `int option` | Optional sliding-window attention span. |
| <a name="fld-mha_config.rope"></a>`rope` | `rope_cache option` | Optional rotary position embedding cache. |
| <a name="fld-mha_config.usealibi"></a>`useAlibi` | `bool` | Add ALiBi relative position biases to attention logits. |

### <a name="val-multiheadattention"></a>`multiHeadAttention`

```sml
val multiHeadAttention :
  mha_config
  -> {init : 'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen,
      apply : 'a ParamTree.var_tree
              * ('a Tensor.t * 'a Tensor.t) option
              * NnContext.t
              * {query : 'a Autograd.var,
                 key : 'a Autograd.var,
                 value : 'a Autograd.var,
                 mask : 'a Tensor.t option,
                 posOffset : int}
              -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t}
```

`multiHeadAttention cfg` builds an attention block supporting cross-attention and KV-cache.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid head or embedding counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-multiheadattention.init"></a>`init` | `'a TensorDtype.dtype -> Random.gen -> 'a ParamTree.t * Random.gen` |  |
| <a name="fld-multiheadattention.apply"></a>`apply` | `'a ParamTree.var_tree * ('a Tensor.t * 'a Tensor.t) option * NnContext.t * {query : 'a Autograd.var, key : 'a Autograd.var, value : 'a Autograd.var, mask : 'a Tensor.t option, posOffset : int} -> 'a Autograd.var * ('a Tensor.t * 'a Tensor.t) option * NnContext.t` |  |

### <a name="val-selfattention"></a>`selfAttention`

```sml
val selfAttention :
  mha_config -> ('a, ('a Tensor.t * 'a Tensor.t) option) NnLayer.module
```

`selfAttention cfg` wraps `multiHeadAttention cfg` as a stateful [`NnLayer.module`](../sig/NN_LAYER.md#type-module) with KV-cache.

**Raises** [`NnError`](../str/NnError.md) with `InvalidArgument` on invalid head or embedding counts.

---

<sub>Generated by runedoc from lib/nn/nn\_attention\_sig.sml; do not edit.</sub>
