# Quantized GGUF & LLM Inference

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML GGUF v2/v3 codec and bit-exact GGML, K-Quant, IQ, and TQ
quantization and fused matrix multiplication kernels.

Provides `GgufQuant` for bit-exact `quantize`, `dequantizeF32`, `dequantizeF64`,
and fused integer `Q8_0`/`Q8_1`/`Q8_K` `vecDot`, `matVec` (`qgemv`), and
`matMul` (`qgemm`) kernels across `F64`, `F32`, `F16`, `BF16`, legacy quants
(`Q4_0`–`Q8_1`), K-quants (`Q2_K`–`Q8_K`), non-linear lookup quants (`IQ4_NL`,
`IQ4_XS`), and ternary BitNet quants (`TQ1_0`, `TQ2_0`) with `NnBackend` hooks;
and `Gguf` for bomb-bounded $O(\text{header})$ streaming `ByteSource` inspection,
endianness-aware GGUF v2/v3 decoding and encoding across all 13 metadata value
types, alignment validation, and tensor decoding.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
