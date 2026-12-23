# signature LLM_SAMPLER

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **LLM_SAMPLER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 4 of 4 entries documented |
| Tests | not listed |
| Source | [lib/nn/llm/llm\_sampler\_sig.sml](../../../../lib/nn/llm/llm_sampler_sig.sml) |

## Synopsis

```sml
signature LLM_SAMPLER
structure LlmSampler :> LLM_SAMPLER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`LlmSampler`](../str/LlmSampler.md) | Composable pure-functional token sampling pipeline over deterministic `Random.gen`, including greedy, temperature, top-k, top-p, min-p, typical-p, Mirostat v2, penalties, logit bias, and grammar masking. | [lib/nn/llm/llm\_sampler.sml](../../../../lib/nn/llm/llm_sampler.sml) |

Composable pure-functional token sampling pipeline over deterministic
[`Random.gen`](../../random/sig/RANDOM.md#type-gen), including greedy, temperature, top-k, top-p, min-p,
typical-p, Mirostat v2, penalties, logit bias, and grammar masking.

External equivalents: llama.cpp `llama_sampler`, HuggingFace `LogitsProcessorList`.

## Interface

<pre>
signature LLM_SAMPLER =
sig
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.greedy">greedy</a> : bool,
    <a href="#fld-config.temperature">temperature</a> : real,
    <a href="#fld-config.topk">topK</a> : int,
    <a href="#fld-config.topp">topP</a> : real,
    <a href="#fld-config.minp">minP</a> : real,
    <a href="#fld-config.typicalp">typicalP</a> : real,
    <a href="#fld-config.mirostatv2">mirostatV2</a> : {tau : real, eta : real} option,
    <a href="#fld-config.repetitionpenalty">repetitionPenalty</a> : real,
    <a href="#fld-config.frequencypenalty">frequencyPenalty</a> : real,
    <a href="#fld-config.presencepenalty">presencePenalty</a> : real,
    <a href="#fld-config.penaltylastn">penaltyLastN</a> : int,
    <a href="#fld-config.logitbias">logitBias</a> : (int * real) list
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-greedyconfig">greedyConfig</a> : config
  val <a href="#val-sample">sample</a> :
    config
    -&gt; {<a href="#fld-sample.logits">logits</a> : Tensor.f32,
        <a href="#fld-sample.history">history</a> : int vector,
        <a href="#fld-sample.mirostatstate">mirostatState</a> : real ref option,
        <a href="#fld-sample.grammarmask">grammarMask</a> : (int -&gt; bool) option}
    -&gt; Random.gen -&gt; int * Random.gen
end
</pre>

### <a name="type-config"></a>`config`

```sml
type config = {
  greedy : bool,
  temperature : real,
  topK : int,
  topP : real,
  minP : real,
  typicalP : real,
  mirostatV2 : {tau : real, eta : real} option,
  repetitionPenalty : real,
  frequencyPenalty : real,
  presencePenalty : real,
  penaltyLastN : int,
  logitBias : (int * real) list
}
```

Sampling hyperparameters controlling logit filtering, penalties, and randomness.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.greedy"></a>`greedy` | `bool` | Always pick argmax token regardless of temperature. |
| <a name="fld-config.temperature"></a>`temperature` | `real` | Softmax temperature (`<= 0.0` acts as greedy). |
| <a name="fld-config.topk"></a>`topK` | `int` | Keep at most top `k` logits (`<= 0` disables). |
| <a name="fld-config.topp"></a>`topP` | `real` | Nucleus cumulative probability cutoff in `(0, 1]`. |
| <a name="fld-config.minp"></a>`minP` | `real` | Minimum probability ratio relative to top token. |
| <a name="fld-config.typicalp"></a>`typicalP` | `real` | Locally typical sampling cutoff in `(0, 1]`. |
| <a name="fld-config.mirostatv2"></a>`mirostatV2` | `{tau : real, eta : real} option` | Optional Mirostat v2 adaptive surprise sampler. |
| <a name="fld-config.repetitionpenalty"></a>`repetitionPenalty` | `real` | Multiplicative penalty for previously seen tokens (`1.0` off). |
| <a name="fld-config.frequencypenalty"></a>`frequencyPenalty` | `real` | Additive penalty proportional to token occurrence count. |
| <a name="fld-config.presencepenalty"></a>`presencePenalty` | `real` | Additive one-time penalty for any previously seen token. |
| <a name="fld-config.penaltylastn"></a>`penaltyLastN` | `int` | Trailing history window length for repetition penalties. |
| <a name="fld-config.logitbias"></a>`logitBias` | `(int * real) list` | Explicit `(tokenId, bias)` logit adjustments. |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default balanced stochastic sampling configuration.

### <a name="val-greedyconfig"></a>`greedyConfig`

```sml
val greedyConfig : config
```

Deterministic greedy argmax sampling configuration.

### <a name="val-sample"></a>`sample`

```sml
val sample :
  config
  -> {logits : Tensor.f32,
      history : int vector,
      mirostatState : real ref option,
      grammarMask : (int -> bool) option}
  -> Random.gen -> int * Random.gen
```

`sample cfg args rng` selects the next token ID and advances `rng`.

Applies `logitBias`, optional `grammarMask`, repetition/frequency/presence
penalties over `history`, and temperature / top-k / min-p / top-p /
typical-p / Mirostat v2 filtering.

**Raises** [`NnError`](../../nn/str/NnError.md) with `ShapeMismatch`, `InvalidArgument`, or `NumericalError`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sample.logits"></a>`logits` | `Tensor.f32` |  |
| <a name="fld-sample.history"></a>`history` | `int vector` |  |
| <a name="fld-sample.mirostatstate"></a>`mirostatState` | `real ref option` |  |
| <a name="fld-sample.grammarmask"></a>`grammarMask` | `(int -> bool) option` |  |

---

<sub>Generated by runedoc from lib/nn/llm/llm\_sampler\_sig.sml; do not edit.</sub>
