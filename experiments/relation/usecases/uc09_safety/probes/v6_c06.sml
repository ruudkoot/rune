val emps = relation [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
] key (id)
val depts = relation [{id = 10, dname = "Eng"}] key (id)
val bad = product emps depts
val () = print (Int.toString (RelRt.size bad) ^ "\n")
