(* A delayed expression forced twice evaluates once: call-by-need.
   datatype lazy makes Th a suspending constructor and val lazy delays the
   whole right-hand side, the print included, until s is first forced; the
   second force finds the value in the cell (rules L5 then L4). *)
datatype lazy 'a thunk = Th of 'a

val lazy s = (print "evaluated\n"; Th 1)

fun force (Th x) = x

val _ = print "before\n"
val _ = print (Int.toString (force s) ^ "\n")
val _ = print (Int.toString (force s) ^ "\n")
val _ = print "after\n"
