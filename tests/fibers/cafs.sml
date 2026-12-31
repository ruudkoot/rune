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
val atomicAdd = _prim "atomic_add" : int ref * int -> int   (* (the fibers of several workers add at once) *)
fun add k = ignore (atomicAdd (total, k))
fun live k = if k = 0 then (collect (); liveBytes ()) else live (k - 1)
val before' = live 2
(* what a list costs, of the same cells and suspensions, held whole *)
val one = ref Nil
val () = (one := from (1, n); add (len (!one, 0)))
val list = live 2 - before'
val () = one := Nil
fun walkX () = add (len (D.force xs, 0))
(* a wait told of, and parked on *)
fun told r = let val g : unit Fiber.wait = Fiber.wait () in r := SOME g; Fiber.park g end
val y = ref (NONE : unit Fiber.wait option)
val k = ref (NONE : unit Fiber.wait option)
val w = ref (NONE : unit Fiber.wait option)
fun walkY () = (add (len (D.force ys, 0)); told y; add 1)
fun walkZ () = (add (len (D.force zs, 0)); Fiber.park (Fiber.wait ()); add 1)
fun walkK () = (add (len (D.force ks, 0)); told k; add (len (D.force ks, 0)))
val inner : int D.susp = D.delay (fn () => (add (len (D.force ws, 0)); told w; len (D.force ws, 0)))
fun go () =
  (List.app (fn f => ignore (Fiber.spawn f)) [walkX, walkY, walkZ, walkK, fn () => add (D.force inner)]; Fiber.drain ())
val () = go ()
val after = live 2
val lists = (after - before' + list div 2) div list
val () = print ("walked " ^ Int.toString (!total) ^ ", lists kept " ^ Int.toString lists ^ ", fibers " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
fun wake f = ignore (Fiber.unpark (valOf (!f), ()))
val () = (wake y; wake k; wake w; Fiber.drain ())
fun again () = D.force inner
val () = print ("walked " ^ Int.toString (!total) ^ ", again " ^ Int.toString (again ()) ^ ", fibers " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
