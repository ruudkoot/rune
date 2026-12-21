(* dump: --passes=shake,lift,workers,simplify,inline,valfun --dump-after=valfun *)
(* The pass valfun (ir-and-optimization M3, D2 A), md5's FF: ff is step
   given mix, which simplify puts in place, leaving the function step's
   outer function made, which the second lift makes a function of the top
   level (g5), so that ff's value (g6) is that function. valfun makes each
   use of ff a use of it, so that ff's calls are known calls of g5; ff is
   left for shake. *)
fun step f (a, b, c) =
  let
    val x = f (a, b) + c * 3
    val y = x * x - a
  in
    (y - x * b) mod 1000
  end
fun mix (x : int, y) = x * 5 + y
val ff = step mix
val r = ff (1, 2, 3) + ff (4, 5, 6)
