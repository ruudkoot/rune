(* Fibers parked on what nothing holds: each round makes N, which hold a
   list each, and drops them; the collections free the fibers, their stacks
   and their lists, so that what the program holds is a round's and not
   all's. What is held by a live fiber alone is kept: a parked fiber whose
   wait a parked fiber holds. *)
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
val collect = _prim "rt_collect" : unit -> unit
val liveBytes = _prim "rt_live" : unit -> int
val n = case CommandLine.arguments () of [s] => valOf (Int.fromString s) | _ => 20
val woken = ref 0
(* rings of three that park, each naming the next, and nothing naming them *)
fun make 0 = ()
  | make k =
      let
        val next = ref (Fiber.self ())
        val l = List.tabulate (20, fn i => k + i)
        fun body f () = (f := Fiber.self (); (Fiber.park (Fiber.wait ()) : unit); woken := !woken + length l + (if !next = !f then 1 else 0))
        val a = ref (!next) val b = ref (!next)
      in
        ignore (Fiber.spawn (body a)); ignore (Fiber.spawn (body b)); ignore (Fiber.spawn (body next));
        Fiber.drain ();
        make (k - 1)
      end
(* a chain of three, each at a wait that the one before it holds, and this one the first's *)
val hits = ref 0
fun chain (0, _) = ()
  | chain (k, up : unit Fiber.wait option ref) =
      let val below = ref (NONE : unit Fiber.wait option)
      in
        ignore (Fiber.spawn (fn () =>
          let val w = Fiber.wait ()
          in up := SOME w; Fiber.park w; hits := !hits + 1; case !below of SOME w => ignore (Fiber.unpark (w, ())) | NONE => () end));
        chain (k - 1, below)
      end
val head = ref (NONE : unit Fiber.wait option)
val () = chain (3, head)
val () = Fiber.drain ()
val () = (make n; collect ())
val live1 = Fiber.stat Fiber.live
val heap1 = liveBytes ()
fun rounds 0 = () | rounds k = (make n; collect (); rounds (k - 1))
val () = rounds 5
val heap2 = liveBytes ()
val () = print ("fibers left " ^ Int.toString (live1 - 1) ^ ", " ^ Int.toString (Fiber.stat Fiber.live - 1) ^ "\n")
val () = print ("collected all of them " ^ Bool.toString (Fiber.stat Fiber.collected = 6 * 3 * n) ^ "\n")
(* what a round's fibers held, structs and stacks of 1,200 bytes each, which is what one is made with, and a
   hundred more: a frame of native code may have made some of the stacks grow, and six rounds' are more *)
val () = print ("bytes no more " ^ Bool.toString (Fiber.stat Fiber.bytes <= (3 * n + 100) * 1200) ^ ", live no more " ^ Bool.toString (heap2 <= heap1 + 256) ^ "\n")
val () = ignore (Fiber.unpark (valOf (!head), ()))
val () = Fiber.drain ()
val () = print ("the chain " ^ Int.toString (!hits) ^ ", woken " ^ Int.toString (!woken) ^ "\n")
val () = (collect (); print ("live " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n"))
