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
val cDname = V8.Col.string "dname"
val depts = V8.fromColumnsWithKey [V8.Col.any cId] [
  V8.Col.fromList cId [10],
  V8.Col.fromList cDname ["Eng"]
]
val bad = V8.crossJoin (emps, depts)
val () = print ("cols=" ^ String.concatWith "," (V8.colNames bad) ^ "\n")
