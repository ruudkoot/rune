(* Large collections before the first spawn, which begin the threads of the
   workers to be (docs/runtime.md, A minor collection by several); what is set
   of the program's one thread after that, a new fiber has on whichever worker
   it runs (rounding.sml); and large collections again while every worker but
   one sleeps for want of work, each of which then goes on with a fiber. *)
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
val n = 32
fun made (0, l) = l | made (k, l) = made (k - 1, k :: l)
val long = 3000   (* (with a nursery of 16 KiB for each worker one is still there when it is collected) *)
fun large () = let val l = made (long, []) in length l = long andalso hd l = 1 andalso List.last l = long end
fun larges k = List.all (fn _ => large ()) (List.tabulate (k, fn i => i))
val () = print ("before: " ^ Bool.toString (larges 3) ^ "\n")

val one = ref 1.0 and three = ref 3.0
fun third () = !one / !three
val nearest = third ()
val () = IEEEReal.setRoundingMode IEEEReal.TO_POSINF
val up = third ()
val right = Atomic.new 0 and over = Atomic.new 0 and parked = Atomic.new 0
val waits : unit Fiber.wait array = Array.tabulate (n, fn _ => Fiber.wait ())   (* (each fiber puts its own there) *)
fun until (count, k) = if Atomic.get count < k then (Fiber.yield (); until (count, k)) else ()
fun computes (0, good) = good
  | computes (k, good) = (Fiber.yield (); computes (k - 1, good andalso Real.== (third (), up)))
fun fiber i =
  let
    val good = computes (20, Real.== (third (), up))
    val w = Fiber.wait ()
  in
    Array.update (waits, i, w);
    ignore (Atomic.fetchAdd (parked, 1));
    Fiber.park w;
    if computes (20, good) then ignore (Atomic.fetchAdd (right, 1)) else ();
    ignore (Atomic.fetchAdd (over, 1))
  end
val _ = List.tabulate (n, fn i => Fiber.spawn (fn () => fiber i))
val () = until (parked, n)
val () = print ("while they sleep: " ^ Bool.toString (larges 3) ^ "\n")
val () = Array.app (fn w => ignore (Fiber.unpark (w, ()))) waits
val () = until (over, n)
val () = print (Int.toString (Atomic.get right) ^ " of " ^ Int.toString n ^ " round up, and that is " ^ (if Real.== (nearest, up) then "nothing\n" else "another number\n"))
