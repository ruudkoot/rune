(* Section 2.4: = may not be bound again *)
fun op = (x : int, y : int) = true
val () = print (Bool.toString (1 = 2) ^ "\n")
