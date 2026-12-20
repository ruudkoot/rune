(* Precomputed line-start offset index over a source string for O(log lines)
   byte-offset to `(line, column)` and `SourcePos.span` resolution.

   Area: Data structures, binary, and I/O *)
signature LINE_TABLE =
sig
  (* Immutable line-start offset index over a source text. *)
  type t

  (* `build src` indexes every line start in `src` in a single linear pass. *)
  val build : string -> t

  (* `lineCount tbl` returns the number of lines in `tbl` (at least `1`).

     Example: `LineTable.lineCount (LineTable.build "a\nb\nc") = 3` *)
  val lineCount : t -> int

  (* `lineCol (tbl, byteOffset)` returns 1-based `(line, byteColumn)` for `byteOffset`. *)
  val lineCol : t * int -> int * int

  (* `utf8Col (tbl, byteOffset)` returns 1-based `(line, scalarColumn)` counting UTF-8 scalar values on the line. *)
  val utf8Col : t * int -> int * int

  (* `posAt (tbl, byteOffset)` constructs a `SourcePos.pos` at `byteOffset` with 1-based line and UTF-8 column. *)
  val posAt : t * int -> SourcePos.pos

  (* `spanOf (tbl, source, startByte, endByte)` constructs a `SourcePos.span` from byte range `[startByte, endByte)`. *)
  val spanOf : t * string option * int * int -> SourcePos.span

  (* `escapeFileName name` escapes control characters in `name` for safe single-line diagnostic rendering. *)
  val escapeFileName : string -> string
end
