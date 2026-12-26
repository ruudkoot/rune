(* dump: --allow-prim --with-passes=hoist --dump-after=hoist *)
(* A loop that waits for another fiber (docs/ir.md, What fibers share): the
   cell c and the limit, fields of a parameter that never changes, are read
   once before it, and what the cell holds is read twice each time round. *)
fun wait (m : int ref * int, n : int) =
  if (_prim "atomic_get" : int ref -> int) (#1 m) >= #2 m then n
  else if (_prim "atomic_get" : int ref -> int) (#1 m) < 0 then ~n
  else wait (m, n + 1)
val r = wait ((ref 1, 1), 0)
