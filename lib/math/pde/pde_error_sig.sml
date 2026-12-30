(* Structured diagnostic error codes and uniform exception shared across
   `lib/math/pde` and `lib/compat/nag/pde`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D03` error diagnostics (`IFAIL`);
   `DiffEqError`; `SparseError`. *)
signature PDE_ERROR =
sig
  (* Diagnostic error classification for partial differential equation solvers. *)
  datatype error_code =
      InvalidConfig      (* Invalid solver scheme, tolerance, order, or option record. *)
    | InvalidDomain      (* Invalid spatial grid, non-monotone coordinates, or degenerate domain. *)
    | InvalidBoundary    (* Invalid or incompatible boundary condition specification. *)
    | CflViolation       (* Courant-Friedrichs-Lewy stability limit was exceeded. *)
    | SingularSystem     (* Singular or near-singular linear, elliptic, or Jacobian system. *)
    | ConvergenceFailure (* Iterative elliptic, nonlinear Newton, or time-stepping solver failed. *)
    | LimitExceeded      (* Configured `PdeLimits.t` resource bound was exceeded. *)
    | NonFiniteInput     (* Input or callback evaluation produced NaN or Inf. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all partial differential equation failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
