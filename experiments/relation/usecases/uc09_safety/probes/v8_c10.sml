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
val p = V8.project [V8.Col.any cId, V8.Col.any cName] emps
val bad = V8.select (V8.Expr.gt (V8.Expr.col cSalary, V8.Expr.litReal 100.0)) p
val () = print (Int.toString (V8.nrows bad) ^ "\n")
