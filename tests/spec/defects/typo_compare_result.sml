(* Item: Appendix E, Figure 27 [typo]. "The types for the comparison
   operators <, >, <= and >= must correctly be numtxt * numtxt -> bool";
   the figure writes numtxt * numtxt -> numtxt.
   Book: reject(type-mismatch) -- 1 < 2 has type int by the figure, and if
   needs bool.
   Fix:  prints:lt -- the result type bool.
   Tests: a comparison as the condition of an if. *)
val () = print (if 1 < 2 then "lt\n" else "ge\n")
