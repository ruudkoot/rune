(* Structured bioinformatics error diagnostics and strict/lenient parsing modes.

   Implements: BIO_ERROR *)
structure BioError :> BIO_ERROR =
struct
  datatype kind =
      Io
    | Format
    | Codec
    | Checksum
    | Coordinate
    | LimitExceeded
    | Alphabet
    | Index
    | ReferenceMismatch
    | InvalidArgument
    | Unsupported

  type error_code = kind

  type info = {
    kind : kind,
    code : string,
    message : string,
    source : string option,
    line : int option,
    offset : IntInf.int option
  }

  datatype parse_mode =
      Strict
    | Lenient

  exception BioError of info

  fun make (info : info) : info = info

  fun fail (info : info) : 'a = raise BioError info

  fun kindName Io = "IO"
    | kindName Format = "FORMAT"
    | kindName Codec = "CODEC"
    | kindName Checksum = "CHECKSUM"
    | kindName Coordinate = "COORDINATE"
    | kindName LimitExceeded = "LIMIT_EXCEEDED"
    | kindName Alphabet = "ALPHABET"
    | kindName Index = "INDEX"
    | kindName ReferenceMismatch = "REFERENCE_MISMATCH"
    | kindName InvalidArgument = "INVALID_ARGUMENT"
    | kindName Unsupported = "UNSUPPORTED"

  val codeToString = kindName

  fun format ({kind, code, message, source, line, offset} : info) : string =
    let
      val parts =
        (case source of SOME s => ["source=" ^ s] | NONE => []) @
        (case line of SOME l => ["line=" ^ Int.toString l] | NONE => []) @
        (case offset of SOME off => ["offset=" ^ IntInf.toString off] | NONE => [])
      val loc =
        case parts of
          [] => ""
        | _ => " (" ^ String.concatWith ", " parts ^ ")"
      val codeTag = if code = "" then "" else "[" ^ code ^ "]"
    in
      kindName kind ^ codeTag ^ loc ^ ": " ^ message
    end
end
