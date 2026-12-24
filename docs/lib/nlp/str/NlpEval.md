# structure NlpEval

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **NlpEval**

|  |  |
| --- | --- |
| Signature | [`NLP_EVAL`](../sig/NLP_EVAL.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/nlp/nlp\_eval.sml](../../../../lib/nlp/nlp_eval.sml) |

## Synopsis

```sml
structure NlpEval :> NLP_EVAL
```

Evaluation metrics for machine translation, summarization, speech recognition,
sequence labeling, dependency parsing, and language modeling
(docs/plans/lib/nlp.md, M12).

## Members

What each means is on [`NLP_EVAL`](../sig/NLP_EVAL.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bleu_options`](../sig/NLP_EVAL.md#type-bleu_options) | `{effectiveOrder : bool, maxOrder : int, smoothing : bleu_smoothing}` |
| type | [`bleu_result`](../sig/NLP_EVAL.md#type-bleu_result) | `{brevityPenalty : real, hypLen : int, precisions : real list, refLen : int, score : real}` |
| datatype | [`bleu_smoothing`](../sig/NLP_EVAL.md#type-bleu_smoothing) | `None` &#124; `Floor` &#124; `AddK` &#124; `Exp` |
| type | [`chrf_options`](../sig/NLP_EVAL.md#type-chrf_options) | `{beta : real, charOrder : int, whitespace : bool, wordOrder : int}` |
| type | [`class_metrics`](../sig/NLP_EVAL.md#type-class_metrics) | `{f1 : real, label : string, precision : real, recall : real, support : int}` |
| type | [`classification_report`](../sig/NLP_EVAL.md#type-classification_report) | `{accuracy : real, confusion : int vector vector, kappa : real, labels : string vector, macroF1 : real, microF1 : real, perClass : class_metrics list, weightedF1 : real}` |
| type | [`dep_score`](../sig/NLP_EVAL.md#type-dep_score) | `{labeledCorrect : int, las : real, totalTokens : int, uas : real, unlabeledCorrect : int}` |
| type | [`edit_counts`](../sig/NLP_EVAL.md#type-edit_counts) | `{deletions : int, hits : int, insertions : int, refLen : int, substitutions : int}` |
| type | [`error_rate_result`](../sig/NLP_EVAL.md#type-error_rate_result) | `{alignment : NlpSimilarity.edit_op list, counts : edit_counts, rate : real}` |
| type | [`prf`](../sig/NLP_EVAL.md#type-prf) | `{f1 : real, precision : real, recall : real}` |
| datatype | [`rouge_kind`](../sig/NLP_EVAL.md#type-rouge_kind) | `Rouge1` &#124; `Rouge2` &#124; `RougeL` |
| val | [`cer`](../sig/NLP_EVAL.md#val-cer) | `{hyp : string, ref : string} -> error_rate_result` |
| val | [`chrf`](../sig/NLP_EVAL.md#val-chrf) | `chrf_options -> (string * string list) list -> real` |
| val | [`classificationMetrics`](../sig/NLP_EVAL.md#val-classificationmetrics) | `{gold : string list, pred : string list} -> classification_report` |
| val | [`corpusBleu`](../sig/NLP_EVAL.md#val-corpusbleu) | `bleu_options -> (string list * string list list) list -> bleu_result` |
| val | [`defaultBleuOptions`](../sig/NLP_EVAL.md#val-defaultbleuoptions) | `bleu_options` |
| val | [`defaultChrfOptions`](../sig/NLP_EVAL.md#val-defaultchrfoptions) | `chrf_options` |
| val | [`defaultChrfPlusPlusOptions`](../sig/NLP_EVAL.md#val-defaultchrfplusplusoptions) | `chrf_options` |
| val | [`docSpanF1`](../sig/NLP_EVAL.md#val-docspanf1) | `{gold : NlpDoc.t list, pred : NlpDoc.t list} -> prf` |
| val | [`perplexity`](../sig/NLP_EVAL.md#val-perplexity) | `real list -> real` |
| val | [`perplexityFromLogProbs`](../sig/NLP_EVAL.md#val-perplexityfromlogprobs) | `real list -> real` |
| val | [`rouge`](../sig/NLP_EVAL.md#val-rouge) | `rouge_kind -> {hyp : string list, refs : string list list} -> prf` |
| val | [`rougeCorpus`](../sig/NLP_EVAL.md#val-rougecorpus) | `rouge_kind -> (string list * string list list) list -> prf` |
| val | [`sentenceBleu`](../sig/NLP_EVAL.md#val-sentencebleu) | `bleu_options -> {hyp : string list, refs : string list list} -> bleu_result` |
| val | [`spanF1`](../sig/NLP_EVAL.md#val-spanf1) | `{gold : {endToken : int, label : string, startToken : int} list list, pred : {endToken : int, label : string, startToken : int} list list} -> prf` |
| val | [`uasLas`](../sig/NLP_EVAL.md#val-uaslas) | `{gold : NlpDoc.t list, pred : NlpDoc.t list} -> dep_score` |
| val | [`uasLasConllu`](../sig/NLP_EVAL.md#val-uaslasconllu) | `{gold : {comments : string list, sentId : string option, text : string option, tokens : {deprel : string option, deps : (string * string) list, feats : (string * string) list, form : string, head : int option, id : NlpCorpus.conllu_id, lemma : string option, misc : (string * string) list, upos : string option, xpos : string option} vector} list, pred : {comments : string list, sentId : string option, text : string option, tokens : {deprel : string option, deps : (string * string) list, feats : (string * string) list, form : string, head : int option, id : NlpCorpus.conllu_id, lemma : string option, misc : (string * string) list, upos : string option, xpos : string option} vector} list} -> dep_score` |
| val | [`wer`](../sig/NLP_EVAL.md#val-wer) | `{hyp : string list, ref : string list} -> error_rate_result` |
| val | [`werCorpus`](../sig/NLP_EVAL.md#val-wercorpus) | `(string list * string list) list -> {counts : edit_counts, rate : real}` |

---

<sub>Generated by runedoc from lib/nlp/nlp\_eval.sml; do not edit.</sub>
