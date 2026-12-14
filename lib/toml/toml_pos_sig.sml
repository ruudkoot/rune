(* Source positions, spans, and structured diagnostics for TOML lexing,
   parsing, table provenance checks, date-time validation, path lookup,
   lossless editing, and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte TOML
   inputs works without overflow or heap allocation. Line and column numbers
   are 1-based, with columns counted in Unicode scalar values.

   Area: TOML *)
signature TOML_POS =
sig
  (* A point in a TOML input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a TOML error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | ControlChar
    | DuplicateKey
    | TableRedefinition
    | ImmutableInlineTable
    | VersionError
    | IntegerOverflow
    | DateTimeError
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured TOML error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by TOML parsers, date-time codecs, editors, combinators, and
     emitters. *)
  exception TomlError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line TomlPos.start = 1 andalso #column TomlPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `TomlPos.formatPos TomlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `TomlPos.formatError {category = TomlPos.Syntax, code = "E001", message = "expected value", span = {source = SOME "Cargo.toml", startPos = TomlPos.start, endPos = TomlPos.start}, context = NONE} = "Cargo.toml:1:1: [Syntax/E001] expected value"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
