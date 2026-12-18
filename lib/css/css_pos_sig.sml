(* Source positions, spans, and structured diagnostics for CSS Syntax,
   Selectors, Media Queries, Stylesheets, Streaming, and Lossless CSTs.

   Area: XML and Web *)
signature CSS_POS =
sig
  (* A point in a CSS text or byte stream (delegating to `SourcePos`). *)
  type pos = SourcePos.pos

  (* A source range between `startPos` and `endPos` with optional source label. *)
  type span = SourcePos.span

  (* Classification of a CSS diagnostic. *)
  datatype error_category =
      Lexical
    | Syntax
    | Selector
    | Media
    | Limit
    | Serialization
    | Io

  (* Structured CSS error record. *)
  type error = error_category SourcePos.diagnostic

  (* Raised by strict CSS parsers, streaming readers, selectors, and editors. *)
  exception CssError of error

  (* Initial source position at line 1, column 1, byte offset 0.

     Example: `#line CssPos.start = 1 andalso #column CssPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source label. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"` or `"byte N"`.

     Example: `CssPos.formatPos CssPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `CssPos.formatError {category = CssPos.Syntax, code = "E_CSS", message = "unexpected token", span = {source = SOME "a.css", startPos = CssPos.start, endPos = CssPos.start}, context = NONE} = "a.css:1:1: [Syntax/E_CSS] unexpected token"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending line and caret underline. *)
  val formatErrorWithSource : string * error -> string
end
