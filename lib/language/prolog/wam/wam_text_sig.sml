(* Deterministic S-expression printer and parser for WAM-lite programs
   (docs/plans/language/prolog.md, M7).

   `show` prints a `Wam.program` in canonical parenthesised form and `parse`
   reads it back losslessly so that `show (parse (show p)) = show p`. Line
   comments run from `;` to the end of the line.

   Area: Compiler and languages *)
signature WAM_TEXT =
sig
  (* A syntax or structural error in WAM-lite text: one-based line number and
     explanation. *)
  exception ParseError of int * string

  (* `show prog` renders `prog` as canonical S-expression text. *)
  val show : Wam.program -> string

  (* `parse text` parses canonical S-expression text into a `Wam.program`.

     Raises: `ParseError` when `text` is malformed. *)
  val parse : string -> Wam.program

  (* `showProc proc` renders a single procedure as S-expression text. *)
  val showProc : Wam.proc -> string

  (* `showInstr instr` renders a single WAM-lite instruction on one line. *)
  val showInstr : Wam.instr -> string

  (* `showPi pi` renders a predicate indicator form `(pi "mod" "name" arity)`. *)
  val showPi : Wam.pi -> string

  (* `showDet d` renders a determinism tag (`det`, `semidet`, `multi`, or
     `nondet`). *)
  val showDet : Wam.det -> string
end
