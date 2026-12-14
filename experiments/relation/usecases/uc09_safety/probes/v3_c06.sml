val emps = V3.fromColumns [
  V3Col.fromIntVec ("id", Vector.fromList [1, 2]),
  V3Col.fromStrVec ("name", Vector.fromList ["Ada", "Bob"]),
  V3Col.fromIntVec ("dept", Vector.fromList [10, 10]),
  V3Col.fromRealVec ("salary", RealVector.fromList [120.0, 90.0])
]
val depts = V3.fromColumns [
  V3Col.fromIntVec ("id", Vector.fromList [10]),
  V3Col.fromStrVec ("dname", Vector.fromList ["Eng"])
]
val bad = V3.collect (V3.joinOn {
  right = V3.lazy depts,
  leftOn = [],
  rightOn = [],
  how = V3.Cross,
  suffix = ""
} (V3.lazy emps))
val () = print ("cols=" ^ String.concatWith "," (V3.colNames bad) ^ "\n")
