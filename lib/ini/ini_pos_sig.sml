(* Source positions, spans, and structured diagnostics for INI lexing,
   parsing, encoding conversion, interpolation, path lookup, lossless editing,
   and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte INI inputs
   works without overflow or heap allocation. Line and column numbers are
   1-based, with columns counted in Unicode scalar values.

   Area: INI *)
signature INI_POS =
sig
  (* A point in an INI input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of an INI error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | Encoding
    | DuplicateSection
    | DuplicateKey
    | MissingSectionHeader
    | InvalidSectionName
    | InvalidKeyName
    | InterpolationCycle
    | InterpolationSyntax
    | InterpolationMissing
    | TypeMismatch
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured INI error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by INI parsers, interpolators, editors, combinators, and emitters. *)
  exception IniError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line IniPos.start = 1 andalso #column IniPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `IniPos.formatPos IniPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `IniPos.formatError {category = IniPos.Syntax, code = "E001", message = "unclosed section header", span = {source = SOME "app.ini", startPos = IniPos.start, endPos = IniPos.start}, context = NONE} = "app.ini:1:1: [Syntax/E001] unclosed section header"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
