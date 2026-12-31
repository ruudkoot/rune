(* rule 43: the variable of a layered pattern is no constructor *)
datatype t = A | B
val f = fn A as x => 1 | _ => 2
val () = print (Int.toString (f B) ^ "\n")
