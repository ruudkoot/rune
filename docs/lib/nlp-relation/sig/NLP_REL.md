# signature NLP_REL

[NLP Relation](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_REL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/nlp/relation/nlp\_rel\_sig.sml](../../../../lib/nlp/relation/nlp_rel_sig.sml) |

## Synopsis

```sml
signature NLP_REL
structure NlpRel :> NLP_REL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpRel`](../str/NlpRel.md) | Bidirectional columnar DataFrame bridges between lib/nlp, lib/nlp/speech, and lib/relation (Rel.t) (docs/plans/lib/nlp.md, M17). | [lib/nlp/relation/nlp\_rel.sml](../../../../lib/nlp/relation/nlp_rel.sml) |

Bidirectional columnar DataFrame bridges between `lib/nlp`,
`lib/nlp/speech`, and `lib/relation` ([`Rel.t`](../../relation/sig/REL.md#type-t)), exposing typed [`RelCol`](../../relation/str/RelCol.md)
witnesses and round-trip conversions for documents, CoNLL-U sentences,
entities, TF-IDF matrices, n-grams, language predictions, Hunspell
diagnostics, and speech transcripts.

## Contents

[Shared Typed Column Witnesses](#shared-typed-column-witnesses) &middot;
[Document &amp; CoNLL-U Bidirectional Bridges](#document--conll-u-bidirectional-bridges) &middot;
[Linguistic Annotation, Statistics &amp; Diagnostics Bridges](#linguistic-annotation-statistics--diagnostics-bridges) &middot;
[Speech Transcript Bidirectional Bridges](#speech-transcript-bidirectional-bridges)

## Interface

<pre>
signature NLP_REL =
sig
  val <a href="#val-coldocid">colDocId</a> : int RelCol.col
  val <a href="#val-colsentid">colSentId</a> : int RelCol.col
  val <a href="#val-coltokenid">colTokenId</a> : int RelCol.col
  val <a href="#val-colform">colForm</a> : string RelCol.col
  val <a href="#val-collemma">colLemma</a> : string RelCol.col
  val <a href="#val-colupos">colUpos</a> : string RelCol.col
  val <a href="#val-colxpos">colXpos</a> : string RelCol.col
  val <a href="#val-colfeats">colFeats</a> : string RelCol.col
  val <a href="#val-colhead">colHead</a> : int RelCol.col
  val <a href="#val-coldeprel">colDeprel</a> : string RelCol.col
  val <a href="#val-colstartbyte">colStartByte</a> : int RelCol.col
  val <a href="#val-colendbyte">colEndByte</a> : int RelCol.col
  val <a href="#val-collabel">colLabel</a> : string RelCol.col
  val <a href="#val-colscore">colScore</a> : real RelCol.col
  val <a href="#val-colterm">colTerm</a> : string RelCol.col
  val <a href="#val-colngram">colNgram</a> : string RelCol.col
  val <a href="#val-colcount">colCount</a> : int RelCol.col
  val <a href="#val-coltfidf">colTfidf</a> : real RelCol.col
  val <a href="#val-collang">colLang</a> : string RelCol.col
  val <a href="#val-colscript">colScript</a> : string RelCol.col
  val <a href="#val-colvalid">colValid</a> : bool RelCol.col
  val <a href="#val-colsuggestions">colSuggestions</a> : string RelCol.col
  val <a href="#val-colsegmentid">colSegmentId</a> : int RelCol.col
  val <a href="#val-colstartsec">colStartSec</a> : real RelCol.col
  val <a href="#val-colendsec">colEndSec</a> : real RelCol.col
  val <a href="#val-colspeaker">colSpeaker</a> : string RelCol.col
  val <a href="#val-coltext">colText</a> : string RelCol.col
  val <a href="#val-tokenstorel">tokensToRel</a> : NlpDoc.t -&gt; Rel.t
  val <a href="#val-reltodoc">relToDoc</a> : Rel.t -&gt; NlpDoc.t
  val <a href="#val-conllutorel">conlluToRel</a> : NlpCorpus.conllu_sentence list -&gt; Rel.t
  val <a href="#val-reltoconllu">relToConllu</a> : Rel.t -&gt; NlpCorpus.conllu_sentence list
  val <a href="#val-entitiestorel">entitiesToRel</a> : NlpDoc.t -&gt; Rel.t
  val <a href="#val-tfidftorel">tfidfToRel</a> : NlpStats.tfidf_model * NlpStats.csr_matrix -&gt; Rel.t
  val <a href="#val-ngramstorel">ngramsToRel</a> : int -&gt; string list -&gt; Rel.t
  val <a href="#val-langdetecttorel">langDetectToRel</a> : LangDetect.prediction list -&gt; Rel.t
  val <a href="#val-hunspelltorel">hunspellToRel</a> : Hunspell.dict -&gt; {<a href="#fld-hunspelltorel.maxsuggestions">maxSuggestions</a> : int} -&gt; string list -&gt; Rel.t
  val <a href="#val-transcripttorel">transcriptToRel</a> : SpeechTranscript.t -&gt; Rel.t
  val <a href="#val-reltotranscript">relToTranscript</a> : Rel.t -&gt; SpeechTranscript.t
end
</pre>

## Shared Typed Column Witnesses

### <a name="val-coldocid"></a>`colDocId`

```sml
val colDocId : int RelCol.col
```

0-based document index column witness (`"doc_id"`).

### <a name="val-colsentid"></a>`colSentId`

```sml
val colSentId : int RelCol.col
```

0-based sentence index column witness (`"sent_id"`).

### <a name="val-coltokenid"></a>`colTokenId`

```sml
val colTokenId : int RelCol.col
```

1-based token identifier column witness (`"token_id"`).

### <a name="val-colform"></a>`colForm`

```sml
val colForm : string RelCol.col
```

Surface token form column witness (`"form"`).

### <a name="val-collemma"></a>`colLemma`

```sml
val colLemma : string RelCol.col
```

Lemmatized token form column witness (`"lemma"`).

### <a name="val-colupos"></a>`colUpos`

```sml
val colUpos : string RelCol.col
```

Universal POS tag column witness (`"upos"`).

### <a name="val-colxpos"></a>`colXpos`

```sml
val colXpos : string RelCol.col
```

Language-specific POS tag column witness (`"xpos"`).

### <a name="val-colfeats"></a>`colFeats`

```sml
val colFeats : string RelCol.col
```

Pipe-delimited morphological features column witness (`"feats"`).

### <a name="val-colhead"></a>`colHead`

```sml
val colHead : int RelCol.col
```

Dependency head token index column witness (`"head"`).

### <a name="val-coldeprel"></a>`colDeprel`

```sml
val colDeprel : string RelCol.col
```

Universal dependency relation label column witness (`"deprel"`).

### <a name="val-colstartbyte"></a>`colStartByte`

```sml
val colStartByte : int RelCol.col
```

0-based inclusive UTF-8 byte start offset column witness (`"start_byte"`).

### <a name="val-colendbyte"></a>`colEndByte`

```sml
val colEndByte : int RelCol.col
```

0-based exclusive UTF-8 byte end offset column witness (`"end_byte"`).

### <a name="val-collabel"></a>`colLabel`

```sml
val colLabel : string RelCol.col
```

Entity or category label column witness (`"label"`).

### <a name="val-colscore"></a>`colScore`

```sml
val colScore : real RelCol.col
```

Numeric confidence or association score column witness (`"score"`).

### <a name="val-colterm"></a>`colTerm`

```sml
val colTerm : string RelCol.col
```

Vocabulary term column witness (`"term"`).

### <a name="val-colngram"></a>`colNgram`

```sml
val colNgram : string RelCol.col
```

Space-joined n-gram string column witness (`"ngram"`).

### <a name="val-colcount"></a>`colCount`

```sml
val colCount : int RelCol.col
```

Integer frequency or document-frequency count column witness (`"count"`).

### <a name="val-coltfidf"></a>`colTfidf`

```sml
val colTfidf : real RelCol.col
```

TF-IDF weight column witness (`"tfidf"`).

### <a name="val-collang"></a>`colLang`

```sml
val colLang : string RelCol.col
```

ISO 639-1 or BCP-47 language code column witness (`"lang"`).

### <a name="val-colscript"></a>`colScript`

```sml
val colScript : string RelCol.col
```

ISO 15924 script code column witness (`"script"`).

### <a name="val-colvalid"></a>`colValid`

```sml
val colValid : bool RelCol.col
```

Boolean validity or reliability flag column witness (`"valid"`).

### <a name="val-colsuggestions"></a>`colSuggestions`

```sml
val colSuggestions : string RelCol.col
```

Comma-separated spelling suggestions column witness (`"suggestions"`).

### <a name="val-colsegmentid"></a>`colSegmentId`

```sml
val colSegmentId : int RelCol.col
```

Speech transcript segment identifier column witness (`"segment_id"`).

### <a name="val-colstartsec"></a>`colStartSec`

```sml
val colStartSec : real RelCol.col
```

Speech segment start time in seconds column witness (`"start_sec"`).

### <a name="val-colendsec"></a>`colEndSec`

```sml
val colEndSec : real RelCol.col
```

Speech segment end time in seconds column witness (`"end_sec"`).

### <a name="val-colspeaker"></a>`colSpeaker`

```sml
val colSpeaker : string RelCol.col
```

Speaker or voice label column witness (`"speaker"`).

### <a name="val-coltext"></a>`colText`

```sml
val colText : string RelCol.col
```

Text or transcript cue payload column witness (`"text"`).

## Document &amp; CoNLL-U Bidirectional Bridges

### <a name="val-tokenstorel"></a>`tokensToRel`

```sml
val tokensToRel : NlpDoc.t -> Rel.t
```

`tokensToRel doc` converts tokens of `doc` into a columnar [`Rel.t`](../../relation/sig/REL.md#type-t).

Emits columns `sent_id`, `token_id`, `form`, `lemma`, `upos`, `xpos`,
`feats`, `head`, `deprel`, `start_byte`, `end_byte`, and `space_after`.

**Example** `Rel.nrows (NlpRel.tokensToRel (NlpDoc.empty "hi")) = 0`

### <a name="val-reltodoc"></a>`relToDoc`

```sml
val relToDoc : Rel.t -> NlpDoc.t
```

`relToDoc rel` reconstructs an [`NlpDoc.t`](../../nlp/sig/NLP_DOC.md#type-t) from a token relation containing `form`.

Optional `sent_id`, `token_id`, `lemma`, `upos`, `xpos`, `feats`, `head`,
`deprel`, `start_byte`, `end_byte`, and `space_after` columns are preserved
when present.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` on missing `form`, type mismatches,
null required cells, or invalid byte spans.

**Example** `Vector.length (NlpDoc.tokens (NlpRel.relToDoc (NlpRel.tokensToRel (NlpDoc.empty "hi")))) = 0`

### <a name="val-conllutorel"></a>`conlluToRel`

```sml
val conlluToRel : NlpCorpus.conllu_sentence list -> Rel.t
```

`conlluToRel sents` converts CoNLL-U v2 sentences `sents` into a columnar [`Rel.t`](../../relation/sig/REL.md#type-t).

Emits `sent_id`, `sent_key`, `text`, `token_id`, `conllu_id`, `form`, `lemma`,
`upos`, `xpos`, `feats`, `head`, `deprel`, `deps`, and `misc`.

**Example** `Rel.nrows (NlpRel.conlluToRel (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n")) = 1`

### <a name="val-reltoconllu"></a>`relToConllu`

```sml
val relToConllu : Rel.t -> NlpCorpus.conllu_sentence list
```

`relToConllu rel` reconstructs CoNLL-U v2 sentences from a relation containing `form`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` on missing `form`, invalid
`conllu_id` or `head` values, type mismatches, or null required cells.

**Example** `List.length (NlpRel.relToConllu (NlpRel.conlluToRel (NlpCorpus.parseConlluString NlpLimits.defaults "1\tdog\tdog\tNOUN\t_\t_\t0\troot\t_\t_\n"))) = 1`

## Linguistic Annotation, Statistics &amp; Diagnostics Bridges

### <a name="val-entitiestorel"></a>`entitiesToRel`

```sml
val entitiesToRel : NlpDoc.t -> Rel.t
```

`entitiesToRel doc` converts named entities of `doc` into a columnar [`Rel.t`](../../relation/sig/REL.md#type-t).

Emits `sent_id`, `label`, `text`, `start_byte`, `end_byte`, `start_token`,
`end_token`, and `score`.

**Example** `Rel.nrows (NlpRel.entitiesToRel (NlpDoc.empty "hello")) = 0`

### <a name="val-tfidftorel"></a>`tfidfToRel`

```sml
val tfidfToRel : NlpStats.tfidf_model * NlpStats.csr_matrix -> Rel.t
```

`tfidfToRel (model, mat)` converts non-zero entries of sparse TF-IDF matrix `mat` to a [`Rel.t`](../../relation/sig/REL.md#type-t).

Emits `doc_id`, `term`, `count` (document frequency), and `tfidf` weights.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `mat` column count mismatches
`model`'s vocabulary size.

**Example** `let val (m, x) = NlpStats.fitTransformTfidf NlpStats.defaultTfidfOptions [["a", "b"], ["a"]] in Rel.nrows (NlpRel.tfidfToRel (m, x)) = 3 end`

### <a name="val-ngramstorel"></a>`ngramsToRel`

```sml
val ngramsToRel : int -> string list -> Rel.t
```

`ngramsToRel n tokens` counts contiguous `n`\-grams in `tokens` into a `(ngram, count)` [`Rel.t`](../../relation/sig/REL.md#type-t).

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `n < 1`.

**Example** `Rel.nrows (NlpRel.ngramsToRel 2 ["a", "b", "c"]) = 2`

### <a name="val-langdetecttorel"></a>`langDetectToRel`

```sml
val langDetectToRel : LangDetect.prediction list -> Rel.t
```

`langDetectToRel preds` converts language-detection predictions `preds` into a [`Rel.t`](../../relation/sig/REL.md#type-t).

Emits `lang`, `iso639_3`, `script`, `score`, and `valid`.

**Example** `Rel.nrows (NlpRel.langDetectToRel (LangDetect.detectTopK LangDetect.defaultDetector 2 "Hello world from Rune.")) >= 1`

### <a name="val-hunspelltorel"></a>`hunspellToRel`

```sml
val hunspellToRel : Hunspell.dict -> {maxSuggestions : int} -> string list -> Rel.t
```

`hunspellToRel dict {maxSuggestions} words` evaluates `words` against `dict` into a [`Rel.t`](../../relation/sig/REL.md#type-t).

Emits `form`, `valid`, `lemma`, and `suggestions`.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` if `maxSuggestions < 0`.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SET UTF-8\n", dic = "1\nhello\n"} in Rel.nrows (NlpRel.hunspellToRel d {maxSuggestions = 3} ["hello", "helo"]) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hunspelltorel.maxsuggestions"></a>`maxSuggestions` | `int` |  |

## Speech Transcript Bidirectional Bridges

### <a name="val-transcripttorel"></a>`transcriptToRel`

```sml
val transcriptToRel : SpeechTranscript.t -> Rel.t
```

`transcriptToRel tr` converts segments of speech transcript `tr` into a [`Rel.t`](../../relation/sig/REL.md#type-t).

Emits `segment_id`, `start_sec`, `end_sec`, `speaker`, `text`, `score`, and `lang`.

**Example** `Rel.nrows (NlpRel.transcriptToRel SpeechTranscript.empty) = 0`

### <a name="val-reltotranscript"></a>`relToTranscript`

```sml
val relToTranscript : Rel.t -> SpeechTranscript.t
```

`relToTranscript rel` reconstructs a [`SpeechTranscript.t`](../../nlp-speech/sig/SPEECH_TRANSCRIPT.md#type-t) from a relation with `start_sec`, `end_sec`, and `text`.

Optional `segment_id`, `speaker`, `score`, and `lang` columns are preserved
when present.

**Raises** [`NlpError.Error`](../../nlp/sig/NLP_ERROR.md#exn-error) with `Format` on missing columns, invalid
timestamps or confidences, type mismatches, or null required cells.

**Example** `List.length (SpeechTranscript.segments (NlpRel.relToTranscript (NlpRel.transcriptToRel SpeechTranscript.empty))) = 0`

## See also

`NLP_DOC`, `NLP_CORPUS`, `NLP_STATS`, `LANG_DETECT`, `HUNSPELL`,
`SPEECH_TRANSCRIPT`, `REL`, `REL_COL`

---

<sub>Generated by runedoc from lib/nlp/relation/nlp\_rel\_sig.sml; do not edit.</sub>
