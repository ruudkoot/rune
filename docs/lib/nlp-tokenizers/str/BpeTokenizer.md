# structure BpeTokenizer

[NLP Tokenizers](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **BpeTokenizer**

|  |  |
| --- | --- |
| Signature | [`BPE_TOKENIZER`](../sig/BPE_TOKENIZER.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/nlp/tokenizers/bpe\_tokenizer.sml](../../../../lib/nlp/tokenizers/bpe_tokenizer.sml) |

## Synopsis

```sml
structure BpeTokenizer :> BPE_TOKENIZER
```

Byte-Pair Encoding (BPE) and WordPiece subword tokenization, GPT-2 and BERT
legacy loaders, and pure-SML corpus trainers (docs/plans/lib/nlp.md, M5).

## Members

What each means is on [`BPE_TOKENIZER`](../sig/BPE_TOKENIZER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bpe_config`](../sig/BPE_TOKENIZER.md#type-bpe_config) | `{byteFallback : bool, continuingSubwordPrefix : string option, dropout : real option, endOfWordSuffix : string option, fuseUnk : bool, ignoreMerges : bool, merges : (string * string) list, unkToken : string option, vocab : (string * int) list}` |
| type | [`bpe_model`](../sig/BPE_TOKENIZER.md#type-bpe_model) | *a type of its own* |
| type | [`token_span`](../sig/BPE_TOKENIZER.md#type-token_span) | `{endByte : int, id : int, startByte : int, token : string}` |
| type | [`wordpiece_config`](../sig/BPE_TOKENIZER.md#type-wordpiece_config) | `{continuingSubwordPrefix : string, maxInputCharsPerWord : int, unkToken : string, vocab : (string * int) list}` |
| type | [`wordpiece_model`](../sig/BPE_TOKENIZER.md#type-wordpiece_model) | *a type of its own* |
| val | [`bpeConfig`](../sig/BPE_TOKENIZER.md#val-bpeconfig) | `bpe_model -> bpe_config` |
| val | [`byteLevelDecode`](../sig/BPE_TOKENIZER.md#val-byteleveldecode) | `string -> string` |
| val | [`byteLevelEncode`](../sig/BPE_TOKENIZER.md#val-bytelevelencode) | `string -> string` |
| val | [`byteToUnicodeScalar`](../sig/BPE_TOKENIZER.md#val-bytetounicodescalar) | `int -> int` |
| val | [`bytesToUnicode`](../sig/BPE_TOKENIZER.md#val-bytestounicode) | `unit -> (int * string) vector` |
| val | [`decodeBpe`](../sig/BPE_TOKENIZER.md#val-decodebpe) | `bpe_model -> int list -> string` |
| val | [`decodeWordPiece`](../sig/BPE_TOKENIZER.md#val-decodewordpiece) | `wordpiece_model -> int list -> string` |
| val | [`encodeBpe`](../sig/BPE_TOKENIZER.md#val-encodebpe) | `bpe_model -> string -> int list` |
| val | [`encodeBpeSample`](../sig/BPE_TOKENIZER.md#val-encodebpesample) | `bpe_model * Word64.word -> string -> int list` |
| val | [`encodeBpeSampleWithOffsets`](../sig/BPE_TOKENIZER.md#val-encodebpesamplewithoffsets) | `bpe_model * Word64.word -> string -> token_span list` |
| val | [`encodeBpeWithOffsets`](../sig/BPE_TOKENIZER.md#val-encodebpewithoffsets) | `bpe_model -> string -> token_span list` |
| val | [`encodeWordPiece`](../sig/BPE_TOKENIZER.md#val-encodewordpiece) | `wordpiece_model -> string -> int list` |
| val | [`encodeWordPieceWithOffsets`](../sig/BPE_TOKENIZER.md#val-encodewordpiecewithoffsets) | `wordpiece_model -> string -> token_span list` |
| val | [`fromBertVocabString`](../sig/BPE_TOKENIZER.md#val-frombertvocabstring) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> wordpiece_model` |
| val | [`fromGpt2Strings`](../sig/BPE_TOKENIZER.md#val-fromgpt2strings) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> {mergesTxt : string, vocabJson : string} -> bpe_model` |
| val | [`idToToken`](../sig/BPE_TOKENIZER.md#val-idtotoken) | `bpe_model * int -> string option` |
| val | [`newBpe`](../sig/BPE_TOKENIZER.md#val-newbpe) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> bpe_config -> bpe_model` |
| val | [`newWordPiece`](../sig/BPE_TOKENIZER.md#val-newwordpiece) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> wordpiece_config -> wordpiece_model` |
| val | [`tokenToId`](../sig/BPE_TOKENIZER.md#val-tokentoid) | `bpe_model * string -> int option` |
| val | [`trainBpe`](../sig/BPE_TOKENIZER.md#val-trainbpe) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> {byteLevel : bool, continuingSubwordPrefix : string option, endOfWordSuffix : string option, minFrequency : int, specialTokens : string list, unkToken : string option, vocabSize : int} -> string list -> bpe_model` |
| val | [`trainWordPiece`](../sig/BPE_TOKENIZER.md#val-trainwordpiece) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> {continuingSubwordPrefix : string, maxInputCharsPerWord : int, minFrequency : int, specialTokens : string list, unkToken : string, vocabSize : int} -> string list -> wordpiece_model` |
| val | [`unicodeScalarToByte`](../sig/BPE_TOKENIZER.md#val-unicodescalartobyte) | `int -> int option` |
| val | [`vocabSize`](../sig/BPE_TOKENIZER.md#val-vocabsize) | `bpe_model -> int` |
| val | [`withBpeDropout`](../sig/BPE_TOKENIZER.md#val-withbpedropout) | `bpe_model * real option -> bpe_model` |
| val | [`wordPieceConfig`](../sig/BPE_TOKENIZER.md#val-wordpiececonfig) | `wordpiece_model -> wordpiece_config` |
| val | [`wordPieceIdToToken`](../sig/BPE_TOKENIZER.md#val-wordpieceidtotoken) | `wordpiece_model * int -> string option` |
| val | [`wordPieceTokenToId`](../sig/BPE_TOKENIZER.md#val-wordpiecetokentoid) | `wordpiece_model * string -> int option` |
| val | [`wordPieceVocabSize`](../sig/BPE_TOKENIZER.md#val-wordpiecevocabsize) | `wordpiece_model -> int` |

---

<sub>Generated by runedoc from lib/nlp/tokenizers/bpe\_tokenizer.sml; do not edit.</sub>
