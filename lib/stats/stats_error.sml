(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and
   `lib/stats/plot`.

   Implements: STATS_ERROR *)
structure StatsError :> STATS_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidInput
    | ShapeMismatch
    | NonFiniteInput
    | EmptyData
    | InsufficientData
    | RankDeficient
    | SingularMatrix
    | ConvergenceFailure
    | NonStationary
    | InvalidFormula
    | InvalidDistribution
    | LimitExceeded
    | InvalidFormat
    | UnsupportedOperation

  type info = {code : error_code, message : string}

  exception Error of info

  type limits = {
    maxSamples : int,
    maxFeatures : int,
    maxGroups : int,
    maxChains : int,
    maxDraws : int,
    maxTreeDepth : int,
    maxFormulaDepth : int,
    maxFormulaTerms : int,
    maxLag : int,
    maxOrder : int,
    maxIter : int,
    maxExactStates : int,
    maxBytes : IntInf.int,
    maxJsonDepth : int
  }

  val defaultLimits : limits = {
    maxSamples = 10000000,
    maxFeatures = 1000000,
    maxGroups = 1000000,
    maxChains = 64,
    maxDraws = 1000000,
    maxTreeDepth = 16,
    maxFormulaDepth = 64,
    maxFormulaTerms = 1024,
    maxLag = 10000,
    maxOrder = 100,
    maxIter = 100000,
    maxExactStates = 1000000,
    maxBytes = IntInf.fromInt 536870912,
    maxJsonDepth = 512
  }

  fun codeToString (c : error_code) : string =
    case c of
      InvalidConfig => "InvalidConfig"
    | InvalidInput => "InvalidInput"
    | ShapeMismatch => "ShapeMismatch"
    | NonFiniteInput => "NonFiniteInput"
    | EmptyData => "EmptyData"
    | InsufficientData => "InsufficientData"
    | RankDeficient => "RankDeficient"
    | SingularMatrix => "SingularMatrix"
    | ConvergenceFailure => "ConvergenceFailure"
    | NonStationary => "NonStationary"
    | InvalidFormula => "InvalidFormula"
    | InvalidDistribution => "InvalidDistribution"
    | LimitExceeded => "LimitExceeded"
    | InvalidFormat => "InvalidFormat"
    | UnsupportedOperation => "UnsupportedOperation"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
