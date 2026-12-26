(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/fft`, `lib/fft/autograd`, and `lib/fft/plot`.

   Implements: FFT_ERROR *)
structure FftError :> FFT_ERROR =
struct
  datatype error_code =
      InvalidLength
    | InvalidAxis
    | InvalidShape
    | InvalidDtype
    | InvalidArgument
    | ShapeMismatch
    | NonFiniteInput
    | LimitExceeded
    | SingularModulus
    | UnsupportedWavelet
    | BackendError

  type info = {code : error_code, context : string, message : string}

  exception Error of info
  exception FftError = Error

  type limits = {
    maxElements : IntInf.int,
    maxPlanBytes : IntInf.int,
    maxRank : int,
    maxNufftGrid : IntInf.int,
    maxSegments : int,
    maxWaveletLevel : int
  }

  val defaultLimits : limits = {
    maxElements = IntInf.fromInt 134217728,
    maxPlanBytes = IntInf.fromInt 536870912,
    maxRank = 32,
    maxNufftGrid = IntInf.fromInt 67108864,
    maxSegments = 1048576,
    maxWaveletLevel = 64
  }

  val strictLimits : limits = {
    maxElements = IntInf.fromInt 1048576,
    maxPlanBytes = IntInf.fromInt 16777216,
    maxRank = 8,
    maxNufftGrid = IntInf.fromInt 1048576,
    maxSegments = 16384,
    maxWaveletLevel = 24
  }

  val unlimited : limits =
    let
      val bigInf = IntInf.pow (IntInf.fromInt 2, 62)
      val bigInt = case Int.maxInt of SOME m => m | NONE => 1073741823
    in
      {
        maxElements = bigInf,
        maxPlanBytes = bigInf,
        maxRank = bigInt,
        maxNufftGrid = bigInf,
        maxSegments = bigInt,
        maxWaveletLevel = bigInt
      }
    end

  fun codeToString (c : error_code) : string =
    case c of
      InvalidLength => "InvalidLength"
    | InvalidAxis => "InvalidAxis"
    | InvalidShape => "InvalidShape"
    | InvalidDtype => "InvalidDtype"
    | InvalidArgument => "InvalidArgument"
    | ShapeMismatch => "ShapeMismatch"
    | NonFiniteInput => "NonFiniteInput"
    | LimitExceeded => "LimitExceeded"
    | SingularModulus => "SingularModulus"
    | UnsupportedWavelet => "UnsupportedWavelet"
    | BackendError => "BackendError"

  fun format {code : error_code, context : string, message : string} : string =
    let
      val tag = "[" ^ codeToString code ^ "]"
    in
      if context = "" then tag ^ " " ^ message
      else tag ^ " " ^ context ^ ": " ^ message
    end

  fun fail (code : error_code, context : string, message : string) : 'a =
    raise Error {code = code, context = context, message = message}
end
