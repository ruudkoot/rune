val r = relation [{id = 1, name = "a"}] key (id)
val bad = project r {id, id}
