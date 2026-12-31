(* Structured diagnostic error codes and uniform exception for `lib/math/cpsat`.

   Shared across core CP-SAT modeling, presolve, solving, and protobuf I/O.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/sat` validation and status
   diagnostics; `OptError`. *)
signature CPSAT_ERROR =
sig
  (* Diagnostic error classification for CP-SAT modeling, solving, and codecs. *)
  datatype error_code =
      InvalidConfig      (* Invalid solver option, strategy, or parameter setting. *)
    | InvalidModel       (* Malformed CP model structure or inconsistent objective. *)
    | InvalidVar         (* Variable, literal, or interval index is out of range. *)
    | InvalidDomain      (* Empty, unbounded, or malformed integer domain specification. *)
    | InvalidConstraint  (* Malformed constraint payload or mismatched argument arity. *)
    | CodecError         (* Malformed Protobuf wire syntax, range overflow, or Gzip error. *)
    | LimitExceeded      (* Configured `CpSatLimits.t` resource ceiling was exceeded. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on CP-SAT configuration, model, codec, and limit failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical ASCII name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
