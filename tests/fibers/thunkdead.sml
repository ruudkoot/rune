(* Suspensions that nothing will evaluate and the fibers they hold: each
   round makes n groups -- a fiber that parks in a suspension's body, one
   that waits for that suspension in another's body, and two that wait for
   the second -- which nothing names, and a collection frees them, the
   four fibers with their stacks; of a group whose last suspension the
   program holds, every fiber is kept, reached from it alone, and goes on
   once the one that parks is woken. *)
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
(* twice: the first ends a cycle that marks, which keeps what there was when it began *)
val collectOnce = _prim "rt_collect" : unit -> unit
fun collect () = (collectOnce (); collectOnce ())
val liveBytes = _prim "rt_live" : unit -> int
val n = case CommandLine.arguments () of [s] => valOf (Int.fromString s) | _ => 20
val woken = ref 0
fun group (k, told : Fiber.fiber option ref) =
  let
    val a : int list D.susp = D.delay (fn () => (told := SOME (Fiber.self ()); Fiber.park (); List.tabulate (20, fn i => i + k)))
    val b : int D.susp = D.delay (fn () => List.length (D.force a) + k)
    fun forces s = ignore (Fiber.spawn (fn () => (ignore (D.force s); woken := !woken + 1)))
  in
    forces a; Fiber.yield (); forces b; Fiber.yield (); forces b; forces b; Fiber.drain (); b
  end
(* the parked fiber's name is held by its own frames alone, once told is gone *)
fun make 0 = () | make k = (ignore (group (k, ref NONE)); make (k - 1))
val told : Fiber.fiber option ref = ref NONE
val held = group (0, told)
val name = valOf (!told)
val () = told := NONE
(* one kept by the suspension alone: it can never go on, but the program could still ask *)
val mute = group (1, ref NONE)
fun rounds 0 = () | rounds k = (make n; collect (); rounds (k - 1))
val () = rounds 1
val live1 = Fiber.stat Fiber.live
val heap1 = liveBytes ()
val () = rounds 4
val heap2 = liveBytes ()
val () = print ("fibers left " ^ Int.toString (live1 - 1) ^ ", " ^ Int.toString (Fiber.stat Fiber.live - 1) ^ "\n")
val () = print ("collected all the others " ^ Bool.toString (Fiber.stat Fiber.collected = 5 * 4 * n) ^ "\n")
val () = print ("live no more " ^ Bool.toString (heap2 <= heap1 + 256) ^ "\n")
val () = ignore (Fiber.unpark (name, ()))
val () = Fiber.drain ()
val () = print ("woken " ^ Int.toString (!woken) ^ ", its value " ^ Int.toString (D.force held) ^ "\n")
val () = (collect (); print ("fibers left " ^ Int.toString (Fiber.stat Fiber.live - 1) ^ "\n"))
fun ask 0 = D.force mute | ask k = ask (k - 1)
val () = if n < 0 then print (Int.toString (ask 3)) else ()
