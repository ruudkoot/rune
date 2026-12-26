(* dump: --allow-prim --passes=shake,lift,workers,simplify,refs --dump-after=refs *)
(* A cell that atomic operations use is no local ref made a value
   (docs/ir.md, What fibers share), though no fiber but this one can reach
   it: count gives loop a ref of its own, as it gives plain one; loop's
   stays a ref, plain's is a value. *)
fun loop (i : int ref, n : int, acc : int ref) =
  if (_prim "atomic_get" : int ref -> int) i >= n then ()
  else (acc := !acc + (_prim "atomic_add" : int ref * int -> int) (i, 1); loop (i, n, acc))
fun plain (i : int ref, n : int, acc : int ref) =
  if !i >= n then () else (acc := !acc + !i; i := !i + 1; plain (i, n, acc))
fun count (n, acc) = (loop (ref 0, n, acc); plain (ref 0, n, acc))
val acc = ref 0
val () = count (10, acc)
val () = count (20, acc)
