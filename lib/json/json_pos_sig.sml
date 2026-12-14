(* Source positions, spans, and structured diagnostics for JSON, JSONC, JSON5,
   JSON Pointer, JSON Patch, JSONPath, canonicalization, and lossless editing.

   Line and column numbers are 1-based, with columns counted in Unicode scalar
   values.

   Area: Data formats *)
signature JSON_POS =
sig
  (* A point in a JSON input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a JSON error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | DuplicateKey
    | DialectError
    | Limit
    | Pointer
    | Patch
    | PatchTestFailed
    | Path
    | Canonical
    | Serialization
    | Io

  (* A structured JSON error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by JSON parsers, pointers, patches, paths, canonicalizer, and editors. *)
  exception JsonError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line JsonPos.start = 1 andalso #column JsonPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `JsonPos.formatPos JsonPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `JsonPos.formatError {category = JsonPos.Syntax, code = "E001", message = "unexpected token", span = {source = SOME "a.json", startPos = JsonPos.start, endPos = JsonPos.start}, context = NONE} = "a.json:1:1: [Syntax/E001] unexpected token"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
