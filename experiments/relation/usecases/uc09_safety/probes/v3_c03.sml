val emps = V3.fromColumns [
  V3Col.fromIntVec ("id", Vector.fromList [1, 2]),
  V3Col.fromStrVec ("name", Vector.fromList ["Ada", "Bob"]),
  V3Col.fromIntVec ("dept", Vector.fromList [10, 10]),
  V3Col.fromRealVec ("salary", RealVector.fromList [120.0, 90.0])
]
val bad = V3.collect (V3.filter (V3.E.gt (V3.E.col "salary", V3.E.int 100)) (V3.lazy emps))
val () = print ("rows=" ^ Int.toString (V3.nrows bad) ^ "\n")
