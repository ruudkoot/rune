(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/tensor` and `lib/tensor/io`.

   Implements: TENSOR_ERROR *)
structure TensorError :> TENSOR_ERROR =
struct
  datatype error_code =
      InvalidShape
    | InvalidStride
    | InvalidAxis
    | ShapeMismatch
    | BroadcastError
    | DtypeMismatch
    | UnsupportedDtype
    | OutOfBounds
    | NonContiguous
    | NonFiniteInput
    | SingularMatrix
    | NotPositiveDefinite
    | NotSymmetric
    | ConvergenceFailure
    | InvalidEinsum
    | InvalidFormat
    | LimitExceeded
    | BackendFailure

  type info = {code : error_code, message : string}

  exception Error of info
  exception TensorError = Error

  type limits = {
    maxRank : int,
    maxElements : IntInf.int,
    maxBytes : IntInf.int,
    maxHeaderBytes : int,
    maxEntries : int,
    maxEinsumOperands : int,
    maxLapackIter : int
  }

  val defaultLimits : limits = {
    maxRank = 32,
    maxElements = IntInf.fromInt 100000000,
    maxBytes = IntInf.fromInt 536870912,
    maxHeaderBytes = 1048576,
    maxEntries = 10000,
    maxEinsumOperands = 32,
    maxLapackIter = 64
  }

  fun codeToString (c : error_code) : string =
    case c of
      InvalidShape => "InvalidShape"
    | InvalidStride => "InvalidStride"
    | InvalidAxis => "InvalidAxis"
    | ShapeMismatch => "ShapeMismatch"
    | BroadcastError => "BroadcastError"
    | DtypeMismatch => "DtypeMismatch"
    | UnsupportedDtype => "UnsupportedDtype"
    | OutOfBounds => "OutOfBounds"
    | NonContiguous => "NonContiguous"
    | NonFiniteInput => "NonFiniteInput"
    | SingularMatrix => "SingularMatrix"
    | NotPositiveDefinite => "NotPositiveDefinite"
    | NotSymmetric => "NotSymmetric"
    | ConvergenceFailure => "ConvergenceFailure"
    | InvalidEinsum => "InvalidEinsum"
    | InvalidFormat => "InvalidFormat"
    | LimitExceeded => "LimitExceeded"
    | BackendFailure => "BackendFailure"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
