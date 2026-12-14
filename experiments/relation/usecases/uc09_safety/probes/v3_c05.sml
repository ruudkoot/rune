val emps = V3.fromColumns [
  V3Col.fromIntVec ("id", Vector.fromList [1, 2]),
  V3Col.fromStrVec ("name", Vector.fromList ["Ada", "Bob"]),
  V3Col.fromIntVec ("dept", Vector.fromList [10, 10]),
  V3Col.fromRealVec ("salary", RealVector.fromList [120.0, 90.0])
]
val bad = V3.collect (V3.withColumn ("salary", V3.E.mul (V3.E.col "salary", V3.E.real 1.1)) (V3.lazy emps))
val () = print ("cols=" ^ Int.toString (V3.ncols bad) ^ "\n")
