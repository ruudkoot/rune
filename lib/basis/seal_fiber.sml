(* The names of fibers, the waits and the keys are abstract: a program can
   neither make a wait nor read one as the `ref` it is typed as here. *)
structure Fiber :> FIBER = Fiber
