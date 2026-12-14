val emps = relation [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
] key (id)
val roles = relation [{id = 1, title = "Staff"}] key (id)
val bad = emps union roles
val () = print (Int.toString (RelRt.size bad) ^ "\n")
