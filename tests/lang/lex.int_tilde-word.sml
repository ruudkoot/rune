(* a word constant has no sign: `~0w` is ~0 and w, and `~0w5` is ~0 and w5
   (Section 2.5, the longest item) *)
fun f x y = x + y
val w = 1 and w5 = 5
val () = print (Int.toString (f ~0w) ^ Int.toString (f ~0w5) ^ Int.toString (f ~0x1w) ^ "\n")
