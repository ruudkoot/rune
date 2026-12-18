(* dump: --passes=shake,lift,workers,simplify,specialise,inline --dump-after=simplify *)
(* A guard of rule A (mid-proposals M5): go, a loop lifted out of a
   definition of the top level and called once, from it, stays a function:
   the code of the top level runs once, and the JIT would enter a loop put
   there mid-way. *)
val r = let fun go (i, a) = if i = 0 then a else go (i - 1, a * 2) in go (10, 1) end
