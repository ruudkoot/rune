# Whisper Speech Recognition Model

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 Whisper Encoder-Decoder Transformer inference over
`lib/nn` (`NnOps`, `NnBackend`), `lib/nn/llm` (`Gguf`, `GgufQuant`,
`LlmKvCache`), `lib/nlp/tokenizers` (`Tokenizer`, `TokenizerStream`), and
`lib/nlp/speech` (`SpeechFeature`, `SpeechTranscript`, `SpeechError`).

## Modules

- `SpeechWhisper` (`SPEECH_WHISPER`) -- GGUF v2/v3 (`F32`, `F16`, `BF16`, legacy quants `Q4_0`--`Q8_1`, and K-quants `Q2_K`--`Q8_K` including `Q4_K`/`Q5_K`/`Q6_K`), legacy `.bin` GGML, and HuggingFace `.safetensors` loader, KV-cached greedy/beam decoding, language detection, and `asr_backend` hooks.

This library is Rune-only: compiled, documented, and executed exclusively with
`rune` and `runevm` without non-Rune host compiler shims.
