(* Keyword extraction, extractive summarization, text classification, and VADER sentiment.

   Provides RAKE and TextRank keyphrases, TextRank and LexRank summarization,
   Naive Bayes and TF-IDF Logistic Regression classifiers, and VADER sentiment.

   Area: Machine learning and NLP

   See also: `NLP_SEGMENT`, `NLP_STATS`, `NLP_LIMITS`, `NLP_ERROR` *)
signature NLP_TEXT =
sig
  (* Extracted keyphrase and relevance score. *)
  type keyword = {
    phrase : string,
    score : real
  }

  (* Ranked summary sentence with 0-based document sentence index. *)
  type ranked_sentence = {
    index : int,
    text : string,
    score : real
  }

  (* Configuration for RAKE keyword extraction. *)
  type rake_options = {
    language : string,
    minWords : int,
    maxWords : int,
    topK : int
  }

  (* Configuration for TextRank keyword extraction. *)
  type textrank_keyword_options = {
    language : string,
    window : int,
    damping : real,
    maxIter : int,
    tol : real,
    topK : int
  }

  (* Configuration for TextRank and LexRank extractive summarization. *)
  type summarize_options = {
    language : string,
    damping : real,
    maxIter : int,
    tol : real,
    topK : int
  }

  (* Naive Bayes model family. *)
  datatype nb_variant =
      Multinomial (* Standard multinomial Naive Bayes with Laplace/Lidstone smoothing. *)
    | Complement  (* Complement Naive Bayes suited for imbalanced class distributions. *)

  (* Hyperparameters for `trainNaiveBayes`. *)
  type nb_options = {
    variant : nb_variant,
    alpha : real,
    fitPrior : bool
  }

  (* Trained Naive Bayes text classifier. *)
  type nb_classifier

  (* Hyperparameters for `trainLogistic`. *)
  type logistic_options = {
    l2 : real,
    maxIter : int,
    tol : real,
    minDf : int
  }

  (* Trained L2-regularized TF-IDF logistic regression classifier. *)
  type logistic_classifier

  (* Predicted class label, confidence, and full probability distribution. *)
  type class_prediction = {
    label : string,
    score : real,
    probs : (string * real) list
  }

  (* VADER sentiment proportions and normalized compound score in `[-1.0, 1.0]`. *)
  type vader_score = {
    neg : real,
    neu : real,
    pos : real,
    compound : real
  }

  (* Default RAKE options (`language = "en"`, `minWords = 1`, `maxWords = 4`, `topK = 10`).

     Example: `#maxWords NlpText.defaultRakeOptions = 4` *)
  val defaultRakeOptions : rake_options

  (* `rake opts text` extracts keyphrases from `text` via Rapid Automatic Keyword Extraction.

     Raises: `NlpError.Error` with `Format` if `minWords < 1`, `maxWords < minWords`,
     or `topK < 0`, and `LimitExceeded` if `text` exceeds `NlpLimits.defaults`.

     Example: `not (List.null (NlpText.rake NlpText.defaultRakeOptions "Linear algebra and natural language processing algorithms."))` *)
  val rake : rake_options -> string -> keyword list

  (* Default TextRank keyword options (`language = "en"`, `window = 4`, `damping = 0.85`, `maxIter = 100`, `tol = 1e~6`, `topK = 10`).

     Example: `#window NlpText.defaultTextRankKeywordOptions = 4` *)
  val defaultTextRankKeywordOptions : textrank_keyword_options

  (* `textRankKeywords opts text` extracts top keyphrases from `text` via co-occurrence PageRank.

     Raises: `NlpError.Error` with `Format` if options are out of range, and
     `LimitExceeded` if `text` exceeds `NlpLimits.defaults`.

     Example: `not (List.null (NlpText.textRankKeywords NlpText.defaultTextRankKeywordOptions "Graph algorithms rank keywords in natural language documents."))` *)
  val textRankKeywords : textrank_keyword_options -> string -> keyword list

  (* Default summarization options (`language = "en"`, `damping = 0.85`, `maxIter = 100`, `tol = 1e~6`, `topK = 3`).

     Example: `#topK NlpText.defaultSummarizeOptions = 3` *)
  val defaultSummarizeOptions : summarize_options

  (* `textRankSummarize opts text` ranks sentences in `text` using overlap-graph PageRank.

     Raises: `NlpError.Error` with `Format` if options are invalid, and
     `LimitExceeded` if `text` exceeds `NlpLimits.defaults`.

     Example: `length (NlpText.textRankSummarize NlpText.defaultSummarizeOptions "Cats sleep. Cats purr softly. Dogs run outside.") >= 2` *)
  val textRankSummarize : summarize_options -> string -> ranked_sentence list

  (* `lexRankSummarize opts text` ranks sentences in `text` via TF-IDF cosine similarity PageRank.

     Raises: `NlpError.Error` with `Format` if options are invalid, and
     `LimitExceeded` if `text` exceeds `NlpLimits.defaults`.

     Example: `length (NlpText.lexRankSummarize NlpText.defaultSummarizeOptions "NLP parses text. Text parsing helps search. Weather is sunny.") >= 2` *)
  val lexRankSummarize : summarize_options -> string -> ranked_sentence list

  (* Default Naive Bayes options (`variant = Multinomial`, `alpha = 1.0`, `fitPrior = true`).

     Example: `#variant NlpText.defaultNbOptions = NlpText.Multinomial` *)
  val defaultNbOptions : nb_options

  (* `trainNaiveBayes opts samples` trains a Multinomial or Complement Naive Bayes model
     over `(tokens, label)` pairs.

     Raises: `NlpError.Error` with `Format` if `samples` is empty or `alpha <= 0.0`,
     and `LimitExceeded` if vocabulary exceeds `NlpLimits.defaults`.

     Example: `let val m = NlpText.trainNaiveBayes NlpText.defaultNbOptions [(["good", "great"], "pos"), (["bad", "awful"], "neg")] in #label (NlpText.predictNaiveBayes m ["good"]) = "pos" end` *)
  val trainNaiveBayes : nb_options -> (string list * string) list -> nb_classifier

  (* `predictNaiveBayes model tokens` predicts the class label and normalized probabilities
     for `tokens`.

     Example: `let val m = NlpText.trainNaiveBayes NlpText.defaultNbOptions [(["cat"], "a"), (["dog"], "b")] in #score (NlpText.predictNaiveBayes m ["cat"]) > 0.5 end` *)
  val predictNaiveBayes : nb_classifier -> string list -> class_prediction

  (* Default L2-regularized TF-IDF logistic regression options (`l2 = 0.1`, `maxIter = 100`, `tol = 1e~6`, `minDf = 1`).

     Example: `#minDf NlpText.defaultLogisticOptions = 1` *)
  val defaultLogisticOptions : logistic_options

  (* `trainLogistic opts samples` trains a multi-class L2-regularized TF-IDF logistic
     regression classifier using L-BFGS.

     Raises: `NlpError.Error` with `Format` if `samples` is empty, `l2 < 0.0`,
     `maxIter < 1`, or `minDf < 1`, and `LimitExceeded` if vocabulary exceeds limits.

     Example: `let val m = NlpText.trainLogistic NlpText.defaultLogisticOptions [(["win", "prize"], "spam"), (["meeting", "notes"], "ham")] in #label (NlpText.predictLogistic m ["win"]) = "spam" end` *)
  val trainLogistic : logistic_options -> (string list * string) list -> logistic_classifier

  (* `predictLogistic model tokens` predicts class probabilities for `tokens` using
     the fitted TF-IDF vectorizer and softmax weights.

     Example: `let val m = NlpText.trainLogistic NlpText.defaultLogisticOptions [(["yes"], "p"), (["no"], "n")] in #score (NlpText.predictLogistic m ["yes"]) > 0.5 end` *)
  val predictLogistic : logistic_classifier -> string list -> class_prediction

  (* `sentimentVader text` computes VADER sentiment scores (`neg`, `neu`, `pos`, `compound`)
     using a demand-loaded lexicon and rule modifiers.

     Raises: `NlpError.Error` with `LimitExceeded` if `text` exceeds `NlpLimits.defaults`.

     Example: `#compound (NlpText.sentimentVader "This is VERY good!!") > 0.5` *)
  val sentimentVader : string -> vader_score
end
