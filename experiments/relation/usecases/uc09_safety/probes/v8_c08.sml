val cBad = V8.Col.custom {name = "cb", ordHash = OrdHash.int}
val rel = V8.fromColumnsWithKey [V8.Col.any cBad] [
  V8.Col.fromList cBad [fn (x : int) => x + 1]
]
val () = print (Int.toString (V8.nrows rel) ^ "\n")
