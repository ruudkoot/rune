(* Structured diagnostic error codes and uniform exception shared across
   `lib/math/interp` and `lib/compat/nag/interp`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E01`/`E02` error diagnostics (`IFAIL`);
   SciPy `scipy.interpolate` exceptions; `TensorError`. *)
signature INTERP_ERROR =
sig
  (* Diagnostic error classification for interpolation and fitting routines. *)
  datatype error_code =
      InvalidConfig      (* Invalid algorithm parameter, degree, order, or option. *)
    | InvalidInput       (* Out-of-bounds query, shape mismatch, or invalid data array. *)
    | UnsortedNodes      (* Nodes or knots fail monotonicity or ordering requirements. *)
    | DuplicateNodes     (* Coincident sample sites where distinct sites are required. *)
    | InsufficientData   (* Too few data points or knots for the requested model. *)
    | SingularSystem     (* Collinear, coplanar, or rank-deficient linear system. *)
    | ConvergenceFailure (* Iterative smoothing, Remez, or QP solver failed to converge. *)
    | LimitExceeded      (* Configured `InterpLimits.t` resource bound was exceeded. *)
    | NonFiniteInput     (* Input coordinate, value, weight, or bound is NaN or Inf. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all interpolation and fitting failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
