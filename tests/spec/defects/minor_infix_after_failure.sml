(* Item: Section 8 [minor]. "The comment to rule 187 states that a failing
   elaboration has no effect. However, it is not clear what infix status is
   in scope after a failing elaboration of a program that contains top-level
   infix directives."
   Book: ambiguous(reject(overload)+prints:12/reject(overload)) --
   the first program fails at true + 1; if its infix directive stands, the
   second parses 3 +++ 4 as an infix application and prints 12, otherwise as
   an application of 3 and is rejected too.
   Fix:  reject(overload)+prints:12 -- HaMLet keeps the updated infix
   status (the directive is a matter of parsing, before elaboration).
   Tests: an infix directive in a program whose elaboration fails, used by
   the next program. *)
infix 6 +++
fun op +++ (x, y) = x + y
val bad = true + 1;
fun op +++ (x, y) = x * y
val () = print (Int.toString (3 +++ 4) ^ "\n");
