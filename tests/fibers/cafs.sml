(* CAFs -- globals that hold suspensions -- in a program of fibers: a full
   collection keeps one where code that may still run reads it, a waiting
   fiber's from where it waits among it, and lets it go elsewhere (docs/runtime.md, The roots; runtime/gc/caf.c;
   the haskell98 roadmap's D19). Each CAF is a list of n elements that is
   made as it is walked: xs, walked by a fiber that is over; ys, by one that
   waits and reads it no more; zs, by one that waits and nothing can wake;
   and ks, kept, by one that waits and then walks it again; and ws, which
   only a suspension's code reads, by the fiber that waits in it. What the
   program holds is printed as so many lists. *)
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
datatype l = Nil | Cons of int * l D.susp
fun from (i, n) = if i > n then Nil else Cons (i, D.delay (fn () => from (i + 1, n)))
fun len (Nil, k) = k
  | len (Cons (_, t), k) = len (D.force t, k + 1)
val n = case CommandLine.arguments () of [s] => valOf (Int.fromString s) | _ => 200
val xs = D.delay (fn () => from (1, n))
val ys = D.delay (fn () => from (1, n))
val zs = D.delay (fn () => from (1, n))
val ks = D.delay (fn () => from (1, n))
val ws = D.delay (fn () => from (1, n))
val total = ref 0
fun add k = total := !total + k
fun live k = if k = 0 then (collect (); liveBytes ()) else live (k - 1)
val before' = live 2
(* what a list costs, of the same cells and suspensions, held whole *)
val one = ref Nil
val () = (one := from (1, n); add (len (!one, 0)))
val list = live 2 - before'
val () = one := Nil
fun walkX () = add (len (D.force xs, 0))
fun walkY () = (add (len (D.force ys, 0)); Fiber.park (); add 1)
fun walkZ () = (add (len (D.force zs, 0)); Fiber.park (); add 1)
fun walkK () = (add (len (D.force ks, 0)); Fiber.park (); add (len (D.force ks, 0)))
val inner : int D.susp = D.delay (fn () => (add (len (D.force ws, 0)); Fiber.park (); len (D.force ws, 0)))
val y = ref (NONE : Fiber.fiber option)
val k = ref (NONE : Fiber.fiber option)
val w = ref (NONE : Fiber.fiber option)
fun go () =
  (ignore (Fiber.spawn walkX); y := SOME (Fiber.spawn walkY); ignore (Fiber.spawn walkZ); k := SOME (Fiber.spawn walkK);
   w := SOME (Fiber.spawn (fn () => add (D.force inner))); Fiber.drain ())
val () = go ()
val after = live 2
val lists = (after - before' + list div 2) div list
val () = print ("walked " ^ Int.toString (!total) ^ ", lists kept " ^ Int.toString lists ^ ", fibers " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
fun wake f = ignore (Fiber.unpark (valOf (!f), ()))
val () = (wake y; wake k; wake w; Fiber.drain ())
fun again () = D.force inner
val () = print ("walked " ^ Int.toString (!total) ^ ", again " ^ Int.toString (again ()) ^ ", fibers " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
