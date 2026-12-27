(* A deep recursion through a closure of a function that is the JIT's in native
   code too, since it forces a suspension. Each call's check of the stack's
   room compares with an address that lies further before the end of what was
   claimed where native code is there (vm_slack, runtime/vm.h), and a call that
   claims more begins again with its check. Past an eighth of the stack's limit
   (--stack-size, .vmargs) no more is claimed than that call asked for. One
   that begins again for ever comes to no poll: the alarm of a system that has
   one ends it. *)
val _ = (_prim "posix_alarm" : int -> int) 60 handle _ => 0
val make = _prim "thunk_make" : (unit -> int) -> int _prim "susp"
val force = _prim "thunk_force" : int _prim "susp" -> int
val blackhole = _prim "thunk_blackhole" : unit -> unit
val update = _prim "thunk_self_update" : int -> unit
val one = make (fn () => (blackhole (); update 1; 1))
val next = ref (fn (k : int) => k)
fun down k = if k = 0 then 0 else force one + !next (k - 1)
val () = next := down
val () = print (Int.toString (down 100000) ^ "\n")
