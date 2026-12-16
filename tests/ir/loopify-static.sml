(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* A guard of rule A (mid-proposals M5): walk, a loop called once, from
   apply, passes its function on to its call of itself as it is, a static
   parameter, and stays a function, for specialisation, which copies a
   function, not a join point. Its call of itself passes the function on
   through a tuple until walk is simplified: the guard is asked again
   then. *)
fun walk (f : int -> int, i, acc) = if i = 0 then acc else walk (f, i - 1, acc + f i)
fun apply (g, n) =
  let val a = n * 3 val b = n + 7 val c = a * b - n
      val m = walk (g, a, b)
  in m * a - b + n * n - c * m + a * c end
val r = (apply (fn x => x + 1, 4), apply (fn x => x * 2, 5))
