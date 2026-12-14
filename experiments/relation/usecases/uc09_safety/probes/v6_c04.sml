val emps = relation [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
] key (id)
val depts = relation [{deptCode = "10", dname = "Eng"}] key (deptCode)
val bad = equijoin emps depts on (dept = deptCode)
val () = print (Int.toString (RelRt.size bad) ^ "\n")
