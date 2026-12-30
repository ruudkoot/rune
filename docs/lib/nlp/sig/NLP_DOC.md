# signature NLP_DOC

[Natural Language Processing](../README.md) &rsaquo; Machine learning and NLP &rsaquo; **NLP_DOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_doc\_sig.sml](../../../../lib/nlp/nlp_doc_sig.sml) |

## Synopsis

```sml
signature NLP_DOC
structure NlpDoc :> NLP_DOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpDoc`](../str/NlpDoc.md) | Immutable document container for text, tokens, sentences, entities, and metadata (docs/plans/lib/nlp.md, M3). | [lib/nlp/nlp\_doc.sml](../../../../lib/nlp/nlp_doc.sml) |

Immutable document container for text, tokens, sentences, entities, and metadata.

## Interface

<pre>
signature NLP_DOC =
sig
  type <a href="#type-token">token</a> = {
    <a href="#fld-token.id">id</a> : int,
    <a href="#fld-token.form">form</a> : string,
    <a href="#fld-token.span">span</a> : NlpSpan.byte_span,
    <a href="#fld-token.lemma">lemma</a> : string option,
    <a href="#fld-token.upos">upos</a> : string option,
    <a href="#fld-token.xpos">xpos</a> : string option,
    <a href="#fld-token.feats">feats</a> : (string * string) list,
    <a href="#fld-token.head">head</a> : int option,
    <a href="#fld-token.deprel">deprel</a> : string option,
    <a href="#fld-token.spaceafter">spaceAfter</a> : bool
  }
  type <a href="#type-entity">entity</a> = {
    <a href="#fld-entity.label">label</a> : string,
    <a href="#fld-entity.starttoken">startToken</a> : int,
    <a href="#fld-entity.endtoken">endToken</a> : int,
    <a href="#fld-entity.span">span</a> : NlpSpan.byte_span,
    <a href="#fld-entity.score">score</a> : real
  }
  type <a href="#type-sentence">sentence</a> = {
    <a href="#fld-sentence.starttoken">startToken</a> : int,
    <a href="#fld-sentence.endtoken">endToken</a> : int,
    <a href="#fld-sentence.span">span</a> : NlpSpan.byte_span
  }
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : string -&gt; t
  val <a href="#val-fromtokens">fromTokens</a> : {<a href="#fld-fromtokens.text">text</a> : string, <a href="#fld-fromtokens.tokens">tokens</a> : token vector, <a href="#fld-fromtokens.sentences">sentences</a> : sentence vector} -&gt; t
  val <a href="#val-text">text</a> : t -&gt; string
  val <a href="#val-tokens">tokens</a> : t -&gt; token vector
  val <a href="#val-sentences">sentences</a> : t -&gt; sentence vector
  val <a href="#val-entities">entities</a> : t -&gt; entity vector
  val <a href="#val-language">language</a> : t -&gt; string option
  val <a href="#val-props">props</a> : t -&gt; (string * string) list
  val <a href="#val-prop">prop</a> : t * string -&gt; string option
  val <a href="#val-withtokens">withTokens</a> : token vector -&gt; t -&gt; t
  val <a href="#val-withsentences">withSentences</a> : sentence vector -&gt; t -&gt; t
  val <a href="#val-withentities">withEntities</a> : entity vector -&gt; t -&gt; t
  val <a href="#val-withlanguage">withLanguage</a> : string -&gt; t -&gt; t
  val <a href="#val-withprop">withProp</a> : string * string -&gt; t -&gt; t
  val <a href="#val-sentencetokens">sentenceTokens</a> : t * int -&gt; token vector
end
</pre>

### <a name="type-token"></a>`token`

```sml
type token = {
  id : int,
  form : string,
  span : NlpSpan.byte_span,
  lemma : string option,
  upos : string option,
  xpos : string option,
  feats : (string * string) list,
  head : int option,
  deprel : string option,
  spaceAfter : bool
}
```

Annotated token aligned to [`NlpSpan.byte_span`](../sig/NLP_SPAN.md#type-byte_span) with CoNLL-U morphosyntactic fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-token.id"></a>`id` | `int` |  |
| <a name="fld-token.form"></a>`form` | `string` |  |
| <a name="fld-token.span"></a>`span` | `NlpSpan.byte_span` |  |
| <a name="fld-token.lemma"></a>`lemma` | `string option` |  |
| <a name="fld-token.upos"></a>`upos` | `string option` |  |
| <a name="fld-token.xpos"></a>`xpos` | `string option` |  |
| <a name="fld-token.feats"></a>`feats` | `(string * string) list` |  |
| <a name="fld-token.head"></a>`head` | `int option` |  |
| <a name="fld-token.deprel"></a>`deprel` | `string option` |  |
| <a name="fld-token.spaceafter"></a>`spaceAfter` | `bool` |  |

### <a name="type-entity"></a>`entity`

```sml
type entity = {
  label : string,
  startToken : int,
  endToken : int,
  span : NlpSpan.byte_span,
  score : real
}
```

Named entity mention over a half-open token interval `[startToken, endToken)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entity.label"></a>`label` | `string` |  |
| <a name="fld-entity.starttoken"></a>`startToken` | `int` |  |
| <a name="fld-entity.endtoken"></a>`endToken` | `int` |  |
| <a name="fld-entity.span"></a>`span` | `NlpSpan.byte_span` |  |
| <a name="fld-entity.score"></a>`score` | `real` |  |

### <a name="type-sentence"></a>`sentence`

```sml
type sentence = {
  startToken : int,
  endToken : int,
  span : NlpSpan.byte_span
}
```

Sentence boundary over a half-open token interval `[startToken, endToken)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sentence.starttoken"></a>`startToken` | `int` |  |
| <a name="fld-sentence.endtoken"></a>`endToken` | `int` |  |
| <a name="fld-sentence.span"></a>`span` | `NlpSpan.byte_span` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable annotated NLP document.

### <a name="val-empty"></a>`empty`

```sml
val empty : string -> t
```

`empty s` creates an unannotated document holding raw UTF-8 text `s`.

**Example** `NlpDoc.text (NlpDoc.empty "hi") = "hi"`

### <a name="val-fromtokens"></a>`fromTokens`

```sml
val fromTokens : {text : string, tokens : token vector, sentences : sentence vector} -> t
```

`fromTokens {text, tokens, sentences}` builds a document from precomputed tokens and sentences.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if token or sentence spans or indices are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtokens.text"></a>`text` | `string` |  |
| <a name="fld-fromtokens.tokens"></a>`tokens` | `token vector` |  |
| <a name="fld-fromtokens.sentences"></a>`sentences` | `sentence vector` |  |

### <a name="val-text"></a>`text`

```sml
val text : t -> string
```

`text doc` returns the raw UTF-8 text of `doc`.

**Example** `NlpDoc.text (NlpDoc.empty "Rune") = "Rune"`

### <a name="val-tokens"></a>`tokens`

```sml
val tokens : t -> token vector
```

`tokens doc` returns the dense token vector of `doc`.

### <a name="val-sentences"></a>`sentences`

```sml
val sentences : t -> sentence vector
```

`sentences doc` returns the sentence span vector of `doc`.

### <a name="val-entities"></a>`entities`

```sml
val entities : t -> entity vector
```

`entities doc` returns the named-entity span vector of `doc`.

### <a name="val-language"></a>`language`

```sml
val language : t -> string option
```

`language doc` returns the optional BCP-47/ISO language tag of `doc`.

**Example** `NlpDoc.language (NlpDoc.withLanguage "en" (NlpDoc.empty "hi")) = SOME "en"`

### <a name="val-props"></a>`props`

```sml
val props : t -> (string * string) list
```

`props doc` returns all document metadata key-value pairs in ascending key order.

**Example** `NlpDoc.props (NlpDoc.withProp ("src", "wiki") (NlpDoc.empty "")) = [("src", "wiki")]`

### <a name="val-prop"></a>`prop`

```sml
val prop : t * string -> string option
```

`prop (doc, k)` looks up metadata property `k` on `doc`.

**Example** `NlpDoc.prop (NlpDoc.withProp ("k", "v") (NlpDoc.empty ""), "k") = SOME "v"`

### <a name="val-withtokens"></a>`withTokens`

```sml
val withTokens : token vector -> t -> t
```

`withTokens toks doc` returns `doc` with its token vector replaced by `toks`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any token span exceeds `text doc`
or existing sentence/entity token ranges exceed `toks`.

### <a name="val-withsentences"></a>`withSentences`

```sml
val withSentences : sentence vector -> t -> t
```

`withSentences sents doc` returns `doc` with its sentence vector replaced by `sents`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any sentence range or span is out of bounds.

### <a name="val-withentities"></a>`withEntities`

```sml
val withEntities : entity vector -> t -> t
```

`withEntities ents doc` returns `doc` with its entity vector replaced by `ents`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any entity range or span is out of bounds.

### <a name="val-withlanguage"></a>`withLanguage`

```sml
val withLanguage : string -> t -> t
```

`withLanguage lang doc` sets the language tag of `doc` to `SOME lang`.

**Example** `NlpDoc.language (NlpDoc.withLanguage "nl" (NlpDoc.empty "hoi")) = SOME "nl"`

### <a name="val-withprop"></a>`withProp`

```sml
val withProp : string * string -> t -> t
```

`withProp (k, v) doc` returns `doc` with metadata property `k` set to `v`.

**Example** `NlpDoc.prop (NlpDoc.withProp ("a", "1") (NlpDoc.empty ""), "a") = SOME "1"`

### <a name="val-sentencetokens"></a>`sentenceTokens`

```sml
val sentenceTokens : t * int -> token vector
```

`sentenceTokens (doc, sentIdx)` returns the slice of tokens belonging to sentence `sentIdx`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `sentIdx < 0` or `sentIdx >= Vector.length (sentences doc)`.

## See also

[`NLP_SPAN`](../sig/NLP_SPAN.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_doc\_sig.sml; do not edit.</sub>
