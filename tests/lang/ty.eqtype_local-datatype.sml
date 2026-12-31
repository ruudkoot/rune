(* Section 4.9: a datatype over a type variable of the function around it
   admits equality where the variable does, and without equality it is a
   datatype like another *)
fun same (x : ''a, y : ''a) = let datatype t = T of ''a * int in T (x, 1) = T (y, 1) end
fun through (x : 'a) = let datatype t = T of 'a in case T x of T y => y end
val () = print (Bool.toString (same ("a", "a")) ^ " " ^ Bool.toString (same (1, 2)) ^ " " ^ through "ok" ^ "\n")
