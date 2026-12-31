(* The first field of getM's argument is a record of getM's own flexible
   record's group: to determine the inner record determines the outer one,
   which the argument of break is not *)
val getM = #m
fun break r = getM (getM r)
val s : string = break {m = {a = 12345, m = "a string"}, z = {a = 0, m = 42}}
