# signature NLP_TAG

[Natural Language Processing](../README.md) &rsaquo; Machine learning and NLP &rsaquo; **NLP_TAG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_tag\_sig.sml](../../../../lib/nlp/nlp_tag_sig.sml) |

## Synopsis

```sml
signature NLP_TAG
structure NlpTag :> NLP_TAG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpTag`](../str/NlpTag.md) | Sequence labeling for POS tagging and NER: BIO/BILOU/IOBES span codecs, Averaged Structured Perceptron, HMM, First-Order Linear-Chain CRF with self-contained L-BFGS + L2, and Aho-Corasick / PcreLite entity matchers (docs/plans/lib/nlp.md, M10). | [lib/nlp/nlp\_tag.sml](../../../../lib/nlp/nlp_tag.sml) |

Sequence labeling for POS tagging, NER, and rule-based entity matching.

Provides BIO/BILOU/IOBES span codecs, Averaged Structured Perceptron, HMM,
First-Order Linear-Chain CRF with L-BFGS + L2 regularization, and
Aho-Corasick / PcreLite entity matchers.

## Interface

<pre>
signature NLP_TAG =
sig
  datatype <a href="#type-scheme">scheme</a> =
      <a href="#con-bio">BIO</a>
    | <a href="#con-bilou">BILOU</a>
    | <a href="#con-iobes">IOBES</a>
  type <a href="#type-entity_span">entity_span</a> = {
    <a href="#fld-entity_span.label">label</a> : string,
    <a href="#fld-entity_span.starttoken">startToken</a> : int,
    <a href="#fld-entity_span.endtoken">endToken</a> : int
  }
  type <a href="#type-entity_match">entity_match</a> = {
    <a href="#fld-entity_match.label">label</a> : string,
    <a href="#fld-entity_match.text">text</a> : string,
    <a href="#fld-entity_match.span">span</a> : NlpSpan.byte_span
  }
  type <a href="#type-gazetteer_options">gazetteer_options</a> = {
    <a href="#fld-gazetteer_options.casesensitive">caseSensitive</a> : bool,
    <a href="#fld-gazetteer_options.tokenboundary">tokenBoundary</a> : bool
  }
  type <a href="#type-perceptron_model">perceptron_model</a>
  type <a href="#type-hmm_model">hmm_model</a>
  type <a href="#type-crf_model">crf_model</a>
  type <a href="#type-gazetteer">gazetteer</a>
  val <a href="#val-upostags">uposTags</a> : string list
  val <a href="#val-ptbtags">ptbTags</a> : string list
  val <a href="#val-decodeentities">decodeEntities</a> : scheme -&gt; string vector -&gt; entity_span list
  val <a href="#val-encodeentities">encodeEntities</a> : scheme -&gt; int -&gt; entity_span list -&gt; string vector
  val <a href="#val-trainperceptron">trainPerceptron</a> : {<a href="#fld-trainperceptron.epochs">epochs</a> : int, <a href="#fld-trainperceptron.seed">seed</a> : Word64.word} -&gt; (string vector * string vector) list -&gt; perceptron_model
  val <a href="#val-tagperceptron">tagPerceptron</a> : perceptron_model -&gt; string vector -&gt; string vector
  val <a href="#val-saveperceptronjson">savePerceptronJson</a> : perceptron_model -&gt; string
  val <a href="#val-loadperceptronjson">loadPerceptronJson</a> : NlpLimits.t -&gt; string -&gt; perceptron_model
  val <a href="#val-trainhmm">trainHmm</a> : {<a href="#fld-trainhmm.smoothing">smoothing</a> : real} -&gt; (string vector * string vector) list -&gt; hmm_model
  val <a href="#val-taghmm">tagHmm</a> : hmm_model -&gt; string vector -&gt; string vector
  val <a href="#val-savehmmjson">saveHmmJson</a> : hmm_model -&gt; string
  val <a href="#val-loadhmmjson">loadHmmJson</a> : NlpLimits.t -&gt; string -&gt; hmm_model
  val <a href="#val-traincrf">trainCrf</a> : {<a href="#fld-traincrf.l2">l2</a> : real, <a href="#fld-traincrf.maxiter">maxIter</a> : int} -&gt; (string vector * string vector) list -&gt; crf_model
  val <a href="#val-tagcrf">tagCrf</a> : crf_model -&gt; string vector -&gt; string vector
  val <a href="#val-savecrfjson">saveCrfJson</a> : crf_model -&gt; string
  val <a href="#val-loadcrfjson">loadCrfJson</a> : NlpLimits.t -&gt; string -&gt; crf_model
  val <a href="#val-buildgazetteer">buildGazetteer</a> : gazetteer_options -&gt; (string * string) list -&gt; gazetteer
  val <a href="#val-matchgazetteer">matchGazetteer</a> : gazetteer -&gt; string -&gt; entity_match list
  val <a href="#val-regexmatcher">regexMatcher</a> : (string * string) list -&gt; string -&gt; entity_match list
end
</pre>

### <a name="type-scheme"></a>`scheme`

```sml
datatype scheme =
    BIO
  | BILOU
  | IOBES
```

Entity chunking tag scheme.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bio"></a>`BIO` |  | Beginning, Inside, Outside (`B-`, `I-`, `O`). |
| <a name="con-bilou"></a>`BILOU` |  | Beginning, Inside, Last, Outside, Unit (`B-`, `I-`, `L-`, `O`, `U-`). |
| <a name="con-iobes"></a>`IOBES` |  | Inside, Outside, Beginning, End, Single (`I-`, `O`, `B-`, `E-`, `S-`). |

### <a name="type-entity_span"></a>`entity_span`

```sml
type entity_span = {
  label : string,
  startToken : int,
  endToken : int
}
```

Decoded entity mention over a half-open token interval `[startToken, endToken)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entity_span.label"></a>`label` | `string` |  |
| <a name="fld-entity_span.starttoken"></a>`startToken` | `int` |  |
| <a name="fld-entity_span.endtoken"></a>`endToken` | `int` |  |

### <a name="type-entity_match"></a>`entity_match`

```sml
type entity_match = {
  label : string,
  text : string,
  span : NlpSpan.byte_span
}
```

Rule- or gazetteer-matched entity mention aligned to a UTF-8 byte span.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entity_match.label"></a>`label` | `string` |  |
| <a name="fld-entity_match.text"></a>`text` | `string` |  |
| <a name="fld-entity_match.span"></a>`span` | `NlpSpan.byte_span` |  |

### <a name="type-gazetteer_options"></a>`gazetteer_options`

```sml
type gazetteer_options = {
  caseSensitive : bool,
  tokenBoundary : bool
}
```

Configuration for building a gazetteer entity matcher.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gazetteer_options.casesensitive"></a>`caseSensitive` | `bool` |  |
| <a name="fld-gazetteer_options.tokenboundary"></a>`tokenBoundary` | `bool` |  |

### <a name="type-perceptron_model"></a>`perceptron_model`

```sml
type perceptron_model
```

Trainable first-order Averaged Structured Perceptron sequence tagger.

### <a name="type-hmm_model"></a>`hmm_model`

```sml
type hmm_model
```

Trainable first-order Hidden Markov Model sequence tagger.

### <a name="type-crf_model"></a>`crf_model`

```sml
type crf_model
```

Trainable first-order Linear-Chain Conditional Random Field sequence tagger.

### <a name="type-gazetteer"></a>`gazetteer`

```sml
type gazetteer
```

Compiled Aho-Corasick gazetteer entity matcher.

### <a name="val-upostags"></a>`uposTags`

```sml
val uposTags : string list
```

The 17 Universal Dependencies v2 universal POS tags in ascending order.

**Example** `List.length NlpTag.uposTags = 17 andalso List.exists (fn t => t = "NOUN") NlpTag.uposTags`

### <a name="val-ptbtags"></a>`ptbTags`

```sml
val ptbTags : string list
```

The 45 Penn Treebank POS tags in ascending order.

**Example** `List.length NlpTag.ptbTags = 45 andalso List.exists (fn t => t = "NNP") NlpTag.ptbTags`

### <a name="val-decodeentities"></a>`decodeEntities`

```sml
val decodeEntities : scheme -> string vector -> entity_span list
```

`decodeEntities scheme tags` extracts `[startToken, endToken)` entity spans
from chunk `tags` encoded under `scheme`.

**Example** `NlpTag.decodeEntities NlpTag.BIO (Vector.fromList ["B-PER", "I-PER", "O"]) = [{label = "PER", startToken = 0, endToken = 2}]`

### <a name="val-encodeentities"></a>`encodeEntities`

```sml
val encodeEntities : scheme -> int -> entity_span list -> string vector
```

`encodeEntities scheme numTokens spans` encodes non-overlapping `spans`
into a length-`numTokens` tag vector under `scheme`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` on out-of-bounds, empty-label, or
overlapping spans, and `LimitExceeded` if `numTokens` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `NlpTag.encodeEntities NlpTag.BILOU 2 [{label = "LOC", startToken = 0, endToken = 1}] = Vector.fromList ["U-LOC", "O"]`

### <a name="val-trainperceptron"></a>`trainPerceptron`

```sml
val trainPerceptron : {epochs : int, seed : Word64.word} -> (string vector * string vector) list -> perceptron_model
```

`trainPerceptron opts corpus` trains an Averaged Structured Perceptron
over `(tokens, tags)` pairs using `epochs` and SplitMix64 `seed`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `epochs < 1`, `corpus` has no
tokens, or any pair has mismatched lengths, and `LimitExceeded` if limits are exceeded.

**Example** `let val m = NlpTag.trainPerceptron {epochs = 3, seed = 0w1} [(Vector.fromList ["cat"], Vector.fromList ["NOUN"])] in Vector.sub (NlpTag.tagPerceptron m (Vector.fromList ["cat"]), 0) = "NOUN" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trainperceptron.epochs"></a>`epochs` | `int` |  |
| <a name="fld-trainperceptron.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-tagperceptron"></a>`tagPerceptron`

```sml
val tagPerceptron : perceptron_model -> string vector -> string vector
```

`tagPerceptron model tokens` predicts the highest-scoring tag sequence for
`tokens` via Viterbi decoding.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `tokens` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

### <a name="val-saveperceptronjson"></a>`savePerceptronJson`

```sml
val savePerceptronJson : perceptron_model -> string
```

`savePerceptronJson model` serializes `model` deterministically as JSON text.

### <a name="val-loadperceptronjson"></a>`loadPerceptronJson`

```sml
val loadPerceptronJson : NlpLimits.t -> string -> perceptron_model
```

`loadPerceptronJson limits json` deserializes a [`perceptron_model`](#type-perceptron_model) from
`json`, enforcing `limits` on input size, tags, and features.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `Model` on malformed JSON or
incompatible payload, and `LimitExceeded` if `limits` are exceeded.

### <a name="val-trainhmm"></a>`trainHmm`

```sml
val trainHmm : {smoothing : real} -> (string vector * string vector) list -> hmm_model
```

`trainHmm opts corpus` trains a first-order HMM with Laplace emission and
transition `smoothing` over `(tokens, tags)` pairs.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `smoothing <= 0.0`, `corpus` has
no tokens, or any pair has mismatched lengths, and `LimitExceeded` if limits are exceeded.

**Example** `let val m = NlpTag.trainHmm {smoothing = 1.0} [(Vector.fromList ["the", "dog"], Vector.fromList ["DET", "NOUN"])] in Vector.sub (NlpTag.tagHmm m (Vector.fromList ["the", "dog"]), 1) = "NOUN" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trainhmm.smoothing"></a>`smoothing` | `real` |  |

### <a name="val-taghmm"></a>`tagHmm`

```sml
val tagHmm : hmm_model -> string vector -> string vector
```

`tagHmm model tokens` decodes the most likely tag sequence for `tokens`
in log space using Viterbi.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `tokens` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

### <a name="val-savehmmjson"></a>`saveHmmJson`

```sml
val saveHmmJson : hmm_model -> string
```

`saveHmmJson model` serializes `model` deterministically as JSON text.

### <a name="val-loadhmmjson"></a>`loadHmmJson`

```sml
val loadHmmJson : NlpLimits.t -> string -> hmm_model
```

`loadHmmJson limits json` deserializes an [`hmm_model`](#type-hmm_model) from `json`,
enforcing `limits` on input size, tags, and vocabulary.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `Model` on malformed JSON or
incompatible payload, and `LimitExceeded` if `limits` are exceeded.

### <a name="val-traincrf"></a>`trainCrf`

```sml
val trainCrf : {l2 : real, maxIter : int} -> (string vector * string vector) list -> crf_model
```

`trainCrf opts corpus` trains a first-order Linear-Chain CRF with L2
penalty `l2` and `maxIter` L-BFGS steps over `(tokens, tags)` pairs.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `l2 < 0.0`, `maxIter < 1`,
`corpus` has no tokens, or any pair has mismatched lengths, and
`LimitExceeded` if limits are exceeded.

**Example** `let val m = NlpTag.trainCrf {l2 = 0.1, maxIter = 15} [(Vector.fromList ["go"], Vector.fromList ["VERB"])] in Vector.sub (NlpTag.tagCrf m (Vector.fromList ["go"]), 0) = "VERB" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traincrf.l2"></a>`l2` | `real` |  |
| <a name="fld-traincrf.maxiter"></a>`maxIter` | `int` |  |

### <a name="val-tagcrf"></a>`tagCrf`

```sml
val tagCrf : crf_model -> string vector -> string vector
```

`tagCrf model tokens` predicts the optimal tag sequence for `tokens` via
Viterbi decoding.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `tokens` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

### <a name="val-savecrfjson"></a>`saveCrfJson`

```sml
val saveCrfJson : crf_model -> string
```

`saveCrfJson model` serializes `model` deterministically as JSON text.

### <a name="val-loadcrfjson"></a>`loadCrfJson`

```sml
val loadCrfJson : NlpLimits.t -> string -> crf_model
```

`loadCrfJson limits json` deserializes a [`crf_model`](#type-crf_model) from `json`,
enforcing `limits` on input size, tags, and features.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` or `Model` on malformed JSON or
incompatible payload, and `LimitExceeded` if `limits` are exceeded.

### <a name="val-buildgazetteer"></a>`buildGazetteer`

```sml
val buildGazetteer : gazetteer_options -> (string * string) list -> gazetteer
```

`buildGazetteer opts entries` compiles `(phrase, label)` pairs into an
Aho-Corasick gazetteer respecting `caseSensitive` and `tokenBoundary`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any phrase or label is empty,
and `LimitExceeded` if entry count exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `let val g = NlpTag.buildGazetteer {caseSensitive = false, tokenBoundary = true} [("New York", "LOC")] in List.length (NlpTag.matchGazetteer g "In new york today") = 1 end`

### <a name="val-matchgazetteer"></a>`matchGazetteer`

```sml
val matchGazetteer : gazetteer -> string -> entity_match list
```

`matchGazetteer gaz text` returns leftmost-longest non-overlapping entity
matches of `gaz` in `text`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

### <a name="val-regexmatcher"></a>`regexMatcher`

```sml
val regexMatcher : (string * string) list -> string -> entity_match list
```

`regexMatcher rules text` compiles `(pattern, label)` rules in [`Regex.PcreLite`](../../regex/sig/REGEX.md#con-pcrelite)
and returns leftmost-longest non-overlapping matches in `text`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with [`Regex`](../../regex/str/Regex.md) if any pattern is invalid or exceeds
step bounds, and `LimitExceeded` if rule count or `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `List.length (NlpTag.regexMatcher [("\\d{4}", "YEAR")] "Born 1999.") = 1`

## See also

[`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_SPAN`](../sig/NLP_SPAN.md), [`NLP_TRIE`](../sig/NLP_TRIE.md), [`NLP_LIMITS`](../sig/NLP_LIMITS.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_tag\_sig.sml; do not edit.</sub>
