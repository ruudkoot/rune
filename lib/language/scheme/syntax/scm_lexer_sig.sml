(* Dialect-aware UTF-8 lexer for Scheme standards (IEEE 1178-1990,
   R4RS, R5RS, R6RS, R7RS-small) (docs/plans/language/scheme.md, M4).

   Produces spanned tokens across all five standards, handling `#!fold-case`
   / `#!no-fold-case` / `#!r6rs` directives, `;` and nested `#|...|#`
   comments, `#;` datum comment markers, `|...|` escaped symbols, `\xHEX;`
   scalar escapes, `[...]` R6RS brackets, `#u8(`/`#vu8(`, `#n=`/`#n#` datum
   labels, and the full Scheme numeric token syntax.

   Area: Compiler and languages *)
signature SCM_LEXER =
sig
  (* ---- Tokens and errors ---- *)

  (* Classification of a Scheme lexical token. *)
  datatype token_kind =
      TokLParen
    | TokRParen
    | TokLBrack
    | TokRBrack
    | TokVecOpen
    | TokBytevecOpen
    | TokDot
    | TokQuote
    | TokQuasiquote
    | TokUnquote
    | TokUnquoteSplicing
    | TokSyntax
    | TokQuasisyntax
    | TokUnsyntax
    | TokUnsyntaxSplicing
    | TokDatumComment
    | TokBool of bool
    | TokChar of int
    | TokString of string
    | TokIdent of string
    | TokNumber of string
    | TokLabelDef of int
    | TokLabelRef of int
    | TokEof

  (* A token together with its source span. *)
  type token = {kind : token_kind, span : ScmSource.span}

  (* Raised on any lexical error, carrying its source span and message. *)
  exception LexError of ScmSource.span * string

  (* ---- Lexer state and operations ---- *)

  (* Immutable UTF-8 lexer cursor state, including active case-folding mode. *)
  type state

  (* `init (cfg, file, src)` initializes a lexer over UTF-8 source `src`
     for file name `file` and dialect configuration `cfg`. *)
  val init : ScmDialect.config * string * string -> state

  (* `nextToken st` returns `(tok, st')`, the next token and updated lexer state.

     Raises: `LexError` on any invalid lexical construct or ill-formed UTF-8. *)
  val nextToken : state -> token * state

  (* `tokenize (cfg, file, src)` lexes the entire input `src` and returns all
     non-EOF tokens in order.

     Raises: `LexError` on any invalid lexical construct or ill-formed UTF-8. *)
  val tokenize : ScmDialect.config * string * string -> token list

  (* `isFoldCase st` returns whether identifier case folding is currently
     enabled in `st`. *)
  val isFoldCase : state -> bool

  (* `isDelimiter (std, cp)` returns `true` iff Unicode scalar `cp` is a token
     delimiter in standard `std`. *)
  val isDelimiter : ScmDialect.std * int -> bool

  (* `isValidNumber (std, s)` returns `true` iff `s` is syntactically a valid
     Scheme number literal in standard `std`. *)
  val isValidNumber : ScmDialect.std * string -> bool

  (* `isValidBareIdent (std, s)` returns `true` iff `s` is a valid unquoted
     Scheme identifier in standard `std`. *)
  val isValidBareIdent : ScmDialect.std * string -> bool

  (* `tokenToString tok` formats `tok` for diagnostics and `--dump-tokens`. *)
  val tokenToString : token -> string
end
