val bad = V3Col.fromIntVec ("cb", Vector.fromList [fn (x : int) => x + 1])
val () = print (V3Col.colName bad ^ "\n")
