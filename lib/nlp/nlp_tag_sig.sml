(* Sequence labeling for POS tagging, NER, and rule-based entity matching.

   Provides BIO/BILOU/IOBES span codecs, Averaged Structured Perceptron, HMM,
   First-Order Linear-Chain CRF with L-BFGS + L2 regularization, and
   Aho-Corasick / PcreLite entity matchers.

   Area: Machine learning and NLP

   See also: `NLP_DOC`, `NLP_SPAN`, `NLP_TRIE`, `NLP_LIMITS` *)
signature NLP_TAG =
sig
  (* Entity chunking tag scheme. *)
  datatype scheme =
      BIO    (* Beginning, Inside, Outside (`B-`, `I-`, `O`). *)
    | BILOU  (* Beginning, Inside, Last, Outside, Unit (`B-`, `I-`, `L-`, `O`, `U-`). *)
    | IOBES  (* Inside, Outside, Beginning, End, Single (`I-`, `O`, `B-`, `E-`, `S-`). *)

  (* Decoded entity mention over a half-open token interval `[startToken, endToken)`. *)
  type entity_span = {
    label : string,
    startToken : int,
    endToken : int
  }

  (* Rule- or gazetteer-matched entity mention aligned to a UTF-8 byte span. *)
  type entity_match = {
    label : string,
    text : string,
    span : NlpSpan.byte_span
  }

  (* Configuration for building a gazetteer entity matcher. *)
  type gazetteer_options = {
    caseSensitive : bool,
    tokenBoundary : bool
  }

  (* Trainable first-order Averaged Structured Perceptron sequence tagger. *)
  type perceptron_model

  (* Trainable first-order Hidden Markov Model sequence tagger. *)
  type hmm_model

  (* Trainable first-order Linear-Chain Conditional Random Field sequence tagger. *)
  type crf_model

  (* Compiled Aho-Corasick gazetteer entity matcher. *)
  type gazetteer

  (* The 17 Universal Dependencies v2 universal POS tags in ascending order.

     Example: `List.length NlpTag.uposTags = 17 andalso List.exists (fn t => t = "NOUN") NlpTag.uposTags` *)
  val uposTags : string list

  (* The 45 Penn Treebank POS tags in ascending order.

     Example: `List.length NlpTag.ptbTags = 45 andalso List.exists (fn t => t = "NNP") NlpTag.ptbTags` *)
  val ptbTags : string list

  (* `decodeEntities scheme tags` extracts `[startToken, endToken)` entity spans
     from chunk `tags` encoded under `scheme`.

     Example: `NlpTag.decodeEntities NlpTag.BIO (Vector.fromList ["B-PER", "I-PER", "O"]) = [{label = "PER", startToken = 0, endToken = 2}]` *)
  val decodeEntities : scheme -> string vector -> entity_span list

  (* `encodeEntities scheme numTokens spans` encodes non-overlapping `spans`
     into a length-`numTokens` tag vector under `scheme`.

     Raises: `NlpError.Error` with `Format` on out-of-bounds, empty-label, or
     overlapping spans, and `LimitExceeded` if `numTokens` exceeds `NlpLimits.defaults`.

     Example: `NlpTag.encodeEntities NlpTag.BILOU 2 [{label = "LOC", startToken = 0, endToken = 1}] = Vector.fromList ["U-LOC", "O"]` *)
  val encodeEntities : scheme -> int -> entity_span list -> string vector

  (* `trainPerceptron opts corpus` trains an Averaged Structured Perceptron
     over `(tokens, tags)` pairs using `epochs` and SplitMix64 `seed`.

     Raises: `NlpError.Error` with `Format` if `epochs < 1`, `corpus` has no
     tokens, or any pair has mismatched lengths, and `LimitExceeded` if limits are exceeded.

     Example: `let val m = NlpTag.trainPerceptron {epochs = 3, seed = 0w1} [(Vector.fromList ["cat"], Vector.fromList ["NOUN"])] in Vector.sub (NlpTag.tagPerceptron m (Vector.fromList ["cat"]), 0) = "NOUN" end` *)
  val trainPerceptron : {epochs : int, seed : Word64.word} -> (string vector * string vector) list -> perceptron_model

  (* `tagPerceptron model tokens` predicts the highest-scoring tag sequence for
     `tokens` via Viterbi decoding.

     Raises: `NlpError.Error` with `LimitExceeded` if `tokens` exceeds `NlpLimits.defaults`. *)
  val tagPerceptron : perceptron_model -> string vector -> string vector

  (* `savePerceptronJson model` serializes `model` deterministically as JSON text. *)
  val savePerceptronJson : perceptron_model -> string

  (* `loadPerceptronJson limits json` deserializes a `perceptron_model` from
     `json`, enforcing `limits` on input size, tags, and features.

     Raises: `NlpError.Error` with `Format` or `Model` on malformed JSON or
     incompatible payload, and `LimitExceeded` if `limits` are exceeded. *)
  val loadPerceptronJson : NlpLimits.t -> string -> perceptron_model

  (* `trainHmm opts corpus` trains a first-order HMM with Laplace emission and
     transition `smoothing` over `(tokens, tags)` pairs.

     Raises: `NlpError.Error` with `Format` if `smoothing <= 0.0`, `corpus` has
     no tokens, or any pair has mismatched lengths, and `LimitExceeded` if limits are exceeded.

     Example: `let val m = NlpTag.trainHmm {smoothing = 1.0} [(Vector.fromList ["the", "dog"], Vector.fromList ["DET", "NOUN"])] in Vector.sub (NlpTag.tagHmm m (Vector.fromList ["the", "dog"]), 1) = "NOUN" end` *)
  val trainHmm : {smoothing : real} -> (string vector * string vector) list -> hmm_model

  (* `tagHmm model tokens` decodes the most likely tag sequence for `tokens`
     in log space using Viterbi.

     Raises: `NlpError.Error` with `LimitExceeded` if `tokens` exceeds `NlpLimits.defaults`. *)
  val tagHmm : hmm_model -> string vector -> string vector

  (* `saveHmmJson model` serializes `model` deterministically as JSON text. *)
  val saveHmmJson : hmm_model -> string

  (* `loadHmmJson limits json` deserializes an `hmm_model` from `json`,
     enforcing `limits` on input size, tags, and vocabulary.

     Raises: `NlpError.Error` with `Format` or `Model` on malformed JSON or
     incompatible payload, and `LimitExceeded` if `limits` are exceeded. *)
  val loadHmmJson : NlpLimits.t -> string -> hmm_model

  (* `trainCrf opts corpus` trains a first-order Linear-Chain CRF with L2
     penalty `l2` and `maxIter` L-BFGS steps over `(tokens, tags)` pairs.

     Raises: `NlpError.Error` with `Format` if `l2 < 0.0`, `maxIter < 1`,
     `corpus` has no tokens, or any pair has mismatched lengths, and
     `LimitExceeded` if limits are exceeded.

     Example: `let val m = NlpTag.trainCrf {l2 = 0.1, maxIter = 15} [(Vector.fromList ["go"], Vector.fromList ["VERB"])] in Vector.sub (NlpTag.tagCrf m (Vector.fromList ["go"]), 0) = "VERB" end` *)
  val trainCrf : {l2 : real, maxIter : int} -> (string vector * string vector) list -> crf_model

  (* `tagCrf model tokens` predicts the optimal tag sequence for `tokens` via
     Viterbi decoding.

     Raises: `NlpError.Error` with `LimitExceeded` if `tokens` exceeds `NlpLimits.defaults`. *)
  val tagCrf : crf_model -> string vector -> string vector

  (* `saveCrfJson model` serializes `model` deterministically as JSON text. *)
  val saveCrfJson : crf_model -> string

  (* `loadCrfJson limits json` deserializes a `crf_model` from `json`,
     enforcing `limits` on input size, tags, and features.

     Raises: `NlpError.Error` with `Format` or `Model` on malformed JSON or
     incompatible payload, and `LimitExceeded` if `limits` are exceeded. *)
  val loadCrfJson : NlpLimits.t -> string -> crf_model

  (* `buildGazetteer opts entries` compiles `(phrase, label)` pairs into an
     Aho-Corasick gazetteer respecting `caseSensitive` and `tokenBoundary`.

     Raises: `NlpError.Error` with `Format` if any phrase or label is empty,
     and `LimitExceeded` if entry count exceeds `NlpLimits.defaults`.

     Example: `let val g = NlpTag.buildGazetteer {caseSensitive = false, tokenBoundary = true} [("New York", "LOC")] in List.length (NlpTag.matchGazetteer g "In new york today") = 1 end` *)
  val buildGazetteer : gazetteer_options -> (string * string) list -> gazetteer

  (* `matchGazetteer gaz text` returns leftmost-longest non-overlapping entity
     matches of `gaz` in `text`.

     Raises: `NlpError.Error` with `LimitExceeded` if `text` exceeds `NlpLimits.defaults`. *)
  val matchGazetteer : gazetteer -> string -> entity_match list

  (* `regexMatcher rules text` compiles `(pattern, label)` rules in `Regex.PcreLite`
     and returns leftmost-longest non-overlapping matches in `text`.

     Raises: `NlpError.Error` with `Regex` if any pattern is invalid or exceeds
     step bounds, and `LimitExceeded` if rule count or `text` exceeds `NlpLimits.defaults`.

     Example: `List.length (NlpTag.regexMatcher [("\\d{4}", "YEAR")] "Born 1999.") = 1` *)
  val regexMatcher : (string * string) list -> string -> entity_match list
end
