(* The second of the two units of fibers/linked: suspensions whose code is
   left by a raise of the first unit, which was compiled before the program
   had any. The fiber that waits is sent on all the same. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  type fiber = unit ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  val self : unit -> fiber = _prim "fiber_self" : unit -> unit ref
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  fun park () = (_prim "fiber_park" : exn -> unit) Blocked
  val unpark : fiber * unit -> bool = _prim "fiber_unpark" : unit ref * unit -> bool
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val collected = 4 val waits = 10
  (* until every fiber but this one waits or is over *)
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
structure D =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
fun forced s = Int.toString (D.force s) handle Linked.Lost n => "Lost " ^ Int.toString n | e => "raised " ^ General.exnName e
fun two what (t : int D.susp) =
  let
    val a = ref "none" and b = ref "none"
    val _ = Fiber.spawn (fn () => a := forced t)
    val _ = Fiber.spawn (fn () => b := forced t)
  in
    Fiber.drain ();
    print (what ^ ": " ^ !a ^ ", " ^ !b ^ "; later " ^ forced t ^ "; waited " ^ Int.toString (Fiber.stat Fiber.waits) ^ "\n")
  end
val () = two "left" (D.delay (fn () => Linked.losing (Fiber.yield, 3)))
val () = two "evaluated" (D.delay (fn () => Linked.kept (Fiber.yield, 3)))
