(* Item: Section 2.9 [minor]. "An important syntactic restriction is missing:
   any tyvar occurring on the right side of a typbind or datbind of the form
   tyvarseq tycon = ... must occur in tyvarseq. Without it the type system
   would be unsound."
   Book: prints:unsound -- rule 29 closes T at 'a -> t, so s is typed string
   and holds the integer 1; the dynamic semantics is stuck at ^ or prints junk.
   Fix:  reject(unbound-tyvar) -- the restriction; HaMLet checks the tyvarseq.
   Tests: a constructor whose argument type mentions a type variable the
   datbind does not bind, used at two types. *)
datatype t = T of 'a
val x = T 1
val s = case x of T s => s ^ "!"
val () = print "unsound\n"
