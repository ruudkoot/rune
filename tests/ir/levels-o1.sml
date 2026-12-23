(* dump: -O1 --dump-after=simplify *)
(* The levels (ir-and-optimization M2, D23; docs/ir.md, The optimisation
   levels), at -O1, against levels-o2.sml at -O2, the same program:
   equality from -O1, a function for shape's `=` (g1, its wrapper g2);
   mid, of 14 nodes, over -O1's inlineSize of 12, stays a function its
   calls call; and once, called once, is put at its call whatever its size
   (the part once, from -O1 since R62), and folds to a constant. Two
   rounds over each definition, where -O2 has three. *)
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
