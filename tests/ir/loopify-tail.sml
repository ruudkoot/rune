(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Loopification, rule A (mid-proposals M5): sum calls itself in tail
   position alone and is called once from elsewhere, from total, in tail
   position: it is put there as a loop, a joinrec of its parameters
   entered with the call's arguments, its calls of itself jumps to it,
   what it returns what total returns. search too, from root, though what
   it returns is of a datatype a constructor of which has an argument: at a
   tail call that is what root returns. total and root are too big to be
   put where they are called, and are called twice. *)
datatype found = Found of int * int | Missing
fun sum (i, n, acc) = if i > n then acc else sum (i + 1, n, acc + i * i)
fun total (a, b) =
  let val lo = a * 3 + b
      val hi = b * 7 - a
  in if lo > hi then 0 else sum (lo, hi, a + b) end
fun search (i, n, k) = if i > n then Missing else if i * i = k then Found (i, n) else search (i + 1, n, k)
fun root (a, b) = let val lo = a * 2 + b val hi = b * 3 - a in if lo > hi then Missing else search (lo, hi, a * b) end
val r = (total (2, 50), total (3, 9), root (2, 9), root (1, 4))
