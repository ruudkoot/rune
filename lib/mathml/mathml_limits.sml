(* MathmlLimits: Explicit DoS and memory-safety bounds (docs/plans/lib/mathml.md, M2).

   Implements: MATHML_LIMITS *)
structure MathmlLimits :> MATHML_LIMITS =
struct
  type limits = {
    maxDepth : int,
    maxNodes : int,
    maxTokenChars : int,
    maxShareExpansions : int,
    maxTableCells : int,
    maxMstackCells : int,
    maxIntentDepth : int,
    maxEvalSteps : int
  }

  val defaults : limits = {
    maxDepth = 128,
    maxNodes = 100000,
    maxTokenChars = 65536,
    maxShareExpansions = 1000,
    maxTableCells = 10000,
    maxMstackCells = 10000,
    maxIntentDepth = 64,
    maxEvalSteps = 100000
  }

  val strict : limits = {
    maxDepth = 64,
    maxNodes = 8192,
    maxTokenChars = 4096,
    maxShareExpansions = 64,
    maxTableCells = 512,
    maxMstackCells = 512,
    maxIntentDepth = 32,
    maxEvalSteps = 4096
  }
end
