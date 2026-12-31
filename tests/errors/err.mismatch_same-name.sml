(* two types of one name are told apart in both halves of the message *)
datatype t = A
val a = A
datatype t = B
val b : t = a
