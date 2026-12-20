(* Scheme source positions and spans across UTF-8 source buffers
   (docs/plans/language/scheme.md, M4).

   Every token, spanned datum, and lexical/read error carries a `span`
   with 1-based line and column (counting Unicode code points) and
   0-based byte offsets.

   Area: Compiler and languages *)
signature SCM_SOURCE =
sig
  (* ---- Positions and spans ---- *)

  (* A source position with file name, 1-based `line` and `col`, and
     0-based byte `offset`. *)
  type pos = {file : string, line : int, col : int, offset : int}

  (* A source range from `start` (inclusive) to `stop` (exclusive). *)
  type span = {start : pos, stop : pos}

  (* Empty synthetic position. *)
  val noPos : pos

  (* Empty synthetic span used when no source location is available. *)
  val noSpan : span

  (* `isNoSpan sp` is `true` iff `sp` is the empty synthetic span. *)
  val isNoSpan : span -> bool

  (* `makePos {file, line, col, offset}` constructs a source position. *)
  val makePos : {file : string, line : int, col : int, offset : int} -> pos

  (* `makeSpan (start, stop)` constructs a span from `start` to `stop`. *)
  val makeSpan : pos * pos -> span

  (* `join (a, b)` is the minimal span covering both `a` and `b`.

     When either span is `noSpan`, the other is returned. *)
  val join : span * span -> span

  (* `formatPos p` formats `p` as `FILE:LINE:COL`, or `LINE:COL` when
     the file name is empty. *)
  val formatPos : pos -> string

  (* `formatSpan sp` formats `sp` as `FILE:LINE:COL`, or `"<unknown>"`
     for `noSpan`. *)
  val formatSpan : span -> string
end
