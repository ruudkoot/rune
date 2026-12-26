# signature SENTENCE_PIECE

[NLP Tokenizers](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **SENTENCE_PIECE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/nlp/tokenizers/sentence\_piece\_sig.sml](../../../../lib/nlp/tokenizers/sentence_piece_sig.sml) |

## Synopsis

```sml
signature SENTENCE_PIECE
structure SentencePiece :> SENTENCE_PIECE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SentencePiece`](../str/SentencePiece.md) | Pure-SML SentencePiece `.model` protobuf codec, Unigram Viterbi &amp; FFBS sampler, and SA-IS seeded Unigram EM trainer (docs/plans/lib/nlp.md, M6). | [lib/nlp/tokenizers/sentence\_piece.sml](../../../../lib/nlp/tokenizers/sentence_piece.sml) |

Pure-SML SentencePiece `.model` protobuf codec, Unigram Viterbi &amp; subword
regularization sampler, and SA-IS seeded Unigram EM trainer.

## Interface

<pre>
signature SENTENCE_PIECE =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-model_type">model_type</a> =
      <a href="#con-unigram">Unigram</a>
    | <a href="#con-bpe">Bpe</a>
    | <a href="#con-word">Word</a>
    | <a href="#con-char">Char</a>
  val <a href="#val-frommodelbytes">fromModelBytes</a> : NlpLimits.t -&gt; Word8Vector.vector -&gt; t
  val <a href="#val-frommodelfile">fromModelFile</a> : NlpLimits.t -&gt; string -&gt; t
  val <a href="#val-tomodelbytes">toModelBytes</a> : t -&gt; Word8Vector.vector
  val <a href="#val-modeltype">modelType</a> : t -&gt; model_type
  val <a href="#val-vocabsize">vocabSize</a> : t -&gt; int
  val <a href="#val-piecetoid">pieceToId</a> : t * string -&gt; int option
  val <a href="#val-idtopiece">idToPiece</a> : t * int -&gt; string option
  val <a href="#val-encodeids">encodeIds</a> : t -&gt; string -&gt; int vector
  val <a href="#val-encodepieces">encodePieces</a> : t -&gt; string -&gt; string vector
  val <a href="#val-encodesample">encodeSample</a> :
    t -&gt; {<a href="#fld-encodesample.nbestsize">nbestSize</a> : int, <a href="#fld-encodesample.alpha">alpha</a> : real, <a href="#fld-encodesample.seed">seed</a> : Word64.word} -&gt; string -&gt; int vector
  val <a href="#val-decodeids">decodeIds</a> : t -&gt; int vector -&gt; string
  val <a href="#val-totokenizer">toTokenizer</a> : t -&gt; Tokenizer.t
  val <a href="#val-trainunigram">trainUnigram</a> : {
    <a href="#fld-trainunigram.vocabsize">vocabSize</a> : int,
    <a href="#fld-trainunigram.seedmultiplier">seedMultiplier</a> : int,
    <a href="#fld-trainunigram.shrinkingfactor">shrinkingFactor</a> : real,
    <a href="#fld-trainunigram.numsubiterations">numSubIterations</a> : int,
    <a href="#fld-trainunigram.charactercoverage">characterCoverage</a> : real,
    <a href="#fld-trainunigram.unktoken">unkToken</a> : string,
    <a href="#fld-trainunigram.specialtokens">specialTokens</a> : string list
  } -&gt; string list -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled SentencePiece model holding vocabulary, scores, and normalizer specs.

### <a name="type-model_type"></a>`model_type`

```sml
datatype model_type =
    Unigram
  | Bpe
  | Word
  | Char
```

Subword segmentation algorithm configured in SentencePiece `TrainerSpec`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unigram"></a>`Unigram` |  | Unigram language model with Viterbi and EM training. |
| <a name="con-bpe"></a>`Bpe` |  | Byte-Pair Encoding guided by piece merge scores. |
| <a name="con-word"></a>`Word` |  | Whitespace-delimited whole-word lookup. |
| <a name="con-char"></a>`Char` |  | Scalar character-level segmentation. |

### <a name="val-frommodelbytes"></a>`fromModelBytes`

```sml
val fromModelBytes : NlpLimits.t -> Word8Vector.vector -> t
```

`fromModelBytes limits bytes` decodes a serialized SentencePiece `.model` protobuf under `limits`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format`, `LimitExceeded`, or `Model` on malformed protobuf,
overlong varints, cyclic `precompiled_charsmap`, or exceeded caps.

### <a name="val-frommodelfile"></a>`fromModelFile`

```sml
val fromModelFile : NlpLimits.t -> string -> t
```

`fromModelFile limits path` reads and decodes a SentencePiece `.model` file under `limits`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded` or `Format` on I/O limits or invalid data.

### <a name="val-tomodelbytes"></a>`toModelBytes`

```sml
val toModelBytes : t -> Word8Vector.vector
```

`toModelBytes sp` serializes `sp` as a canonical SentencePiece `.model` protobuf payload.

### <a name="val-modeltype"></a>`modelType`

```sml
val modelType : t -> model_type
```

`modelType sp` returns the [`model_type`](#type-model_type) declared by `sp`.

### <a name="val-vocabsize"></a>`vocabSize`

```sml
val vocabSize : t -> int
```

`vocabSize sp` returns the number of pieces in `sp`'s vocabulary.

### <a name="val-piecetoid"></a>`pieceToId`

```sml
val pieceToId : t * string -> int option
```

`pieceToId (sp, piece)` returns `SOME id` if `piece` is in `sp`'s vocabulary, or `NONE`.

### <a name="val-idtopiece"></a>`idToPiece`

```sml
val idToPiece : t * int -> string option
```

`idToPiece (sp, id)` returns `SOME piece` if `id` is a valid piece index in `sp`, or `NONE`.

### <a name="val-encodeids"></a>`encodeIds`

```sml
val encodeIds : t -> string -> int vector
```

`encodeIds sp text` normalizes and segments `text` into SentencePiece token IDs.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, normalization, or missing `unk` errors.

### <a name="val-encodepieces"></a>`encodePieces`

```sml
val encodePieces : t -> string -> string vector
```

`encodePieces sp text` normalizes and segments `text` into SentencePiece piece strings.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) on limit, normalization, or missing `unk` errors.

### <a name="val-encodesample"></a>`encodeSample`

```sml
val encodeSample :
  t -> {nbestSize : int, alpha : real, seed : Word64.word} -> string -> int vector
```

`encodeSample sp {nbestSize, alpha, seed} text` samples a segmentation using SplitMix64 `seed`.

When `nbestSize = 1`, returns the Viterbi 1-best path; when `nbestSize <= 0`, runs
Forward-Filtering Backward-Sampling (FFBS) over the full lattice; when `nbestSize > 1`,
samples from top `nbestSize` A\* derivations with temperature `alpha`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `alpha < 0.0` or NaN, or on encoding errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodesample.nbestsize"></a>`nbestSize` | `int` |  |
| <a name="fld-encodesample.alpha"></a>`alpha` | `real` |  |
| <a name="fld-encodesample.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-decodeids"></a>`decodeIds`

```sml
val decodeIds : t -> int vector -> string
```

`decodeIds sp ids` decodes `ids` back to UTF-8 text, handling byte-fallback `<0xXX>` tokens.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if any ID in `ids` is out of bounds.

### <a name="val-totokenizer"></a>`toTokenizer`

```sml
val toTokenizer : t -> Tokenizer.t
```

`toTokenizer sp` converts `sp` into an equivalent HuggingFace-compatible [`Tokenizer.t`](../sig/TOKENIZER.md#type-t).

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) if the resulting pipeline violates [`Tokenizer`](../str/Tokenizer.md) validation.

### <a name="val-trainunigram"></a>`trainUnigram`

```sml
val trainUnigram : {
  vocabSize : int,
  seedMultiplier : int,
  shrinkingFactor : real,
  numSubIterations : int,
  characterCoverage : real,
  unkToken : string,
  specialTokens : string list
} -> string list -> t
```

`trainUnigram opts corpus` trains a Unigram SentencePiece model via SA-IS seeding and EM pruning.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format`, `Vocab`, or `LimitExceeded` on invalid options or caps.

**Example** `let val sp = SentencePiece.trainUnigram {vocabSize = 32, seedMultiplier = 4, shrinkingFactor = 0.75, numSubIterations = 2, characterCoverage = 1.0, unkToken = "<unk>", specialTokens = ["<s>", "</s>"]} ["hello world hello", "world hello there"] in SentencePiece.vocabSize sp <= 32 andalso SentencePiece.decodeIds sp (SentencePiece.encodeIds sp "hello world") = "hello world" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trainunigram.vocabsize"></a>`vocabSize` | `int` |  |
| <a name="fld-trainunigram.seedmultiplier"></a>`seedMultiplier` | `int` |  |
| <a name="fld-trainunigram.shrinkingfactor"></a>`shrinkingFactor` | `real` |  |
| <a name="fld-trainunigram.numsubiterations"></a>`numSubIterations` | `int` |  |
| <a name="fld-trainunigram.charactercoverage"></a>`characterCoverage` | `real` |  |
| <a name="fld-trainunigram.unktoken"></a>`unkToken` | `string` |  |
| <a name="fld-trainunigram.specialtokens"></a>`specialTokens` | `string list` |  |

## See also

[`TOKENIZER`](../sig/TOKENIZER.md), `NLP_TRIE`, `NLP_LIMITS`, `NLP_ERROR`

---

<sub>Generated by runedoc from lib/nlp/tokenizers/sentence\_piece\_sig.sml; do not edit.</sub>
