# signature NLP_SEGMENT

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_SEGMENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_segment\_sig.sml](../../../../lib/nlp/nlp_segment_sig.sml) |

## Synopsis

```sml
signature NLP_SEGMENT
structure NlpSegment :> NLP_SEGMENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpSegment`](../str/NlpSegment.md) | Unicode word/sentence tokenization, unsupervised Punkt sentence boundary detection, and multi-language stopword lookup (docs/plans/lib/nlp.md, M4). | [lib/nlp/nlp\_segment.sml](../../../../lib/nlp/nlp_segment.sml) |

Unicode word/sentence tokenization, unsupervised Punkt sentence boundary
detection, and multi-language stopword lookup.

## Interface

<pre>
signature NLP_SEGMENT =
sig
  type <a href="#type-punkt_model">punkt_model</a>
  val <a href="#val-wordbreaktokens">wordBreakTokens</a> : string -&gt; NlpDoc.token vector
  val <a href="#val-wordbreakwords">wordBreakWords</a> : string -&gt; NlpDoc.token vector
  val <a href="#val-sentencebreakspans">sentenceBreakSpans</a> : string -&gt; NlpSpan.byte_span vector
  val <a href="#val-tokenizewhitespace">tokenizeWhitespace</a> : string -&gt; NlpDoc.token vector
  val <a href="#val-tokenizeregex">tokenizeRegex</a> : string -&gt; string -&gt; NlpDoc.token vector
  val <a href="#val-tokenizewithregex">tokenizeWithRegex</a> : Regex.regex -&gt; string -&gt; NlpDoc.token vector
  val <a href="#val-defaultpunktenglish">defaultPunktEnglish</a> : punkt_model
  val <a href="#val-trainpunkt">trainPunkt</a> : string list -&gt; punkt_model
  val <a href="#val-punktsentences">punktSentences</a> : punkt_model -&gt; string -&gt; NlpSpan.byte_span vector
  val <a href="#val-punktabbrevtypes">punktAbbrevTypes</a> : punkt_model -&gt; string list
  val <a href="#val-segmentdoc">segmentDoc</a> : punkt_model option -&gt; string -&gt; NlpDoc.t
  val <a href="#val-stopwords">stopwords</a> : string -&gt; string list
  val <a href="#val-isstopword">isStopword</a> : string -&gt; string -&gt; bool
  val <a href="#val-supportedstopwordlanguages">supportedStopwordLanguages</a> : string list
end
</pre>

### <a name="type-punkt_model"></a>`punkt_model`

```sml
type punkt_model
```

Trained or prebuilt Punkt sentence boundary detector parameters.

### <a name="val-wordbreaktokens"></a>`wordBreakTokens`

```sml
val wordBreakTokens : string -> NlpDoc.token vector
```

`wordBreakTokens s` tokenizes `s` using UAX \#29 [`WordBreak`](../../unicode/str/WordBreak.md) segments,
dropping pure-whitespace segments and preserving exact UTF-8 byte spans.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Vector.length (NlpSegment.wordBreakTokens "Hello, world!") = 4`

### <a name="val-wordbreakwords"></a>`wordBreakWords`

```sml
val wordBreakWords : string -> NlpDoc.token vector
```

`wordBreakWords s` extracts word-content UAX \#29 tokens from `s`, omitting
whitespace and standalone punctuation.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Vector.length (NlpSegment.wordBreakWords "Hello, world!") = 2`

### <a name="val-sentencebreakspans"></a>`sentenceBreakSpans`

```sml
val sentenceBreakSpans : string -> NlpSpan.byte_span vector
```

`sentenceBreakSpans s` splits `s` into lossless byte spans using UAX \#29
[`SentenceBreak`](../../unicode/str/SentenceBreak.md) rules.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Vector.length (NlpSegment.sentenceBreakSpans "Hi! Bye.") = 2`

### <a name="val-tokenizewhitespace"></a>`tokenizeWhitespace`

```sml
val tokenizeWhitespace : string -> NlpDoc.token vector
```

`tokenizeWhitespace s` splits `s` on Unicode `White_Space` characters,
returning tokens with exact UTF-8 byte spans.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Vector.length (NlpSegment.tokenizeWhitespace "  one   two\nthree ") = 3`

### <a name="val-tokenizeregex"></a>`tokenizeRegex`

```sml
val tokenizeRegex : string -> string -> NlpDoc.token vector
```

`tokenizeRegex pattern s` compiles `pattern` in [`Regex.PcreLite`](../../regex/sig/REGEX.md#con-pcrelite) dialect
and returns non-empty matches as tokens with exact UTF-8 byte spans.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with [`Regex`](../../regex/str/Regex.md) if `pattern` is invalid or exceeds step limits,
and `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Vector.length (NlpSegment.tokenizeRegex "\\w+" "a-b c") = 3`

### <a name="val-tokenizewithregex"></a>`tokenizeWithRegex`

```sml
val tokenizeWithRegex : Regex.regex -> string -> NlpDoc.token vector
```

`tokenizeWithRegex re s` extracts non-empty matches of compiled regex `re`
from `s` as tokens with exact UTF-8 byte spans.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with [`Regex`](../../regex/str/Regex.md) on step-budget exhaustion, and
`LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

### <a name="val-defaultpunktenglish"></a>`defaultPunktEnglish`

```sml
val defaultPunktEnglish : punkt_model
```

Prebuilt English Punkt model with common abbreviations, collocations, and
sentence-starter parameters.

**Example** `Vector.length (NlpSegment.punktSentences NlpSegment.defaultPunktEnglish "Dr. Smith went to U.S.A. Yesterday.") = 2`

### <a name="val-trainpunkt"></a>`trainPunkt`

```sml
val trainPunkt : string list -> punkt_model
```

`trainPunkt docs` learns Punkt abbreviation, collocation, orthographic, and
sentence-starter parameters unsupervised from raw corpus documents `docs`.

### <a name="val-punktsentences"></a>`punktSentences`

```sml
val punktSentences : punkt_model -> string -> NlpSpan.byte_span vector
```

`punktSentences model s` detects sentence byte spans in `s` using `model`,
trimming leading and trailing whitespace around each sentence.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `NlpSpan.slice ("Dr. Smith left. Next.", Vector.sub (NlpSegment.punktSentences NlpSegment.defaultPunktEnglish "Dr. Smith left. Next.", 0)) = "Dr. Smith left."`

### <a name="val-punktabbrevtypes"></a>`punktAbbrevTypes`

```sml
val punktAbbrevTypes : punkt_model -> string list
```

`punktAbbrevTypes model` returns the learned or configured lowercase
abbreviation stems (without trailing periods) in ascending order.

### <a name="val-segmentdoc"></a>`segmentDoc`

```sml
val segmentDoc : punkt_model option -> string -> NlpDoc.t
```

`segmentDoc punktOpt s` builds an [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) from `s` with UAX \#29 tokens
and sentences segmented by `punktOpt` (or UAX \#29 [`SentenceBreak`](../../unicode/str/SentenceBreak.md) when `NONE`).

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `s` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Vector.length (NlpDoc.sentences (NlpSegment.segmentDoc (SOME NlpSegment.defaultPunktEnglish) "Mr. Lee left. Soon.")) = 2`

### <a name="val-stopwords"></a>`stopwords`

```sml
val stopwords : string -> string list
```

`stopwords lang` returns the curated stopword list for BCP-47/ISO 639-1
language tag `lang`, or `[]` if `lang` is unsupported.

**Example** `not (List.null (NlpSegment.stopwords "en"))`

### <a name="val-isstopword"></a>`isStopword`

```sml
val isStopword : string -> string -> bool
```

`isStopword lang word` checks case-insensitively whether `word` is a
curated stopword for language `lang`.

**Example** `NlpSegment.isStopword "en" "The" andalso not (NlpSegment.isStopword "en" "algorithm")`

### <a name="val-supportedstopwordlanguages"></a>`supportedStopwordLanguages`

```sml
val supportedStopwordLanguages : string list
```

Sorted list of ISO 639-1 language codes supported by [`stopwords`](#val-stopwords) and [`isStopword`](#val-isstopword).

**Example** `List.length NlpSegment.supportedStopwordLanguages >= 30`

## See also

[`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_SPAN`](../sig/NLP_SPAN.md), [`NLP_STATS`](../sig/NLP_STATS.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_segment\_sig.sml; do not edit.</sub>
