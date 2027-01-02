(* dump: --passes=shake,lift,workers,simplify,inline,valfun,reworkers --dump-after=reworkers *)
(* reworkers after valfun, md5's FF: the calls of ff name the function that
   takes the triple apart only once valfun has put it in ff's place
   (valfun.sml). reworkers makes them calls of that function's worker, given
   the three ints, and leaves the triples to nobody, so that resimplify takes
   them away. Before valfun they are calls of a global, which need them. *)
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
