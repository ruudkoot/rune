(* Portable source positions, byte/bit spans, and caret-underlined diagnostic
   rendering shared across parsers, validators, and lossless CST editors.

   Byte offsets use `IntInf.int` for large-stream safety on both 31-bit and
   63-bit hosts (`bitOffset` is `0` for byte-oriented formats and `0..7` for
   bit-oriented formats such as ASN.1 PER). Line and column numbers are
   1-based, with columns counted in Unicode scalar values.

   Area: Data structures, binary, and I/O *)
signature SOURCE_POS =
sig
  (* A point in a text or binary stream. *)
  type pos = {
    byteOffset : IntInf.int,
    bitOffset : int,
    line : int,
    column : int
  }

  (* A source range between `startPos` and `endPos`, optionally tagged with a
     file, stream, or entity name. *)
  type span = {
    source : string option,
    startPos : pos,
    endPos : pos
  }

  (* Generic diagnostic record parameterized by domain error category `'cat`. *)
  type 'cat diagnostic = {
    category : 'cat,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* The initial position at byte 0, bit 0, line 1, column 1.

     Example: `#line SourcePos.start = 1 andalso #column SourcePos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name.

     Example: `#source SourcePos.emptySpan = NONE` *)
  val emptySpan : span

  (* `atByte (source, offset)` constructs a zero-width binary span at `offset`. *)
  val atByte : string option * IntInf.int -> span

  (* `byteRange (source, lo, hi)` constructs a binary span from `lo` to `hi`. *)
  val byteRange : string option * IntInf.int * IntInf.int -> span

  (* `spanAt (source, p)` constructs a zero-width span at position `p`. *)
  val spanAt : string option * pos -> span

  (* `spanBetween (a, b)` merges spans `a` and `b` from `#startPos a` to `#endPos b`. *)
  val spanBetween : span * span -> span

  (* `formatPos p` formats `p` as `"line:column"` (or `"byte N"` when `line = 0`).

     Example: `SourcePos.formatPos SourcePos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatSpan sp` formats `sp` with its source name if present.

     Example: `SourcePos.formatSpan {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start} = "a.json:1:1"` *)
  val formatSpan : span -> string

  (* `extractLine (src, lineNum)` returns 1-based line `lineNum` of `src` without its trailing newline, or `NONE`.

     Example: `SourcePos.extractLine ("a\nb\nc", 2) = SOME "b"` *)
  val extractLine : string * int -> string option

  (* `formatDiagnostic categoryToString d` formats `d` as a single diagnostic line.

     Example: `SourcePos.formatDiagnostic (fn s => s) {category = "Syntax", code = "E001", message = "bad", span = {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start}, context = NONE} = "a.json:1:1: [Syntax/E001] bad"` *)
  val formatDiagnostic : ('cat -> string) -> 'cat diagnostic -> string

  (* `formatDiagnosticWithSource categoryToString (src, d)` formats `d` followed by the offending line and caret underline. *)
  val formatDiagnosticWithSource : ('cat -> string) -> string * 'cat diagnostic -> string

  (* `formatHexDump (bytes, offset, window)` formats a hex-and-ASCII excerpt around byte `offset` for binary diagnostics. *)
  val formatHexDump : Word8Vector.vector * IntInf.int * int -> string
end
