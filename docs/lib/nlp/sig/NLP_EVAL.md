# signature NLP_EVAL

[Natural Language Processing](../README.md) &rsaquo; Machine learning and NLP &rsaquo; **NLP_EVAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_eval\_sig.sml](../../../../lib/nlp/nlp_eval_sig.sml) |

## Synopsis

```sml
signature NLP_EVAL
structure NlpEval :> NLP_EVAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpEval`](../str/NlpEval.md) | Evaluation metrics for machine translation, summarization, speech recognition, sequence labeling, dependency parsing, and language modeling (docs/plans/lib/nlp.md, M12). | [lib/nlp/nlp\_eval.sml](../../../../lib/nlp/nlp_eval.sml) |

Evaluation metrics for machine translation, summarization, speech recognition,
sequence labeling, dependency parsing, and language modeling.

## Interface

<pre>
signature NLP_EVAL =
sig
  datatype <a href="#type-bleu_smoothing">bleu_smoothing</a> =
      <a href="#con-none">None</a>
    | <a href="#con-floor">Floor</a> of real
    | <a href="#con-addk">AddK</a> of real
    | <a href="#con-exp">Exp</a>
  type <a href="#type-bleu_options">bleu_options</a> = {
    <a href="#fld-bleu_options.maxorder">maxOrder</a> : int,
    <a href="#fld-bleu_options.smoothing">smoothing</a> : bleu_smoothing,
    <a href="#fld-bleu_options.effectiveorder">effectiveOrder</a> : bool
  }
  type <a href="#type-bleu_result">bleu_result</a> = {
    <a href="#fld-bleu_result.score">score</a> : real,
    <a href="#fld-bleu_result.precisions">precisions</a> : real list,
    <a href="#fld-bleu_result.brevitypenalty">brevityPenalty</a> : real,
    <a href="#fld-bleu_result.hyplen">hypLen</a> : int,
    <a href="#fld-bleu_result.reflen">refLen</a> : int
  }
  type <a href="#type-chrf_options">chrf_options</a> = {
    <a href="#fld-chrf_options.charorder">charOrder</a> : int,
    <a href="#fld-chrf_options.wordorder">wordOrder</a> : int,
    <a href="#fld-chrf_options.beta">beta</a> : real,
    <a href="#fld-chrf_options.whitespace">whitespace</a> : bool
  }
  datatype <a href="#type-rouge_kind">rouge_kind</a> =
      <a href="#con-rouge1">Rouge1</a>
    | <a href="#con-rouge2">Rouge2</a>
    | <a href="#con-rougel">RougeL</a>
  type <a href="#type-prf">prf</a> = {
    <a href="#fld-prf.precision">precision</a> : real,
    <a href="#fld-prf.recall">recall</a> : real,
    <a href="#fld-prf.f1">f1</a> : real
  }
  type <a href="#type-edit_counts">edit_counts</a> = {
    <a href="#fld-edit_counts.substitutions">substitutions</a> : int,
    <a href="#fld-edit_counts.insertions">insertions</a> : int,
    <a href="#fld-edit_counts.deletions">deletions</a> : int,
    <a href="#fld-edit_counts.hits">hits</a> : int,
    <a href="#fld-edit_counts.reflen">refLen</a> : int
  }
  type <a href="#type-error_rate_result">error_rate_result</a> = {
    <a href="#fld-error_rate_result.rate">rate</a> : real,
    <a href="#fld-error_rate_result.counts">counts</a> : edit_counts,
    <a href="#fld-error_rate_result.alignment">alignment</a> : NlpSimilarity.edit_op list
  }
  type <a href="#type-class_metrics">class_metrics</a> = {
    <a href="#fld-class_metrics.label">label</a> : string,
    <a href="#fld-class_metrics.precision">precision</a> : real,
    <a href="#fld-class_metrics.recall">recall</a> : real,
    <a href="#fld-class_metrics.f1">f1</a> : real,
    <a href="#fld-class_metrics.support">support</a> : int
  }
  type <a href="#type-classification_report">classification_report</a> = {
    <a href="#fld-classification_report.accuracy">accuracy</a> : real,
    <a href="#fld-classification_report.macrof1">macroF1</a> : real,
    <a href="#fld-classification_report.microf1">microF1</a> : real,
    <a href="#fld-classification_report.weightedf1">weightedF1</a> : real,
    <a href="#fld-classification_report.kappa">kappa</a> : real,
    <a href="#fld-classification_report.labels">labels</a> : string vector,
    <a href="#fld-classification_report.confusion">confusion</a> : int vector vector,
    <a href="#fld-classification_report.perclass">perClass</a> : class_metrics list
  }
  type <a href="#type-dep_score">dep_score</a> = {
    <a href="#fld-dep_score.uas">uas</a> : real,
    <a href="#fld-dep_score.las">las</a> : real,
    <a href="#fld-dep_score.totaltokens">totalTokens</a> : int,
    <a href="#fld-dep_score.unlabeledcorrect">unlabeledCorrect</a> : int,
    <a href="#fld-dep_score.labeledcorrect">labeledCorrect</a> : int
  }
  val <a href="#val-defaultbleuoptions">defaultBleuOptions</a> : bleu_options
  val <a href="#val-corpusbleu">corpusBleu</a> : bleu_options -&gt; (string list * string list list) list -&gt; bleu_result
  val <a href="#val-sentencebleu">sentenceBleu</a> : bleu_options -&gt; {<a href="#fld-sentencebleu.hyp">hyp</a> : string list, <a href="#fld-sentencebleu.refs">refs</a> : string list list} -&gt; bleu_result
  val <a href="#val-defaultchrfoptions">defaultChrfOptions</a> : chrf_options
  val <a href="#val-defaultchrfplusplusoptions">defaultChrfPlusPlusOptions</a> : chrf_options
  val <a href="#val-chrf">chrf</a> : chrf_options -&gt; (string * string list) list -&gt; real
  val <a href="#val-rouge">rouge</a> : rouge_kind -&gt; {<a href="#fld-rouge.hyp">hyp</a> : string list, <a href="#fld-rouge.refs">refs</a> : string list list} -&gt; prf
  val <a href="#val-rougecorpus">rougeCorpus</a> : rouge_kind -&gt; (string list * string list list) list -&gt; prf
  val <a href="#val-wer">wer</a> : {<a href="#fld-wer.ref">ref</a> : string list, <a href="#fld-wer.hyp">hyp</a> : string list} -&gt; error_rate_result
  val <a href="#val-wercorpus">werCorpus</a> : (string list * string list) list -&gt; {<a href="#fld-wercorpus.rate">rate</a> : real, <a href="#fld-wercorpus.counts">counts</a> : edit_counts}
  val <a href="#val-cer">cer</a> : {<a href="#fld-cer.ref">ref</a> : string, <a href="#fld-cer.hyp">hyp</a> : string} -&gt; error_rate_result
  val <a href="#val-classificationmetrics">classificationMetrics</a> : {<a href="#fld-classificationmetrics.gold">gold</a> : string list, <a href="#fld-classificationmetrics.pred">pred</a> : string list} -&gt; classification_report
  val <a href="#val-spanf1">spanF1</a> : {<a href="#fld-spanf1.gold">gold</a> : NlpTag.entity_span list list, <a href="#fld-spanf1.pred">pred</a> : NlpTag.entity_span list list} -&gt; prf
  val <a href="#val-docspanf1">docSpanF1</a> : {<a href="#fld-docspanf1.gold">gold</a> : NlpDoc.t list, <a href="#fld-docspanf1.pred">pred</a> : NlpDoc.t list} -&gt; prf
  val <a href="#val-uaslas">uasLas</a> : {<a href="#fld-uaslas.gold">gold</a> : NlpDoc.t list, <a href="#fld-uaslas.pred">pred</a> : NlpDoc.t list} -&gt; dep_score
  val <a href="#val-uaslasconllu">uasLasConllu</a> :
    {<a href="#fld-uaslasconllu.gold">gold</a> : NlpCorpus.conllu_sentence list, <a href="#fld-uaslasconllu.pred">pred</a> : NlpCorpus.conllu_sentence list} -&gt; dep_score
  val <a href="#val-perplexity">perplexity</a> : real list -&gt; real
  val <a href="#val-perplexityfromlogprobs">perplexityFromLogProbs</a> : real list -&gt; real
end
</pre>

### <a name="type-bleu_smoothing"></a>`bleu_smoothing`

```sml
datatype bleu_smoothing =
    None
  | Floor of real
  | AddK of real
  | Exp
```

SacreBLEU n-gram precision smoothing strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-none"></a>`None` |  | Unsmoothed raw clipped n-gram precision. |
| <a name="con-floor"></a>`Floor` | `real` | Replace zero matches with `eps / total` (e.g. `0.1`). |
| <a name="con-addk"></a>`AddK` | `real` | Add `k` smoothing to numerator and denominator for `n >= 2`. |
| <a name="con-exp"></a>`Exp` |  | Geometric-decay exponential smoothing (`1 / (2^k * total)`). |

### <a name="type-bleu_options"></a>`bleu_options`

```sml
type bleu_options = {
  maxOrder : int,
  smoothing : bleu_smoothing,
  effectiveOrder : bool
}
```

Configuration for [`corpusBleu`](#val-corpusbleu) and [`sentenceBleu`](#val-sentencebleu).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bleu_options.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-bleu_options.smoothing"></a>`smoothing` | `bleu_smoothing` |  |
| <a name="fld-bleu_options.effectiveorder"></a>`effectiveOrder` | `bool` |  |

### <a name="type-bleu_result"></a>`bleu_result`

```sml
type bleu_result = {
  score : real,
  precisions : real list,
  brevityPenalty : real,
  hypLen : int,
  refLen : int
}
```

BLEU evaluation summary with score in `[0.0, 1.0]`, per-order precisions, and brevity penalty.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bleu_result.score"></a>`score` | `real` |  |
| <a name="fld-bleu_result.precisions"></a>`precisions` | `real list` |  |
| <a name="fld-bleu_result.brevitypenalty"></a>`brevityPenalty` | `real` |  |
| <a name="fld-bleu_result.hyplen"></a>`hypLen` | `int` |  |
| <a name="fld-bleu_result.reflen"></a>`refLen` | `int` |  |

### <a name="type-chrf_options"></a>`chrf_options`

```sml
type chrf_options = {
  charOrder : int,
  wordOrder : int,
  beta : real,
  whitespace : bool
}
```

Configuration for chrF and chrF++ evaluation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chrf_options.charorder"></a>`charOrder` | `int` |  |
| <a name="fld-chrf_options.wordorder"></a>`wordOrder` | `int` |  |
| <a name="fld-chrf_options.beta"></a>`beta` | `real` |  |
| <a name="fld-chrf_options.whitespace"></a>`whitespace` | `bool` |  |

### <a name="type-rouge_kind"></a>`rouge_kind`

```sml
datatype rouge_kind =
    Rouge1
  | Rouge2
  | RougeL
```

ROUGE variant selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rouge1"></a>`Rouge1` |  | Unigram overlap F1. |
| <a name="con-rouge2"></a>`Rouge2` |  | Bigram overlap F1. |
| <a name="con-rougel"></a>`RougeL` |  | Longest-common-subsequence F1. |

### <a name="type-prf"></a>`prf`

```sml
type prf = {
  precision : real,
  recall : real,
  f1 : real
}
```

Precision, recall, and F1 triple in `[0.0, 1.0]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prf.precision"></a>`precision` | `real` |  |
| <a name="fld-prf.recall"></a>`recall` | `real` |  |
| <a name="fld-prf.f1"></a>`f1` | `real` |  |

### <a name="type-edit_counts"></a>`edit_counts`

```sml
type edit_counts = {
  substitutions : int,
  insertions : int,
  deletions : int,
  hits : int,
  refLen : int
}
```

Edit-operation counts for WER and CER (`S + I + D` over `refLen`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edit_counts.substitutions"></a>`substitutions` | `int` |  |
| <a name="fld-edit_counts.insertions"></a>`insertions` | `int` |  |
| <a name="fld-edit_counts.deletions"></a>`deletions` | `int` |  |
| <a name="fld-edit_counts.hits"></a>`hits` | `int` |  |
| <a name="fld-edit_counts.reflen"></a>`refLen` | `int` |  |

### <a name="type-error_rate_result"></a>`error_rate_result`

```sml
type error_rate_result = {
  rate : real,
  counts : edit_counts,
  alignment : NlpSimilarity.edit_op list
}
```

WER or CER score, edit breakdown, and optimal edit alignment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error_rate_result.rate"></a>`rate` | `real` |  |
| <a name="fld-error_rate_result.counts"></a>`counts` | `edit_counts` |  |
| <a name="fld-error_rate_result.alignment"></a>`alignment` | `NlpSimilarity.edit_op list` |  |

### <a name="type-class_metrics"></a>`class_metrics`

```sml
type class_metrics = {
  label : string,
  precision : real,
  recall : real,
  f1 : real,
  support : int
}
```

Per-class precision, recall, F1, and gold support count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_metrics.label"></a>`label` | `string` |  |
| <a name="fld-class_metrics.precision"></a>`precision` | `real` |  |
| <a name="fld-class_metrics.recall"></a>`recall` | `real` |  |
| <a name="fld-class_metrics.f1"></a>`f1` | `real` |  |
| <a name="fld-class_metrics.support"></a>`support` | `int` |  |

### <a name="type-classification_report"></a>`classification_report`

```sml
type classification_report = {
  accuracy : real,
  macroF1 : real,
  microF1 : real,
  weightedF1 : real,
  kappa : real,
  labels : string vector,
  confusion : int vector vector,
  perClass : class_metrics list
}
```

Full multi-class classification report with confusion matrix and Cohen's kappa.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classification_report.accuracy"></a>`accuracy` | `real` |  |
| <a name="fld-classification_report.macrof1"></a>`macroF1` | `real` |  |
| <a name="fld-classification_report.microf1"></a>`microF1` | `real` |  |
| <a name="fld-classification_report.weightedf1"></a>`weightedF1` | `real` |  |
| <a name="fld-classification_report.kappa"></a>`kappa` | `real` |  |
| <a name="fld-classification_report.labels"></a>`labels` | `string vector` |  |
| <a name="fld-classification_report.confusion"></a>`confusion` | `int vector vector` |  |
| <a name="fld-classification_report.perclass"></a>`perClass` | `class_metrics list` |  |

### <a name="type-dep_score"></a>`dep_score`

```sml
type dep_score = {
  uas : real,
  las : real,
  totalTokens : int,
  unlabeledCorrect : int,
  labeledCorrect : int
}
```

Unlabeled and labeled attachment scores for dependency parsing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dep_score.uas"></a>`uas` | `real` |  |
| <a name="fld-dep_score.las"></a>`las` | `real` |  |
| <a name="fld-dep_score.totaltokens"></a>`totalTokens` | `int` |  |
| <a name="fld-dep_score.unlabeledcorrect"></a>`unlabeledCorrect` | `int` |  |
| <a name="fld-dep_score.labeledcorrect"></a>`labeledCorrect` | `int` |  |

### <a name="val-defaultbleuoptions"></a>`defaultBleuOptions`

```sml
val defaultBleuOptions : bleu_options
```

Default corpus BLEU options (`maxOrder = 4`, `smoothing = Exp`, `effectiveOrder = false`).

**Example** `#maxOrder NlpEval.defaultBleuOptions = 4`

### <a name="val-corpusbleu"></a>`corpusBleu`

```sml
val corpusBleu : bleu_options -> (string list * string list list) list -> bleu_result
```

`corpusBleu opts pairs` computes corpus-level SacreBLEU over `(hyp, refs)` token lists.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `maxOrder < 1`, smoothing parameter is
negative, or any sample has an empty `refs` list.

**Example** `#score (NlpEval.corpusBleu NlpEval.defaultBleuOptions [(["a", "b", "c", "d"], [["a", "b", "c", "d"]])]) > 0.99`

### <a name="val-sentencebleu"></a>`sentenceBleu`

```sml
val sentenceBleu : bleu_options -> {hyp : string list, refs : string list list} -> bleu_result
```

`sentenceBleu opts {hyp, refs}` computes sentence-level BLEU with effective-order smoothing.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `maxOrder < 1` or `refs` is empty.

**Example** `#score (NlpEval.sentenceBleu NlpEval.defaultBleuOptions {hyp = ["hi"], refs = [["hi"]]}) > 0.99`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sentencebleu.hyp"></a>`hyp` | `string list` |  |
| <a name="fld-sentencebleu.refs"></a>`refs` | `string list list` |  |

### <a name="val-defaultchrfoptions"></a>`defaultChrfOptions`

```sml
val defaultChrfOptions : chrf_options
```

Default chrF options (`charOrder = 6`, `wordOrder = 0`, `beta = 2.0`, `whitespace = false`).

**Example** `#charOrder NlpEval.defaultChrfOptions = 6 andalso #wordOrder NlpEval.defaultChrfOptions = 0`

### <a name="val-defaultchrfplusplusoptions"></a>`defaultChrfPlusPlusOptions`

```sml
val defaultChrfPlusPlusOptions : chrf_options
```

Default chrF++ options (`charOrder = 6`, `wordOrder = 2`, `beta = 2.0`, `whitespace = false`).

**Example** `#wordOrder NlpEval.defaultChrfPlusPlusOptions = 2`

### <a name="val-chrf"></a>`chrf`

```sml
val chrf : chrf_options -> (string * string list) list -> real
```

`chrf opts pairs` computes corpus chrF or chrF++ F-beta score in `[0.0, 1.0]`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `charOrder < 1`, `wordOrder < 0`,
`beta <= 0.0`, or any `refs` list is empty.

**Example** `NlpEval.chrf NlpEval.defaultChrfOptions [("hello world", ["hello world"])] > 0.99`

### <a name="val-rouge"></a>`rouge`

```sml
val rouge : rouge_kind -> {hyp : string list, refs : string list list} -> prf
```

`rouge kind {hyp, refs}` computes ROUGE-1, ROUGE-2, or ROUGE-L precision/recall/F1.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `refs` is empty.

**Example** `#f1 (NlpEval.rouge NlpEval.RougeL {hyp = ["a", "b", "c"], refs = [["a", "b", "c"]]}) > 0.99`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rouge.hyp"></a>`hyp` | `string list` |  |
| <a name="fld-rouge.refs"></a>`refs` | `string list list` |  |

### <a name="val-rougecorpus"></a>`rougeCorpus`

```sml
val rougeCorpus : rouge_kind -> (string list * string list list) list -> prf
```

`rougeCorpus kind pairs` computes macro-averaged ROUGE across `(hyp, refs)` pairs.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any `refs` list is empty.

### <a name="val-wer"></a>`wer`

```sml
val wer : {ref : string list, hyp : string list} -> error_rate_result
```

`wer {ref, hyp}` computes Word Error Rate, `S/I/D/H/N` counts, and edit alignment.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if the alignment DP matrix exceeds resource bounds.

**Example** `#substitutions (#counts (NlpEval.wer {ref = ["the", "cat"], hyp = ["the", "dog"]})) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wer.ref"></a>`ref` | `string list` |  |
| <a name="fld-wer.hyp"></a>`hyp` | `string list` |  |

### <a name="val-wercorpus"></a>`werCorpus`

```sml
val werCorpus : (string list * string list) list -> {rate : real, counts : edit_counts}
```

`werCorpus pairs` computes corpus-level Word Error Rate across `(ref, hyp)` pairs.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if any sequence exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `Real.abs (#rate (NlpEval.werCorpus [(["a", "b"], ["a", "c"])]) - 0.5) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wercorpus.rate"></a>`rate` | `real` |  |
| <a name="fld-wercorpus.counts"></a>`counts` | `edit_counts` |  |

### <a name="val-cer"></a>`cer`

```sml
val cer : {ref : string, hyp : string} -> error_rate_result
```

`cer {ref, hyp}` computes Character Error Rate over Unicode scalars and edit alignment.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if the alignment DP matrix exceeds resource bounds.

**Example** `Real.abs (#rate (NlpEval.cer {ref = "cat", hyp = "car"}) - (1.0 / 3.0)) < 1e~9`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cer.ref"></a>`ref` | `string` |  |
| <a name="fld-cer.hyp"></a>`hyp` | `string` |  |

### <a name="val-classificationmetrics"></a>`classificationMetrics`

```sml
val classificationMetrics : {gold : string list, pred : string list} -> classification_report
```

`classificationMetrics {gold, pred}` computes accuracy, F1 scores, confusion matrix, and kappa.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if lists are empty or differ in length, and
`LimitExceeded` if distinct labels exceed confusion-matrix bounds.

**Example** `#kappa (NlpEval.classificationMetrics {gold = ["A", "B"], pred = ["A", "B"]}) > 0.99`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classificationmetrics.gold"></a>`gold` | `string list` |  |
| <a name="fld-classificationmetrics.pred"></a>`pred` | `string list` |  |

### <a name="val-spanf1"></a>`spanF1`

```sml
val spanF1 : {gold : NlpTag.entity_span list list, pred : NlpTag.entity_span list list} -> prf
```

`spanF1 {gold, pred}` computes exact-match entity span micro precision, recall, and F1.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `gold` and `pred` have different sentence counts.

**Example** `#f1 (NlpEval.spanF1 {gold = [[{label = "PER", startToken = 0, endToken = 1}]], pred = [[{label = "PER", startToken = 0, endToken = 1}]]}) > 0.99`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spanf1.gold"></a>`gold` | `NlpTag.entity_span list list` |  |
| <a name="fld-spanf1.pred"></a>`pred` | `NlpTag.entity_span list list` |  |

### <a name="val-docspanf1"></a>`docSpanF1`

```sml
val docSpanF1 : {gold : NlpDoc.t list, pred : NlpDoc.t list} -> prf
```

`docSpanF1 {gold, pred}` computes exact-match entity span micro P/R/F1 over [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) lists.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `gold` and `pred` lengths differ.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docspanf1.gold"></a>`gold` | `NlpDoc.t list` |  |
| <a name="fld-docspanf1.pred"></a>`pred` | `NlpDoc.t list` |  |

### <a name="val-uaslas"></a>`uasLas`

```sml
val uasLas : {gold : NlpDoc.t list, pred : NlpDoc.t list} -> dep_score
```

`uasLas {gold, pred}` computes unlabeled and labeled attachment scores over [`NlpDoc.t`](../sig/NLP_DOC.md#type-t) lists.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if document or token counts disagree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-uaslas.gold"></a>`gold` | `NlpDoc.t list` |  |
| <a name="fld-uaslas.pred"></a>`pred` | `NlpDoc.t list` |  |

### <a name="val-uaslasconllu"></a>`uasLasConllu`

```sml
val uasLasConllu :
  {gold : NlpCorpus.conllu_sentence list, pred : NlpCorpus.conllu_sentence list} -> dep_score
```

`uasLasConllu {gold, pred}` computes UAS and LAS over `WordId` tokens of CoNLL-U sentences.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if sentence or word token counts disagree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-uaslasconllu.gold"></a>`gold` | `NlpCorpus.conllu_sentence list` |  |
| <a name="fld-uaslasconllu.pred"></a>`pred` | `NlpCorpus.conllu_sentence list` |  |

### <a name="val-perplexity"></a>`perplexity`

```sml
val perplexity : real list -> real
```

`perplexity probs` computes `exp(-(1/N) * sum ln(p))` from positive token probabilities.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `probs` is empty or any probability is outside `(0.0, 1.0]`.

**Example** `Real.abs (NlpEval.perplexity [0.5, 0.5] - 2.0) < 1e~9`

### <a name="val-perplexityfromlogprobs"></a>`perplexityFromLogProbs`

```sml
val perplexityFromLogProbs : real list -> real
```

`perplexityFromLogProbs logProbs` computes `exp(-(1/N) * sum lp)` from natural log probabilities.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `logProbs` is empty or any log probability is `> 0.0` or non-finite.

**Example** `Real.abs (NlpEval.perplexityFromLogProbs [~0.0, ~0.0] - 1.0) < 1e~9`

## See also

[`NLP_CORPUS`](../sig/NLP_CORPUS.md), [`NLP_DOC`](../sig/NLP_DOC.md), [`NLP_TAG`](../sig/NLP_TAG.md), [`NLP_SIMILARITY`](../sig/NLP_SIMILARITY.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_eval\_sig.sml; do not edit.</sub>
