(* What the stack of a parked fiber alone holds goes into an old object as soon
   as the fiber is woken, and the fiber is over: a cycle that has marked that
   object by then, and has not come to the fiber's stack, has to hear of it. The
   fiber that wakes allocates nothing until the other is done, so that no
   collection sees the stack between. Of the two arrays one is marked before
   the waits are, and one after. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked and Refused
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : unit ref = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
end
val n = 40
val first : string list array = Array.array (n, [])
val waits : unit Fiber.wait array = Array.tabulate (n, fn _ => Fiber.wait ())
val parked = Atomic.new 0
val over = Atomic.new 0
val later : string list array = Array.array (n, [])
fun until (count, k) = if Atomic.get count < k then (Fiber.yield (); until (count, k)) else ()
fun held i = List.tabulate (4, fn k => Int.toString (100 * i + k))
fun waiter i =
  let
    val l = held i
    val w = Fiber.wait ()
  in
    Array.update (waits, i, w);
    ignore (Atomic.fetchAdd (parked, 1));
    Fiber.park w;
    Array.update (if i mod 2 = 0 then first else later, i, l);
    ignore (Atomic.fetchAdd (over, 1))
  end
fun churn (0, l) = length l | churn (k, l) = churn (k - 1, if k mod 10 = 0 then [Int.toString k] else Int.toString k :: l)
fun round r =
  let
    val () = Atomic.set (parked, 0)
    val () = Atomic.set (over, 0)
    val () = Array.modify (fn _ => []) first
    val () = Array.modify (fn _ => []) later
    val _ = List.tabulate (n, fn i => Fiber.spawn (fn () => waiter i))
    val () = until (parked, n)
    val c = churn (60, [])
    fun wake i = if i = n then () else (ignore (Fiber.unpark (Array.sub (waits, i), ())); until (over, i + 1); ignore (churn (i mod 7, [])); wake (i + 1))
    val () = wake 0
    val c = c + churn (60, [])
    fun right i = Array.sub (if i mod 2 = 0 then first else later, i) = held i
  in
    c = 20 andalso List.all right (List.tabulate (n, fn i => i))
  end
val () = print ("slipped " ^ (if List.all round (List.tabulate (4, fn r => r)) then "right" else "WRONG") ^ "\n")
