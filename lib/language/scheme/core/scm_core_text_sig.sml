(* Deterministic S-expression text codec for ScmCore
   (docs/plans/language/scheme.md, M6).

   Provides lossless `show` and `parse` functions satisfying
   `show (parse (show p)) = show p` across all `ScmCore` forms, including
   cyclic `CGraph` literals, rationals, complex numbers, IEEE-754 special
   floats (`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`), bytevectors, and spans.

   Area: Compiler and languages *)
signature SCM_CORE_TEXT =
sig
  (* Raised on malformed S-expression syntax with the 0-based byte offset and reason. *)
  exception ParseError of int * string

  (* `show prog` renders `prog` as a deterministic S-expression string. *)
  val show : ScmCore.program -> string

  (* `parse s` parses a `program` from `s`.

     Raises: `ParseError` on invalid syntax or trailing junk. *)
  val parse : string -> ScmCore.program

  (* `showExp e` renders a `core_exp` as an S-expression string. *)
  val showExp : ScmCore.core_exp -> string

  (* `parseExp s` parses a `core_exp` from `s`.

     Raises: `ParseError` on invalid syntax or trailing junk. *)
  val parseExp : string -> ScmCore.core_exp

  (* `showConst d` renders a `const_datum` as an S-expression string. *)
  val showConst : ScmCore.const_datum -> string

  (* `parseConst s` parses a `const_datum` from `s`.

     Raises: `ParseError` on invalid syntax or trailing junk. *)
  val parseConst : string -> ScmCore.const_datum
end
