val bad = relation [{id = 1, cb = fn (x : int) => x + 1}] key (cb)
val () = print (Int.toString (RelRt.size bad) ^ "\n")
