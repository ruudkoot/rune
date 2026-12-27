# signature NLP_TEXT

[Natural Language Processing](../README.md) &rsaquo; Machine learning and NLP &rsaquo; **NLP_TEXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_text\_sig.sml](../../../../lib/nlp/nlp_text_sig.sml) |

## Synopsis

```sml
signature NLP_TEXT
structure NlpText :> NLP_TEXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpText`](../str/NlpText.md) | Keyword extraction (RAKE, TextRank), extractive summarization (TextRank, LexRank), Naive Bayes and TF-IDF Logistic Regression classifiers, and VADER sentiment analysis (docs/plans/lib/nlp.md, M12). | [lib/nlp/nlp\_text.sml](../../../../lib/nlp/nlp_text.sml) |

Keyword extraction, extractive summarization, text classification, and VADER sentiment.

Provides RAKE and TextRank keyphrases, TextRank and LexRank summarization,
Naive Bayes and TF-IDF Logistic Regression classifiers, and VADER sentiment.

## Interface

<pre>
signature NLP_TEXT =
sig
  type <a href="#type-keyword">keyword</a> = {
    <a href="#fld-keyword.phrase">phrase</a> : string,
    <a href="#fld-keyword.score">score</a> : real
  }
  type <a href="#type-ranked_sentence">ranked_sentence</a> = {
    <a href="#fld-ranked_sentence.index">index</a> : int,
    <a href="#fld-ranked_sentence.text">text</a> : string,
    <a href="#fld-ranked_sentence.score">score</a> : real
  }
  type <a href="#type-rake_options">rake_options</a> = {
    <a href="#fld-rake_options.language">language</a> : string,
    <a href="#fld-rake_options.minwords">minWords</a> : int,
    <a href="#fld-rake_options.maxwords">maxWords</a> : int,
    <a href="#fld-rake_options.topk">topK</a> : int
  }
  type <a href="#type-textrank_keyword_options">textrank_keyword_options</a> = {
    <a href="#fld-textrank_keyword_options.language">language</a> : string,
    <a href="#fld-textrank_keyword_options.window">window</a> : int,
    <a href="#fld-textrank_keyword_options.damping">damping</a> : real,
    <a href="#fld-textrank_keyword_options.maxiter">maxIter</a> : int,
    <a href="#fld-textrank_keyword_options.tol">tol</a> : real,
    <a href="#fld-textrank_keyword_options.topk">topK</a> : int
  }
  type <a href="#type-summarize_options">summarize_options</a> = {
    <a href="#fld-summarize_options.language">language</a> : string,
    <a href="#fld-summarize_options.damping">damping</a> : real,
    <a href="#fld-summarize_options.maxiter">maxIter</a> : int,
    <a href="#fld-summarize_options.tol">tol</a> : real,
    <a href="#fld-summarize_options.topk">topK</a> : int
  }
  datatype <a href="#type-nb_variant">nb_variant</a> =
      <a href="#con-multinomial">Multinomial</a>
    | <a href="#con-complement">Complement</a>
  type <a href="#type-nb_options">nb_options</a> = {
    <a href="#fld-nb_options.variant">variant</a> : nb_variant,
    <a href="#fld-nb_options.alpha">alpha</a> : real,
    <a href="#fld-nb_options.fitprior">fitPrior</a> : bool
  }
  type <a href="#type-nb_classifier">nb_classifier</a>
  type <a href="#type-logistic_options">logistic_options</a> = {
    <a href="#fld-logistic_options.l2">l2</a> : real,
    <a href="#fld-logistic_options.maxiter">maxIter</a> : int,
    <a href="#fld-logistic_options.tol">tol</a> : real,
    <a href="#fld-logistic_options.mindf">minDf</a> : int
  }
  type <a href="#type-logistic_classifier">logistic_classifier</a>
  type <a href="#type-class_prediction">class_prediction</a> = {
    <a href="#fld-class_prediction.label">label</a> : string,
    <a href="#fld-class_prediction.score">score</a> : real,
    <a href="#fld-class_prediction.probs">probs</a> : (string * real) list
  }
  type <a href="#type-vader_score">vader_score</a> = {
    <a href="#fld-vader_score.neg">neg</a> : real,
    <a href="#fld-vader_score.neu">neu</a> : real,
    <a href="#fld-vader_score.pos">pos</a> : real,
    <a href="#fld-vader_score.compound">compound</a> : real
  }
  val <a href="#val-defaultrakeoptions">defaultRakeOptions</a> : rake_options
  val <a href="#val-rake">rake</a> : rake_options -&gt; string -&gt; keyword list
  val <a href="#val-defaulttextrankkeywordoptions">defaultTextRankKeywordOptions</a> : textrank_keyword_options
  val <a href="#val-textrankkeywords">textRankKeywords</a> : textrank_keyword_options -&gt; string -&gt; keyword list
  val <a href="#val-defaultsummarizeoptions">defaultSummarizeOptions</a> : summarize_options
  val <a href="#val-textranksummarize">textRankSummarize</a> : summarize_options -&gt; string -&gt; ranked_sentence list
  val <a href="#val-lexranksummarize">lexRankSummarize</a> : summarize_options -&gt; string -&gt; ranked_sentence list
  val <a href="#val-defaultnboptions">defaultNbOptions</a> : nb_options
  val <a href="#val-trainnaivebayes">trainNaiveBayes</a> : nb_options -&gt; (string list * string) list -&gt; nb_classifier
  val <a href="#val-predictnaivebayes">predictNaiveBayes</a> : nb_classifier -&gt; string list -&gt; class_prediction
  val <a href="#val-defaultlogisticoptions">defaultLogisticOptions</a> : logistic_options
  val <a href="#val-trainlogistic">trainLogistic</a> : logistic_options -&gt; (string list * string) list -&gt; logistic_classifier
  val <a href="#val-predictlogistic">predictLogistic</a> : logistic_classifier -&gt; string list -&gt; class_prediction
  val <a href="#val-sentimentvader">sentimentVader</a> : string -&gt; vader_score
end
</pre>

### <a name="type-keyword"></a>`keyword`

```sml
type keyword = {
  phrase : string,
  score : real
}
```

Extracted keyphrase and relevance score.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keyword.phrase"></a>`phrase` | `string` |  |
| <a name="fld-keyword.score"></a>`score` | `real` |  |

### <a name="type-ranked_sentence"></a>`ranked_sentence`

```sml
type ranked_sentence = {
  index : int,
  text : string,
  score : real
}
```

Ranked summary sentence with 0-based document sentence index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ranked_sentence.index"></a>`index` | `int` |  |
| <a name="fld-ranked_sentence.text"></a>`text` | `string` |  |
| <a name="fld-ranked_sentence.score"></a>`score` | `real` |  |

### <a name="type-rake_options"></a>`rake_options`

```sml
type rake_options = {
  language : string,
  minWords : int,
  maxWords : int,
  topK : int
}
```

Configuration for RAKE keyword extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rake_options.language"></a>`language` | `string` |  |
| <a name="fld-rake_options.minwords"></a>`minWords` | `int` |  |
| <a name="fld-rake_options.maxwords"></a>`maxWords` | `int` |  |
| <a name="fld-rake_options.topk"></a>`topK` | `int` |  |

### <a name="type-textrank_keyword_options"></a>`textrank_keyword_options`

```sml
type textrank_keyword_options = {
  language : string,
  window : int,
  damping : real,
  maxIter : int,
  tol : real,
  topK : int
}
```

Configuration for TextRank keyword extraction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-textrank_keyword_options.language"></a>`language` | `string` |  |
| <a name="fld-textrank_keyword_options.window"></a>`window` | `int` |  |
| <a name="fld-textrank_keyword_options.damping"></a>`damping` | `real` |  |
| <a name="fld-textrank_keyword_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-textrank_keyword_options.tol"></a>`tol` | `real` |  |
| <a name="fld-textrank_keyword_options.topk"></a>`topK` | `int` |  |

### <a name="type-summarize_options"></a>`summarize_options`

```sml
type summarize_options = {
  language : string,
  damping : real,
  maxIter : int,
  tol : real,
  topK : int
}
```

Configuration for TextRank and LexRank extractive summarization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-summarize_options.language"></a>`language` | `string` |  |
| <a name="fld-summarize_options.damping"></a>`damping` | `real` |  |
| <a name="fld-summarize_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-summarize_options.tol"></a>`tol` | `real` |  |
| <a name="fld-summarize_options.topk"></a>`topK` | `int` |  |

### <a name="type-nb_variant"></a>`nb_variant`

```sml
datatype nb_variant =
    Multinomial
  | Complement
```

Naive Bayes model family.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-multinomial"></a>`Multinomial` |  | Standard multinomial Naive Bayes with Laplace/Lidstone smoothing. |
| <a name="con-complement"></a>`Complement` |  | Complement Naive Bayes suited for imbalanced class distributions. |

### <a name="type-nb_options"></a>`nb_options`

```sml
type nb_options = {
  variant : nb_variant,
  alpha : real,
  fitPrior : bool
}
```

Hyperparameters for [`trainNaiveBayes`](#val-trainnaivebayes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nb_options.variant"></a>`variant` | `nb_variant` |  |
| <a name="fld-nb_options.alpha"></a>`alpha` | `real` |  |
| <a name="fld-nb_options.fitprior"></a>`fitPrior` | `bool` |  |

### <a name="type-nb_classifier"></a>`nb_classifier`

```sml
type nb_classifier
```

Trained Naive Bayes text classifier.

### <a name="type-logistic_options"></a>`logistic_options`

```sml
type logistic_options = {
  l2 : real,
  maxIter : int,
  tol : real,
  minDf : int
}
```

Hyperparameters for [`trainLogistic`](#val-trainlogistic).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logistic_options.l2"></a>`l2` | `real` |  |
| <a name="fld-logistic_options.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-logistic_options.tol"></a>`tol` | `real` |  |
| <a name="fld-logistic_options.mindf"></a>`minDf` | `int` |  |

### <a name="type-logistic_classifier"></a>`logistic_classifier`

```sml
type logistic_classifier
```

Trained L2-regularized TF-IDF logistic regression classifier.

### <a name="type-class_prediction"></a>`class_prediction`

```sml
type class_prediction = {
  label : string,
  score : real,
  probs : (string * real) list
}
```

Predicted class label, confidence, and full probability distribution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_prediction.label"></a>`label` | `string` |  |
| <a name="fld-class_prediction.score"></a>`score` | `real` |  |
| <a name="fld-class_prediction.probs"></a>`probs` | `(string * real) list` |  |

### <a name="type-vader_score"></a>`vader_score`

```sml
type vader_score = {
  neg : real,
  neu : real,
  pos : real,
  compound : real
}
```

VADER sentiment proportions and normalized compound score in `[-1.0, 1.0]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vader_score.neg"></a>`neg` | `real` |  |
| <a name="fld-vader_score.neu"></a>`neu` | `real` |  |
| <a name="fld-vader_score.pos"></a>`pos` | `real` |  |
| <a name="fld-vader_score.compound"></a>`compound` | `real` |  |

### <a name="val-defaultrakeoptions"></a>`defaultRakeOptions`

```sml
val defaultRakeOptions : rake_options
```

Default RAKE options (`language = "en"`, `minWords = 1`, `maxWords = 4`, `topK = 10`).

**Example** `#maxWords NlpText.defaultRakeOptions = 4`

### <a name="val-rake"></a>`rake`

```sml
val rake : rake_options -> string -> keyword list
```

`rake opts text` extracts keyphrases from `text` via Rapid Automatic Keyword Extraction.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `minWords < 1`, `maxWords < minWords`,
or `topK < 0`, and `LimitExceeded` if `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `not (List.null (NlpText.rake NlpText.defaultRakeOptions "Linear algebra and natural language processing algorithms."))`

### <a name="val-defaulttextrankkeywordoptions"></a>`defaultTextRankKeywordOptions`

```sml
val defaultTextRankKeywordOptions : textrank_keyword_options
```

Default TextRank keyword options (`language = "en"`, `window = 4`, `damping = 0.85`, `maxIter = 100`, `tol = 1e~6`, `topK = 10`).

**Example** `#window NlpText.defaultTextRankKeywordOptions = 4`

### <a name="val-textrankkeywords"></a>`textRankKeywords`

```sml
val textRankKeywords : textrank_keyword_options -> string -> keyword list
```

`textRankKeywords opts text` extracts top keyphrases from `text` via co-occurrence PageRank.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if options are out of range, and
`LimitExceeded` if `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `not (List.null (NlpText.textRankKeywords NlpText.defaultTextRankKeywordOptions "Graph algorithms rank keywords in natural language documents."))`

### <a name="val-defaultsummarizeoptions"></a>`defaultSummarizeOptions`

```sml
val defaultSummarizeOptions : summarize_options
```

Default summarization options (`language = "en"`, `damping = 0.85`, `maxIter = 100`, `tol = 1e~6`, `topK = 3`).

**Example** `#topK NlpText.defaultSummarizeOptions = 3`

### <a name="val-textranksummarize"></a>`textRankSummarize`

```sml
val textRankSummarize : summarize_options -> string -> ranked_sentence list
```

`textRankSummarize opts text` ranks sentences in `text` using overlap-graph PageRank.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if options are invalid, and
`LimitExceeded` if `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `length (NlpText.textRankSummarize NlpText.defaultSummarizeOptions "Cats sleep. Cats purr softly. Dogs run outside.") >= 2`

### <a name="val-lexranksummarize"></a>`lexRankSummarize`

```sml
val lexRankSummarize : summarize_options -> string -> ranked_sentence list
```

`lexRankSummarize opts text` ranks sentences in `text` via TF-IDF cosine similarity PageRank.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if options are invalid, and
`LimitExceeded` if `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `length (NlpText.lexRankSummarize NlpText.defaultSummarizeOptions "NLP parses text. Text parsing helps search. Weather is sunny.") >= 2`

### <a name="val-defaultnboptions"></a>`defaultNbOptions`

```sml
val defaultNbOptions : nb_options
```

Default Naive Bayes options (`variant = Multinomial`, `alpha = 1.0`, `fitPrior = true`).

**Example** `#variant NlpText.defaultNbOptions = NlpText.Multinomial`

### <a name="val-trainnaivebayes"></a>`trainNaiveBayes`

```sml
val trainNaiveBayes : nb_options -> (string list * string) list -> nb_classifier
```

`trainNaiveBayes opts samples` trains a Multinomial or Complement Naive Bayes model
over `(tokens, label)` pairs.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `samples` is empty or `alpha <= 0.0`,
and `LimitExceeded` if vocabulary exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `let val m = NlpText.trainNaiveBayes NlpText.defaultNbOptions [(["good", "great"], "pos"), (["bad", "awful"], "neg")] in #label (NlpText.predictNaiveBayes m ["good"]) = "pos" end`

### <a name="val-predictnaivebayes"></a>`predictNaiveBayes`

```sml
val predictNaiveBayes : nb_classifier -> string list -> class_prediction
```

`predictNaiveBayes model tokens` predicts the class label and normalized probabilities
for `tokens`.

**Example** `let val m = NlpText.trainNaiveBayes NlpText.defaultNbOptions [(["cat"], "a"), (["dog"], "b")] in #score (NlpText.predictNaiveBayes m ["cat"]) > 0.5 end`

### <a name="val-defaultlogisticoptions"></a>`defaultLogisticOptions`

```sml
val defaultLogisticOptions : logistic_options
```

Default L2-regularized TF-IDF logistic regression options (`l2 = 0.1`, `maxIter = 100`, `tol = 1e~6`, `minDf = 1`).

**Example** `#minDf NlpText.defaultLogisticOptions = 1`

### <a name="val-trainlogistic"></a>`trainLogistic`

```sml
val trainLogistic : logistic_options -> (string list * string) list -> logistic_classifier
```

`trainLogistic opts samples` trains a multi-class L2-regularized TF-IDF logistic
regression classifier using L-BFGS.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `samples` is empty, `l2 < 0.0`,
`maxIter < 1`, or `minDf < 1`, and `LimitExceeded` if vocabulary exceeds limits.

**Example** `let val m = NlpText.trainLogistic NlpText.defaultLogisticOptions [(["win", "prize"], "spam"), (["meeting", "notes"], "ham")] in #label (NlpText.predictLogistic m ["win"]) = "spam" end`

### <a name="val-predictlogistic"></a>`predictLogistic`

```sml
val predictLogistic : logistic_classifier -> string list -> class_prediction
```

`predictLogistic model tokens` predicts class probabilities for `tokens` using
the fitted TF-IDF vectorizer and softmax weights.

**Example** `let val m = NlpText.trainLogistic NlpText.defaultLogisticOptions [(["yes"], "p"), (["no"], "n")] in #score (NlpText.predictLogistic m ["yes"]) > 0.5 end`

### <a name="val-sentimentvader"></a>`sentimentVader`

```sml
val sentimentVader : string -> vader_score
```

`sentimentVader text` computes VADER sentiment scores (`neg`, `neu`, `pos`, `compound`)
using a demand-loaded lexicon and rule modifiers.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `LimitExceeded` if `text` exceeds [`NlpLimits.defaults`](../sig/NLP_LIMITS.md#val-defaults).

**Example** `#compound (NlpText.sentimentVader "This is VERY good!!") > 0.5`

## See also

[`NLP_SEGMENT`](../sig/NLP_SEGMENT.md), [`NLP_STATS`](../sig/NLP_STATS.md), [`NLP_LIMITS`](../sig/NLP_LIMITS.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_text\_sig.sml; do not edit.</sub>
