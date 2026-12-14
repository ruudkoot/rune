val cId = V2.Col.int "id"
val cName = V2.Col.string "name"
val cDept = V2.Col.int "dept"
val cSalary = V2.Col.real "salary"
val fds0 = FdSet.fromKeys {
  universe = FdSet.setFromList ["id", "name", "dept", "salary"],
  keys = [FdSet.setFromList ["id"]]
}
val emps = V2.fromColumnsWithFds ([
  V2.Col.fromList cId [1, 2],
  V2.Col.fromList cName ["Ada", "Bob"],
  V2.Col.fromList cDept [10, 10],
  V2.Col.fromList cSalary [120.0, 90.0]
], fds0)
val bad = V2.extend (cSalary, V2.Expr.mul (V2.Expr.col cSalary, V2.Expr.litReal 1.1)) emps
val () = print (Int.toString (V2.size bad) ^ "\n")
