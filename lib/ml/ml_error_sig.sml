(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and
   `lib/ml/plot`.

   Area: Machine learning, NLP, and vision

   Equivalents: scikit-learn `exceptions`; `StatsError` and `TensorError`. *)
signature ML_ERROR =
sig
  (* Diagnostic error classification for machine learning operations and codecs. *)
  datatype error_code =
      InvalidConfig        (* Hyperparameter or configuration record is invalid. *)
    | InvalidInput         (* Input array, argument, or parameter value is invalid. *)
    | ShapeMismatch        (* Sample count, feature count, or tensor shape mismatch. *)
    | NonFiniteInput       (* Input contains `NaN` or `Inf` where finite values are required. *)
    | EmptyData            (* Input dataset, target, or split is empty. *)
    | NotFitted            (* Estimator or transformer used before fitting. *)
    | InvalidLabel         (* Class labels are invalid, insufficient, or mismatch fitted classes. *)
    | ConvergenceFailure   (* Iterative solver failed to converge within `maxIter`. *)
    | SingularCovariance   (* Covariance or kernel matrix is singular or not positive definite. *)
    | LimitExceeded        (* Pre-allocation size, depth, iteration, or byte limit exceeded. *)
    | InvalidFormat        (* Corrupted or unsupported serialized model or dataset payload. *)
    | UnsupportedOperation (* Requested operation is not supported for this model or mode. *)

  (* Structured error payload carried by `Error` and `MlError`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all machine learning domain, shape, convergence, and limit errors. *)
  exception Error of info

  (* Backwards-compatible alias for `Error`. *)
  exception MlError of info

  (* Pre-allocation resource bounds protecting against oversized payloads and bombs. *)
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

  (* Default resource bounds rejecting adversarial bombs while allowing large datasets. *)
  val defaultLimits : limits

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
