(* Selectors (Wadler's rule; docs/ir.md, Suspensions; runtime/gc/gc.h,
   gc_select) that fibers share: a, b, the fields of a pair whose suspension
   one fiber evaluates and gives way in. Two force the selector a: the first
   enters it and waits for the pair, the second waits for the first, not for
   the pair; a third forces b, which waits for the pair. Then the pair is
   evaluated and a selector never forced gives its field by a FORCE or a
   collection alone. Rounds, so that collections find each stage. Where a turn
   ends only where a fiber gives way, each of a round's fibers but one waits; in
   another order the pair may be there before they ask, so that a bound is
   what holds in every one, and is printed in place of the number where an
   argument is given. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  type fiber = unit ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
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
datatype 'a pair = P of 'a * 'a
val mark = _prim "thunk_selector" : 'a D.susp * 'b D.susp * int -> unit
fun first (p : int list pair D.susp) : int list D.susp =
  let val s = D.make (fn () => let val q = p val () = D.blackhole () val v = case D.force q of P (x, _) => x val () = D.update v in v end)
  in mark (s, p, 0); s end
fun second (p : int list pair D.susp) : int list D.susp =
  let val s = D.make (fn () => let val q = p val () = D.blackhole () val v = case D.force q of P (_, y) => y val () = D.update v in v end)
  in mark (s, p, 1); s end
val runs = ref 0
val sum = ref 0
val atomicAdd = _prim "atomic_add" : int ref * int -> int   (* (the fibers of several workers add at once) *)
fun add l = ignore (atomicAdd (sum, List.foldl op + 0 l))
fun round k =
  let
    val p = D.delay (fn () => (runs := !runs + 1; Fiber.yield (); Fiber.yield ();
                               P (List.tabulate (4, fn i => i + k), List.tabulate (3, fn i => i * k))))
    val a = first p and b = second p and c = first p
  in
    ignore (Fiber.spawn (fn () => ignore (D.force p)));
    ignore (Fiber.spawn (fn () => add (D.force a)));
    ignore (Fiber.spawn (fn () => add (D.force a)));
    ignore (Fiber.spawn (fn () => add (D.force b)));
    Fiber.drain ();
    add (D.force c)
  end
fun rounds 0 = () | rounds k = (round k; rounds (k - 1))
val n = 12
val () = rounds n
fun want 0 = 0 | want k = 3 * (6 + 4 * k) + 3 * k + want (k - 1)
fun waited w =
  if null (CommandLine.arguments ()) then Int.toString w
  else if w <= 3 * n then "3 times a round at most" else "WRONG " ^ Int.toString w
val () = print ("fields " ^ (if !sum = want n then "right" else "WRONG " ^ Int.toString (!sum) ^ ", " ^ Int.toString (want n))
                ^ ", the pairs' bodies ran " ^ Int.toString (!runs) ^ ", waited " ^ waited (Fiber.stat Fiber.waits)
                ^ ", live " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
