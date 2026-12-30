(* Structured error diagnostics for lib/binfmt (docs/plans/lib/binfmt.md, M2).

   Implements: BINFMT_ERROR *)
structure BinfmtError :> BINFMT_ERROR =
struct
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

  type detail = {
    kind : kind,
    code : string,
    offset : int option,
    message : string
  }

  exception Error of detail

  fun fail (k, c, m) = raise Error {kind = k, code = c, offset = NONE, message = m}
  fun failAt (k, c, off, m) = raise Error {kind = k, code = c, offset = off, message = m}

  fun toString ({code, offset, message, ...} : detail) : string =
    let
      val loc =
        case offset of
          SOME o1 =>
            if o1 < 0 then " @" ^ Int.toString o1
            else " @0x" ^ Int.fmt StringCvt.HEX o1
        | NONE => ""
    in "[" ^ code ^ loc ^ "] " ^ message end
end
