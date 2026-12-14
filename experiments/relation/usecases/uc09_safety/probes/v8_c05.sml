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
val bad = V8.extend (cSalary, V8.Expr.mul (V8.Expr.col cSalary, V8.Expr.litReal 1.1)) emps
val () = print ("cols=" ^ Int.toString (V8.ncols bad) ^ "\n")
