val cId = V8.Col.int "id"
val cName = V8.Col.string "name"
val cDept = V8.Col.int "dept"
val cSalary = V8.Col.real "salary"
val emps = V8.fromColumnsWithKey [V8.Col.any cId] [
  V8.Col.fromList cId [1, 2],
  V8.Col.fromList cName ["Ada", "Bob"],
  V8.Col.fromList cDept [10, 10],
  V8.Col.fromList cSalary [120.0, 90.0]
]
val cTitle = V8.Col.string "title"
val roles = V8.fromColumnsWithKey [V8.Col.any cId] [
  V8.Col.fromList cId [1],
  V8.Col.fromList cTitle ["Staff"]
]
val bad = V8.union (emps, roles)
val () = print (Int.toString (V8.nrows bad) ^ "\n")
