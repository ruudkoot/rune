(* Parked fibers across whole collections and cycles of the low-pause
   collector: lists that only the stacks of parked fibers reach, grown old,
   and the first fiber allocating with every other parked; then each is
   woken, some while a cycle marks, and looks at its list. *)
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
val nfibers = 12
val results = Array.array (nfibers, ~1)
fun build (i, n) = List.tabulate (n, fn k => (i, k, Int.toString (i * 1000 + k)))
fun sum l = List.foldl (fn ((a, b, s), acc) => acc + a + b + String.size s) 0 l
val rounds = 3
val waits : unit Fiber.wait array = Array.array (nfibers, Fiber.wait ())   (* what each is parked on *)
fun worker i () =
  let
    val () = Fiber.setLocal (ref (build (i, 3)))
    fun go (0, l) = l
      | go (k, l) =
          let val w = Fiber.wait () in Array.update (waits, i, w); Fiber.park w; go (k - 1, if k = 2 then build (i, 10) else l) end
    val l = go (rounds, build (i, 10))
    val r : (int * int * string) list ref = Fiber.local_ ()
  in Array.update (results, i, sum l + sum (!r)) end
val () = List.app (fn i => ignore (Fiber.spawn (worker i))) (List.tabulate (nfibers, fn i => i))
val () = Fiber.drain ()
val sink : int list ref = ref []
fun churn (0, keep) = keep
  | churn (k, keep) = (sink := [k, k + 1]; churn (k - 1, if k mod 50 = 0 then Int.toString k :: keep else keep))
fun round kept =
  Array.foldl (fn (w, kept) => let val kept = churn (17, kept) in ignore (Fiber.unpark (w, ())); kept end) kept waits
val kept = churn (300, [])
val kept = round kept
val () = Fiber.drain ()
val kept = churn (300, kept)
val kept = round kept
val () = Fiber.drain ()
val kept = round kept
val () = Fiber.drain ()
val bad = List.filter (fn i => Array.sub (results, i) <> sum (build (i, 10)) + sum (build (i, 3))) (List.tabulate (nfibers, fn i => i))
val () = print ("parked lists " ^ (if null bad then "right" else "WRONG " ^ Int.toString (length bad)) ^ ", kept "
                ^ Int.toString (length kept) ^ ", live " ^ Int.toString (Fiber.stat Fiber.live) ^ "\n")
