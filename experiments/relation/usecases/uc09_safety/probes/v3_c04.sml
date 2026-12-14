val emps = V3.fromColumns [
  V3Col.fromIntVec ("id", Vector.fromList [1, 2]),
  V3Col.fromStrVec ("name", Vector.fromList ["Ada", "Bob"]),
  V3Col.fromIntVec ("dept", Vector.fromList [10, 10]),
  V3Col.fromRealVec ("salary", RealVector.fromList [120.0, 90.0])
]
val depts = V3.fromColumns [
  V3Col.fromStrVec ("deptCode", Vector.fromList ["10"]),
  V3Col.fromStrVec ("dname", Vector.fromList ["Eng"])
]
val bad = V3.collect (V3.joinOn {
  right = V3.lazy depts,
  leftOn = ["dept"],
  rightOn = ["deptCode"],
  how = V3.Inner,
  suffix = "_r"
} (V3.lazy emps))
val () = print ("rows=" ^ Int.toString (V3.nrows bad) ^ "\n")
