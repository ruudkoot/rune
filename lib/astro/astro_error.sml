(* Structured error diagnostics for `lib/astro*`.

   Implements: ASTRO_ERROR *)
structure AstroError :> ASTRO_ERROR =
struct
  datatype error_code =
      InvalidArgument
    | OutOfRange
    | SingularTransform
    | ConvergenceFailure
    | FormatError
    | ChecksumMismatch
    | LimitExceeded
    | UnsupportedFeature
    | MissingData
    | IoError
    | SolveFailure

  type code = error_code

  type info = {
    code : error_code,
    context : string,
    message : string
  }

  exception Error of info

  fun codeToString c =
    case c of
      InvalidArgument => "INVALID_ARGUMENT"
    | OutOfRange => "OUT_OF_RANGE"
    | SingularTransform => "SINGULAR_TRANSFORM"
    | ConvergenceFailure => "CONVERGENCE_FAILURE"
    | FormatError => "FORMAT_ERROR"
    | ChecksumMismatch => "CHECKSUM_MISMATCH"
    | LimitExceeded => "LIMIT_EXCEEDED"
    | UnsupportedFeature => "UNSUPPORTED_FEATURE"
    | MissingData => "MISSING_DATA"
    | IoError => "IO_ERROR"
    | SolveFailure => "SOLVE_FAILURE"

  fun format {code, context, message} =
    let
      val tag = codeToString code
    in
      if context = "" then tag ^ ": " ^ message
      else tag ^ " [" ^ context ^ "]: " ^ message
    end

  fun fail (code : error_code, message : string) : 'a =
    raise Error {
      code = code,
      context = "",
      message = message
    }
end
