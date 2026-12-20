(* Prolog lexical tokens (ISO/IEC 13211-1 Clause 6.4, WD TS 13211-4, and
   SWI-7 feature-flagged literals).

   Tokens preserve the ISO distinction between `TokOpenCT` (left parenthesis
   immediately following a functor without intervening layout) and `TokOpen`
   (preceded by layout or at start of input), as well as `TokOpenCurlyCT`
   versus `TokOpenCurly` for SWI-7 dicts, and whether an atom was written
   single-quoted.

   Area: Compiler and languages *)
signature PL_TOKEN =
sig
  (* A lexical token of Prolog text. *)
  datatype token =
      TokAtom of string * bool             (* atom name and whether single-quoted *)
    | TokVar of string                     (* variable name, `"_"` for anonymous *)
    | TokInt of IntInf.int                 (* non-negative integer literal *)
    | TokFloat of real                     (* non-negative IEEE-754 float literal *)
    | TokRat of IntInf.int * IntInf.int    (* SWI-7 rational literal `(num, den)` *)
    | TokDoubleQuoted of string            (* double-quoted literal UTF-8 text *)
    | TokString of string                  (* SWI-7 atomic string literal *)
    | TokBackQuoted of string              (* back-quoted literal UTF-8 text *)
    | TokOpenCT                            (* `(` with no preceding layout *)
    | TokOpen                              (* `(` preceded by layout or input start *)
    | TokClose                             (* `)` *)
    | TokOpenList                          (* `[` *)
    | TokCloseList                         (* `]` *)
    | TokOpenCurlyCT                       (* `{` with no preceding layout *)
    | TokOpenCurly                         (* `{` preceded by layout or input start *)
    | TokCloseCurly                        (* `}` *)
    | TokComma                             (* unquoted `,` *)
    | TokBar                               (* unquoted `|` *)
    | TokEnd                               (* full stop `.` followed by layout or EOF *)
    | TokEof                               (* end of input *)

  (* A token paired with its source span. *)
  type located = {token : token, span : PlSource.span}

  (* `equal (a, b)` tests whether tokens `a` and `b` are equal, comparing
     floating-point values by IEEE-754 value and sign bit. *)
  val equal : token * token -> bool

  (* `show tok` formats `tok` as a concise debugging string. *)
  val show : token -> string

  (* `describe tok` names `tok` in a syntax error message. *)
  val describe : token -> string
end
