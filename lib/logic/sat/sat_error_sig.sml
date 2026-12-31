(* Structured error codes and uniform exception for `lib/logic/sat`.

   Covers validation, solver configuration, proof verification, DIMACS/OPB/WCNF
   codecs, and resource-limit failures across propositional SAT, PB, and MaxSAT.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/sat/sat_status.h`;
   `OptError`; `GraphError`. *)
signature SAT_ERROR =
sig
  (* Diagnostic error classification for SAT, PB, MaxSAT, and proof codecs. *)
  datatype error_code =
      InvalidLiteral   (* Zero literal or out-of-range variable identifier. *)
    | InvalidFormula   (* Malformed clause, PB constraint, or objective specification. *)
    | InvalidConfig    (* Invalid restart, decay, polarity, or solver option value. *)
    | InvalidProof     (* Malformed or unverifiable RUP, DRAT, or LRAT proof step. *)
    | CodecError       (* Malformed DIMACS CNF, WCNF, OPB, DRAT, or LRAT text. *)
    | LimitExceeded    (* Configured `SatCore.limits` resource ceiling was exceeded. *)

  (* Structured diagnostic payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform exception raised on SAT validation, codec, proof, or limit failures. *)
  exception Error of info

  (* `codeToString code` returns the canonical ASCII constructor name of `code`. *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`. *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
