(* Fibers that wait deep in calls and under handlers while others' code is
   compiled and goes: each parks six calls down, every second one under a
   handler, and is given a number later, which it takes up through the
   frames or raises to a handler below. Between, the first fiber calls the
   same functions and others, so that under --jit-stress code dies into
   which the frames that wait return, and is made again; and collections
   walk those frames. N and the rounds of the calls between by arguments. *)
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
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
val (n, rounds) =
  case List.mapPartial Int.fromString (CommandLine.arguments ()) of
    [n, r] => (n, r)
  | _ => (40, 6)
exception Taken of int * int list
(* what waits at the bottom is a call of its own, so that both parties run
   the same code: a park, or a number at once *)
fun bottom (wait, l) =
  let val k = case wait of SOME w => Fiber.park w | NONE => List.length l
  in if k mod 3 = 0 then raise Taken (k, l) else k + List.foldl op + 0 l end
fun down (0, wait, l) = bottom (wait, l)
  | down (d, wait, l) = if d mod 2 = 0 then plain (d, wait, d :: l) else (caught (d, wait, l) handle Taken (k, l') => if d = 1 then raise Taken (k + 1, l) else k + List.length l')
and plain (d, wait, l) = let val r = down (d - 1, wait, l) in r + List.length l end
and caught (d, wait, l) = let val r = down (d - 1, wait, d :: l) in r + d end
fun alone k = down (6, NONE, List.tabulate (k mod 4, fn i => i))
val sum = Atomic.new 0
val waits : int Fiber.wait array = Array.array (n, Fiber.wait ())   (* what each is parked on *)
fun waiter i () = let val w = Fiber.wait () in Array.update (waits, i, w); let val r = down (6, SOME w, [i mod 7]) in ignore (Atomic.fetchAdd (sum, r)) end end
val _ = List.tabulate (n, fn i => Fiber.spawn (waiter i))
val () = Fiber.drain ()
fun between (0, acc) = acc | between (k, acc) = between (k - 1, (acc + alone k + length (Int.toString k :: [])) mod 100003)
val b = between (rounds, 0)
val () = Array.appi (fn (i, w) => (ignore (Fiber.unpark (w, i)); if i mod 5 = 0 then (Fiber.drain (); ignore (between (1, 0))) else ())) waits
val () = Fiber.drain ()
(* the same worked out by the calls alone, the number given in place of the park *)
fun bottom' (k, l) = if k mod 3 = 0 then raise Taken (k, l) else k + List.foldl op + 0 l
fun down' (0, g, l) = bottom' (g, l)
  | down' (d, g, l) = if d mod 2 = 0 then down' (d - 1, g, d :: l) + List.length l + 1 else ((down' (d - 1, g, d :: l) + d) handle Taken (k, l') => if d = 1 then raise Taken (k + 1, l) else k + List.length l')
fun want (i, acc) = if i = n then acc else want (i + 1, acc + down' (6, i, [i mod 7]))
val () = print ("taken up " ^ (if Atomic.get sum = want (0, 0) then "right" else "WRONG " ^ Int.toString (Atomic.get sum) ^ ", " ^ Int.toString (want (0, 0))) ^ "\n")
val () = print ("between " ^ Int.toString b ^ ", live " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
