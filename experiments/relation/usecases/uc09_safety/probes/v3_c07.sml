val emps = V3.fromColumns [
  V3Col.fromIntVec ("id", Vector.fromList [1, 2]),
  V3Col.fromStrVec ("name", Vector.fromList ["Ada", "Bob"]),
  V3Col.fromIntVec ("dept", Vector.fromList [10, 10]),
  V3Col.fromRealVec ("salary", RealVector.fromList [120.0, 90.0])
]
val roles = V3.fromColumns [
  V3Col.fromIntVec ("id", Vector.fromList [1]),
  V3Col.fromStrVec ("title", Vector.fromList ["Staff"]),
  V3Col.fromIntVec ("dept", Vector.fromList [10]),
  V3Col.fromRealVec ("salary", RealVector.fromList [120.0])
]
val bad = V3.collect (V3.union (V3.lazy emps) (V3.lazy roles))
val () = print ("rows=" ^ Int.toString (V3.nrows bad) ^ "\n")
