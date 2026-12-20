(* Shared bottom-up REPL utilities (path completion, cached ghost hints, command
   tokenization, delimiter highlight helpers, and duration formatting) reused by
   `rune-repl`, `rprolog`, `rscheme`, and `rlisp`.

   Area: Compiler and languages *)
signature REPL_UTIL =
sig
  (* A syntax highlight span `(startByte, endByte, semanticRole)`. *)
  type span = int * int * string

  (* `splitWords s` splits `s` on ASCII whitespace, keeping quoted tokens intact.

     Example: `ReplUtil.splitWords "  :color   always " = [":color", "always"]` *)
  val splitWords : string -> string list

  (* `stripQuotes s` removes matching surrounding double quotes from `s` if present. *)
  val stripQuotes : string -> string

  (* `fmtDurationMs ms` formats elapsed milliseconds `ms` concisely for timing commands. *)
  val fmtDurationMs : IntInf.int -> string

  (* `openDoubleQuoteStart (line, cursor)` returns the start index of an unclosed string literal before `cursor`, if any. *)
  val openDoubleQuoteStart : string * int -> int option

  (* `completePath {prefix, exts}` returns sorted matching directory entries for filesystem path `prefix`, preferring `exts`. *)
  val completePath : {prefix : string, exts : string list} -> string list

  (* `completeChoice (prefix, choices)` returns sorted elements of `choices` starting with `prefix`. *)
  val completeChoice : string * string list -> string list

  (* `ghostHint {prefix, candidates}` returns the suffix completion for `prefix` if uniquely or best matched in sorted `candidates`. *)
  val ghostHint : {prefix : string, candidates : string list} -> string option

  (* `delimRole depth` maps 0-based nesting `depth` to one of four rainbow delimiter semantic roles. *)
  val delimRole : int -> string

  (* `highlightCommandLine {line, prefix, validCmds}` highlights a REPL meta-command line with semantic roles. *)
  val highlightCommandLine : {line : string, prefix : char, validCmds : string list} -> span list
end
