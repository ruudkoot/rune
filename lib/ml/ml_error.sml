(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and
   `lib/ml/plot`.

   Implements: ML_ERROR *)
structure MlError :> ML_ERROR =
struct
  datatype error_code =
      InvalidConfig
    | InvalidInput
    | ShapeMismatch
    | NonFiniteInput
    | EmptyData
    | NotFitted
    | InvalidLabel
    | ConvergenceFailure
    | SingularCovariance
    | LimitExceeded
    | InvalidFormat
    | UnsupportedOperation

  type info = {code : error_code, message : string}

  exception Error of info
  exception MlError = Error

  type limits = {
    maxSamples : int,
    maxFeatures : int,
    maxClasses : int,
    maxTrees : int,
    maxTreeDepth : int,
    maxNodes : int,
    maxSupportVectors : int,
    maxBins : int,
    maxClusters : int,
    maxComponents : int,
    maxIter : int,
    maxBytes : IntInf.int,
    maxJsonDepth : int,
    maxPmmlDepth : int
  }

  val defaultLimits : limits = {
    maxSamples = 10000000,
    maxFeatures = 1000000,
    maxClasses = 100000,
    maxTrees = 100000,
    maxTreeDepth = 64,
    maxNodes = 10000000,
    maxSupportVectors = 2000000,
    maxBins = 256,
    maxClusters = 100000,
    maxComponents = 100000,
    maxIter = 10000000,
    maxBytes = IntInf.fromInt 536870912,
    maxJsonDepth = 512,
    maxPmmlDepth = 512
  }

  fun codeToString (c : error_code) : string =
    case c of
      InvalidConfig => "InvalidConfig"
    | InvalidInput => "InvalidInput"
    | ShapeMismatch => "ShapeMismatch"
    | NonFiniteInput => "NonFiniteInput"
    | EmptyData => "EmptyData"
    | NotFitted => "NotFitted"
    | InvalidLabel => "InvalidLabel"
    | ConvergenceFailure => "ConvergenceFailure"
    | SingularCovariance => "SingularCovariance"
    | LimitExceeded => "LimitExceeded"
    | InvalidFormat => "InvalidFormat"
    | UnsupportedOperation => "UnsupportedOperation"

  fun format ({code, message} : info) : string =
    "[" ^ codeToString code ^ "] " ^ message

  fun fail (code : error_code, message : string) : 'a =
    raise Error {code = code, message = message}
end
