(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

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

  exception SparseError of {code : error_code, message : string}

  type limits = {
    maxDim : int,
    maxNnz : int,
    maxFactorNnz : int,
    maxDenseBytes : IntInf.int,
    maxFormatBytes : IntInf.int,
    maxTensorRank : int,
    maxBlockSize : int
  }

  val defaultLimits : limits = {
    maxDim = 100000000,
    maxNnz = 50000000,
    maxFactorNnz = 50000000,
    maxDenseBytes = IntInf.fromInt 268435456,
    maxFormatBytes = IntInf.fromInt 268435456,
    maxTensorRank = 16,
    maxBlockSize = 256
  }

  val strictLimits : limits = {
    maxDim = 10000000,
    maxNnz = 2000000,
    maxFactorNnz = 2000000,
    maxDenseBytes = IntInf.fromInt 8388608,
    maxFormatBytes = IntInf.fromInt 8388608,
    maxTensorRank = 12,
    maxBlockSize = 64
  }

  fun codeName (c : error_code) : string =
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

  fun format ({code, message} : {code : error_code, message : string}) : string =
    "[" ^ codeName code ^ "] " ^ message

  fun fail (code : error_code) (message : string) : 'a =
    raise SparseError {code = code, message = message}
end
