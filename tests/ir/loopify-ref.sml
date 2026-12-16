(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* A guard of rule A (mid-proposals M5): bump, a loop called once, from
   run, has a ref parameter, and stays a function, for Refs, which gives a
   copy of it the ref's value where run makes the ref for it alone. *)
fun bump (c : int ref, i, n) = if i > n then !c else (c := !c + i; bump (c, i + 1, n))
fun run n = let val c = ref (n * 2) val a = n + 3 val m = bump (c, a, n * 4) in m * a + n * n - a end
val r = (run 3, run 4)
