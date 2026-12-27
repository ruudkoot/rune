(* Structured diagnostic error codes and exception shared across
   `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

   Implements: SPARSE_ERROR *)
structure SparseError :> SPARSE_ERROR =
struct
  datatype error_code =
      DimensionMismatch
    | IndexOutOfBounds
    | InvalidFormat
    | InvalidDtype
    | InvalidOption
    | NonFiniteInput
    | SingularMatrix
    | NotPositiveDefinite
    | NotSymmetric
    | NotHermitian
    | NotSquare
    | Breakdown
    | ConvergenceFailure
    | PatternMismatch
    | LimitExceeded
    | FillLimitExceeded
    | UnsupportedOperation

  type info = {code : error_code, message : string}

  exception Error of info
  exception SparseError = Error

  fun codeToString (c : error_code) : string =
    case c of
      DimensionMismatch => "DimensionMismatch"
    | IndexOutOfBounds => "IndexOutOfBounds"
    | InvalidFormat => "InvalidFormat"
    | InvalidDtype => "InvalidDtype"
    | InvalidOption => "InvalidOption"
    | NonFiniteInput => "NonFiniteInput"
    | SingularMatrix => "SingularMatrix"
    | NotPositiveDefinite => "NotPositiveDefinite"
    | NotSymmetric => "NotSymmetric"
    | NotHermitian => "NotHermitian"
    | NotSquare => "NotSquare"
    | Breakdown => "Breakdown"
    | ConvergenceFailure => "ConvergenceFailure"
    | PatternMismatch => "PatternMismatch"
    | LimitExceeded => "LimitExceeded"
    | FillLimitExceeded => "FillLimitExceeded"
    | UnsupportedOperation => "UnsupportedOperation"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
