(* Prolog source text: spans, line/column lookup, and syntax errors.

   Every token and AST node carries a `span` recording its file name, byte
   offsets `[start, stop)`, and 1-based starting line and column. Syntax
   errors carry both a span and an ISO `syntax_error` culprit tag.

   Area: Compiler and languages *)
signature PL_SOURCE =
sig
  (* A half-open byte range `[start, stop)` in `file` with 1-based `line` and
     `column` at `start`. *)
  type span = {file : string, start : int, stop : int, line : int, column : int}

  (* The empty synthetic span used for nodes not read from source text. *)
  val noSpan : span

  (* `make {file, start, stop, line, column}` constructs a span from its fields. *)
  val make : {file : string, start : int, stop : int, line : int, column : int} -> span

  (* `join (a, b)` is the minimal span covering both `a` and `b`.

     When either span is `noSpan`, the other is returned. Otherwise the earlier
     start determines `file`, `start`, `line`, and `column`, and `stop` is the
     maximum of both end offsets. *)
  val join : span * span -> span

  (* A source file buffer with precomputed line-start byte offsets. *)
  type text

  (* `text {file, bytes}` indexes the line starts of UTF-8 source `bytes` for
     file name `file`. *)
  val text : {file : string, bytes : string} -> text

  (* `file t` is the file name associated with `t`. *)
  val file : text -> string

  (* `bytes t` is the raw UTF-8 byte content of `t`. *)
  val bytes : text -> string

  (* `position (t, offset)` is the 1-based `{line, column}` of byte `offset` in
     `t`, counting UTF-8 code points along the line. *)
  val position : text * int -> {line : int, column : int}

  (* `spanOf (t, start, stop)` builds a `span` covering bytes `[start, stop)`
     in `t` with its computed 1-based starting line and column. *)
  val spanOf : text * int * int -> span

  (* `formatSpan sp` formats `sp` as `FILE:LINE:COLUMN`, escaping control
     characters in the file name. *)
  val formatSpan : span -> string

  (* Raised on any ISO Prolog lexical or syntactic error, carrying its source
     span, ISO `syntax_error` culprit atom `kind`, and diagnostic `message`. *)
  exception SyntaxError of {span : span, kind : string, message : string}

  (* `formatError {span, kind, message}` formats a syntax error diagnostic line
     as `FILE:LINE:COLUMN: syntax_error(KIND): MESSAGE`. *)
  val formatError : {span : span, kind : string, message : string} -> string
end
