(* A recursion of N calls in a fiber, whose stack grows by copying, others
   parked at every depth between; it yields at the bottom and unwinds, once
   by returning and once by an exception to a handler at the top. *)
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
val n = case CommandLine.arguments () of [s] => valOf (Int.fromString s) | _ => 3000
exception Up of int
fun down 0 = (Fiber.yield (); 0) | down k = 1 + down (k - 1)
fun fall (0, a) = (Fiber.yield (); raise Up a) | fall (k, a) = 1 + fall (k - 1, a + 1)
val r = ref 0
val s = ref 0
val woken = Atomic.new 0
val waits : int Fiber.wait array = Array.array (20, Fiber.wait ())   (* what each of those is parked on *)
fun parked i () =
  let
    fun go 0 = let val w = Fiber.wait () in Array.update (waits, i, w); Fiber.park w end
      | go k = 1 + go (k - 1)
    val v = go (i * 10)
  in ignore (Atomic.fetchAdd (woken, v)) end
val _ = List.tabulate (20, fn i => Fiber.spawn (parked i))
val _ = Fiber.spawn (fn () => r := down n)
val _ = Fiber.spawn (fn () => s := (fall (n, 0) handle Up a => a))
val () = Fiber.drain ()
val () = Array.app (fn w => ignore (Fiber.unpark (w, 1))) waits
val () = Fiber.drain ()
val () = print ("deep " ^ Bool.toString (!r = n) ^ " " ^ Bool.toString (!s = n) ^ " " ^ Int.toString (Atomic.get woken) ^ "\n")
(* the first fiber's own stack is as it was *)
val () = print ("first " ^ Bool.toString (down n = n) ^ "\n")
