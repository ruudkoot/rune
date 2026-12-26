(* Suspensions that more than one fiber forces (docs/ir.md, Suspensions;
   docs/plans/concurrent-runtime, M10): the first evaluates, the others wait
   for it and get its value, and the body runs once; a raise that leaves the
   body leaves Loop to those that wait and to every later force; and a force
   from inside the body is a loop still. The suspensions are Haskell's: the
   code says BLACKHOLE first and UPDATE with its value. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked and Refused
  type fiber = unit ref
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val collected = 4 val waits = 11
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
val out : string list ref = ref []
fun say s = out := s :: !out
fun name e = General.exnName e
fun forced s = Int.toString (D.force s) handle e => "raised " ^ name e
(* two fibers; the body gives way inside *)
val runs = ref 0
val t1 : int D.susp = D.delay (fn () => (runs := !runs + 1; Fiber.yield (); 42))
val r1 = ref "none"
val r2 = ref "none"
val _ = Fiber.spawn (fn () => r1 := forced t1)
val _ = Fiber.spawn (fn () => r2 := forced t1)
val () = Fiber.drain ()
val () = say ("two: " ^ !r1 ^ " " ^ !r2 ^ ", the body ran " ^ Int.toString (!runs) ^ ", waited " ^ Int.toString (Fiber.stat Fiber.waits))
(* twenty; the body gives way three times and makes a list *)
val runs2 = ref 0
val t2 : int list D.susp =
  D.delay (fn () => (runs2 := !runs2 + 1; Fiber.yield (); Fiber.yield (); Fiber.yield (); List.tabulate (20, fn i => i * i)))
val sums = Array.array (20, ~1)
val _ = List.tabulate (20, fn i => Fiber.spawn (fn () => Array.update (sums, i, List.foldl op + 0 (D.force t2))))
val () = Fiber.drain ()
val () = say ("many: " ^ Int.toString (Array.foldl op + 0 sums) ^ ", the body ran " ^ Int.toString (!runs2) ^ ", waited " ^ Int.toString (Fiber.stat Fiber.waits))
(* the evaluator parks in the body, five wait, and the program allocates: collections, and a cycle that begins and
   ends while they wait *)
val owner : unit Fiber.wait option ref = ref NONE
val t3 : string list D.susp =
  D.delay (fn () =>
    let val w = Fiber.wait () in owner := SOME w; Fiber.park w; List.tabulate (10, fn i => Int.toString (i * 7)) end)
val got = ref 0
val order : int list ref = ref []
val _ = List.tabulate (6, fn i => Fiber.spawn (fn () =>
          let val n = List.foldl (fn (s, a) => a + String.size s) 0 (D.force t3) in got := !got + n; order := i :: !order end))
val () = Fiber.drain ()
val sink : int list ref = ref []
fun churn 0 = () | churn k = (sink := [k, k + 1]; churn (k - 1))
val () = churn 600
val waiting = Fiber.stat Fiber.live
val true = Fiber.unpark (valOf (!owner), ())
val () = Fiber.drain ()
val () = say ("parked: " ^ Int.toString (!got) ^ ", " ^ Int.toString waiting ^ " fibers alive meanwhile, on in the order "
              ^ String.concatWith " " (List.map Int.toString (List.rev (!order))))
(* the body raises after it gave way: its evaluator sees the exception, those that wait and every later force Loop *)
exception Boom of int
val t4 : int D.susp = D.delay (fn () => (Fiber.yield (); raise Boom 7))
val rs = Array.array (3, "none")
fun forcedB s = Int.toString (D.force s) handle Boom n => "Boom " ^ Int.toString n | e => "raised " ^ name e
val _ = List.tabulate (3, fn i => Fiber.spawn (fn () => Array.update (rs, i, forcedB t4)))
val () = Fiber.drain ()
val () = say ("raises: " ^ String.concatWith ", " (Array.foldr op :: [] rs) ^ "; later: " ^ forcedB t4)
(* the raise leaves three bodies, nested, through frames between, each with one that waits *)
val u1 : int D.susp = D.delay (fn () => (Fiber.yield (); Fiber.yield (); raise Boom 8))
fun deep (0, s) = D.force s | deep (k, s) = 1 + deep (k - 1, s)
val u2 : int D.susp = D.delay (fn () => deep (5, u1) + 1)
val u3 : int D.susp = D.delay (fn () => deep (3, u2) + 1)
val us = Array.array (4, "none")
val _ = Fiber.spawn (fn () => Array.update (us, 0, forcedB u3))
val _ = List.app (fn (i, u) => ignore (Fiber.spawn (fn () => Array.update (us, i, forcedB u)))) [(1, u1), (2, u2), (3, u3)]
val () = Fiber.drain ()
val () = say ("nested: " ^ String.concatWith ", " (Array.foldr op :: [] us) ^ "; later: "
              ^ String.concatWith ", " (List.map forcedB [u1, u2, u3]))
(* a force from inside its own body, after it gave way *)
val self : int D.susp option ref = ref NONE
val t5 : int D.susp = D.delay (fn () => (Fiber.yield (); D.force (valOf (!self)) + 1))
val () = self := SOME t5
val r5 = ref "none"
val _ = Fiber.spawn (fn () => r5 := forced t5)
val () = Fiber.drain ()
val () = say ("its own: " ^ !r5)
(* nobody waits *)
val t6 : int D.susp = D.delay (fn () => 5)
val () = say ("plain: " ^ Int.toString (D.force t6 + D.force t6))
(* the evaluator ends in the body, by the exception that ends it, which its first function takes *)
exception Over
val t7 : int D.susp = D.delay (fn () => (Fiber.yield (); raise Over))
val gs = Array.array (3, "none")
val _ = List.tabulate (3, fn i => Fiber.spawn (fn () => Array.update (gs, i, forced t7 handle Over => "over")))
val _ = Fiber.spawn (fn () => ignore (D.force t7) handle _ => ())
val () = Fiber.drain ()
val () = say ("ended: " ^ String.concatWith ", " (Array.foldr op :: [] gs) ^ "; later: " ^ forced t7)
(* one waits for a suspension whose evaluator waits for another's *)
val c1 : int D.susp = D.delay (fn () => (Fiber.yield (); Fiber.yield (); 1))
val c2 : int D.susp = D.delay (fn () => D.force c1 + 1)
val c3 : int D.susp = D.delay (fn () => D.force c2 + 1)
val cs = Array.array (4, 0)
val _ = List.app (fn (i, c) => ignore (Fiber.spawn (fn () => Array.update (cs, i, D.force c)))) [(0, c1), (1, c2), (2, c3), (3, c3)]
val () = Fiber.drain ()
val () = say ("a chain: " ^ String.concatWith " " (List.map Int.toString (Array.foldr op :: [] cs)) ^ ", live " ^ Int.toString (Fiber.stat Fiber.live))
(* the first fiber waits for one *)
val w : int D.susp = D.delay (fn () => (Fiber.yield (); Fiber.yield (); 11))
val _ = Fiber.spawn (fn () => ignore (D.force w))
val () = Fiber.yield ()
val () = say ("the first waits: " ^ Int.toString (D.force w) ^ ", waited " ^ Int.toString (Fiber.stat Fiber.waits))
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!out))
