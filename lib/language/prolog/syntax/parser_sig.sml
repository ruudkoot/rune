(* ISO/IEC 13211-1 Clause 6 Pratt term parser and live-directive file reader.

   Parses Prolog terms up to priority 1200 (and 1201 for standalone operator
   atoms at top level and inside parentheses/braces), handling prefix, infix,
   and postfix operators, ISO 6.3.1.2 negative numbers, `TokOpenCT` versus
   `TokOpen` disambiguation, feature-flagged SWI-7 dicts and functional dot
   notation, and inline `:- op/3`, `:- char_conversion/2`, and
   `:- set_prolog_flag/2` directives during file parsing.

   Area: Compiler and languages *)
signature PL_PARSER =
sig
  (* Parser state pairing the active operator table with the lexer configuration. *)
  type state = {ops : PlOp.table, lexer : PlLexer.config}

  (* Strict ISO/IEC 13211-1..4 default parser state with all SWI extensions off. *)
  val strictIsoState : state

  (* SWI-Prolog parity parser state with SWI/CLP/CHR/dict/rational operators
     and SWI-7 lexical extensions enabled. *)
  val swiState : state

  (* `parseTerm (st, file, src)` parses a single full-stop-terminated Prolog
     term from `src` (named `file`) under `st`.

     Raises: `PlSource.SyntaxError` on any lexical error, syntactic error,
     missing full stop, or trailing tokens after the full stop. *)
  val parseTerm : state * string * string -> PlAst.term

  (* `parseTermFromTokens (st, tokens)` parses a single full-stop-terminated
     term from a pre-tokenized stream `tokens`.

     Raises: `PlSource.SyntaxError` on any syntactic error or trailing tokens. *)
  val parseTermFromTokens : state * PlToken.located list -> PlAst.term

  (* `parseTermPrefix (st, lexState)` parses the next full-stop-terminated term
     from a live lexer cursor.

     Returns `NONE` at end of input, or `SOME (term, nextLexState)` positioned
     immediately after the full stop.

     Raises: `PlSource.SyntaxError` on any lexical or syntactic error. *)
  val parseTermPrefix : state * PlLexer.state -> (PlAst.term * PlLexer.state) option

  (* `parseFile (st, file, src)` parses all directives and clauses in `src` in
     file order, returning the parsed items and final parser state.

     Updates the live operator table and lexer configuration upon `:- op/3`,
     `:- char_conversion/2`, and `:- set_prolog_flag/2` directives as items are
     read.

     Raises: `PlSource.SyntaxError` on any lexical, syntactic, or invalid
     inline directive error. *)
  val parseFile : state * string * string -> PlAst.program_item list * state
end
