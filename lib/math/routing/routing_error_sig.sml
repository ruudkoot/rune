(* Structured diagnostic error codes and uniform exception for routing modules.

   Shared across `lib/math/routing`, `lib/math/routing/io`, and
   `lib/compat/ortools/routing`.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools `ortools/routing` validation errors; `OptError`. *)
signature ROUTING_ERROR =
sig
  (* Diagnostic error classification for vehicle routing operations. *)
  datatype error_code =
      InvalidConfig    (* Invalid search parameter, metaheuristic option, or limit setting. *)
    | InvalidModel     (* Malformed routing model, duplicate name, or contradictory constraint. *)
    | InvalidNode      (* Out-of-range node identifier or internal variable index. *)
    | InvalidVehicle   (* Out-of-range vehicle identifier or empty allowed-vehicle mask. *)
    | InvalidDimension (* Unknown dimension name, negative capacity, or invalid window. *)
    | InvalidRoute     (* Malformed initial or candidate route structure. *)
    | CodecError       (* Malformed TSPLIB, CVRPLIB, Solomon, Li-Lim, CARP, or Protobuf input. *)
    | LimitExceeded    (* Configured `RoutingLimits.t` resource bound was exceeded. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {
    code : error_code, (* Classification code of the routing error. *)
    message : string   (* Human-readable diagnostic explanation. *)
  }

  (* Uniform exception raised on routing validation, codec, and limit failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical ASCII name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
