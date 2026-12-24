# signature LLM_CONFIG

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **LLM_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/nn/llm/llm\_config\_sig.sml](../../../../lib/nn/llm/llm_config_sig.sml) |

## Synopsis

```sml
signature LLM_CONFIG
structure LlmConfig :> LLM_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LlmConfig`](../str/LlmConfig.md) | Declarative transformer architecture descriptor for multi-family LLM inference, parsed from GGUF metadata or HuggingFace config.json. | [lib/nn/llm/llm\_config.sml](../../../../lib/nn/llm/llm_config.sml) |

Declarative transformer architecture descriptor for multi-family LLM
inference, parsed from GGUF metadata or HuggingFace config.json.

External equivalents: HuggingFace transformers.PretrainedConfig,
llama.cpp `llama_hparams`.

## Interface

<pre>
signature LLM_CONFIG =
sig
  datatype <a href="#type-arch">arch</a> =
      <a href="#con-llama">Llama</a>
    | <a href="#con-mistral">Mistral</a>
    | <a href="#con-qwen2">Qwen2</a>
    | <a href="#con-gemma">Gemma</a>
    | <a href="#con-gemma2">Gemma2</a>
    | <a href="#con-phi3">Phi3</a>
    | <a href="#con-gpt2">Gpt2</a>
    | <a href="#con-gptneox">GptNeoX</a>
    | <a href="#con-mixtralmoe">MixtralMoe</a>
    | <a href="#con-qwenmoe">QwenMoe</a>
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.arch">arch</a> : arch,
    <a href="#fld-t.vocabsize">vocabSize</a> : int,
    <a href="#fld-t.hiddensize">hiddenSize</a> : int,
    <a href="#fld-t.intermediatesize">intermediateSize</a> : int,
    <a href="#fld-t.numlayers">numLayers</a> : int,
    <a href="#fld-t.numheads">numHeads</a> : int,
    <a href="#fld-t.numkvheads">numKvHeads</a> : int,
    <a href="#fld-t.headdim">headDim</a> : int,
    <a href="#fld-t.maxpositionembeddings">maxPositionEmbeddings</a> : int,
    <a href="#fld-t.rmsnormeps">rmsNormEps</a> : real,
    <a href="#fld-t.ropetheta">ropeTheta</a> : real,
    <a href="#fld-t.ropelayout">ropeLayout</a> : NnAttention.rope_layout,
    <a href="#fld-t.ropescaling">ropeScaling</a> : NnAttention.rope_scaling,
    <a href="#fld-t.partialrotaryfactor">partialRotaryFactor</a> : real,
    <a href="#fld-t.slidingwindow">slidingWindow</a> : int option,
    <a href="#fld-t.slidingwindowevery">slidingWindowEvery</a> : int option,
    <a href="#fld-t.attnlogitsoftcap">attnLogitSoftcap</a> : real option,
    <a href="#fld-t.finallogitsoftcap">finalLogitSoftcap</a> : real option,
    <a href="#fld-t.embedscale">embedScale</a> : real,
    <a href="#fld-t.normoffset">normOffset</a> : real,
    <a href="#fld-t.qkvbias">qkvBias</a> : bool,
    <a href="#fld-t.mlpbias">mlpBias</a> : bool,
    <a href="#fld-t.tiewordembeddings">tieWordEmbeddings</a> : bool,
    <a href="#fld-t.numexperts">numExperts</a> : int option,
    <a href="#fld-t.numexpertspertok">numExpertsPerTok</a> : int option,
    <a href="#fld-t.sharedexpertintermediatesize">sharedExpertIntermediateSize</a> : int option,
    <a href="#fld-t.normtopkprob">normTopkProb</a> : bool,
    <a href="#fld-t.parallelresidual">parallelResidual</a> : bool,
    <a href="#fld-t.hasprepostnorm">hasPrePostNorm</a> : bool,
    <a href="#fld-t.bostokenid">bosTokenId</a> : int option,
    <a href="#fld-t.eostokenids">eosTokenIds</a> : int list
  }
  val <a href="#val-archname">archName</a> : arch -&gt; string
  val <a href="#val-parsearch">parseArch</a> : string -&gt; arch option
  val <a href="#val-fromgguf">fromGguf</a> : Gguf.header -&gt; t
  val <a href="#val-fromhfjson">fromHfJson</a> : string -&gt; t
  val <a href="#val-fromhffile">fromHfFile</a> : string -&gt; t
end
</pre>

### <a name="type-arch"></a>`arch`

```sml
datatype arch =
    Llama
  | Mistral
  | Qwen2
  | Gemma
  | Gemma2
  | Phi3
  | Gpt2
  | GptNeoX
  | MixtralMoe
  | QwenMoe
```

Supported autoregressive transformer and MoE model families.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-llama"></a>`Llama` |  | Llama 1 / 2 / 3 dense RMSNorm + SwiGLU architecture. |
| <a name="con-mistral"></a>`Mistral` |  | Mistral architecture with sliding-window causal attention. |
| <a name="con-qwen2"></a>`Qwen2` |  | Qwen2 / Qwen2.5 architecture with QKV attention biases. |
| <a name="con-gemma"></a>`Gemma` |  | Gemma 1 architecture with `1 + w` RMSNorm, GeGLU, and embed scaling. |
| <a name="con-gemma2"></a>`Gemma2` |  | Gemma 2 with pre/post norms, alternating windows, and logit soft-capping. |
| <a name="con-phi3"></a>`Phi3` |  | Phi-3 architecture with fused QKV and gate-up projections. |
| <a name="con-gpt2"></a>`Gpt2` |  | GPT-2 architecture with LayerNorm, GELU, and learned positional embeddings. |
| <a name="con-gptneox"></a>`GptNeoX` |  | GPT-NeoX architecture with LayerNorm, parallel residual, and partial RoPE. |
| <a name="con-mixtralmoe"></a>`MixtralMoe` |  | Mixtral sparse Mixture-of-Experts with top-k softmax routing. |
| <a name="con-qwenmoe"></a>`QwenMoe` |  | Qwen-MoE with top-k routing and gated shared expert. |

### <a name="type-t"></a>`t`

```sml
type t = {
  arch : arch,
  vocabSize : int,
  hiddenSize : int,
  intermediateSize : int,
  numLayers : int,
  numHeads : int,
  numKvHeads : int,
  headDim : int,
  maxPositionEmbeddings : int,
  rmsNormEps : real,
  ropeTheta : real,
  ropeLayout : NnAttention.rope_layout,
  ropeScaling : NnAttention.rope_scaling,
  partialRotaryFactor : real,
  slidingWindow : int option,
  slidingWindowEvery : int option,
  attnLogitSoftcap : real option,
  finalLogitSoftcap : real option,
  embedScale : real,
  normOffset : real,
  qkvBias : bool,
  mlpBias : bool,
  tieWordEmbeddings : bool,
  numExperts : int option,
  numExpertsPerTok : int option,
  sharedExpertIntermediateSize : int option,
  normTopkProb : bool,
  parallelResidual : bool,
  hasPrePostNorm : bool,
  bosTokenId : int option,
  eosTokenIds : int list
}
```

Unified transformer hyperparameter record covering all supported model families.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.arch"></a>`arch` | `arch` | Model architecture family. |
| <a name="fld-t.vocabsize"></a>`vocabSize` | `int` | Vocabulary token count. |
| <a name="fld-t.hiddensize"></a>`hiddenSize` | `int` | Model hidden dimension `d_model`. |
| <a name="fld-t.intermediatesize"></a>`intermediateSize` | `int` | FFN intermediate dimension. |
| <a name="fld-t.numlayers"></a>`numLayers` | `int` | Number of transformer decoder blocks. |
| <a name="fld-t.numheads"></a>`numHeads` | `int` | Number of query attention heads. |
| <a name="fld-t.numkvheads"></a>`numKvHeads` | `int` | Number of key/value heads (GQA/MQA). |
| <a name="fld-t.headdim"></a>`headDim` | `int` | Per-head dimension `D`. |
| <a name="fld-t.maxpositionembeddings"></a>`maxPositionEmbeddings` | `int` | Maximum context length. |
| <a name="fld-t.rmsnormeps"></a>`rmsNormEps` | `real` | Normalization epsilon (`RMSNorm` or `LayerNorm`). |
| <a name="fld-t.ropetheta"></a>`ropeTheta` | `real` | Base frequency theta for RoPE. |
| <a name="fld-t.ropelayout"></a>`ropeLayout` | `NnAttention.rope_layout` | RoPE pairing convention (`Interleaved` or `SplitHalf`). |
| <a name="fld-t.ropescaling"></a>`ropeScaling` | `NnAttention.rope_scaling` | Context-extension RoPE frequency scaling. |
| <a name="fld-t.partialrotaryfactor"></a>`partialRotaryFactor` | `real` | Fraction of `headDim` rotated by RoPE in `(0, 1]`. |
| <a name="fld-t.slidingwindow"></a>`slidingWindow` | `int option` | Optional sliding-window attention span. |
| <a name="fld-t.slidingwindowevery"></a>`slidingWindowEvery` | `int option` | Optional layer period for sliding-window attention. |
| <a name="fld-t.attnlogitsoftcap"></a>`attnLogitSoftcap` | `real option` | Optional attention logit soft-capping value. |
| <a name="fld-t.finallogitsoftcap"></a>`finalLogitSoftcap` | `real option` | Optional output logit soft-capping value. |
| <a name="fld-t.embedscale"></a>`embedScale` | `real` | Embedding multiplier (`sqrt(hiddenSize)` for Gemma). |
| <a name="fld-t.normoffset"></a>`normOffset` | `real` | Weight offset added inside RMSNorm (`1.0` for Gemma). |
| <a name="fld-t.qkvbias"></a>`qkvBias` | `bool` | Whether Q/K/V projections carry additive biases. |
| <a name="fld-t.mlpbias"></a>`mlpBias` | `bool` | Whether MLP projections carry additive biases. |
| <a name="fld-t.tiewordembeddings"></a>`tieWordEmbeddings` | `bool` | Whether output LM head shares `token_embd` weights. |
| <a name="fld-t.numexperts"></a>`numExperts` | `int option` | Total routed MoE experts per layer. |
| <a name="fld-t.numexpertspertok"></a>`numExpertsPerTok` | `int option` | Active top-k experts selected per token. |
| <a name="fld-t.sharedexpertintermediatesize"></a>`sharedExpertIntermediateSize` | `int option` | Optional shared MoE expert intermediate width. |
| <a name="fld-t.normtopkprob"></a>`normTopkProb` | `bool` | Normalize top-k router weights to sum to 1. |
| <a name="fld-t.parallelresidual"></a>`parallelResidual` | `bool` | Parallel attention + MLP residual (GPT-NeoX). |
| <a name="fld-t.hasprepostnorm"></a>`hasPrePostNorm` | `bool` | Separate pre- and post-norms on attn &amp; FFN (Gemma2). |
| <a name="fld-t.bostokenid"></a>`bosTokenId` | `int option` | Optional beginning-of-sequence token ID. |
| <a name="fld-t.eostokenids"></a>`eosTokenIds` | `int list` | End-of-sequence stop token IDs. |

### <a name="val-archname"></a>`archName`

```sml
val archName : arch -> string
```

`archName a` returns the canonical lowercase architecture identifier for `a`.

### <a name="val-parsearch"></a>`parseArch`

```sml
val parseArch : string -> arch option
```

`parseArch name` parses an architecture or HuggingFace `model_type` string into [`arch`](#type-arch).

### <a name="val-fromgguf"></a>`fromGguf`

```sml
val fromGguf : Gguf.header -> t
```

`fromGguf hdr` extracts transformer hyperparameters from GGUF metadata `hdr`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter`, `FormatError`, or `UnsupportedOp`.

### <a name="val-fromhfjson"></a>`fromHfJson`

```sml
val fromHfJson : string -> t
```

`fromHfJson jsonText` parses HuggingFace config.json text into [`LlmConfig.t`](#type-t).

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `MissingParameter`, or `UnsupportedOp`.

### <a name="val-fromhffile"></a>`fromHfFile`

```sml
val fromHfFile : string -> t
```

`fromHfFile path` reads and parses HuggingFace config.json at `path`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `MissingParameter`, `UnsupportedOp`, or `IoError`.

---

<sub>Generated by runedoc from lib/nn/llm/llm\_config\_sig.sml; do not edit.</sub>
