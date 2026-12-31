(* Results in globals (docs/ir.md) with fibers: from -O1 a function that
   returns a tuple returns its first field and leaves the others in global
   slots, the same for every such function of as many fields, which its
   caller reads right after the call; likewise a datatype's arguments. A
   switch between the two would have another fiber's call write over them.
   Every function here yields as late as it can before its tuple is made
   and every caller right after it has the fields; what is mixed is
   counted. *)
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
val nfibers = 6
val rounds = case CommandLine.arguments () of n :: _ => valOf (Int.fromString n) | [] => 40
val errors = Atomic.new 0
val checks = Atomic.new 0
fun check b = (ignore (Atomic.fetchAdd (checks, 1)); if b then () else ignore (Atomic.fetchAdd (errors, 1)))
fun yieldThen (x : int) = (Fiber.yield (); x)
(* Each function loops k times first (a tail call of itself), which keeps the inliner off it: the
   pass applies only to a function that is still called. *)
(* a pair, the yield the last thing before it is made *)
fun pair (x : int, k : int) = if k > 0 then (Fiber.yield (); pair (x, k - 1)) else (x, x + 1000)
(* the first field's computation yields after the second is known *)
fun late (x : int, k : int) = if k > 0 then late (x, k - 1) else let val b = x + 2000 in (yieldThen x, b) end
(* a triple made of a pair's fields, a yield between the call and the return *)
fun triple (x : int, k : int) =
  if k > 0 then triple (x, k - 1) else let val (a, b) = pair (x, 1) in Fiber.yield (); (a, b, a + b) end
(* a tail call of another such function *)
fun viaTail (x : int, k : int) = if k > 0 then viaTail (x, k - 1) else if x mod 2 = 0 then pair (x, 1) else late (x, 1)
(* two calls in a row: the first's fields must be read before the second call *)
fun both (x : int, k : int) =
  if k > 0 then both (x, k - 1) else let val (a, b) = pair (x, 1) val (c, d) = late (x, 1) in (a + c, b + d) end
(* a datatype's constructor made at the return: the tag returned, the arguments in the datatype's slots *)
datatype shape = Box of int * int | Dot of int | Nothing
fun classify (x : int, k : int) =
  if k > 0 then (Fiber.yield (); classify (x, k - 1))
  else if x mod 3 = 0 then Box (x, x + 3000) else if x mod 3 = 1 then Dot (x + 4000) else Nothing
fun worker (id : int) () =
  let
    fun go i =
      if i = rounds then ()
      else
        let
          val x = id * 1000000 + i
          val (a, b) = pair (x, 1 + i mod 2)
          val () = Fiber.yield ()
          val () = check (a = x andalso b = x + 1000)
          val (c, d) = late (x, 1 + i mod 2)
          val () = check (c = x andalso d = x + 2000)
          val (e, f, g) = triple (x, 1 + i mod 2)
          val () = Fiber.yield ()
          val () = check (e = x andalso f = x + 1000 andalso g = 2 * x + 1000)
          val (h, j) = viaTail (x, 1 + i mod 2)
          val () = check (h = x andalso (j = x + 1000 orelse j = x + 2000))
          val (k, l) = both (x, 1 + i mod 2)
          val () = check (k = 2 * x andalso l = 2 * x + 3000)
          val () =
            case classify (x, 1 + i mod 2) of
              Box (p, q) => (Fiber.yield (); check (x mod 3 = 0 andalso p = x andalso q = x + 3000))
            | Dot p => (Fiber.yield (); check (x mod 3 = 1 andalso p = x + 4000))
            | Nothing => check (x mod 3 = 2)
        in go (i + 1) end
  in go 0 end
val finished = Atomic.new 0
val _ = List.tabulate (nfibers, fn id => Fiber.spawn (fn () => (worker (id + 1) (); ignore (Atomic.fetchAdd (finished, 1)))))
fun wait () = if Atomic.get finished < nfibers then (Fiber.yield (); wait ()) else ()
val () = wait ()
val () = print ("results in globals: " ^ Int.toString (Atomic.get checks) ^ " checks, " ^ Int.toString (Atomic.get errors) ^ " wrong\n")
