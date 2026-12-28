(* Fibers against the collector: what only a parked fiber's stack, a frame
   under a handler or a local value reaches; stacks that grow while others
   wait; exceptions that leave frames of one fiber with others between; and
   values fresh from the nursery given to a fiber whose stack is old. *)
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
val nfibers = 8
val steps = 5
val results : int array = Array.array (nfibers, ~1)
val finished = Atomic.new 0
fun build (i, n) = List.tabulate (n, fn k => (i, k, Int.toString (i * 1000 + k)))
fun sum l = List.foldl (fn ((a, b, s), acc) => acc + a + b + String.size s) 0 l
exception Deep of int list
(* yields at its deepest and unwinds through a handler a frame, a list live in each *)
fun deep (i, d, acc) =
  if d = 0 then (Fiber.yield (); raise Deep acc)
  else (deep (i, d - 1, (i + d) :: acc) handle Deep l => (if d mod 7 = 0 then Fiber.yield () else (); raise Deep (d :: l)))
fun worker i () =
  let
    val () = Fiber.setLocal (build (i, 3))
    fun go (k, l) = if k = steps then l else (Fiber.yield (); go (k + 1, build (i, k) @ l))
    val l = go (0, [])
    val d = (deep (i, 20 + i, []); 0) handle Deep l => List.foldl op + 0 l
    val mine : (int * int * string) list = Fiber.local_ ()
  in
    Array.update (results, i, sum l + d + sum mine);
    ignore (Atomic.fetchAdd (finished, 1))
  end
val fibers = List.tabulate (nfibers, fn i => Fiber.spawn (worker i))
fun wait () = if Atomic.get finished < nfibers then (Fiber.yield (); wait ()) else ()
val () = wait ()
(* the same worked out without fibers *)
fun expect i =
  let
    fun go (k, l) = if k = steps then l else go (k + 1, build (i, k) @ l)
    fun dsum (d, acc) = if d = 0 then acc else dsum (d - 1, (i + d) :: acc)
    val n = 20 + i
  in sum (go (0, [])) + List.foldl op + 0 (dsum (n, [])) + n * (n + 1) div 2 + sum (build (i, 3)) end
val bad = List.filter (fn i => Array.sub (results, i) <> expect i) (List.tabulate (nfibers, fn i => i))
val () = print ("stacks " ^ (if null bad then "right" else "WRONG " ^ String.concatWith "," (List.map Int.toString bad)) ^ "\n")
(* values given to fibers that have waited through many collections, taken many later *)
val got = Atomic.new 0
val waits : string list Fiber.wait option array = Array.array (6, NONE)
fun waiter i () =
  let val w = Fiber.wait ()
  in Array.update (waits, i, SOME w); let val l = Fiber.park w in ignore (Atomic.fetchAdd (got, List.foldl (fn (s, a) => a + String.size s) 0 l)) end end
val _ = List.tabulate (6, fn i => Fiber.spawn (waiter i))
val () = Fiber.drain ()
fun churn (0, l) = length l | churn (k, l) = churn (k - 1, if k mod 10 = 0 then [Int.toString k] else Int.toString k :: l)
val j = churn (60, [])
val () = Array.app (fn w => ignore (Fiber.unpark (valOf w, List.tabulate (5, fn k => Int.toString (k * 111))))) waits
val j = j + churn (60, [])
val () = Fiber.drain ()
val () = print ("given " ^ Int.toString (Atomic.get got) ^ ", after " ^ Int.toString j ^ "\n")
(* a value given to a wait before its fiber parks at it, kept there through the collections between *)
val kept = ref ""
val its : string list Fiber.wait option ref = ref NONE
val _ = Fiber.spawn (fn () => let val w = Fiber.wait () in its := SOME w; Fiber.yield (); kept := String.concatWith "," (Fiber.park w) end)
fun begun () = (Fiber.yield (); if isSome (!its) then () else begun ())   (* (at once on one worker) *)
val () = begun ()
val true = Fiber.unpark (valOf (!its), List.tabulate (3, Int.toString))
val j = churn (60, [])
val () = Fiber.drain ()
val () = print ("kept " ^ !kept ^ "\n")
(* a new fiber's closure, reached by its stack alone until it first runs *)
val sums = Atomic.new 0
fun start k = let val l = build (k, 4) in ignore (Fiber.spawn (fn () => ignore (Atomic.fetchAdd (sums, sum l)))) end
val () = List.app start [1, 2, 3]
val j = churn (60, [])
val () = Fiber.drain ()
val () = print ("started " ^ Int.toString (Atomic.get sums) ^ "\n")
val () = print ("live " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
