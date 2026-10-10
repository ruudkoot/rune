(* Item: Section 4.10, rule 26 [minor]. The comment to rule 26 says that
   datatype t = T val rec T = fn x => x is legal since C + VE overwrites
   identifier status; "in the corresponding rule 126 of the dynamic
   semantics recursion is handled differently, so that the identifier
   status is not overwritten. Consequently, the second declaration will
   raise a Bind exception."
   Book: raise(Bind) -- rule 126 evaluates the valbind in E, where T is a
   constructor, so the pattern T is a constant pattern (rule 136 fails).
   Fix:  prints:ok -- the status the static side gives: T is bound as a
   variable ("most implementations do not implement the correct dynamic
   semantics"; HaMLet takes the Definition literally).
   Tests: a val rec whose pattern is a constructor in scope, then a print. *)
datatype t = T
val rec T = fn x => x
val () = print "ok\n"
