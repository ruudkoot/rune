# NLP Tokenizers

<!-- Area: Machine learning, NLP, and vision -->

Pure Standard ML '97 subword tokenizers: BPE, WordPiece, HuggingFace
`tokenizer.json`, SentencePiece `.model`, `.tiktoken`, and streaming UTF-8
decoding.

This library is Rune-only, extracted from `lib/nlp` so neural network runtimes
(`lib/nn/llm`, `lib/nn/whisper`) can depend on subword tokenizers without
pulling core NLP tagging, parsing, or morphology tables.

## Modules

- `BpeTokenizer` -- GPT-2 BPE, BERT WordPiece, and pure-SML BPE/WordPiece corpus trainers.
- `Tokenizer` -- Full HuggingFace `tokenizer.json` normalizer, pre-tokenizer, model, post-processor, and decoder pipeline.
- `SentencePiece` -- Protobuf `.model` codec (`ProtoWire`), Unigram Viterbi/FFBS/A* sampling, and SA-IS EM trainer.
- `Tiktoken` -- OpenAI `.tiktoken` Base64 rank-file codec and GPT-2/3/4/4o/Llama-3/Qwen-2 presets.
- `TokenizerStream` -- Incremental UTF-8-safe token stream decoder buffering incomplete multi-byte sequences.
