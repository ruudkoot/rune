(* Source positions, spans, structured errors, and lint warnings for Markdown
   parsing, frontmatter decoding, linting, path queries, editing, and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte Markdown
   files works without overflow. Lines and columns are 1-based, with columns
   counted in Unicode scalar values.

   Area: Markdown *)
signature MD_POS =
sig
  (* A point in a Markdown input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a Markdown error. *)
  datatype error_category =
      Syntax
    | Frontmatter
    | Utf8
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured Markdown error carrying category, short code, human message,
     source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Classification of a non-fatal Markdown document lint warning. *)
  datatype warning_kind =
      BrokenRefLink
    | DuplicateLinkDef
    | UnusedLinkDef
    | BrokenFootnoteRef
    | DuplicateFootnoteDef
    | SkippedHeadingLevel
    | UnclosedFence
    | EmptyLinkTarget

  (* A structured non-fatal lint warning with source span. *)
  type warning = {
    kind : warning_kind,
    code : string,
    message : string,
    span : span
  }

  (* Raised by Markdown parsers, frontmatter decoders, editors, builders, and
     emitters. *)
  exception MdError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line MdPos.start = 1 andalso #column MdPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `MdPos.formatPos MdPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatSourcePos sp` formats `sp` as CommonMark XML `sourcepos`
     (`"line1:col1-line2:col2"`). *)
  val formatSourcePos : span -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `MdPos.formatError {category = MdPos.Frontmatter, code = "F001", message = "bad yaml", span = {source = SOME "a.md", startPos = MdPos.start, endPos = MdPos.start}, context = NONE} = "a.md:1:1: [Frontmatter/F001] bad yaml"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string

  (* `formatWarning w` formats lint warning `w` as a single diagnostic line. *)
  val formatWarning : warning -> string
end
