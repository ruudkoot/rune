# structure NlpCorpus

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **NlpCorpus**

|  |  |
| --- | --- |
| Signature | [`NLP_CORPUS`](../sig/NLP_CORPUS.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/nlp/nlp\_corpus.sml](../../../../lib/nlp/nlp_corpus.sml) |

## Synopsis

```sml
structure NlpCorpus :> NLP_CORPUS
```

Streaming and in-memory linguistic corpus codecs for CoNLL-U v2, CoNLL-2003 BIO,
Penn Treebank S-expressions, JSONL, TSV, and Princeton WordNet databases
(docs/plans/lib/nlp.md, M12).

## Members

What each means is on [`NLP_CORPUS`](../sig/NLP_CORPUS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`conll2003_token`](../sig/NLP_CORPUS.md#type-conll2003_token) | `{chunk : string, form : string, ner : string, pos : string}` |
| datatype | [`conllu_id`](../sig/NLP_CORPUS.md#type-conllu_id) | `WordId` &#124; `MultiwordId` &#124; `EmptyId` |
| type | [`conllu_sentence`](../sig/NLP_CORPUS.md#type-conllu_sentence) | `{comments : string list, sentId : string option, text : string option, tokens : conllu_token vector}` |
| type | [`conllu_token`](../sig/NLP_CORPUS.md#type-conllu_token) | `{deprel : string option, deps : (string * string) list, feats : (string * string) list, form : string, head : int option, id : conllu_id, lemma : string option, misc : (string * string) list, upos : string option, xpos : string option}` |
| type | [`wn_pointer`](../sig/NLP_CORPUS.md#type-wn_pointer) | `{symbol : string, targetOffset : int, targetPos : wn_pos}` |
| datatype | [`wn_pos`](../sig/NLP_CORPUS.md#type-wn_pos) | `WnNoun` &#124; `WnVerb` &#124; `WnAdj` &#124; `WnAdv` |
| type | [`wn_synset`](../sig/NLP_CORPUS.md#type-wn_synset) | `{gloss : string, offset : int, pointers : wn_pointer list, pos : wn_pos, words : string list}` |
| type | [`wordnet`](../sig/NLP_CORPUS.md#type-wordnet) | *a type of its own* |
| val | [`conll2003ToDoc`](../sig/NLP_CORPUS.md#val-conll2003todoc) | `conll2003_token vector -> NlpDoc.t` |
| val | [`conlluIdToString`](../sig/NLP_CORPUS.md#val-conlluidtostring) | `conllu_id -> string` |
| val | [`conlluToDoc`](../sig/NLP_CORPUS.md#val-conllutodoc) | `conllu_sentence -> NlpDoc.t` |
| val | [`docToConllu`](../sig/NLP_CORPUS.md#val-doctoconllu) | `NlpDoc.t -> conllu_sentence list` |
| val | [`hypernyms`](../sig/NLP_CORPUS.md#val-hypernyms) | `wordnet -> wn_synset -> wn_synset list` |
| val | [`hyponyms`](../sig/NLP_CORPUS.md#val-hyponyms) | `wordnet -> wn_synset -> wn_synset list` |
| val | [`loadWordNetDir`](../sig/NLP_CORPUS.md#val-loadwordnetdir) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> wordnet` |
| val | [`loadWordNetStrings`](../sig/NLP_CORPUS.md#val-loadwordnetstrings) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> {adjData : string, adjExc : string, adjIndex : string, advData : string, advExc : string, advIndex : string, nounData : string, nounExc : string, nounIndex : string, verbData : string, verbExc : string, verbIndex : string} -> wordnet` |
| val | [`parseConll2003String`](../sig/NLP_CORPUS.md#val-parseconll2003string) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> conll2003_token vector list` |
| val | [`parseConlluString`](../sig/NLP_CORPUS.md#val-parseconllustring) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> conllu_sentence list` |
| val | [`parsePtbCorpus`](../sig/NLP_CORPUS.md#val-parseptbcorpus) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> NlpParse.tree list` |
| val | [`streamConll2003File`](../sig/NLP_CORPUS.md#val-streamconll2003file) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> (conll2003_token vector -> unit) -> unit` |
| val | [`streamConll2003Lines`](../sig/NLP_CORPUS.md#val-streamconll2003lines) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> (unit -> string option) -> (conll2003_token vector -> unit) -> unit` |
| val | [`streamConlluFile`](../sig/NLP_CORPUS.md#val-streamconllufile) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> (conllu_sentence -> unit) -> unit` |
| val | [`streamConlluLines`](../sig/NLP_CORPUS.md#val-streamconllulines) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> (unit -> string option) -> (conllu_sentence -> unit) -> unit` |
| val | [`streamJsonlFile`](../sig/NLP_CORPUS.md#val-streamjsonlfile) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> (Json.value -> unit) -> unit` |
| val | [`streamJsonlLines`](../sig/NLP_CORPUS.md#val-streamjsonllines) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> (unit -> string option) -> (Json.value -> unit) -> unit` |
| val | [`streamPtbFile`](../sig/NLP_CORPUS.md#val-streamptbfile) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> string -> (NlpParse.tree -> unit) -> unit` |
| val | [`streamTsvFile`](../sig/NLP_CORPUS.md#val-streamtsvfile) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> {hasHeader : bool} -> string -> (string list -> unit) -> unit` |
| val | [`streamTsvLines`](../sig/NLP_CORPUS.md#val-streamtsvlines) | `{maxAffixRules : int, maxBeamWidth : int, maxChartLen : int, maxCompoundDepth : int, maxDecompressedBytes : int, maxInputBytes : int, maxMerges : int, maxSuggestions : int, maxTokens : int, maxVocabSize : int} -> {hasHeader : bool} -> (unit -> string option) -> (string list -> unit) -> unit` |
| val | [`toConll2003String`](../sig/NLP_CORPUS.md#val-toconll2003string) | `conll2003_token vector list -> string` |
| val | [`toConlluString`](../sig/NLP_CORPUS.md#val-toconllustring) | `conllu_sentence list -> string` |
| val | [`toMorphyLookup`](../sig/NLP_CORPUS.md#val-tomorphylookup) | `wordnet -> {lookup : string * string -> bool}` |
| val | [`wordnetExceptions`](../sig/NLP_CORPUS.md#val-wordnetexceptions) | `wordnet -> wn_pos * string -> string list` |
| val | [`wordnetLookup`](../sig/NLP_CORPUS.md#val-wordnetlookup) | `wordnet -> wn_pos * string -> wn_synset list` |

---

<sub>Generated by runedoc from lib/nlp/nlp\_corpus.sml; do not edit.</sub>
