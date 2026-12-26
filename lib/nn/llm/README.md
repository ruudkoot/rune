# Quantized GGUF & LLM Inference

<!-- Area: Machine learning and NLP -->

Pure Standard ML GGUF v2/v3 codec, bit-exact GGML/K-Quant/IQ/TQ quantization
kernels, self-contained LLM tokenizers, KV-caches, samplers, autoregressive LLM
inference, and atomic training checkpoints.

## Modules

- `GgufQuant` (`GGUF_QUANT`) -- bit-exact `quantize`, `dequantizeF32`,
  `dequantizeF64`, and fused integer `Q8_0`/`Q8_1`/`Q8_K` `vecDot`, `matVec`
  (`qgemv`), and `matMul` (`qgemm`) kernels across `F64`, `F32`, `F16`, `BF16`,
  legacy quants (`Q4_0`-`Q8_1`), K-quants (`Q2_K`-`Q8_K`), non-linear lookup
  quants (`IQ4_NL`, `IQ4_XS`), and ternary BitNet quants (`TQ1_0`, `TQ2_0`) with
  `NnBackend` hooks.
- `Gguf` (`GGUF`) -- bomb-bounded $O(\text{header})$ streaming `ByteSource`
  inspection, endianness-aware GGUF v2/v3 decoding and encoding across all 13
  metadata value types, alignment validation, and tensor decoding.
- `NnTokenizer` (`NN_TOKENIZER`) -- Byte-Level BPE, SentencePiece BPE,
  SentencePiece Unigram Viterbi, and WordPiece tokenization loaded from GGUF
  metadata or HuggingFace `tokenizer.json`.
- `LlmConfig` (`LLM_CONFIG`) -- declarative transformer architecture descriptor
  parsed from GGUF metadata or HuggingFace `config.json`.
- `LlmKvCache` (`LLM_KV_CACHE`) -- per-layer FP32, FP16, and Q8_0 key/value
  cache with copy-on-write prefix rollback and sliding-window eviction.
- `LlmSampler` (`LLM_SAMPLER`) -- composable token sampling pipeline over
  `Random.gen` (greedy, temperature, top-k, top-p, min-p, typical-p, Mirostat
  v2, repetition/frequency penalties, logit bias, and grammar masking).
- `LlmRuntime` (`LLM_RUNTIME`) -- multi-family autoregressive LLM inference
  runtime loading GGUF and Safetensors models (Llama, Mistral, Qwen2,
  Gemma/Gemma2, Phi-3, GPT-2, GPT-NeoX, and Mixtral/Qwen MoE).
- `NnCheckpoint` (`NN_CHECKPOINT`) -- atomic `TensorBundle` (`"RNN1"` JSON +
  `.safetensors`) training checkpoint persistence for `ParamTree.t` and
  training state.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
