(* Source positions, spans and structured diagnostics for XML parsing,
   validation and serialization (delegating to `SourcePos`).

   Byte offsets use `IntInf.int` for large-stream safety on both 31-bit and
   63-bit hosts. Line and column numbers are 1-based, with columns counted in
   Unicode scalar values.

   Area: XML and Web *)
signature XML_POS =
sig
  (* A point in an XML input stream: 0-based byte offset and 1-based line
     and column (delegating to `SourcePos`). *)
  type pos = SourcePos.pos

  (* A source range between `startPos` and `endPos`, optionally tagged with
     an entity or file name. *)
  type span = SourcePos.span

  (* Classification of an XML error. *)
  datatype error_category =
      Lexical
    | WellFormedness
    | Namespace
    | Validity
    | Encoding
    | Normalization
    | Limit
    | ExternalEntity
    | Serialization

  (* A structured XML error carrying category, short machine code, human
     message, source span and optional context (e.g. active entity stack). *)
  type error = error_category SourcePos.diagnostic

  (* Raised by XML parsers, validators, combinators and serializers. *)
  exception XmlError of error

  (* The initial position at byte offset 0, bit 0, line 1, column 1.

     Example: `#line XmlPos.start = 1 andalso #column XmlPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name.

     Example: `#source XmlPos.emptySpan = NONE` *)
  val emptySpan : span

  (* `spanAt (source, p)` constructs a zero-width span at position `p`. *)
  val spanAt : string option * pos -> span

  (* `spanBetween (a, b)` merges spans `a` and `b` from `#startPos a` to `#endPos b`. *)
  val spanBetween : span * span -> span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `XmlPos.formatPos XmlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `XmlPos.formatError {category = XmlPos.WellFormedness, code = "WFC", message = "bad", span = {source = SOME "a.xml", startPos = XmlPos.start, endPos = XmlPos.start}, context = NONE} = "a.xml:1:1: [WellFormedness/WFC] bad"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending line
     and caret underline from `src`. *)
  val formatErrorWithSource : string * error -> string
end
