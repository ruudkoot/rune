(* Pre-allocation and search resource bounds for lib/nlp (docs/plans/lib/nlp.md, M3).

   Implements: NLP_LIMITS *)
structure NlpLimits :> NLP_LIMITS =
struct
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

  val defaults : t = {
    maxInputBytes = 16777216,
    maxTokens = 1048576,
    maxVocabSize = 524288,
    maxMerges = 524288,
    maxAffixRules = 65536,
    maxCompoundDepth = 16,
    maxSuggestions = 64,
    maxChartLen = 256,
    maxBeamWidth = 64,
    maxDecompressedBytes = 33554432
  }

  val strict : t = {
    maxInputBytes = 262144,
    maxTokens = 65536,
    maxVocabSize = 65536,
    maxMerges = 65536,
    maxAffixRules = 8192,
    maxCompoundDepth = 8,
    maxSuggestions = 16,
    maxChartLen = 128,
    maxBeamWidth = 16,
    maxDecompressedBytes = 1048576
  }

  fun validate (lim : t) : unit =
    if #maxInputBytes lim <= 0
       orelse #maxTokens lim <= 0
       orelse #maxVocabSize lim <= 0
       orelse #maxMerges lim <= 0
       orelse #maxAffixRules lim <= 0
       orelse #maxCompoundDepth lim <= 0
       orelse #maxSuggestions lim <= 0
       orelse #maxChartLen lim <= 0
       orelse #maxBeamWidth lim <= 0
       orelse #maxDecompressedBytes lim <= 0
    then NlpError.fail (NlpError.LimitExceeded, "all resource limits must be positive")
    else ()

  fun checkCap (name : string, cap : int, actual : int) : unit =
    if actual < 0 orelse actual > cap then
      NlpError.fail (
        NlpError.LimitExceeded,
        name ^ " limit exceeded: " ^ Int.toString actual ^ " (cap " ^ Int.toString cap ^ ")"
      )
    else ()
end
