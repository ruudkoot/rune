(* Where the VM runs no fibers -- the stack VM, native code -- a program has
   one: fiber_spawn raises the exception it is given, and the rest answers
   as it does for a fiber alone. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked and Refused
  type fiber = unit ref
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  val self : unit -> fiber = _prim "fiber_self" : unit -> unit ref
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
  val local_ : unit -> 'a = _prim "fiber_local" : unit -> 'a
  val setLocal : 'a -> unit = _prim "fiber_local_set" : 'a -> unit
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val created = 2 val ended = 3 val collected = 4 val switches = 5 val bytes = 6 val structs = 7
  (* until every fiber but this one waits or is over *)
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
val () = print ("spawn " ^ ((ignore (Fiber.spawn (fn () => print "NOT REACHED\n")); "makes one") handle Fiber.Blocked => "raises") ^ "\n")
val () = Fiber.yield ()
val me = Fiber.self ()
val w = Fiber.wait ()
val () = print ("self " ^ Bool.toString (me = Fiber.self ()) ^ ", given " ^ Bool.toString (Fiber.unpark (w, 3)) ^ " "
                ^ Bool.toString (Fiber.unpark (w, 4)) ^ ", parks " ^ Int.toString (Fiber.park w) ^ "\n")
val () = Fiber.setLocal [1, 2]
val () = print ("local " ^ Int.toString (length (Fiber.local_ () : int list)) ^ ", workers " ^ Int.toString ((_prim "fiber_workers" : unit -> int) ()) ^ "\n")
val () = if null (CommandLine.arguments ()) then () else (Fiber.park (Fiber.wait ()); print "NOT REACHED\n")
