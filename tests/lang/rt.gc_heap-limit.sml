(* An array the heap cannot hold under --heap-limit (its .vmargs) is refused
   by the primitive that asks for it, which raises Size; uncaught, it ends
   the run with status 1 (rt.size; rt.gc_heap-exhausted for small objects,
   which end it with status 2) *)
val retained = Array.array (100000, 0)
val () = print (Int.toString (Array.length retained) ^ "\n")
