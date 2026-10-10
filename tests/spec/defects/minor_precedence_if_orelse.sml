(* Item: Appendix B [minor]. The precedence rules for expressions "are not
   sufficient to disambiguate all possible phrases. Moreover, for some
   phrases they actually rule out any possible parse, e.g. a andalso if b
   then c else d orelse e".
   Book: reject(syntax) -- no parse satisfies the precedence note.
   Fix:  prints:true -- Yacc precedence declarations for the expression
   keywords (HaMLet): a andalso (if b then c else (d orelse e)).
   Tests: the item's phrase with values that make the Yacc parse true. *)
val a = true val b = false val c = true val d = false val e = true
val r = a andalso if b then c else d orelse e
val () = print (if r then "true\n" else "false\n")
