(* dump: --passes= --dump-after=lower *)
(* A join point's parameters have their types' representations, as a
   function's and a loop head's have (docs/plans/ir/mid-proposals.md, M3):
   the value of each if below is the parameter of the block after it, of
   representation int, real, char, word, unit, con0 (way), con (t), ptr (a
   tuple, a string), so that the reps line names each; in choose, the
   parameter of a polymorphic type is of representation anything, which the
   line leaves out. *)
datatype way = Lo | Hi
datatype t = A | B of int
fun pick (b, x : int, y : real, c : char, w : word, s : string) =
  let
    val i = if b then x + 1 else x - 1
    val r = if b then y * 2.0 else y
    val d = if b then c else #"a"
    val v = if b then w else 0w1
    val u = if b then () else ()
    val k = if b then Lo else Hi
    val e = if b then A else B i
    val p = if b then (i, r) else (0, 0.0)
    val z = if b then s else "z"
  in (i, r, d, v, u, k, e, p, z) end
fun choose (b, x : 'a, y : 'a) = let val z = if b then x else y in (z, z) end
