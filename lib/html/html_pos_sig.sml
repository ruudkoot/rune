(* Source positions, spans, error categories, and canonical WHATWG §13.2.2
   parse error codes for HTML syntax processing.

   Area: XML and Web *)
signature HTML_POS =
sig
  (* A point in an HTML input stream: 0-based byte offset and 1-based line
     and column numbers. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or resource name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of an HTML processing diagnostic or error. *)
  datatype error_category =
      Tokenize
    | TreeBuild
    | Encoding
    | Limit
    | Serialization
    | Validation

  (* A structured HTML error carrying classification, canonical WHATWG code,
     human message, and source span. *)
  type error = {
    category : error_category,
    code : string,        (* canonical WHATWG §13.2.2 kebab-case code when applicable *)
    message : string,
    span : span
  }

  (* Raised by HTML parsers, validators, combinators, and serializers when
     configured in strict mode or encountering fatal limit violations. *)
  exception HtmlError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line HtmlPos.start = 1 andalso #column HtmlPos.start = 1 andalso #byteOffset HtmlPos.start = 0` *)
  val start : pos

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `HtmlPos.formatPos HtmlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `HtmlPos.formatError {category = HtmlPos.Tokenize, code = "eof-in-tag", message = "unexpected EOF", span = {source = SOME "test.html", startPos = HtmlPos.start, endPos = HtmlPos.start}} = "test.html:1:1: [Tokenize/eof-in-tag] unexpected EOF"` *)
  val formatError : error -> string
end
