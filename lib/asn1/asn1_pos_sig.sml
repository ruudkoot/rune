(* Source positions, byte/bit spans, and structured diagnostics for binary
   BER/DER/CER/OER/PER streams, PEM bundles, Value Notation, and .asn schemas.

   Text line and column numbers are 1-based; binary offsets are 0-based byte
   offsets with optional 0..7 intra-byte bit offsets for PER diagnostics.

   Area: Data formats *)
signature ASN1_POS =
sig
  (* A position in a binary or textual ASN.1 input stream. *)
  type pos = {
    byteOffset : int,
    bitOffset : int,
    line : int,
    column : int
  }

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file, PEM label, or module name. *)
  type span = {
    source : string option,
    startPos : pos,
    endPos : pos
  }

  (* Classification of an ASN.1 error. *)
  datatype error_category =
      Lexical
    | Tag
    | Length
    | Content
    | Canonical
    | Indefinite
    | Pem
    | Schema
    | Constraint
    | Per
    | Oer
    | Xer
    | Jer
    | Path
    | Limit
    | Serialization
    | Io

  (* A structured ASN.1 error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by ASN.1 decoders, encoders, schema compilers, validators, and editors. *)
  exception Asn1Error of error

  (* The initial position at byte offset 0, bit offset 0, line 1, column 1.

     Example: `#byteOffset Asn1Pos.start = 0 andalso #line Asn1Pos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `byteSpan (src, offset, len)` builds a binary span covering `[offset, offset + len)`. *)
  val byteSpan : string option * int * int -> span

  (* `bitSpan (src, byteOff, bitOff)` builds a single-bit span for PER diagnostics. *)
  val bitSpan : string option * int * int -> span

  (* `formatPos p` formats text positions as `"line:column"` or binary offsets
     as `"@0xHEX"` (with `":bit"` when `bitOffset > 0`).

     Example: `Asn1Pos.formatPos Asn1Pos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `Asn1Pos.formatError {category = Asn1Pos.Tag, code = "E_TAG", message = "bad tag", span = Asn1Pos.emptySpan, context = NONE} = "1:1: [Tag/E_TAG] bad tag"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline for textual `.asn`/PEM/Value Notation errors. *)
  val formatErrorWithSource : string * error -> string

  (* `formatHexDump (bytes, e)` formats `e` followed by a 16-byte-wide hex/ASCII
     window around `#byteOffset (#startPos (#span e))` with an offset caret. *)
  val formatHexDump : Word8Vector.vector * error -> string
end
