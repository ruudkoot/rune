(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* A guard of rule A (mid-proposals M5): search, a loop called once, from
   look, returns a datatype a constructor of which has an argument, and
   look's call of it is no tail call: it stays a function, since Lower's
   results in globals returns such a value from a call without making it,
   where a join point's parameter is made. *)
datatype found = Found of int * int | Missing
fun search (i, n, k) = if i > n then Missing else if i * i = k then Found (i, n) else search (i + 1, n, k)
fun look (a, b) =
  let val lo = a * 2 + b val hi = b * 3 - a
  in case search (lo, hi, a * b) of Found (x, y) => x + y * lo | Missing => hi - lo end
val r = (look (2, 9), look (1, 4))
