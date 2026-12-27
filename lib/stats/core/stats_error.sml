(* Structured diagnostic error codes and exception shared across `lib/stats/core`,
   `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and `lib/stats/plot`.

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
