(* The first of the two units of fibers/linked, loaded into a program that
   runs (Runtime.load, tests/units/load.sml) before the second,
   linked_lazy.sml, which brings the program's first suspensions: what is
   compiled of this one until then is for a program without them, and its
   raise is one that leaves a suspension's code. It spawns a fiber, so that
   the program has had several before it has a suspension. *)
structure Linked =
struct
  exception Lost of int
  (* by a cell, so that no unit after this one has a copy of the raise *)
  val lose : (int -> int) ref = ref (fn n => if n > 100 then n else raise Lost n)
  fun losing (f, n) = (f (); !lose n)
  fun kept (f, n) = losing (f, n) handle Lost k => k
end
(* called often enough for every tier *)
fun warm (0, s) = s
  | warm (n, s) = warm (n - 1, s + Linked.kept (fn () => (), 3))
val done = ref false
val _ = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (fn () => done := true, Fail "blocked")
val () = while not (!done) do (_prim "fiber_yield" : exn -> unit) (Fail "blocked")
val () = print ("without suspensions: " ^ Int.toString (warm (5000, 0)) ^ "\n")
