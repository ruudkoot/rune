(* Structured error diagnostics for `lib/binfmt`.

   Area: Compiler and languages

   See also: `BINFMT_LIMITS`, `BINFMT_OBJ` *)
signature BINFMT_ERROR =
sig
  (* Diagnostic error category across ELF, PE/COFF, Mach-O, ar, DWARF, and WASM codecs. *)
  datatype kind =
      InvalidMagic
    | UnsupportedFormat
    | UnsupportedArch
    | InvalidHeader
    | InvalidSection
    | InvalidSegment
    | InvalidSymbol
    | InvalidRelocation
    | InvalidArchive
    | InvalidDwarf
    | TruncatedData
    | LimitExceeded
    | RelocationOverflow
    | ChecksumMismatch

  (* Structured diagnostic payload carried by `Error`. *)
  type detail = {
    kind : kind,
    code : string,
    offset : int option,
    message : string
  }

  (* Raised on malformed binary formats, relocation overflows, or resource limit violations. *)
  exception Error of detail

  (* `fail (kind, code, msg)` raises `Error` without a byte offset. *)
  val fail : kind * string * string -> 'a

  (* `failAt (kind, code, off, msg)` raises `Error` at byte offset `off`. *)
  val failAt : kind * string * int option * string -> 'a

  (* `toString detail` formats a human-readable diagnostic line.

     Example: `String.isSubstring "ELF" (BinfmtError.toString {kind = BinfmtError.InvalidMagic, code = "ELF-MAG", offset = SOME 0, message = "bad magic"})` *)
  val toString : detail -> string
end
