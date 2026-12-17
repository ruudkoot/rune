(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* A guard of rule A (mid-proposals M5): sum, a loop called once, from
   upto, stays a function, since upto is small enough to be put where it
   is called as it was: a loop put in it would be put there too, and stay
   beside its copies. upto is put at both its calls, which call sum. *)
fun sum (i, n, acc) = if i > n then acc else sum (i + 1, n, acc + i)
fun upto n = sum (0, n, 0)
val r = (upto 10, upto 20)
