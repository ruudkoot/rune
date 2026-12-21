(* dump: -O2 --dump-after=simplify *)
(* The levels (ir-and-optimization M2, D23; docs/ir.md, The optimisation
   levels), at -O2, against levels-o1.sml at -O1, the same program: mid,
   of 14 nodes, within -O2's inlineSize of 16, is put where it is called
   and folds to a constant; once, called once, is put at its call
   whatever its size (the part once, from -O2), and folds too; equality
   as at -O1, its g1, over 16 nodes, a function that g2 and same call. *)
datatype shape = Dot | Box of int * int
fun same (a : shape, b : shape) = a = b
fun mid (x : int) =
  let
    val a = x * 3 + 1
    val b = a * a - x
    val c = b + a * 7
    val d = c - b
  in
    if c > 100 then d - a * b else d + b * 2
  end
fun once (x : int) =
  let
    val a = x * 5 + 2
    val b = a * a - x
    val c = b + a * 11
    val d = c * c - b
    val e = d + c * a
    val f = e * e - d
  in
    if f > 1000 then f - e * d else f + c * b
  end
val s = same (Box (1, 2), Box (1, 3))
val m = mid 3 + mid 4
val n = once 5
