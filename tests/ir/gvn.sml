(* dump: --passes=shake,gvn --dump-after=gvn *)
(* The value numbering on Low (gvn; ir-and-optimization M4, D10 B). In k,
   Lower makes 1000 where each use is; the second, in the same block and
   before any call, is the first's variable, and so is the second field 0
   of p; the 1000 after the call of h is made again, a constant never
   shared across a call (g23), where tier 2 would keep it in a frame's
   slot. *)
fun h (x : int) = x + 1
fun k (a : int, b : int, p : int * int) =
  let
    val c = a + 1000
    val d = b + 1000 + #1 p
    val e = h (c + d + #1 p)
  in
    e + 1000
  end
val r = k (1, 2, (3, 4))
