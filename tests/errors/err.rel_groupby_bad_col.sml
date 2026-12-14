val r = relation [{id = 1, dept = 10}] key (id)
val bad = groupby r by (dept) { x = id }
