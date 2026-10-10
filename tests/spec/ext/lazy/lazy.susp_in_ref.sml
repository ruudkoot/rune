(* A suspension stored in a reference cell.  The cell holds the address of
   the suspension; forcing through the cell updates the suspension, not the
   cell, so the suspension stays forced wherever it is reached from, and a
   second suspension assigned later is evaluated on its own first force. *)
datatype lazy 'a thunk = Th of 'a

fun force (Th x) = x

val lazy a = (print "a evaluated\n"; Th 1)
val lazy b = (print "b evaluated\n"; Th 2)

val cell = ref a
val _ = print "stored\n"
val _ = print (Int.toString (force (!cell)) ^ "\n")
val _ = print (Int.toString (force (!cell)) ^ "\n")
val _ = cell := b
val _ = print "replaced\n"
val _ = print (Int.toString (force (!cell)) ^ "\n")
val _ = print (Int.toString (force a + force b) ^ "\n")
