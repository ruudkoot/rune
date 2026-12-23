(* Pre-allocation and search resource bounds for `lib/nlp`.

   Area: Machine learning, NLP, and vision

   See also: `NLP_ERROR` *)
signature NLP_LIMITS =
sig
  (* Resource caps enforced across parsers, tokenizers, tries, and spellcheckers. *)
  type t = {
    maxInputBytes : int,
    maxTokens : int,
    maxVocabSize : int,
    maxMerges : int,
    maxAffixRules : int,
    maxCompoundDepth : int,
    maxSuggestions : int,
    maxChartLen : int,
    maxBeamWidth : int,
    maxDecompressedBytes : int
  }

  (* Production defaults safe inside a 16 MiB fixed-heap VM while handling realistic inputs.

     Example: `#maxChartLen NlpLimits.defaults = 256 andalso #maxCompoundDepth NlpLimits.defaults = 16` *)
  val defaults : t

  (* Tighter limits intended for untrusted inputs and adversarial bomb tests.

     Example: `#maxInputBytes NlpLimits.strict < #maxInputBytes NlpLimits.defaults` *)
  val strict : t

  (* `validate lim` verifies that every cap in `lim` is strictly positive.

     Raises: `NlpError.Error` with `LimitExceeded` if any cap is zero or negative. *)
  val validate : t -> unit

  (* `checkCap (name, cap, actual)` verifies that `0 <= actual andalso actual <= cap`.

     Raises: `NlpError.Error` with `LimitExceeded` when `actual` is negative or exceeds `cap`.

     Example: `NlpLimits.checkCap ("tokens", 10, 5) = ()` *)
  val checkCap : string * int * int -> unit
end
