(* Item: Section 4.11, item 2, reason 2 [minor]. "It is difficult in general
   to check equality of exception constructors -- they may or may not be
   aliased ... The Definition should point out that it only requires
   considering syntactic equivalence in the case of exception constructors."
   Book: prints:1+warn(redundant-match) -- F is E (rule 21 copies the
   exception name), so the rule F => 2 is redundant and item 2 demands a
   warning.
   Fix:  prints:1 -- only syntactically equal longvids count as the same
   exception constructor (HaMLet), so nothing is redundant.
   Tests: a case over an exception and its alias. *)
exception E
exception F = E
fun f e = case e of E => 1 | F => 2 | _ => 0
val () = print (Int.toString (f E) ^ "\n")
