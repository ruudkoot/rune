# signature BPE_TOKENIZER

[NLP Tokenizers](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **BPE_TOKENIZER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/nlp/tokenizers/bpe\_tokenizer\_sig.sml](../../../../lib/nlp/tokenizers/bpe_tokenizer_sig.sml) |

## Synopsis

```sml
signature BPE_TOKENIZER
structure BpeTokenizer :> BPE_TOKENIZER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BpeTokenizer`](../str/BpeTokenizer.md) | Byte-Pair Encoding (BPE) and WordPiece subword tokenization, GPT-2 and BERT legacy loaders, and pure-SML corpus trainers (docs/plans/lib/nlp.md, M5). | [lib/nlp/tokenizers/bpe\_tokenizer.sml](../../../../lib/nlp/tokenizers/bpe_tokenizer.sml) |

Byte-Pair Encoding (BPE) and WordPiece subword tokenization, GPT-2 and BERT
legacy loaders, and pure-SML corpus trainers.

## Contents

[GPT-2 byte-level bijection](#gpt-2-byte-level-bijection) &middot;
[BPE model construction, GPT-2 loader &amp; inference](#bpe-model-construction-gpt-2-loader--inference) &middot;
[WordPiece model construction, BERT loader &amp; inference](#wordpiece-model-construction-bert-loader--inference) &middot;
[Pure-SML BPE &amp; WordPiece corpus trainers](#pure-sml-bpe--wordpiece-corpus-trainers)

## Interface

<pre>
signature BPE_TOKENIZER =
sig
  type <a href="#type-bpe_model">bpe_model</a>
  type <a href="#type-wordpiece_model">wordpiece_model</a>
  type <a href="#type-token_span">token_span</a> = {
    <a href="#fld-token_span.id">id</a> : int,
    <a href="#fld-token_span.token">token</a> : string,
    <a href="#fld-token_span.startbyte">startByte</a> : int,
    <a href="#fld-token_span.endbyte">endByte</a> : int
  }
  type <a href="#type-bpe_config">bpe_config</a> = {
    <a href="#fld-bpe_config.vocab">vocab</a> : (string * int) list,
    <a href="#fld-bpe_config.merges">merges</a> : (string * string) list,
    <a href="#fld-bpe_config.unktoken">unkToken</a> : string option,
    <a href="#fld-bpe_config.continuingsubwordprefix">continuingSubwordPrefix</a> : string option,
    <a href="#fld-bpe_config.endofwordsuffix">endOfWordSuffix</a> : string option,
    <a href="#fld-bpe_config.fuseunk">fuseUnk</a> : bool,
    <a href="#fld-bpe_config.bytefallback">byteFallback</a> : bool,
    <a href="#fld-bpe_config.dropout">dropout</a> : real option,
    <a href="#fld-bpe_config.ignoremerges">ignoreMerges</a> : bool
  }
  type <a href="#type-wordpiece_config">wordpiece_config</a> = {
    <a href="#fld-wordpiece_config.vocab">vocab</a> : (string * int) list,
    <a href="#fld-wordpiece_config.unktoken">unkToken</a> : string,
    <a href="#fld-wordpiece_config.continuingsubwordprefix">continuingSubwordPrefix</a> : string,
    <a href="#fld-wordpiece_config.maxinputcharsperword">maxInputCharsPerWord</a> : int
  }
  val <a href="#val-bytestounicode">bytesToUnicode</a> : unit -&gt; (int * string) vector
  val <a href="#val-bytetounicodescalar">byteToUnicodeScalar</a> : int -&gt; int
  val <a href="#val-unicodescalartobyte">unicodeScalarToByte</a> : int -&gt; int option
  val <a href="#val-bytelevelencode">byteLevelEncode</a> : string -&gt; string
  val <a href="#val-byteleveldecode">byteLevelDecode</a> : string -&gt; string
  val <a href="#val-newbpe">newBpe</a> : NlpLimits.t -&gt; bpe_config -&gt; bpe_model
  val <a href="#val-fromgpt2strings">fromGpt2Strings</a> : NlpLimits.t -&gt; {<a href="#fld-fromgpt2strings.vocabjson">vocabJson</a> : string, <a href="#fld-fromgpt2strings.mergestxt">mergesTxt</a> : string} -&gt; bpe_model
  val <a href="#val-withbpedropout">withBpeDropout</a> : bpe_model * real option -&gt; bpe_model
  val <a href="#val-vocabsize">vocabSize</a> : bpe_model -&gt; int
  val <a href="#val-tokentoid">tokenToId</a> : bpe_model * string -&gt; int option
  val <a href="#val-idtotoken">idToToken</a> : bpe_model * int -&gt; string option
  val <a href="#val-bpeconfig">bpeConfig</a> : bpe_model -&gt; bpe_config
  val <a href="#val-encodebpe">encodeBpe</a> : bpe_model -&gt; string -&gt; int list
  val <a href="#val-encodebpesample">encodeBpeSample</a> : bpe_model * Word64.word -&gt; string -&gt; int list
  val <a href="#val-encodebpewithoffsets">encodeBpeWithOffsets</a> : bpe_model -&gt; string -&gt; token_span list
  val <a href="#val-encodebpesamplewithoffsets">encodeBpeSampleWithOffsets</a> : bpe_model * Word64.word -&gt; string -&gt; token_span list
  val <a href="#val-decodebpe">decodeBpe</a> : bpe_model -&gt; int list -&gt; string
  val <a href="#val-newwordpiece">newWordPiece</a> : NlpLimits.t -&gt; wordpiece_config -&gt; wordpiece_model
  val <a href="#val-frombertvocabstring">fromBertVocabString</a> : NlpLimits.t -&gt; string -&gt; wordpiece_model
  val <a href="#val-wordpiecevocabsize">wordPieceVocabSize</a> : wordpiece_model -&gt; int
  val <a href="#val-wordpiecetokentoid">wordPieceTokenToId</a> : wordpiece_model * string -&gt; int option
  val <a href="#val-wordpieceidtotoken">wordPieceIdToToken</a> : wordpiece_model * int -&gt; string option
  val <a href="#val-wordpiececonfig">wordPieceConfig</a> : wordpiece_model -&gt; wordpiece_config
  val <a href="#val-encodewordpiece">encodeWordPiece</a> : wordpiece_model -&gt; string -&gt; int list
  val <a href="#val-encodewordpiecewithoffsets">encodeWordPieceWithOffsets</a> : wordpiece_model -&gt; string -&gt; token_span list
  val <a href="#val-decodewordpiece">decodeWordPiece</a> : wordpiece_model -&gt; int list -&gt; string
  val <a href="#val-trainbpe">trainBpe</a> : NlpLimits.t -&gt; {
    <a href="#fld-trainbpe.vocabsize">vocabSize</a> : int,
    <a href="#fld-trainbpe.minfrequency">minFrequency</a> : int,
    <a href="#fld-trainbpe.specialtokens">specialTokens</a> : string list,
    <a href="#fld-trainbpe.continuingsubwordprefix">continuingSubwordPrefix</a> : string option,
    <a href="#fld-trainbpe.endofwordsuffix">endOfWordSuffix</a> : string option,
    <a href="#fld-trainbpe.bytelevel">byteLevel</a> : bool,
    <a href="#fld-trainbpe.unktoken">unkToken</a> : string option
  } -&gt; string list -&gt; bpe_model
  val <a href="#val-trainwordpiece">trainWordPiece</a> : NlpLimits.t -&gt; {
    <a href="#fld-trainwordpiece.vocabsize">vocabSize</a> : int,
    <a href="#fld-trainwordpiece.minfrequency">minFrequency</a> : int,
    <a href="#fld-trainwordpiece.specialtokens">specialTokens</a> : string list,
    <a href="#fld-trainwordpiece.continuingsubwordprefix">continuingSubwordPrefix</a> : string,
    <a href="#fld-trainwordpiece.unktoken">unkToken</a> : string,
    <a href="#fld-trainwordpiece.maxinputcharsperword">maxInputCharsPerWord</a> : int
  } -&gt; string list -&gt; wordpiece_model
end
</pre>

### <a name="type-bpe_model"></a>`bpe_model`

```sml
type bpe_model
```

Compiled Byte-Pair Encoding model with priority-queue merge ranking.

### <a name="type-wordpiece_model"></a>`wordpiece_model`

```sml
type wordpiece_model
```

Compiled WordPiece model with greedy longest-match subword segmentation.

### <a name="type-token_span"></a>`token_span`

```sml
type token_span = {
  id : int,
  token : string,
  startByte : int,
  endByte : int
}
```

Encoded subword token with its 0-based UTF-8 byte span inside the input piece.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-token_span.id"></a>`id` | `int` |  |
| <a name="fld-token_span.token"></a>`token` | `string` |  |
| <a name="fld-token_span.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-token_span.endbyte"></a>`endByte` | `int` |  |

### <a name="type-bpe_config"></a>`bpe_config`

```sml
type bpe_config = {
  vocab : (string * int) list,
  merges : (string * string) list,
  unkToken : string option,
  continuingSubwordPrefix : string option,
  endOfWordSuffix : string option,
  fuseUnk : bool,
  byteFallback : bool,
  dropout : real option,
  ignoreMerges : bool
}
```

Configuration record describing a BPE vocabulary, ordered merges, and flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bpe_config.vocab"></a>`vocab` | `(string * int) list` |  |
| <a name="fld-bpe_config.merges"></a>`merges` | `(string * string) list` |  |
| <a name="fld-bpe_config.unktoken"></a>`unkToken` | `string option` |  |
| <a name="fld-bpe_config.continuingsubwordprefix"></a>`continuingSubwordPrefix` | `string option` |  |
| <a name="fld-bpe_config.endofwordsuffix"></a>`endOfWordSuffix` | `string option` |  |
| <a name="fld-bpe_config.fuseunk"></a>`fuseUnk` | `bool` |  |
| <a name="fld-bpe_config.bytefallback"></a>`byteFallback` | `bool` |  |
| <a name="fld-bpe_config.dropout"></a>`dropout` | `real option` |  |
| <a name="fld-bpe_config.ignoremerges"></a>`ignoreMerges` | `bool` |  |

### <a name="type-wordpiece_config"></a>`wordpiece_config`

```sml
type wordpiece_config = {
  vocab : (string * int) list,
  unkToken : string,
  continuingSubwordPrefix : string,
  maxInputCharsPerWord : int
}
```

Configuration record describing a WordPiece vocabulary and segmentation options.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wordpiece_config.vocab"></a>`vocab` | `(string * int) list` |  |
| <a name="fld-wordpiece_config.unktoken"></a>`unkToken` | `string` |  |
| <a name="fld-wordpiece_config.continuingsubwordprefix"></a>`continuingSubwordPrefix` | `string` |  |
| <a name="fld-wordpiece_config.maxinputcharsperword"></a>`maxInputCharsPerWord` | `int` |  |

## GPT-2 byte-level bijection

### <a name="val-bytestounicode"></a>`bytesToUnicode`

```sml
val bytesToUnicode : unit -> (int * string) vector
```

`bytesToUnicode ()` returns the 256-entry GPT-2 bijection mapping bytes `0..255` to UTF-8 strings.

**Example** `Vector.length (BpeTokenizer.bytesToUnicode ()) = 256`

### <a name="val-bytetounicodescalar"></a>`byteToUnicodeScalar`

```sml
val byteToUnicodeScalar : int -> int
```

`byteToUnicodeScalar b` maps raw byte `b` in `0..255` to its GPT-2 printable Unicode scalar.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `b < 0` or `b > 255`.

**Example** `BpeTokenizer.byteToUnicodeScalar 0x20 = 0x120 andalso BpeTokenizer.byteToUnicodeScalar 0x41 = 0x41`

### <a name="val-unicodescalartobyte"></a>`unicodeScalarToByte`

```sml
val unicodeScalarToByte : int -> int option
```

`unicodeScalarToByte cp` returns `SOME b` if scalar `cp` is in the GPT-2 byte range, or `NONE`.

**Example** `BpeTokenizer.unicodeScalarToByte 0x120 = SOME 0x20 andalso BpeTokenizer.unicodeScalarToByte 0x20AC = NONE`

### <a name="val-bytelevelencode"></a>`byteLevelEncode`

```sml
val byteLevelEncode : string -> string
```

`byteLevelEncode s` encodes raw bytes of `s` using the GPT-2 byte-to-Unicode bijection.

**Example** `BpeTokenizer.byteLevelEncode " a" = "\196\160a"`

### <a name="val-byteleveldecode"></a>`byteLevelDecode`

```sml
val byteLevelDecode : string -> string
```

`byteLevelDecode s` decodes a GPT-2 byte-level UTF-8 string back to raw bytes.

**Example** `BpeTokenizer.byteLevelDecode (BpeTokenizer.byteLevelEncode "hello world!") = "hello world!"`

## BPE model construction, GPT-2 loader &amp; inference

### <a name="val-newbpe"></a>`newBpe`

```sml
val newBpe : NlpLimits.t -> bpe_config -> bpe_model
```

`newBpe limits cfg` compiles a BPE model from `cfg` while enforcing `limits`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if vocab or merges exceed `limits`,
or `Vocab` on duplicate/negative IDs or missing `unkToken`.

### <a name="val-fromgpt2strings"></a>`fromGpt2Strings`

```sml
val fromGpt2Strings : NlpLimits.t -> {vocabJson : string, mergesTxt : string} -> bpe_model
```

`fromGpt2Strings limits {vocabJson, mergesTxt}` parses legacy GPT-2 vocab.json and merges.txt.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded`, `Format`, or `Vocab` on invalid inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromgpt2strings.vocabjson"></a>`vocabJson` | `string` |  |
| <a name="fld-fromgpt2strings.mergestxt"></a>`mergesTxt` | `string` |  |

### <a name="val-withbpedropout"></a>`withBpeDropout`

```sml
val withBpeDropout : bpe_model * real option -> bpe_model
```

`withBpeDropout (m, p)` returns a copy of `m` with BPE dropout probability set to `p`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `p` is `SOME r` outside `[0.0, 1.0)`.

### <a name="val-vocabsize"></a>`vocabSize`

```sml
val vocabSize : bpe_model -> int
```

`vocabSize m` returns the number of entries in `m`'s vocabulary.

### <a name="val-tokentoid"></a>`tokenToId`

```sml
val tokenToId : bpe_model * string -> int option
```

`tokenToId (m, tok)` returns `SOME id` if `tok` exists in `m`, or `NONE`.

### <a name="val-idtotoken"></a>`idToToken`

```sml
val idToToken : bpe_model * int -> string option
```

`idToToken (m, id)` returns `SOME tok` if `id` exists in `m`, or `NONE`.

### <a name="val-bpeconfig"></a>`bpeConfig`

```sml
val bpeConfig : bpe_model -> bpe_config
```

`bpeConfig m` returns the normalized configuration record of `m`.

### <a name="val-encodebpe"></a>`encodeBpe`

```sml
val encodeBpe : bpe_model -> string -> int list
```

`encodeBpe m s` encodes pre-tokenized string `s` into BPE token IDs in O(n log n) time.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if an unknown symbol lacks `unkToken`.

### <a name="val-encodebpesample"></a>`encodeBpeSample`

```sml
val encodeBpeSample : bpe_model * Word64.word -> string -> int list
```

`encodeBpeSample (m, seed) s` encodes `s` using `seed` for SplitMix64 BPE dropout.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if an unknown symbol lacks `unkToken`.

### <a name="val-encodebpewithoffsets"></a>`encodeBpeWithOffsets`

```sml
val encodeBpeWithOffsets : bpe_model -> string -> token_span list
```

`encodeBpeWithOffsets m s` encodes `s` and returns token IDs, strings, and byte spans.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if an unknown symbol lacks `unkToken`.

### <a name="val-encodebpesamplewithoffsets"></a>`encodeBpeSampleWithOffsets`

```sml
val encodeBpeSampleWithOffsets : bpe_model * Word64.word -> string -> token_span list
```

`encodeBpeSampleWithOffsets (m, seed) s` encodes `s` with dropout `seed` and byte spans.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if an unknown symbol lacks `unkToken`.

### <a name="val-decodebpe"></a>`decodeBpe`

```sml
val decodeBpe : bpe_model -> int list -> string
```

`decodeBpe m ids` concatenates the token strings for `ids` in `m`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if any ID in `ids` is not in `m`.

## WordPiece model construction, BERT loader &amp; inference

### <a name="val-newwordpiece"></a>`newWordPiece`

```sml
val newWordPiece : NlpLimits.t -> wordpiece_config -> wordpiece_model
```

`newWordPiece limits cfg` compiles a WordPiece model from `cfg` while enforcing `limits`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded` or `Vocab` on invalid vocab or `unkToken`.

### <a name="val-frombertvocabstring"></a>`fromBertVocabString`

```sml
val fromBertVocabString : NlpLimits.t -> string -> wordpiece_model
```

`fromBertVocabString limits vocabTxt` parses a newline-delimited BERT vocab.txt string.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded` or `Vocab` if `vocabTxt` exceeds `limits` or lacks `[UNK]`.

### <a name="val-wordpiecevocabsize"></a>`wordPieceVocabSize`

```sml
val wordPieceVocabSize : wordpiece_model -> int
```

`wordPieceVocabSize m` returns the number of entries in `m`'s vocabulary.

### <a name="val-wordpiecetokentoid"></a>`wordPieceTokenToId`

```sml
val wordPieceTokenToId : wordpiece_model * string -> int option
```

`wordPieceTokenToId (m, tok)` returns `SOME id` if `tok` exists in `m`, or `NONE`.

### <a name="val-wordpieceidtotoken"></a>`wordPieceIdToToken`

```sml
val wordPieceIdToToken : wordpiece_model * int -> string option
```

`wordPieceIdToToken (m, id)` returns `SOME tok` if `id` exists in `m`, or `NONE`.

### <a name="val-wordpiececonfig"></a>`wordPieceConfig`

```sml
val wordPieceConfig : wordpiece_model -> wordpiece_config
```

`wordPieceConfig m` returns the configuration record of `m`.

### <a name="val-encodewordpiece"></a>`encodeWordPiece`

```sml
val encodeWordPiece : wordpiece_model -> string -> int list
```

`encodeWordPiece m word` encodes a single pre-tokenized word via greedy longest-match WordPiece.

**Example** `let val m = BpeTokenizer.fromBertVocabString NlpLimits.strict "[UNK]\nplay\n##ing\n" in BpeTokenizer.encodeWordPiece m "playing" = [1, 2] end`

### <a name="val-encodewordpiecewithoffsets"></a>`encodeWordPieceWithOffsets`

```sml
val encodeWordPieceWithOffsets : wordpiece_model -> string -> token_span list
```

`encodeWordPieceWithOffsets m word` encodes `word` via WordPiece with local UTF-8 byte spans.

### <a name="val-decodewordpiece"></a>`decodeWordPiece`

```sml
val decodeWordPiece : wordpiece_model -> int list -> string
```

`decodeWordPiece m ids` joins WordPiece token strings and strips `continuingSubwordPrefix`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Vocab` if any ID in `ids` is not in `m`.

## Pure-SML BPE &amp; WordPiece corpus trainers

### <a name="val-trainbpe"></a>`trainBpe`

```sml
val trainBpe : NlpLimits.t -> {
  vocabSize : int,
  minFrequency : int,
  specialTokens : string list,
  continuingSubwordPrefix : string option,
  endOfWordSuffix : string option,
  byteLevel : bool,
  unkToken : string option
} -> string list -> bpe_model
```

`trainBpe limits opts corpus` trains a BPE model on `corpus` using an inverted pair index.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded` or `Format` on invalid caps or training parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trainbpe.vocabsize"></a>`vocabSize` | `int` |  |
| <a name="fld-trainbpe.minfrequency"></a>`minFrequency` | `int` |  |
| <a name="fld-trainbpe.specialtokens"></a>`specialTokens` | `string list` |  |
| <a name="fld-trainbpe.continuingsubwordprefix"></a>`continuingSubwordPrefix` | `string option` |  |
| <a name="fld-trainbpe.endofwordsuffix"></a>`endOfWordSuffix` | `string option` |  |
| <a name="fld-trainbpe.bytelevel"></a>`byteLevel` | `bool` |  |
| <a name="fld-trainbpe.unktoken"></a>`unkToken` | `string option` |  |

### <a name="val-trainwordpiece"></a>`trainWordPiece`

```sml
val trainWordPiece : NlpLimits.t -> {
  vocabSize : int,
  minFrequency : int,
  specialTokens : string list,
  continuingSubwordPrefix : string,
  unkToken : string,
  maxInputCharsPerWord : int
} -> string list -> wordpiece_model
```

`trainWordPiece limits opts corpus` trains a WordPiece model maximizing `freq(ab)/(freq(a)*freq(b))`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `LimitExceeded` or `Format` on invalid caps or training parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trainwordpiece.vocabsize"></a>`vocabSize` | `int` |  |
| <a name="fld-trainwordpiece.minfrequency"></a>`minFrequency` | `int` |  |
| <a name="fld-trainwordpiece.specialtokens"></a>`specialTokens` | `string list` |  |
| <a name="fld-trainwordpiece.continuingsubwordprefix"></a>`continuingSubwordPrefix` | `string` |  |
| <a name="fld-trainwordpiece.unktoken"></a>`unkToken` | `string` |  |
| <a name="fld-trainwordpiece.maxinputcharsperword"></a>`maxInputCharsPerWord` | `int` |  |

## See also

[`TOKENIZER`](../sig/TOKENIZER.md), `NLP_LIMITS`, `NLP_ERROR`

---

<sub>Generated by runedoc from lib/nlp/tokenizers/bpe\_tokenizer\_sig.sml; do not edit.</sub>
