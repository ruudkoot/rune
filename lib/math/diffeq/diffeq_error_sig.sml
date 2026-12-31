(* Structured diagnostic error codes and uniform exception shared across
   `lib/math/diffeq` and `lib/compat/nag/diffeq`.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D02`/`D05` error diagnostics (`IFAIL`);
   SUNDIALS CVODE/IDA return codes; `TensorError`. *)
signature DIFFEQ_ERROR =
sig
  (* Diagnostic error classification for differential and integral equation solvers. *)
  datatype error_code =
      InvalidConfig       (* Invalid solver method, order, tolerance, or option record. *)
    | InvalidInput        (* Invalid interval, boundary condition, endpoint, or argument. *)
    | DimensionMismatch   (* Incompatible state, mass-matrix, Jacobian, or parameter sizes. *)
    | SingularJacobian    (* Singular or nearly singular iteration or collocation matrix. *)
    | InconsistentInitial (* Initial state and derivative fail the DAE algebraic constraints. *)
    | StepUnderflow       (* Adaptive step size shrank below the configured minimum bound. *)
    | ConvergenceFailure  (* Nonlinear Newton, collocation, shooting, or integral iteration failed. *)
    | LimitExceeded       (* Configured `DiffEqLimits.t` resource bound was exceeded. *)
    | NonFiniteInput      (* Input or callback evaluation produced NaN or Inf. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on all differential and integral equation failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical human-readable name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
