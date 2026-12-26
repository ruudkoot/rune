(* What each primitive of fibers does: the order they run in, a value
   given before the park and after it, the second value refused, a fiber
   that ended, equality, the local values, the counts. What a wait takes and
   refuses besides is in waits.sml. *)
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
val log : string list ref = ref []
fun say s = log := s :: !log
val main = Fiber.self ()
val () = say ("self is itself " ^ Bool.toString (main = Fiber.self ()))
fun worker name n () =
  let fun go i = if i > n then say (name ^ " ends") else (say (name ^ Int.toString i); Fiber.yield (); go (i + 1))
  in go 1 end
val a = Fiber.spawn (worker "a" 3)
val b = Fiber.spawn (worker "b" 2)
val () = say ("spawned, " ^ Int.toString (Fiber.stat Fiber.ready) ^ " ready, a is b " ^ Bool.toString (a = b))
val () = Fiber.drain ()
val () = say ("live " ^ Int.toString (Fiber.stat Fiber.live))
(* a value given to a fiber that waits *)
val inner = ref main
val its : string Fiber.wait option ref = ref NONE   (* the wait it is at *)
val mine : int Fiber.wait = Fiber.wait ()
val waiter =
  Fiber.spawn (fn () =>
    let
      val () = inner := Fiber.self ()
      val () = say "waits"
      fun next () = let val w = Fiber.wait () in its := SOME w; Fiber.park w end
      val s = next ()
      val () = say ("got " ^ s)
      val t = next ()
    in say ("then " ^ t); ignore (Fiber.unpark (mine, 41 + size t)) end)
fun give s = Bool.toString (Fiber.unpark (valOf (!its), s))
val () = Fiber.yield ()
val () = say ("its self is what spawn gave " ^ Bool.toString (!inner = waiter) ^ ", and not mine " ^ Bool.toString (!inner <> main))
val () = say ("given " ^ give "one")
(* it is ready and has not run: its wait is over, and it is at its next once it ran *)
val () = say ("given " ^ give "two")
val () = Fiber.yield ()
val () = say ("given " ^ give "three")
val n = Fiber.park mine
val () = say ("main got " ^ Int.toString n)
val () = Fiber.drain ()
val () = say ("to one that ended " ^ give "four")
(* a value given to the fiber that runs *)
val w = Fiber.wait ()
val () = say ("to itself " ^ Bool.toString (Fiber.unpark (w, [1, 2, 3])) ^ ", again " ^ Bool.toString (Fiber.unpark (w, [4])))
val l = Fiber.park w
val () = say ("of length " ^ Int.toString (length l))
(* the local values *)
val () = say ("local unit " ^ Bool.toString ((Fiber.local_ () : unit) = ()))
val () = Fiber.setLocal "main's"
val _ = Fiber.spawn (fn () => (say ("a new fiber's is unit " ^ Bool.toString ((Fiber.local_ () : unit) = ()));
                               Fiber.setLocal 7; Fiber.yield (); say ("its own " ^ Int.toString (Fiber.local_ ()))))
val () = Fiber.yield ()
val () = say ("mine " ^ Fiber.local_ ())
val () = Fiber.drain ()
(* a fiber that spawns, and one whose closure returns something *)
val _ = Fiber.spawn (fn () => (say "outer"; ignore (Fiber.spawn (fn () => say "inner")); Fiber.yield (); say "outer again"))
val () = Fiber.drain ()
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!log))
val () = print (String.concatWith " " (List.map (fn (s, k) => s ^ " " ^ Int.toString (Fiber.stat k))
                  [("live", Fiber.live), ("ready", Fiber.ready), ("created", Fiber.created), ("ended", Fiber.ended)]) ^ "\n")
