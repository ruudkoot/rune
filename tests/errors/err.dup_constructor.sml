(* Section 2.9: one name for one constructor of the whole declaration *)
datatype t = A of int and u = A of string
val _ = case A "x" of A s => print (s ^ "\n")
