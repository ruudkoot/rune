(* Common Lisp source spans and diagnostic formatting across UTF-8 source
   buffers (docs/plans/language/lisp.md, M4).

   Tracks file name and 1-based start/end line and column positions (counting
   Unicode code points) for reader datums, error reporting, and downstream
   macro expansion.

   Area: Compiler and languages *)
signature CL_SOURCE =
sig
  (* ---- Source positions and spans ---- *)

  (* Source position with file name and 1-based `line` and `col`. *)
  type pos = {file : string, line : int, col : int}

  (* Source range from `(line, col)` inclusive to `(endLine, endCol)` exclusive. *)
  type span = {file : string, line : int, col : int, endLine : int, endCol : int}

  (* Empty synthetic span used when no source location is available. *)
  val noSpan : span

  (* `isNoSpan sp` returns `true` iff `sp` is the empty synthetic span. *)
  val isNoSpan : span -> bool

  (* `makeSpan r` constructs a source span from `{file, line, col, endLine, endCol}`. *)
  val makeSpan : {file : string, line : int, col : int, endLine : int, endCol : int} -> span

  (* `fromPositions (start, stop)` builds a span from start and stop positions. *)
  val fromPositions : pos * pos -> span

  (* `join (a, b)` returns the minimal span covering both `a` and `b`. *)
  val join : span * span -> span

  (* ---- Diagnostic formatting and Core conversion ---- *)

  (* `formatSpan sp` formats `sp` as `FILE:LINE:COL`, or `"<unknown>"` for `noSpan`. *)
  val formatSpan : span -> string

  (* `formatRange sp` formats `sp` including its end line and column. *)
  val formatRange : span -> string

  (* `formatDiagnostic (sp, kind, msg)` formats `FILE:LINE:COL: KIND: MSG`. *)
  val formatDiagnostic : span * string * string -> string

  (* `toCoreSpan sp` projects `sp` to `{file, line, col}` for `ClCore`. *)
  val toCoreSpan : span -> {file : string, line : int, col : int}
end
