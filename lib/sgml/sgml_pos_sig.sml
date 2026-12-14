(* Source positions, spans, and structured diagnostics for ISO 8879 SGML.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte SGML
   documents works without overflow or heap allocation. Line and column
   numbers are 1-based, with columns counted in Unicode scalar values.

   Area: XML and Web *)
signature SGML_POS =
sig
  (* A point in an SGML input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     an entity or file name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of an SGML error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Declaration
    | Dtd
    | Validity
    | Entity
    | Catalog
    | Link
    | Concur
    | Encoding
    | Limit
    | EntityBoundary
    | Serialization

  (* A structured SGML diagnostic carrying category, machine code, human
     message, source span, and active entity expansion stack. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    entityStack : string list
  }

  (* Raised by SGML parsers, validators, builders, CST updaters, and writers. *)
  exception SgmlError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#byteOffset SgmlPos.start = 0 andalso #line SgmlPos.start = 1 andalso #column SgmlPos.start = 1` *)
  val start : pos

  (* `spanAt (source, p)` builds a zero-width span at `p`. *)
  val spanAt : string option * pos -> span

  (* `spanBetween (s1, s2)` builds the span from `#startPos s1` to `#endPos s2`. *)
  val spanBetween : span * span -> span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `SgmlPos.formatPos SgmlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a concise single-line diagnostic.

     Example: `SgmlPos.formatError {category = SgmlPos.Syntax, code = "SYN", message = "bad", span = SgmlPos.spanAt (SOME "a.sgm", SgmlPos.start), entityStack = []} = "a.sgm:1:1: [Syntax/SYN] bad"` *)
  val formatError : error -> string

  (* `formatErrorWithSource src e` formats `e` with a caret snippet from `src`. *)
  val formatErrorWithSource : string -> error -> string
end
