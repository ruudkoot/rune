(* Source positions, spans, and structured WHATWG HTML5 diagnostics
   (delegating to `SourcePos`).

   Used across HTML5 tokenization, tree building, validation, and
   serialization. Byte offsets use `IntInf.int` for large-stream safety on
   both 31-bit and 63-bit hosts. Line and column numbers are 1-based, with
   columns counted in Unicode scalar values.

   Area: XML and Web *)
signature HTML_POS =
sig
  (* A point in an HTML input stream: 0-based byte offset and 1-based line
     and column (delegating to `SourcePos`). *)
  type pos = SourcePos.pos

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a document URL or file name. *)
  type span = SourcePos.span

  (* Classification of an HTML diagnostic. *)
  datatype error_category =
      Tokenize
    | TreeBuild
    | Encoding
    | Validation
    | Limit
    | Serialization

  (* A structured diagnostic carrying its category, canonical WHATWG section 13.2.2
     kebab-case code, message, source span, and optional context. *)
  type error = error_category SourcePos.diagnostic

  (* Raised on strict parse errors, resource limit violations, or strict
     XML interop/serialization failures. *)
  exception HtmlError of error

  (* The initial source position at byte 0, bit 0, line 1, column 1.

     Example: `#line HtmlPos.start = 1 andalso #column HtmlPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name.

     Example: `#source HtmlPos.emptySpan = NONE` *)
  val emptySpan : span

  (* `spanAt (source, p)` constructs a zero-width span at position `p`. *)
  val spanAt : string option * pos -> span

  (* `spanBetween (a, b)` merges spans `a` and `b` from `#startPos a` to `#endPos b`. *)
  val spanBetween : span * span -> span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `HtmlPos.formatPos HtmlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single diagnostic line.

     Example: `HtmlPos.formatError {category = HtmlPos.Tokenize, code = "eof-in-tag", message = "unexpected EOF", span = {source = SOME "test.html", startPos = HtmlPos.start, endPos = HtmlPos.start}, context = NONE} = "test.html:1:1: [Tokenize/eof-in-tag] unexpected EOF"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and caret underline. *)
  val formatErrorWithSource : string * error -> string
end
