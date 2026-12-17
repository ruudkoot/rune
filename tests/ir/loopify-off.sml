(* dump: --loopify=off --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* Rule A at --loopify=off (MidOptions; docs/ir.md, The optional
   optimisations' settings): no loop anywhere. loopify-tail's program,
   whose sum and search the default, auto, puts where they are called as
   loops, each a function here, called. *)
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
