(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* A guard of rule A (mid-proposals M5): walk, a loop called once, from
   apply, passes its function on to its call of itself as it is, a static
   parameter, and stays a function, for specialisation, which copies a
   function, not a join point (it carries a real, as a loop must for the
   guards for tier 2). Its call of itself passes the function on
   through a tuple until walk is simplified: the guard is asked again
   then. *)
fun walk (f : int -> int, i, acc : real) = if i = 0 then acc else walk (f, i - 1, if f i > 3 then acc * 0.5 else acc + 1.0)
fun apply (g, n) =
  let val a = n * 3 val b = n + 7 val c = a * b - n
      val m = walk (g, a, 0.25)
  in if m > 1.0 then a - b + n * n - c + a * c else b * c - a end
val r = (apply (fn x => x + 1, 4), apply (fn x => x * 2, 5))
