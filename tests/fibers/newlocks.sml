(* The library's lock in an object that was made a moment before, which the
   next collection moves: who takes the lock, waits for it or gives it back asks
   for the scheduler's on the way, where another worker may collect
   (docs/runtime.md, In C). Each round has a lock of its own, which the first
   fiber has until two others wait for it. *)
exception Blocked and Own
val take = _prim "lock_take" : int ref * (exn * exn) -> unit
val give = _prim "lock_give" : int ref -> unit
val add = _prim "atomic_add" : int ref * int -> int
val get = _prim "atomic_get" : int ref -> int
val rounds = 400
val right = ref 0
fun until f = if f () then () else (Fiber.yield (); until f)
fun round k =
  let
    val here = ref 0 and over = ref 0 and cell = ref 0
    val lock = ref 0
    fun counts () =
      (ignore (add (here, 1)); take (lock, (Blocked, Own)); let val n = !cell in Fiber.yield (); cell := n + 1 end; give lock; ignore (add (over, 1)))
  in
    take (lock, (Blocked, Own));
    ignore (Fiber.spawn counts); ignore (Fiber.spawn counts);
    until (fn () => get here = 2); Fiber.yield ();
    give lock;
    until (fn () => get over = 2);
    if !cell = 2 andalso !lock = 0 then right := !right + 1 else ();
    if k = rounds then () else round (k + 1)
  end
val () = round 1
val () = print ("the locks of " ^ Int.toString (!right) ^ " rounds of " ^ Int.toString rounds ^ " were held by one at a time, and are free\n")
