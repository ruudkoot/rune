# structure Tokenizer

[NLP Tokenizers](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **Tokenizer**

|  |  |
| --- | --- |
| Signature | [`TOKENIZER`](../sig/TOKENIZER.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/nlp/tokenizers/tokenizer.sml](../../../../lib/nlp/tokenizers/tokenizer.sml) |

## Synopsis

```sml
structure Tokenizer :> TOKENIZER
```

Full HuggingFace tokenizer.json codec and execution pipeline
(docs/plans/lib/nlp.md, M5).

## Members

What each means is on [`TOKENIZER`](../sig/TOKENIZER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`added_token`](../sig/TOKENIZER.md#type-added_token) | `{content : string, id : int, lstrip : bool, normalized : bool, rstrip : bool, singleWord : bool, special : bool}` |
| datatype | [`decoder`](../sig/TOKENIZER.md#type-decoder) | `DecByteLevel` &#124; `DecBpe` &#124; `DecWordPiece` &#124; `DecMetaspace` &#124; `DecByteFallback` &#124; `DecCtc` &#124; `DecFuse` &#124; `DecStrip` &#124; `DecReplace` &#124; `DecSequence` |
| type | [`encode_options`](../sig/TOKENIZER.md#type-encode_options) | `{addSpecialTokens : bool, padding : padding_options option, truncation : truncation_options option}` |
| type | [`encoding`](../sig/TOKENIZER.md#type-encoding) | *a type of its own* |
| datatype | [`model`](../sig/TOKENIZER.md#type-model) | `ModelBpe` &#124; `ModelWordPiece` &#124; `ModelUnigram` &#124; `ModelWordLevel` |
| datatype | [`normalizer`](../sig/TOKENIZER.md#type-normalizer) | `NormNfc` &#124; `NormNfd` &#124; `NormNfkc` &#124; `NormNfkd` &#124; `NormLowercase` &#124; `NormStrip` &#124; `NormStripAccents` &#124; `NormReplace` &#124; `NormBert` &#124; `NormPrecompiled` &#124; `NormByteLevel` &#124; `NormPrepend` &#124; `NormSequence` |
| datatype | [`pad_direction`](../sig/TOKENIZER.md#type-pad_direction) | `PadRight` &#124; `PadLeft` |
| type | [`padding_options`](../sig/TOKENIZER.md#type-padding_options) | `{direction : pad_direction, length : int option, padId : int option, padToMultipleOf : int option, padToken : string option, padTypeId : int}` |
| datatype | [`post_processor`](../sig/TOKENIZER.md#type-post_processor) | `PostTemplate` &#124; `PostBert` &#124; `PostRoberta` &#124; `PostByteLevel` &#124; `PostSequence` |
| datatype | [`pre_tokenizer`](../sig/TOKENIZER.md#type-pre_tokenizer) | `PreByteLevel` &#124; `PreMetaspace` &#124; `PreWhitespace` &#124; `PreWhitespaceSplit` &#124; `PrePunctuation` &#124; `PreDigits` &#124; `PreBert` &#124; `PreSplit` &#124; `PreUnicodeScripts` &#124; `PreSequence` |
| datatype | [`split_delimiter_behavior`](../sig/TOKENIZER.md#type-split_delimiter_behavior) | `Removed` &#124; `Isolated` &#124; `MergedWithPrevious` &#124; `MergedWithNext` &#124; `Contiguous` |
| type | [`t`](../sig/TOKENIZER.md#type-t) | *a type of its own* |
| datatype | [`template_piece`](../sig/TOKENIZER.md#type-template_piece) | `TplSequence` &#124; `TplSpecialToken` |
| type | [`truncation_options`](../sig/TOKENIZER.md#type-truncation_options) | `{maxLength : int, strategy : truncation_strategy, stride : int}` |
| datatype | [`truncation_strategy`](../sig/TOKENIZER.md#type-truncation_strategy) | `LongestFirst` &#124; `OnlyFirst` &#124; `OnlySecond` |
| val | [`attentionMask`](../sig/TOKENIZER.md#val-attentionmask) | `encoding -> int vector` |
| val | [`decode`](../sig/TOKENIZER.md#val-decode) | `t * {skipSpecialTokens : bool} -> int list -> string` |
| val | [`decodeBatch`](../sig/TOKENIZER.md#val-decodebatch) | `t * {skipSpecialTokens : bool} -> int list list -> string list` |
| val | [`defaultEncodeOptions`](../sig/TOKENIZER.md#val-defaultencodeoptions) | `encode_options` |
| val | [`encode`](../sig/TOKENIZER.md#val-encode) | `t * encode_options -> string -> encoding` |
| val | [`encodeBatch`](../sig/TOKENIZER.md#val-encodebatch) | `t * encode_options -> string list -> encoding list` |
| val | [`encodePair`](../sig/TOKENIZER.md#val-encodepair) | `t * encode_options -> string * string -> encoding` |
| val | [`encodePairBatch`](../sig/TOKENIZER.md#val-encodepairbatch) | `t * encode_options -> (string * string) list -> encoding list` |
| val | [`encodingLength`](../sig/TOKENIZER.md#val-encodinglength) | `encoding -> int` |
| val | [`fromJsonFile`](../sig/TOKENIZER.md#val-fromjsonfile) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> t` |
| val | [`fromJsonString`](../sig/TOKENIZER.md#val-fromjsonstring) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> t` |
| val | [`fromParts`](../sig/TOKENIZER.md#val-fromparts) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> {addedTokens : added_token list, decoder : decoder option, model : model, normalizer : normalizer option, padding : padding_options option, postProcessor : post_processor option, preTokenizer : pre_tokenizer option, truncation : truncation_options option} -> t` |
| val | [`idToToken`](../sig/TOKENIZER.md#val-idtotoken) | `t * int -> string option` |
| val | [`ids`](../sig/TOKENIZER.md#val-ids) | `encoding -> int vector` |
| val | [`offsets`](../sig/TOKENIZER.md#val-offsets) | `encoding -> {endByte : int, startByte : int} vector` |
| val | [`overflowing`](../sig/TOKENIZER.md#val-overflowing) | `encoding -> encoding list` |
| val | [`sequenceIds`](../sig/TOKENIZER.md#val-sequenceids) | `encoding -> int option vector` |
| val | [`specialTokensMask`](../sig/TOKENIZER.md#val-specialtokensmask) | `encoding -> int vector` |
| val | [`toJsonString`](../sig/TOKENIZER.md#val-tojsonstring) | `t -> string` |
| val | [`tokenToId`](../sig/TOKENIZER.md#val-tokentoid) | `t * string -> int option` |
| val | [`tokens`](../sig/TOKENIZER.md#val-tokens) | `encoding -> string vector` |
| val | [`typeIds`](../sig/TOKENIZER.md#val-typeids) | `encoding -> int vector` |
| val | [`vocabSize`](../sig/TOKENIZER.md#val-vocabsize) | `t -> int` |
| val | [`withPadding`](../sig/TOKENIZER.md#val-withpadding) | `t * padding_options option -> t` |
| val | [`withTruncation`](../sig/TOKENIZER.md#val-withtruncation) | `t * truncation_options option -> t` |
| val | [`wordIds`](../sig/TOKENIZER.md#val-wordids) | `encoding -> int option vector` |

---

<sub>Generated by runedoc from lib/nlp/tokenizers/tokenizer.sml; do not edit.</sub>
