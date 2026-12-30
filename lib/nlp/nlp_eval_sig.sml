(* Evaluation metrics for machine translation, summarization, speech recognition,
   sequence labeling, dependency parsing, and language modeling.

   Area: Machine learning and NLP

   See also: `NLP_CORPUS`, `NLP_DOC`, `NLP_TAG`, `NLP_SIMILARITY` *)
signature NLP_EVAL =
sig
  (* SacreBLEU n-gram precision smoothing strategy. *)
  datatype bleu_smoothing =
      None         (* Unsmoothed raw clipped n-gram precision. *)
    | Floor of real (* Replace zero matches with `eps / total` (e.g. `0.1`). *)
    | AddK of real  (* Add `k` smoothing to numerator and denominator for `n >= 2`. *)
    | Exp           (* Geometric-decay exponential smoothing (`1 / (2^k * total)`). *)

  (* Configuration for `corpusBleu` and `sentenceBleu`. *)
  type bleu_options = {
    maxOrder : int,
    smoothing : bleu_smoothing,
    effectiveOrder : bool
  }

  (* BLEU evaluation summary with score in `[0.0, 1.0]`, per-order precisions, and brevity penalty. *)
  type bleu_result = {
    score : real,
    precisions : real list,
    brevityPenalty : real,
    hypLen : int,
    refLen : int
  }

  (* Configuration for chrF and chrF++ evaluation. *)
  type chrf_options = {
    charOrder : int,
    wordOrder : int,
    beta : real,
    whitespace : bool
  }

  (* ROUGE variant selector. *)
  datatype rouge_kind =
      Rouge1 (* Unigram overlap F1. *)
    | Rouge2 (* Bigram overlap F1. *)
    | RougeL (* Longest-common-subsequence F1. *)

  (* Precision, recall, and F1 triple in `[0.0, 1.0]`. *)
  type prf = {
    precision : real,
    recall : real,
    f1 : real
  }

  (* Edit-operation counts for WER and CER (`S + I + D` over `refLen`). *)
  type edit_counts = {
    substitutions : int,
    insertions : int,
    deletions : int,
    hits : int,
    refLen : int
  }

  (* WER or CER score, edit breakdown, and optimal edit alignment. *)
  type error_rate_result = {
    rate : real,
    counts : edit_counts,
    alignment : NlpSimilarity.edit_op list
  }

  (* Per-class precision, recall, F1, and gold support count. *)
  type class_metrics = {
    label : string,
    precision : real,
    recall : real,
    f1 : real,
    support : int
  }

  (* Full multi-class classification report with confusion matrix and Cohen's kappa. *)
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

  (* Unlabeled and labeled attachment scores for dependency parsing. *)
  type dep_score = {
    uas : real,
    las : real,
    totalTokens : int,
    unlabeledCorrect : int,
    labeledCorrect : int
  }

  (* Default corpus BLEU options (`maxOrder = 4`, `smoothing = Exp`, `effectiveOrder = false`).

     Example: `#maxOrder NlpEval.defaultBleuOptions = 4` *)
  val defaultBleuOptions : bleu_options

  (* `corpusBleu opts pairs` computes corpus-level SacreBLEU over `(hyp, refs)` token lists.

     Raises: `NlpError.Error` with `Format` if `maxOrder < 1`, smoothing parameter is
     negative, or any sample has an empty `refs` list.

     Example: `#score (NlpEval.corpusBleu NlpEval.defaultBleuOptions [(["a", "b", "c", "d"], [["a", "b", "c", "d"]])]) > 0.99` *)
  val corpusBleu : bleu_options -> (string list * string list list) list -> bleu_result

  (* `sentenceBleu opts {hyp, refs}` computes sentence-level BLEU with effective-order smoothing.

     Raises: `NlpError.Error` with `Format` if `maxOrder < 1` or `refs` is empty.

     Example: `#score (NlpEval.sentenceBleu NlpEval.defaultBleuOptions {hyp = ["hi"], refs = [["hi"]]}) > 0.99` *)
  val sentenceBleu : bleu_options -> {hyp : string list, refs : string list list} -> bleu_result

  (* Default chrF options (`charOrder = 6`, `wordOrder = 0`, `beta = 2.0`, `whitespace = false`).

     Example: `#charOrder NlpEval.defaultChrfOptions = 6 andalso #wordOrder NlpEval.defaultChrfOptions = 0` *)
  val defaultChrfOptions : chrf_options

  (* Default chrF++ options (`charOrder = 6`, `wordOrder = 2`, `beta = 2.0`, `whitespace = false`).

     Example: `#wordOrder NlpEval.defaultChrfPlusPlusOptions = 2` *)
  val defaultChrfPlusPlusOptions : chrf_options

  (* `chrf opts pairs` computes corpus chrF or chrF++ F-beta score in `[0.0, 1.0]`.

     Raises: `NlpError.Error` with `Format` if `charOrder < 1`, `wordOrder < 0`,
     `beta <= 0.0`, or any `refs` list is empty.

     Example: `NlpEval.chrf NlpEval.defaultChrfOptions [("hello world", ["hello world"])] > 0.99` *)
  val chrf : chrf_options -> (string * string list) list -> real

  (* `rouge kind {hyp, refs}` computes ROUGE-1, ROUGE-2, or ROUGE-L precision/recall/F1.

     Raises: `NlpError.Error` with `Format` if `refs` is empty.

     Example: `#f1 (NlpEval.rouge NlpEval.RougeL {hyp = ["a", "b", "c"], refs = [["a", "b", "c"]]}) > 0.99` *)
  val rouge : rouge_kind -> {hyp : string list, refs : string list list} -> prf

  (* `rougeCorpus kind pairs` computes macro-averaged ROUGE across `(hyp, refs)` pairs.

     Raises: `NlpError.Error` with `Format` if any `refs` list is empty. *)
  val rougeCorpus : rouge_kind -> (string list * string list list) list -> prf

  (* `wer {ref, hyp}` computes Word Error Rate, `S/I/D/H/N` counts, and edit alignment.

     Raises: `NlpError.Error` with `LimitExceeded` if the alignment DP matrix exceeds resource bounds.

     Example: `#substitutions (#counts (NlpEval.wer {ref = ["the", "cat"], hyp = ["the", "dog"]})) = 1` *)
  val wer : {ref : string list, hyp : string list} -> error_rate_result

  (* `werCorpus pairs` computes corpus-level Word Error Rate across `(ref, hyp)` pairs.

     Raises: `NlpError.Error` with `LimitExceeded` if any sequence exceeds `NlpLimits.defaults`.

     Example: `Real.abs (#rate (NlpEval.werCorpus [(["a", "b"], ["a", "c"])]) - 0.5) < 1e~9` *)
  val werCorpus : (string list * string list) list -> {rate : real, counts : edit_counts}

  (* `cer {ref, hyp}` computes Character Error Rate over Unicode scalars and edit alignment.

     Raises: `NlpError.Error` with `LimitExceeded` if the alignment DP matrix exceeds resource bounds.

     Example: `Real.abs (#rate (NlpEval.cer {ref = "cat", hyp = "car"}) - (1.0 / 3.0)) < 1e~9` *)
  val cer : {ref : string, hyp : string} -> error_rate_result

  (* `classificationMetrics {gold, pred}` computes accuracy, F1 scores, confusion matrix, and kappa.

     Raises: `NlpError.Error` with `Format` if lists are empty or differ in length, and
     `LimitExceeded` if distinct labels exceed confusion-matrix bounds.

     Example: `#kappa (NlpEval.classificationMetrics {gold = ["A", "B"], pred = ["A", "B"]}) > 0.99` *)
  val classificationMetrics : {gold : string list, pred : string list} -> classification_report

  (* `spanF1 {gold, pred}` computes exact-match entity span micro precision, recall, and F1.

     Raises: `NlpError.Error` with `Format` if `gold` and `pred` have different sentence counts.

     Example: `#f1 (NlpEval.spanF1 {gold = [[{label = "PER", startToken = 0, endToken = 1}]], pred = [[{label = "PER", startToken = 0, endToken = 1}]]}) > 0.99` *)
  val spanF1 : {gold : NlpTag.entity_span list list, pred : NlpTag.entity_span list list} -> prf

  (* `docSpanF1 {gold, pred}` computes exact-match entity span micro P/R/F1 over `NlpDoc.t` lists.

     Raises: `NlpError.Error` with `Format` if `gold` and `pred` lengths differ. *)
  val docSpanF1 : {gold : NlpDoc.t list, pred : NlpDoc.t list} -> prf

  (* `uasLas {gold, pred}` computes unlabeled and labeled attachment scores over `NlpDoc.t` lists.

     Raises: `NlpError.Error` with `Format` if document or token counts disagree. *)
  val uasLas : {gold : NlpDoc.t list, pred : NlpDoc.t list} -> dep_score

  (* `uasLasConllu {gold, pred}` computes UAS and LAS over `WordId` tokens of CoNLL-U sentences.

     Raises: `NlpError.Error` with `Format` if sentence or word token counts disagree. *)
  val uasLasConllu :
    {gold : NlpCorpus.conllu_sentence list, pred : NlpCorpus.conllu_sentence list} -> dep_score

  (* `perplexity probs` computes `exp(-(1/N) * sum ln(p))` from positive token probabilities.

     Raises: `NlpError.Error` with `Format` if `probs` is empty or any probability is outside `(0.0, 1.0]`.

     Example: `Real.abs (NlpEval.perplexity [0.5, 0.5] - 2.0) < 1e~9` *)
  val perplexity : real list -> real

  (* `perplexityFromLogProbs logProbs` computes `exp(-(1/N) * sum lp)` from natural log probabilities.

     Raises: `NlpError.Error` with `Format` if `logProbs` is empty or any log probability is `> 0.0` or non-finite.

     Example: `Real.abs (NlpEval.perplexityFromLogProbs [~0.0, ~0.0] - 1.0) < 1e~9` *)
  val perplexityFromLogProbs : real list -> real
end
