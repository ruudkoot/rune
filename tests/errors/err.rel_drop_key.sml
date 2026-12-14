val emps = relation [{id = 1, dept = 10}, {id = 2, dept = 10}] key (id)
val bad = project emps {dept}
