(* Real's rounding mode is a fiber's own (D54): a new fiber begins with its
   parent's, and what one sets no other sees. *)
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
fun name () = case IEEEReal.getRoundingMode () of IEEEReal.TO_NEAREST => "nearest" | IEEEReal.TO_NEGINF => "neginf" | IEEEReal.TO_POSINF => "posinf" | IEEEReal.TO_ZERO => "zero"
val one = ref 1.0 val three = ref 3.0
(* 1/3 rounded up, less 1/3 rounded down, is an ulp and not 0 *)
fun third () = !one / !three
val down = (IEEEReal.setRoundingMode IEEEReal.TO_NEGINF; third ())
val up = (IEEEReal.setRoundingMode IEEEReal.TO_POSINF; third ())
val () = IEEEReal.setRoundingMode IEEEReal.TO_NEAREST
fun which () = let val t = third () in if Real.== (t, down) then "down" else if Real.== (t, up) then "up" else "WRONG" end
fun say who = print (who ^ " " ^ name () ^ " " ^ which () ^ "\n")
val its : unit Fiber.wait option ref = ref NONE
val _ = Fiber.spawn (fn () => (say "a"; IEEEReal.setRoundingMode IEEEReal.TO_POSINF; Fiber.yield (); say "a";
                               let val w = Fiber.wait () in its := SOME w; Fiber.park w end; say "a"))
val () = Fiber.yield ()
val () = say "main"
val () = IEEEReal.setRoundingMode IEEEReal.TO_NEGINF
val _ = Fiber.spawn (fn () => (say "b"; Fiber.yield (); say "b"))
val () = Fiber.yield ()
val () = say "main"
val () = IEEEReal.setRoundingMode IEEEReal.TO_ZERO
val () = ignore (Fiber.unpark (valOf (!its), ()))
val () = Fiber.drain ()
val () = say "main"
