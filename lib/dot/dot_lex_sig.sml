(* Lexer for the Graphviz DOT language with spans and byte offsets.

   Supports keywords, unquoted and UTF-8 identifiers, numerals, double-quoted
   strings with line continuation and escapes, balanced HTML-like strings,
   and C/C++/# comments.

   Area: Data formats *)
signature DOT_LEX =
sig
  (* Lexical token categories of the Graphviz DOT grammar. *)
  datatype token_kind =
      KwStrict
    | KwGraph
    | KwDigraph
    | KwNode
    | KwEdge
    | KwSubgraph
    | IdentTok of string
    | NumeralTok of string
    | QuotedTok of string
    | HtmlTok of string
    | DirectedOp
    | UndirectedOp
    | LBrace
    | RBrace
    | LBracket
    | RBracket
    | Colon
    | Semi
    | Comma
    | Equal
    | Plus
    | Eof

  (* A lexed DOT token with source span and exact byte offsets `[startByte, endByte)`. *)
  type token = {
    kind : token_kind,
    span : SourcePos.span,
    startByte : int,
    endByte : int
  }

  (* `lex src` tokenizes `src` under `DotLimits.defaultLimits`.

     Raises: `DotError.DotError` on lexical errors or exceeded limits.

     Example: `length (DotLex.lex "digraph G { }") = 5` *)
  val lex : string -> token list

  (* `lexWithLimits lim src` tokenizes `src` while enforcing `lim`.

     Raises: `DotError.DotError` on lexical errors or exceeded limits. *)
  val lexWithLimits : DotLimits.limits -> string -> token list

  (* `tokenToString k` renders a human-readable description of token kind `k`.

     Example: `DotLex.tokenToString DotLex.DirectedOp = "->"` *)
  val tokenToString : token_kind -> string
end
