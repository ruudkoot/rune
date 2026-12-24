(* Structured diagnostic error codes, exception, and pre-allocation resource
   limits shared across `lib/stats`, `lib/stats/relation`, `lib/stats/io`, and
   `lib/stats/plot`.

   Area: Mathematics, time, and finance *)
signature STATS_ERROR =
sig
  (* Diagnostic error classification for statistical modeling, inference, and codecs. *)
  datatype error_code =
      InvalidConfig        (* Configuration, hyperparameter, or option record is invalid. *)
    | InvalidInput         (* Input vector, scalar argument, or parameter value is invalid. *)
    | ShapeMismatch        (* Sample count, feature count, group count, or tensor shape mismatch. *)
    | NonFiniteInput       (* Input contains `NaN` or `Inf` where finite values are required. *)
    | EmptyData            (* Input dataset, sample vector, or design matrix is empty. *)
    | InsufficientData     (* Too few observations or degrees of freedom for the requested procedure. *)
    | RankDeficient        (* Design matrix is rank-deficient or collinear where full rank is required. *)
    | SingularMatrix       (* Matrix is singular, numerically non-invertible, or not positive definite. *)
    | ConvergenceFailure   (* Iterative optimizer, IRLS, EM, or solver failed to converge. *)
    | NonStationary        (* Time-series or ARMA/GARCH parameters violate stationarity or invertibility. *)
    | InvalidFormula       (* Malformed or unsupported Wilkinson/R statistical formula string. *)
    | InvalidDistribution  (* Distribution or copula parameters or support values are out of domain. *)
    | LimitExceeded        (* Pre-allocation size, depth, term, lag, iteration, or byte limit exceeded. *)
    | InvalidFormat        (* Corrupted or unsupported serialized model, CSV, or JSON payload. *)
    | UnsupportedOperation (* Requested operation is not supported for this model or mode. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Exception raised on all `lib/stats*` domain, shape, convergence, formula, and limit errors. *)
  exception Error of info

  (* Pre-allocation resource bounds protecting against formula, matrix, and codec bombs. *)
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

  (* Default resource bounds rejecting adversarial bombs while allowing large analyses. *)
  val defaultLimits : limits

  (* `codeToString code` returns the canonical human-readable name of `code`.

     Example: `codeToString InvalidDistribution = "InvalidDistribution"` *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`.

     Example: `format {code = EmptyData, message = "empty"} = "[EmptyData] empty"` *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
