(* Source positions, spans and structured diagnostics for XML parsing,
   validation and serialization.

   Byte offsets use `IntInf.int` so streaming multi-gigabyte documents works
   without overflow even on 31-bit SML hosts. Line and column numbers are
   1-based, with columns counted in Unicode scalar values.

   Area: XML *)
signature XML_POS =
sig
  (* A point in an XML input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : IntInf.int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     an entity or file name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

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
     message, source span and active entity expansion stack. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    entityStack : string list
  }

  (* Raised by XML parsers, validators, combinators and serializers. *)
  exception XmlError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line start = 1 andalso #column start = 1` *)
  val start : pos

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `formatPos start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `formatError {category = WellFormedness, code = "WFC", message = "bad", span = {source = SOME "a.xml", startPos = start, endPos = start}, entityStack = []} = "a.xml:1:1: [WellFormedness/WFC] bad"` *)
  val formatError : error -> string
end
