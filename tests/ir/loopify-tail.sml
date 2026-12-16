(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Loopification, rule A (mid-proposals M5): sum calls itself in tail
   position alone and is called once from elsewhere, from total, in tail
   position: it is put there as a loop, a joinrec of its parameters
   entered with the call's arguments, its calls of itself jumps to it,
   what it returns what total returns. search too, from root, though what
   it returns is of a datatype a constructor of which has an argument: at a
   tail call that is what root returns. Each carries a real, which tier 2
   keeps raw in a join point's parameter, and has two general parameters,
   its caller two (the guards for tier 2). total and root are too big to
   be put where they are called, and are called twice. *)
datatype found = Found of int * int | Missing
fun sum (i, n, acc : real) = if i > n then acc else sum (i + 1, n, acc * 0.5 + 1.25)
fun total (a, b) =
  let val lo = a * 3 + b
      val hi = b * 7 - a
      val w = a * b - lo
  in if lo > hi then 0.0 else if w > hi then 1.0 else sum (lo, hi, 0.75) end
fun search (i, n, k : real) = if i > n then Missing else if k > 100.0 then Found (i, n) else search (i + 1, n, k * 2.0)
fun root (a, b) =
  let val lo = a * 2 + b val hi = b * 3 - a val w = a * b - lo
  in if lo > hi then Missing else if w > hi then Found (w, lo) else search (lo, hi, 1.5) end
val r = (total (2, 50), total (3, 9), root (2, 9), root (1, 4))
