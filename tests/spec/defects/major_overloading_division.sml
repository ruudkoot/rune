(* Item: Appendix E [major]. "Overloading is the most hand-waving part of
   the otherwise pleasantly accurate Definition ... type-checking of the
   following declaration does not succeed on all systems: fun f(x,y) = (x +
   y)/y".
   Book: ambiguous(prints:ok/reject(type-mismatch)) -- the context of + may
   be the whole declaration, where / makes it real, or "an implementation
   may require that a smaller context determines the type".
   Fix:  prints:ok -- the smallest enclosing core declaration is the lower
   bound an implementation must consider (HaMLet accepts).
   Tests: the item's declaration applied at real. *)
fun f (x, y) = (x + y) / y
val () = print (if f (1.0, 2.0) > 1.0 then "ok\n" else "no\n")
