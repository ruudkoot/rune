(* Telling an .ast by its start.

   Implements: PEREGRINE_AST *)
structure PeregrineAst : PEREGRINE_AST =
struct
  val blanks = Substring.dropl Char.isSpace

  fun recognise start =
    case Substring.getc (blanks (Substring.full start)) of
      SOME (#"(", rest) =>
        let val word = Substring.string (Substring.takel Char.isAlphaNum (blanks rest))
        in word = "Untyped" orelse word = "Typed"
        end
    | _ => false
end
