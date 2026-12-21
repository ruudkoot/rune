(* dump: --passes=shake,lift,workers,simplify,inline --dump-after=simplify *)
(* Inline-once over groups (Simplify; ir-and-optimization M1, D12 B): step
   is in one group with walk, which calls it once, and names no other
   member of it, so it is put at its call, as a function alone in its
   group and called once is, though it is too large to be put there for
   its size. *)
fun step (x : int) =
  let
    val a = x * 3 + 1
    val b = a * a - x
    val c = b + a * 7
  in
    if c > 100 then c - a * b else c + b * 2
  end
and walk (0, acc) = acc
  | walk (n, acc) = walk (n - 1, step acc)
val r = walk (10, 1)
