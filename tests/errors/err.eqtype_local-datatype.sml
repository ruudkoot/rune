(* Section 4.9: a type variable of the function around a datatype
   declaration is no parameter of the datatype, and does not admit equality;
   so neither does the datatype. The functions compared here have none *)
fun f (x : 'a, y : 'a) = let datatype t = T of 'a in T x = T y end
val () = print (Bool.toString (f (fn x => x + 1, fn x => x + 2)) ^ "\n")
