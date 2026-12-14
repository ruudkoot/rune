val cBad = V2.Col.custom {name = "cb", ordHash = OrdHash.int}
val rel = V2.fromColumns [V2.Col.fromList cBad [fn (x : int) => x + 1]]
val () = print (Int.toString (V2.size rel) ^ "\n")
