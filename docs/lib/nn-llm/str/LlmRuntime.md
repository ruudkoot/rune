# structure LlmRuntime

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **LlmRuntime**

|  |  |
| --- | --- |
| Signature | [`LLM_RUNTIME`](../sig/LLM_RUNTIME.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/nn/llm/llm\_runtime.sml](../../../../lib/nn/llm/llm_runtime.sml) |

## Synopsis

```sml
structure LlmRuntime :> LLM_RUNTIME
```

Multi-family pure Standard ML autoregressive LLM inference runtime loading
GGUF and HuggingFace Safetensors models across Llama, Mistral, Qwen2,
Gemma/Gemma2, Phi-3, GPT-2, GPT-NeoX, and Mixtral/Qwen MoE, built over
[`NnOps`](../../nn/str/NnOps.md), [`NnAttention`](../../nn/str/NnAttention.md), [`NnBackend`](../../nn/str/NnBackend.md), and [`GgufQuant`](../str/GgufQuant.md).

## Members

What each means is on [`LLM_RUNTIME`](../sig/LLM_RUNTIME.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`gen_stats`](../sig/LLM_RUNTIME.md#type-gen_stats) | `{generatedTokens : int, promptTokens : int, totalTokens : int}` |
| type | [`model`](../sig/LLM_RUNTIME.md#type-model) | *a type of its own* |
| val | [`config`](../sig/LLM_RUNTIME.md#val-config) | `model -> {arch : LlmConfig.arch, attnLogitSoftcap : real option, bosTokenId : int option, embedScale : real, eosTokenIds : int list, finalLogitSoftcap : real option, hasPrePostNorm : bool, headDim : int, hiddenSize : int, intermediateSize : int, maxPositionEmbeddings : int, mlpBias : bool, normOffset : real, normTopkProb : bool, numExperts : int option, numExpertsPerTok : int option, numHeads : int, numKvHeads : int, numLayers : int, parallelResidual : bool, partialRotaryFactor : real, qkvBias : bool, rmsNormEps : real, ropeLayout : NnAttention.rope_layout, ropeScaling : NnAttention.rope_scaling, ropeTheta : real, sharedExpertIntermediateSize : int option, slidingWindow : int option, slidingWindowEvery : int option, tieWordEmbeddings : bool, vocabSize : int}` |
| val | [`forward`](../sig/LLM_RUNTIME.md#val-forward) | `model * LlmKvCache.t * int list -> Real32.real Tensor.t * LlmKvCache.t` |
| val | [`fromWeightMap`](../sig/LLM_RUNTIME.md#val-fromweightmap) | `{arch : LlmConfig.arch, attnLogitSoftcap : real option, bosTokenId : int option, embedScale : real, eosTokenIds : int list, finalLogitSoftcap : real option, hasPrePostNorm : bool, headDim : int, hiddenSize : int, intermediateSize : int, maxPositionEmbeddings : int, mlpBias : bool, normOffset : real, normTopkProb : bool, numExperts : int option, numExpertsPerTok : int option, numHeads : int, numKvHeads : int, numLayers : int, parallelResidual : bool, partialRotaryFactor : real, qkvBias : bool, rmsNormEps : real, ropeLayout : NnAttention.rope_layout, ropeScaling : NnAttention.rope_scaling, ropeTheta : real, sharedExpertIntermediateSize : int option, slidingWindow : int option, slidingWindowEvery : int option, tieWordEmbeddings : bool, vocabSize : int} -> NnTokenizer.t option -> (string * {bytes : Word8Vector.vector, qtype : Gguf.ggml_type, shape : int list}) list -> model` |
| val | [`generate`](../sig/LLM_RUNTIME.md#val-generate) | `{kvDtype : LlmKvCache.kv_dtype, maxTokens : int, model : model, onToken : (int -> bool) option, prompt : int list, rng : Random.gen, sampler : {frequencyPenalty : real, greedy : bool, logitBias : (int * real) list, minP : real, mirostatV2 : {eta : real, tau : real} option, penaltyLastN : int, presencePenalty : real, repetitionPenalty : real, temperature : real, topK : int, topP : real, typicalP : real}, stopTokens : int list} -> {rng : Random.gen, stats : gen_stats, tokens : int list}` |
| val | [`generateText`](../sig/LLM_RUNTIME.md#val-generatetext) | `{kvDtype : LlmKvCache.kv_dtype, maxTokens : int, model : model, onText : (string -> bool) option, prompt : string, rng : Random.gen, sampler : {frequencyPenalty : real, greedy : bool, logitBias : (int * real) list, minP : real, mirostatV2 : {eta : real, tau : real} option, penaltyLastN : int, presencePenalty : real, repetitionPenalty : real, temperature : real, topK : int, topP : real, typicalP : real}, tokenizer : NnTokenizer.t option} -> {rng : Random.gen, stats : gen_stats, text : string, tokens : int list}` |
| val | [`loadGguf`](../sig/LLM_RUNTIME.md#val-loadgguf) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> string -> model` |
| val | [`loadSafetensorsDir`](../sig/LLM_RUNTIME.md#val-loadsafetensorsdir) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> string -> model` |
| val | [`newKvCache`](../sig/LLM_RUNTIME.md#val-newkvcache) | `LlmKvCache.kv_dtype -> int -> model -> LlmKvCache.t` |
| val | [`tokenizer`](../sig/LLM_RUNTIME.md#val-tokenizer) | `model -> NnTokenizer.t option` |

---

<sub>Generated by runedoc from lib/nn/llm/llm\_runtime.sml; do not edit.</sub>
