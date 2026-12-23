# signature NLP_PIPELINE

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_PIPELINE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_pipeline\_sig.sml](../../../../lib/nlp/nlp_pipeline_sig.sml) |

## Synopsis

```sml
signature NLP_PIPELINE
structure NlpPipeline :> NLP_PIPELINE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpPipeline`](../str/NlpPipeline.md) | Composable functional NLP pipelines over [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) (docs/plans/lib/nlp.md, M12). | [lib/nlp/nlp\_pipeline.sml](../../../../lib/nlp/nlp_pipeline.sml) |

Composable functional NLP pipelines over [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) integrating
segmentation, language detection, lemmatization, POS/NER tagging, and dependency parsing.

## Interface

<pre>
signature NLP_PIPELINE =
sig
  datatype <a href="#type-pos_tagger">pos_tagger</a> =
      <a href="#con-posperceptron">PosPerceptron</a> of NlpTag.perceptron_model
    | <a href="#con-poshmm">PosHmm</a> of NlpTag.hmm_model
    | <a href="#con-poscrf">PosCrf</a> of NlpTag.crf_model
    | <a href="#con-poscustom">PosCustom</a> of string vector -&gt; string vector
  datatype <a href="#type-ner_tagger">ner_tagger</a> =
      <a href="#con-nerperceptron">NerPerceptron</a> of NlpTag.scheme * NlpTag.perceptron_model
    | <a href="#con-nerhmm">NerHmm</a> of NlpTag.scheme * NlpTag.hmm_model
    | <a href="#con-nercrf">NerCrf</a> of NlpTag.scheme * NlpTag.crf_model
    | <a href="#con-nergazetteer">NerGazetteer</a> of NlpTag.gazetteer
    | <a href="#con-nerregex">NerRegex</a> of (string * string) list
  type <a href="#type-t">t</a>
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-withstage">withStage</a> : string * (NlpDoc.t -&gt; NlpDoc.t) -&gt; t -&gt; t
  val <a href="#val-withsegmenter">withSegmenter</a> : NlpSegment.punkt_model option -&gt; t -&gt; t
  val <a href="#val-withlangdetect">withLangDetect</a> : LangDetect.detector -&gt; t -&gt; t
  val <a href="#val-withlemmatizer">withLemmatizer</a> : (Lemmatizer.pos -&gt; string -&gt; string) -&gt; t -&gt; t
  val <a href="#val-withmorphylemmatizer">withMorphyLemmatizer</a> : {<a href="#fld-withmorphylemmatizer.lookup">lookup</a> : Lemmatizer.pos * string -&gt; bool} -&gt; t -&gt; t
  val <a href="#val-withhunspelllemmatizer">withHunspellLemmatizer</a> : Hunspell.dict -&gt; t -&gt; t
  val <a href="#val-withpostagger">withPosTagger</a> : pos_tagger -&gt; t -&gt; t
  val <a href="#val-withnertagger">withNerTagger</a> : ner_tagger -&gt; t -&gt; t
  val <a href="#val-withdepparser">withDepParser</a> : NlpParse.dep_model -&gt; t -&gt; t
  val <a href="#val-stagenames">stageNames</a> : t -&gt; string list
  val <a href="#val-rundoc">runDoc</a> : t -&gt; NlpDoc.t -&gt; NlpDoc.t
  val <a href="#val-run">run</a> : t -&gt; string -&gt; NlpDoc.t
  val <a href="#val-runbatch">runBatch</a> : t -&gt; string list -&gt; NlpDoc.t list
end
</pre>

### <a name="type-pos_tagger"></a>`pos_tagger`

```sml
datatype pos_tagger =
    PosPerceptron of NlpTag.perceptron_model
  | PosHmm of NlpTag.hmm_model
  | PosCrf of NlpTag.crf_model
  | PosCustom of string vector -> string vector
```

Part-of-speech tagger backend supported by [`withPosTagger`](#val-withpostagger).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-posperceptron"></a>`PosPerceptron` | `NlpTag.perceptron_model` | Averaged Structured Perceptron tagger. |
| <a name="con-poshmm"></a>`PosHmm` | `NlpTag.hmm_model` | First-order Hidden Markov Model tagger. |
| <a name="con-poscrf"></a>`PosCrf` | `NlpTag.crf_model` | First-order Linear-Chain CRF tagger. |
| <a name="con-poscustom"></a>`PosCustom` | `string vector -> string vector` | Custom token-sequence tagger function. |

### <a name="type-ner_tagger"></a>`ner_tagger`

```sml
datatype ner_tagger =
    NerPerceptron of NlpTag.scheme * NlpTag.perceptron_model
  | NerHmm of NlpTag.scheme * NlpTag.hmm_model
  | NerCrf of NlpTag.scheme * NlpTag.crf_model
  | NerGazetteer of NlpTag.gazetteer
  | NerRegex of (string * string) list
```

Named-entity recognizer backend supported by [`withNerTagger`](#val-withnertagger).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nerperceptron"></a>`NerPerceptron` | `NlpTag.scheme * NlpTag.perceptron_model` | Perceptron sequence NER with chunk scheme. |
| <a name="con-nerhmm"></a>`NerHmm` | `NlpTag.scheme * NlpTag.hmm_model` | HMM sequence NER with chunk scheme. |
| <a name="con-nercrf"></a>`NerCrf` | `NlpTag.scheme * NlpTag.crf_model` | Linear-chain CRF NER with chunk scheme. |
| <a name="con-nergazetteer"></a>`NerGazetteer` | `NlpTag.gazetteer` | Aho-Corasick gazetteer entity matcher. |
| <a name="con-nerregex"></a>`NerRegex` | `(string * string) list` | `(pattern, label)` `Regex.PcreLite` rules. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable composable document-processing pipeline.

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty identity pipeline with no processing stages.

**Example** `NlpPipeline.stageNames NlpPipeline.empty = []`

### <a name="val-withstage"></a>`withStage`

```sml
val withStage : string * (NlpDoc.t -> NlpDoc.t) -> t -> t
```

`withStage (name, stageFn) pipe` appends a named `NlpDoc.t -> NlpDoc.t` stage to `pipe`.

**Example** `NlpPipeline.stageNames (NlpPipeline.withStage ("upper", fn d => NlpDoc.withProp ("k", "v") d) NlpPipeline.empty) = ["upper"]`

### <a name="val-withsegmenter"></a>`withSegmenter`

```sml
val withSegmenter : NlpSegment.punkt_model option -> t -> t
```

`withSegmenter punktOpt pipe` appends UAX \#29 tokenization and Punkt or UAX \#29 sentence segmentation to `pipe`.

**Example** `Vector.length (NlpDoc.tokens (NlpPipeline.run (NlpPipeline.withSegmenter NONE NlpPipeline.empty) "Hi there.")) = 3`

### <a name="val-withlangdetect"></a>`withLangDetect`

```sml
val withLangDetect : LangDetect.detector -> t -> t
```

`withLangDetect det pipe` appends language identification using `det` to `pipe`.

**Example** `NlpDoc.language (NlpPipeline.run (NlpPipeline.withLangDetect LangDetect.defaultDetector NlpPipeline.empty) "The quick brown fox jumps over the lazy dog.") = SOME "en"`

### <a name="val-withlemmatizer"></a>`withLemmatizer`

```sml
val withLemmatizer : (Lemmatizer.pos -> string -> string) -> t -> t
```

`withLemmatizer lemmaFn pipe` appends token lemmatization using `lemmaFn` to `pipe`.

**Example** `let val p = NlpPipeline.withLemmatizer Lemmatizer.lemmatizeEnglish (NlpPipeline.withPosTagger (NlpPipeline.PosCustom (fn ts => Vector.tabulate (Vector.length ts, fn _ => "VERB"))) (NlpPipeline.withSegmenter NONE NlpPipeline.empty)) in #lemma (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "running"), 0)) = SOME "run" end`

### <a name="val-withmorphylemmatizer"></a>`withMorphyLemmatizer`

```sml
val withMorphyLemmatizer : {lookup : Lemmatizer.pos * string -> bool} -> t -> t
```

`withMorphyLemmatizer {lookup} pipe` appends WordNet Morphy lemmatization backed by `lookup` to `pipe`.

**Example** `let val p = NlpPipeline.withMorphyLemmatizer {lookup = fn (_, w) => w = "goose"} (NlpPipeline.withPosTagger (NlpPipeline.PosCustom (fn ts => Vector.tabulate (Vector.length ts, fn _ => "NOUN"))) (NlpPipeline.withSegmenter NONE NlpPipeline.empty)) in #lemma (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "geese"), 0)) = SOME "goose" end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withmorphylemmatizer.lookup"></a>`lookup` | `Lemmatizer.pos * string -> bool` |  |

### <a name="val-withhunspelllemmatizer"></a>`withHunspellLemmatizer`

```sml
val withHunspellLemmatizer : Hunspell.dict -> t -> t
```

`withHunspellLemmatizer dict pipe` appends Hunspell morphological lemmatization using `dict` to `pipe`.

**Example** `let val d = Hunspell.loadStrings {limits = NlpLimits.strict, aff = "SFX S Y 1\nSFX S 0 s .\n", dic = "1\ncat/S\n"} val p = NlpPipeline.withHunspellLemmatizer d (NlpPipeline.withSegmenter NONE NlpPipeline.empty) in #lemma (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "cats"), 0)) = SOME "cat" end`

### <a name="val-withpostagger"></a>`withPosTagger`

```sml
val withPosTagger : pos_tagger -> t -> t
```

`withPosTagger tagger pipe` appends part-of-speech tagging to `pipe`, setting `#upos` on every token.

**Example** `let val m = NlpTag.trainPerceptron {epochs = 3, seed = 0w1} [(Vector.fromList ["dog"], Vector.fromList ["NOUN"])] val p = NlpPipeline.withPosTagger (NlpPipeline.PosPerceptron m) (NlpPipeline.withSegmenter NONE NlpPipeline.empty) in #upos (Vector.sub (NlpDoc.tokens (NlpPipeline.run p "dog"), 0)) = SOME "NOUN" end`

### <a name="val-withnertagger"></a>`withNerTagger`

```sml
val withNerTagger : ner_tagger -> t -> t
```

`withNerTagger tagger pipe` appends named-entity recognition to `pipe`, updating document entities.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with [`Regex`](../../regex/str/Regex.md), `Format`, or `LimitExceeded` when building a [`NerRegex`](#con-nerregex) stage with invalid rules.

**Example** `let val g = NlpTag.buildGazetteer {caseSensitive = false, tokenBoundary = true} [("Paris", "LOC")] val p = NlpPipeline.withNerTagger (NlpPipeline.NerGazetteer g) (NlpPipeline.withSegmenter NONE NlpPipeline.empty) in Vector.length (NlpDoc.entities (NlpPipeline.run p "Visit paris.")) = 1 end`

### <a name="val-withdepparser"></a>`withDepParser`

```sml
val withDepParser : NlpParse.dep_model -> t -> t
```

`withDepParser model pipe` appends transition-based dependency parsing to `pipe`.

**Example** `let val tok = {id = 1, form = "go", span = {startByte = 0, endByte = 2}, lemma = NONE, upos = SOME "VERB", xpos = NONE, feats = [], head = SOME 0, deprel = SOME "root", spaceAfter = false} val d = NlpDoc.fromTokens {text = "go", tokens = Vector.fromList [tok], sentences = Vector.fromList [{startToken = 0, endToken = 1, span = {startByte = 0, endByte = 2}}]} val m = NlpParse.trainDepParser {system = NlpParse.ArcStandard, epochs = 3, seed = 0w1} [d] val p = NlpPipeline.withDepParser m NlpPipeline.empty in #head (Vector.sub (NlpDoc.tokens (NlpPipeline.runDoc p d), 0)) = SOME 0 end`

### <a name="val-stagenames"></a>`stageNames`

```sml
val stageNames : t -> string list
```

`stageNames pipe` returns the stage names of `pipe` in execution order.

**Example** `NlpPipeline.stageNames (NlpPipeline.withLangDetect LangDetect.defaultDetector (NlpPipeline.withSegmenter NONE NlpPipeline.empty)) = ["segment", "langDetect"]`

### <a name="val-rundoc"></a>`runDoc`

```sml
val runDoc : t -> NlpDoc.t -> NlpDoc.t
```

`runDoc pipe doc` runs every stage in `pipe` sequentially on `doc`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) if `doc` text exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults) or any stage fails.

**Example** `NlpDoc.text (NlpPipeline.runDoc NlpPipeline.empty (NlpDoc.empty "hi")) = "hi"`

### <a name="val-run"></a>`run`

```sml
val run : t -> string -> NlpDoc.t
```

`run pipe text` builds `NlpDoc.empty text` and executes `pipe` on it.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) if `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults) or any stage fails.

**Example** `NlpDoc.text (NlpPipeline.run NlpPipeline.empty "Rune") = "Rune"`

### <a name="val-runbatch"></a>`runBatch`

```sml
val runBatch : t -> string list -> NlpDoc.t list
```

`runBatch pipe texts` runs `pipe` on every input string in `texts`, preserving order.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) if any string exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults) or fails a stage.

**Example** `List.length (NlpPipeline.runBatch (NlpPipeline.withSegmenter NONE NlpPipeline.empty) ["One.", "Two."]) = 2`

## See also

[`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_SEGMENT`](../sig/NLP_SEGMENT.md), [`LANG_DETECT`](../sig/LANG_DETECT.md), [`LEMMATIZER`](../sig/LEMMATIZER.md), [`HUNSPELL`](../sig/HUNSPELL.md), [`NLP_TAG`](../sig/NLP_TAG.md), [`NLP_PARSE`](../sig/NLP_PARSE.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_pipeline\_sig.sml; do not edit.</sub>
