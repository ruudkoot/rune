(* a primitive of two constants, which nothing folds at -O0: the code made of it has a register for the first, so that
   the function has native code there too (tests/native-left.txt) *)
fun f () = 40 + 2
val () = print (Int.toString (f ()) ^ "\n")
