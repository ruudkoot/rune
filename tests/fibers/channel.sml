(* A channel, a mutex and a lazy value written over park and unpark, as a
   library would: the list of those that wait is the program's, and what a
   waiter gets comes with the unpark. *)
(* the primitives as they come (src/isa/prims.sml, fibers) *)
structure Fiber =
struct
  exception Blocked
  type fiber = unit ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  val self : unit -> fiber = _prim "fiber_self" : unit -> unit ref
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  fun park () = (_prim "fiber_park" : exn -> 'a) Blocked
  val unpark : fiber * 'a -> bool = _prim "fiber_unpark" : unit ref * 'a -> bool
  val local_ : unit -> 'a = _prim "fiber_local" : unit -> 'a
  val setLocal : 'a -> unit = _prim "fiber_local_set" : 'a -> unit
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val created = 2 val ended = 3 val collected = 4 val switches = 5 val bytes = 6 val structs = 7
  (* until every fiber but this one waits or is over *)
  fun drain () = if stat ready > 0 then (yield (); drain ()) else ()
end
val out : string list ref = ref []
fun say s = out := s :: !out
datatype 'a chan = Chan of {items : 'a list ref, waiting : Fiber.fiber list ref}
fun chan () = Chan {items = ref [], waiting = ref []}
fun send (Chan {items, waiting}, v) =
  case !waiting of
    r :: rest => (waiting := rest; ignore (Fiber.unpark (r, v)))
  | [] => items := !items @ [v]
fun recv (Chan {items, waiting}) =
  case !items of
    v :: rest => (items := rest; v)
  | [] => (waiting := !waiting @ [Fiber.self ()]; Fiber.park ())
val c : string chan = chan ()
val done : int chan = chan ()
fun consumer name () =
  let fun go n = case recv c of "stop" => send (done, n) | s => (say (name ^ " got " ^ s); go (n + 1))
  in go 0 end
val _ = Fiber.spawn (consumer "x")
val _ = Fiber.spawn (consumer "y")
val () = Fiber.yield ()
val () = List.app (fn s => send (c, s)) ["1", "2", "3", "4", "5"]
val () = (send (c, "stop"); send (c, "stop"))
val n1 = recv done
val n2 = recv done
val () = say ("received " ^ Int.toString (n1 + n2))
(* a mutex: what it guards is read, left and written again with the others let run between *)
val held = ref false
val waiters : Fiber.fiber list ref = ref []
fun lock () = if !held then (waiters := !waiters @ [Fiber.self ()]; Fiber.park ()) else held := true
fun unlock () = case !waiters of f :: rest => (waiters := rest; ignore (Fiber.unpark (f, ()))) | [] => held := false
val counter = ref 0
val finished : unit chan = chan ()
val _ = List.tabulate (10, fn _ => Fiber.spawn (fn () =>
          let fun go 0 = send (finished, ())
                | go k = (lock (); let val n = !counter in Fiber.yield (); counter := n + 1 end; unlock (); go (k - 1))
          in go 20 end))
val _ = List.tabulate (10, fn _ => recv finished)
val () = say ("counted " ^ Int.toString (!counter))
(* a pipeline of primes, a fiber a prime *)
fun filter (p : int, from) =
  let val to = chan ()
      fun go () = let val n = recv from in if n mod p <> 0 then send (to, n) else (); go () end
  in ignore (Fiber.spawn go); to end
val numbers : int chan = chan ()
val _ = Fiber.spawn (fn () => let fun go n = if n > 120 then () else (send (numbers, n); Fiber.yield (); go (n + 1)) in go 2 end)
fun primes (0, _) = []
  | primes (k, from) = let val p = recv from in p :: primes (k - 1, filter (p, from)) end
val () = say ("primes " ^ String.concatWith " " (List.map Int.toString (primes (25, numbers))))
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!out))
