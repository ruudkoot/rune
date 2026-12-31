(* Structured diagnostic error codes and uniform exception for combinatorial OR.

   Shared across `lib/math/combopt`, `lib/math/combopt/io`, and
   `lib/compat/ortools/combopt`.

   Area: Numerical computing and statistics

   Equivalents: `OptError`; `RoutingError`; `CpSatError`. *)
signature COMBOPT_ERROR =
sig
  (* Diagnostic error classification for combinatorial OR routines. *)
  datatype error_code =
      InvalidConfig   (* Invalid solver option, algorithm selection, or limit setting. *)
    | InvalidModel    (* Malformed problem data, negative weights/costs, or mismatched lengths. *)
    | InvalidIndex    (* Out-of-range item, subset, element, machine, task, or facility index. *)
    | CyclicGraph     (* Directed cycle detected in a scheduling precedence graph. *)
    | UnsupportedAlgo (* Requested algorithm does not support the problem shape or dimension. *)
    | CodecError      (* Malformed benchmark text, Protobuf wire data, or Gzip stream. *)
    | LimitExceeded   (* Configured `CombOptLimits.t` resource bound was exceeded. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {
    code : error_code, (* Classification code of the combinatorial OR error. *)
    message : string   (* Human-readable diagnostic explanation. *)
  }

  (* Uniform exception raised on combinatorial OR validation, codec, and limit failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical ASCII name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
