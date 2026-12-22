(* dump: --passes=shake,workers,simplify,cse,reworkers --dump-after=reworkers *)
(* What Simplify wrote down of the functions' effects, for cse, does not
   outlive reworkers. `find` allocates nothing: it returns the pair it was
   given. Reworkers carries the pair's two fields round the loop and makes
   the pair again where it is returned, so that `find` as a value, which now
   calls that worker, allocates. The lint, from level 2, works the effects
   out again after each pass, and refused this program while the old ones
   were kept. *)
exception No
fun find (n : int, q : int * int) : int * int =
  if n = 0 then q else if n = #1 q then q else find (n - 1, q)
fun other (_ : int, q : int * int) = q
fun first (f, k) = #1 (f (k, (3, 1)))
val () =
  if #1 (find (10, (7, 1))) + first (if #2 (find (5, (2, 1))) = 3 then find else other, 4) = 0 then raise No else ()
