(* Eight fibers that force the same 300 suspensions in the same order: those
   behind catch up with the first at the one it is about to enter. Each body
   runs once and every fiber reads every value: where every third body gives
   way inside, and, on the VM that gives the worker away at the polls
   (runevm-polls), at an ENTER's own, between the FORCE that saw a suspension
   and the ENTER that finds it evaluated since, or under evaluation. *)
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
val (nsusp, nfib) = (300, 8)
val runs = ref 0
fun work (i, 0, acc) = acc | work (i, k, acc) = work (i, k - 1, (acc * 31 + i + k) mod 1000003)
val ts = Vector.tabulate (nsusp, fn i =>
           D.delay (fn () => (runs := !runs + 1; if i mod 3 = 0 then Fiber.yield () else (); work (i, 5 + i mod 7, i))))
val expect = Vector.foldl (fn (v, a) => (a + v) mod 1000003) 0 (Vector.tabulate (nsusp, fn i => work (i, 5 + i mod 7, i)))
val sums = Array.array (nfib, ~1)
val _ = List.tabulate (nfib, fn f => Fiber.spawn (fn () =>
          let fun go (k, a) = if k = nsusp then a else go (k + 1, (a + D.force (Vector.sub (ts, k))) mod 1000003)
          in Array.update (sums, f, go (0, 0)) end))
val () = Fiber.drain ()
val right = Array.foldl (fn (s, n) => if s = expect then n + 1 else n) 0 sums
val () = print (Int.toString right ^ " of " ^ Int.toString nfib ^ " fibers read every value; the bodies ran "
                ^ Int.toString (!runs) ^ " times for " ^ Int.toString nsusp ^ " suspensions\n")
