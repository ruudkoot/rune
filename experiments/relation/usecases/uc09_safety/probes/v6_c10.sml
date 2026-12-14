val emps = relation [
  {id = 1, name = "Ada", dept = 10, salary = 120.0},
  {id = 2, name = "Bob", dept = 10, salary = 90.0}
] key (id)
val p = project emps {id, name}
val bad = select p (salary > 100.0)
val () = print (Int.toString (RelRt.size bad) ^ "\n")
