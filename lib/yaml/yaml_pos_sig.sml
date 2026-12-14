(* Source positions, spans, and structured diagnostics for YAML lexing,
   parsing, schema resolution, path lookup, lossless editing, and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte YAML
   streams works without overflow or heap allocation. Line and column numbers
   are 1-based, with columns counted in Unicode scalar values.

   Area: YAML *)
signature YAML_POS =
sig
  (* A point in a YAML input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a YAML error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Directive
    | Tag
    | Anchor
    | Alias
    | CyclicAlias
    | DuplicateKey
    | Schema
    | Encoding
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured YAML error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by YAML parsers, schema resolvers, editors, combinators, and
     emitters. *)
  exception YamlError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line YamlPos.start = 1 andalso #column YamlPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `YamlPos.formatPos YamlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `YamlPos.formatError {category = YamlPos.Syntax, code = "E001", message = "bad indent", span = {source = SOME "a.yaml", startPos = YamlPos.start, endPos = YamlPos.start}, context = NONE} = "a.yaml:1:1: [Syntax/E001] bad indent"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
