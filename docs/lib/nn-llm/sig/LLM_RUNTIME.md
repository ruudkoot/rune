# signature LLM_RUNTIME

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **LLM_RUNTIME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/nn/llm/llm\_runtime\_sig.sml](../../../../lib/nn/llm/llm_runtime_sig.sml) |

## Synopsis

```sml
signature LLM_RUNTIME
structure LlmRuntime :> LLM_RUNTIME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LlmRuntime`](../str/LlmRuntime.md) | Multi-family pure Standard ML autoregressive LLM inference runtime loading GGUF and HuggingFace Safetensors models across Llama, Mistral, Qwen2, Gemma/Gemma2, Phi-3, GPT-2, GPT-NeoX, and Mixtral/Qwen MoE, built over `NnOps`, `NnAttention`, `NnBackend`, and [`GgufQuant`](../str/GgufQuant.md). | [lib/nn/llm/llm\_runtime.sml](../../../../lib/nn/llm/llm_runtime.sml) |

Multi-family pure Standard ML autoregressive LLM inference runtime loading
GGUF and HuggingFace Safetensors models across Llama, Mistral, Qwen2,
Gemma/Gemma2, Phi-3, GPT-2, GPT-NeoX, and Mixtral/Qwen MoE.

External equivalents: llama.cpp, HuggingFace `transformers`, `candle-transformers`.

## Contents

[Model Loading &amp; Construction](#model-loading--construction) &middot;
[Model Accessors &amp; KV-Cache Allocation](#model-accessors--kv-cache-allocation) &middot;
[Prefill / Decode Forward &amp; Autoregressive Generation](#prefill--decode-forward--autoregressive-generation)

## Interface

<pre>
signature LLM_RUNTIME =
sig
  type <a href="#type-model">model</a>
  type <a href="#type-gen_stats">gen_stats</a> = {
    <a href="#fld-gen_stats.prompttokens">promptTokens</a> : int,
    <a href="#fld-gen_stats.generatedtokens">generatedTokens</a> : int,
    <a href="#fld-gen_stats.totaltokens">totalTokens</a> : int
  }
  val <a href="#val-loadgguf">loadGguf</a> : NnLimits.limits -&gt; string -&gt; model
  val <a href="#val-loadsafetensorsdir">loadSafetensorsDir</a> : NnLimits.limits -&gt; string -&gt; model
  val <a href="#val-fromweightmap">fromWeightMap</a> :
    LlmConfig.t -&gt; NnTokenizer.t option -&gt; (string * GgufQuant.qtensor) list -&gt; model
  val <a href="#val-config">config</a> : model -&gt; LlmConfig.t
  val <a href="#val-tokenizer">tokenizer</a> : model -&gt; NnTokenizer.t option
  val <a href="#val-newkvcache">newKvCache</a> : LlmKvCache.kv_dtype -&gt; int -&gt; model -&gt; LlmKvCache.t
  val <a href="#val-forward">forward</a> : model * LlmKvCache.t * int list -&gt; Tensor.f32 * LlmKvCache.t
  val <a href="#val-generate">generate</a> : {
    <a href="#fld-generate.model">model</a> : model,
    <a href="#fld-generate.prompt">prompt</a> : int list,
    <a href="#fld-generate.maxtokens">maxTokens</a> : int,
    <a href="#fld-generate.stoptokens">stopTokens</a> : int list,
    <a href="#fld-generate.sampler">sampler</a> : LlmSampler.config,
    <a href="#fld-generate.kvdtype">kvDtype</a> : LlmKvCache.kv_dtype,
    <a href="#fld-generate.rng">rng</a> : Random.gen,
    <a href="#fld-generate.ontoken">onToken</a> : (int -&gt; bool) option
  } -&gt; {
    tokens : int list,
    stats : gen_stats,
    rng : Random.gen
  }
  val <a href="#val-generatetext">generateText</a> : {
    <a href="#fld-generatetext.model">model</a> : model,
    <a href="#fld-generatetext.tokenizer">tokenizer</a> : NnTokenizer.t option,
    <a href="#fld-generatetext.prompt">prompt</a> : string,
    <a href="#fld-generatetext.maxtokens">maxTokens</a> : int,
    <a href="#fld-generatetext.sampler">sampler</a> : LlmSampler.config,
    <a href="#fld-generatetext.kvdtype">kvDtype</a> : LlmKvCache.kv_dtype,
    <a href="#fld-generatetext.rng">rng</a> : Random.gen,
    <a href="#fld-generatetext.ontext">onText</a> : (string -&gt; bool) option
  } -&gt; {
    text : string,
    tokens : int list,
    stats : gen_stats,
    rng : Random.gen
  }
end
</pre>

### <a name="type-model"></a>`model`

```sml
type model
```

Loaded quantized or float LLM weights, configuration, and optional tokenizer.

### <a name="type-gen_stats"></a>`gen_stats`

```sml
type gen_stats = {
  promptTokens : int,
  generatedTokens : int,
  totalTokens : int
}
```

Token count summary returned by autoregressive generation routines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gen_stats.prompttokens"></a>`promptTokens` | `int` | Number of input prompt tokens evaluated. |
| <a name="fld-gen_stats.generatedtokens"></a>`generatedTokens` | `int` | Number of new tokens sampled. |
| <a name="fld-gen_stats.totaltokens"></a>`totalTokens` | `int` | Sum of prompt and generated tokens. |

## Model Loading &amp; Construction

### <a name="val-loadgguf"></a>`loadGguf`

```sml
val loadGguf : NnLimits.limits -> string -> model
```

`loadGguf lim path` loads a GGUF v2/v3 model at `path` under `lim` keeping weights quantized.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `MissingParameter`, or `IoError`.

### <a name="val-loadsafetensorsdir"></a>`loadSafetensorsDir`

```sml
val loadSafetensorsDir : NnLimits.limits -> string -> model
```

`loadSafetensorsDir lim dir` loads HuggingFace config.json, `.safetensors`, and optional tokenizer.json.

Supports both single model.safetensors and sharded model.safetensors.index.json
with path-traversal validation and [`NnLimits`](../../nn/str/NnLimits.md) bounds.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `MissingParameter`, or `IoError`.

### <a name="val-fromweightmap"></a>`fromWeightMap`

```sml
val fromWeightMap :
  LlmConfig.t -> NnTokenizer.t option -> (string * GgufQuant.qtensor) list -> model
```

`fromWeightMap cfg tokOpt weights` constructs a [`model`](#type-model) directly from named [`GgufQuant.qtensor`](../sig/GGUF_QUANT.md#type-qtensor) weights.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` if duplicate weight names are given.

## Model Accessors &amp; KV-Cache Allocation

### <a name="val-config"></a>`config`

```sml
val config : model -> LlmConfig.t
```

`config m` returns the [`LlmConfig.t`](../sig/LLM_CONFIG.md#type-t) architecture descriptor of `m`.

### <a name="val-tokenizer"></a>`tokenizer`

```sml
val tokenizer : model -> NnTokenizer.t option
```

`tokenizer m` returns the embedded or loaded [`NnTokenizer.t`](../sig/NN_TOKENIZER.md#type-t) of `m`, if present.

### <a name="val-newkvcache"></a>`newKvCache`

```sml
val newKvCache : LlmKvCache.kv_dtype -> int -> model -> LlmKvCache.t
```

`newKvCache kvDtype maxSeqLen m` allocates an empty [`LlmKvCache.t`](../sig/LLM_KV_CACHE.md#type-t) sized for `m`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument` if `maxSeqLen <= 0`.

## Prefill / Decode Forward &amp; Autoregressive Generation

### <a name="val-forward"></a>`forward`

```sml
val forward : model * LlmKvCache.t * int list -> Tensor.f32 * LlmKvCache.t
```

`forward (m, kv, tokenIds)` evaluates transformer layers over `tokenIds`, returning last-token `[vocabSize]` logits and updated `kv`.

Supports both multi-token prefill and single-token autoregressive decode.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `MissingParameter`, `ShapeMismatch`, or `LimitExceeded`.

### <a name="val-generate"></a>`generate`

```sml
val generate : {
  model : model,
  prompt : int list,
  maxTokens : int,
  stopTokens : int list,
  sampler : LlmSampler.config,
  kvDtype : LlmKvCache.kv_dtype,
  rng : Random.gen,
  onToken : (int -> bool) option
} -> {
  tokens : int list,
  stats : gen_stats,
  rng : Random.gen
}
```

`generate opts` runs autoregressive token generation from `prompt` with optional `onToken` streaming callback.

Stops on `maxTokens`, any token in `stopTokens`, or when `onToken` returns `false`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `MissingParameter`, `ShapeMismatch`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-generate.model"></a>`model` | `model` |  |
| <a name="fld-generate.prompt"></a>`prompt` | `int list` |  |
| <a name="fld-generate.maxtokens"></a>`maxTokens` | `int` |  |
| <a name="fld-generate.stoptokens"></a>`stopTokens` | `int list` |  |
| <a name="fld-generate.sampler"></a>`sampler` | `LlmSampler.config` |  |
| <a name="fld-generate.kvdtype"></a>`kvDtype` | `LlmKvCache.kv_dtype` |  |
| <a name="fld-generate.rng"></a>`rng` | `Random.gen` |  |
| <a name="fld-generate.ontoken"></a>`onToken` | `(int -> bool) option` |  |

### <a name="val-generatetext"></a>`generateText`

```sml
val generateText : {
  model : model,
  tokenizer : NnTokenizer.t option,
  prompt : string,
  maxTokens : int,
  sampler : LlmSampler.config,
  kvDtype : LlmKvCache.kv_dtype,
  rng : Random.gen,
  onText : (string -> bool) option
} -> {
  text : string,
  tokens : int list,
  stats : gen_stats,
  rng : Random.gen
}
```

`generateText opts` tokenizes `prompt`, generates tokens with UTF-8-safe `onText` streaming, and returns decoded text.

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter` if [`model`](#type-model) lacks a tokenizer, or runtime errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-generatetext.model"></a>`model` | `model` |  |
| <a name="fld-generatetext.tokenizer"></a>`tokenizer` | `NnTokenizer.t option` |  |
| <a name="fld-generatetext.prompt"></a>`prompt` | `string` |  |
| <a name="fld-generatetext.maxtokens"></a>`maxTokens` | `int` |  |
| <a name="fld-generatetext.sampler"></a>`sampler` | `LlmSampler.config` |  |
| <a name="fld-generatetext.kvdtype"></a>`kvDtype` | `LlmKvCache.kv_dtype` |  |
| <a name="fld-generatetext.rng"></a>`rng` | `Random.gen` |  |
| <a name="fld-generatetext.ontext"></a>`onText` | `(string -> bool) option` |  |

---

<sub>Generated by runedoc from lib/nn/llm/llm\_runtime\_sig.sml; do not edit.</sub>
