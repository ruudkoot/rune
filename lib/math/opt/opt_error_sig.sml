(* Structured diagnostic error codes and uniform exception shared across
   `lib/math/opt`, `lib/math/opt/io`, and `lib/compat/nag/opt`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04`/`E05`/`H` error diagnostics (`IFAIL`);
   SciPy `scipy.optimize` exceptions; `SparseError`. *)
signature OPT_ERROR =
sig
  (* Diagnostic error classification for optimization and operations research routines. *)
  datatype error_code =
      InvalidConfig            (* Invalid solver option, tolerance, step size, or algorithm setting. *)
    | InvalidModel             (* Malformed optimization model, invalid bounds, or duplicate name. *)
    | ShapeMismatch            (* Incompatible vector, matrix, cone, or constraint dimensions. *)
    | NonFiniteInput           (* Input coefficient, bound, starting point, or callback output is NaN or Inf. *)
    | NonConvexProblem         (* Non-convex quadratic or conic objective/constraint rejected by a convex solver. *)
    | SingularKkt              (* Singular or numerically unfactorizable linear basis or KKT system. *)
    | UnsupportedProblemClass  (* Problem class is not supported by the requested solver or dispatcher. *)
    | CodecError               (* Malformed MPS, QPS, SDPA, or binary snapshot syntax or framing. *)
    | LimitExceeded            (* Configured `OptLimits.t` resource bound was exceeded. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all optimization configuration, model, and limit failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
