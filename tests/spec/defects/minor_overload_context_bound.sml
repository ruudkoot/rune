(* Item: Appendix E [minor]. "The Definition specifies an upper bound on the
   context a compiler may consider to resolve overloading, which is quite
   odd ... much more important would have been to specify a lower bound".
   Book: ambiguous(prints:ok/reject(type-mismatch)) -- the text around the
   constant 1 may be as large as the structure-level declaration val r, in
   which n + 1.0 makes it real; a smaller context may be required.
   Fix:  reject(type-mismatch) -- the smallest enclosing core declaration,
   val n = 1, as lower and upper bound: 1 defaults to int (HaMLet).
   Tests: a constant in an inner declaration determined by the outer one. *)
val r = let val n = 1 in n + 1.0 end
val () = print "ok\n"
