(* Item: Section 7.3, rule 182 [typo]. "Rule 182 contains a typo: both
   occurrences of IB have to be replaced by B": the functor closure is
   written as (strid : I, strexp, IB), an interface basis.
   Book: ill-defined -- a closure over Inter B holds no values, so rule
   183's B' + {strid |-> E} |- strexp has nothing for x.
   Fix:  prints:2 -- the closure holds B, the basis of the declaration.
   Tests: a functor body that uses a value declared before the functor. *)
val x = 1
functor F () = struct val y = x + 1 end
structure A = F ()
val () = print (Int.toString A.y ^ "\n")
