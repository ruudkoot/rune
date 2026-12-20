(* Portable "RLF1" FASL binary codec for rlisp
   (docs/plans/language/lisp.md, D7, M6, M25).

   Encodes and decodes top-level compilation units containing package/symbol
   interning tables, immutable constant literal graphs (`CGraph`),
   `LoadTimeValue` records, macro definitions, and `ClCore` / `ClCoreText` /
   `.rbu` payloads in a portable big-endian binary format.

   Area: Compiler and languages *)
signature CL_FASL =
sig
  (* Raised on malformed, truncated, or version-incompatible FASL data. *)
  exception FaslError of string

  (* FASL magic header `"RLF1"`. *)
  val magic : string

  (* Current FASL format version (`1`). *)
  val formatVersion : int

  (* Serialized `LOAD-TIME-VALUE` initialization record. *)
  type ltv_record = {
    id : int,
    form : ClCore.cl_exp,
    readOnly : bool
  }

  (* Serialized macro definition record. *)
  type macro_record = {
    name : ClCore.sym_ref,
    core : ClCore.cl_lam
  }

  (* Top-level code payload carried inside a `.rlf` FASL unit. *)
  datatype payload =
      CorePayload of ClCore.program          (* direct binary `ClCore.program` AST *)
    | CoreTextPayload of string              (* serialized `ClCoreText` payload *)
    | RbuPayload of Word8Vector.vector       (* precompiled Rune `.rbu` unit bytes *)

  (* Portable `.rlf` FASL compilation unit. *)
  type fasl_unit = {
    version : int,
    sourceFile : string,
    package : string option,
    symbols : ClCore.sym_ref list,
    literals : ClCore.const_datum list,
    loadTimeValues : ltv_record list,
    macros : macro_record list,
    payload : payload
  }

  (* `encode unit` serializes `unit` into a portable `"RLF1"` byte vector.

     Raises: `FaslError` if `unit` contains an unsupported version or invalid data. *)
  val encode : fasl_unit -> Word8Vector.vector

  (* `decode bytes` parses and validates a `"RLF1"` FASL unit from `bytes`.

     Raises: `FaslError` if `bytes` has invalid magic, version, tags, or truncation. *)
  val decode : Word8Vector.vector -> fasl_unit

  (* `encodeProgram prog` wraps `prog` into a default `fasl_unit` (collecting any
     `LoadTimeValue` entries) and encodes it as `"RLF1"` bytes. *)
  val encodeProgram : ClCore.program -> Word8Vector.vector

  (* `decodeProgram bytes` decodes a `"RLF1"` FASL unit and extracts its `ClCore.program`
     (parsing `CoreTextPayload` if present).

     Raises: `FaslError` if `bytes` is invalid or carries an `RbuPayload`. *)
  val decodeProgram : Word8Vector.vector -> ClCore.program

  (* `writeFile (path, unit)` writes an encoded `"RLF1"` FASL unit to `path`.

     Raises: `FaslError` on encoding or I/O failure. *)
  val writeFile : string * fasl_unit -> unit

  (* `readFile path` reads and decodes a `"RLF1"` FASL unit from `path`.

     Raises: `FaslError` on I/O or decoding failure. *)
  val readFile : string -> fasl_unit
end
