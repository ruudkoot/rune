(* A line of fibers that wait, at whose end is one that runs a suspension of
   lazy ML's: such a one names nobody (lazyrings.sml), so whoever is about to
   join the line looks for the fiber whose frames run it (runtime/fiber.c,
   circle), which may be at work on another worker meanwhile, and here goes up
   and down its stack all the time. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  fun spawn (f : unit -> unit) = ignore ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked))
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
end
structure L =
struct
  type 'a susp = 'a _prim "susp"
  val make = _prim "thunk_make" : (unit -> 'a) -> 'a susp
  val force = _prim "thunk_force" : 'a susp -> 'a
  val blackhole = _prim "thunk_blackhole" : unit -> unit
  val update = _prim "thunk_self_update" : 'a -> unit
  fun delay f = make (fn () => let val v = f () val () = update v in v end)
  (* Haskell's *)
  fun once f = make (fn () => let val () = blackhole () val v = f () val () = update v in v end)
end
val add = _prim "atomic_add" : int ref * int -> int
fun until f = if f () then () else (Fiber.yield (); until f)
fun rest 0 = () | rest n = (Fiber.yield (); rest (n - 1))
fun deep 0 = 0 | deep n = 1 + deep (n - 1)
val rounds = 100
fun round _ =
  let
    val at = ref 0          (* how many suspensions are begun *)
    val asked = ref false   (* the last one is about to join the line *)
    val over = ref 0
    fun begun k = until (fn () => !at >= k)
    fun works n = if !asked andalso n > 200 then 1 else (ignore (deep 50); if n mod 16 = 0 then Fiber.yield () else (); works (n + 1))
    val h = L.delay (fn () => (ignore (add (at, 1)); works 0))
    val x = L.once (fn () => (ignore (add (at, 1)); L.force h + 10))
    val y = L.once (fn () => (ignore (add (at, 1)); rest 20; asked := true; L.force x + 100))
    val sum = ref 0
    fun forces s () = (ignore (add (sum, L.force s)); ignore (add (over, 1)))
  in
    Fiber.spawn (forces h); begun 1;
    Fiber.spawn (forces x); begun 2;
    Fiber.spawn (forces y); begun 3;
    Fiber.spawn (forces y);   (* (without which nobody waits for the third, and it asks for no circle) *)
    until (fn () => !over = 4);
    !sum
  end
val () = print (Int.toString (List.foldl op + 0 (List.tabulate (rounds, round))) ^ "\n")
