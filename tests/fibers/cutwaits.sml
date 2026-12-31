(* Fibers that wait for a suspension, and interrupts for some of them and for
   the one that evaluates it (fiber_interrupt; docs/runtime.md, Interrupts):
   who is cut waits no more, and the others do as they did. On several workers
   too, since nothing is cut before every fiber waits. *)
exception Cut and Blocked and Refused
structure Fiber =
struct
  type fiber = unit ref
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
  fun interrupt (f : fiber) = (_prim "fiber_interrupt" : unit ref * exn -> unit) (f, Cut)
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1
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
fun say s = print (s ^ "\n")
fun result f = f () handle Cut => "cut" | e => "raised " ^ General.exnName e
(* f in a fiber of its own; what it said, once it has *)
fun apart f = let val said = ref "nothing" in (Fiber.spawn (fn () => said := result f), said) end

(* five wait for a suspension that another evaluates, of which the first, the
   last or one in the middle is cut, and with it the evaluator; or all of the
   five, before it goes on *)
val () =
  let
    fun one (name, cuts, evaluator) =
      let
        val w : int Fiber.wait option ref = ref NONE
        val t = D.delay (fn () => let val mine = Fiber.wait () in w := SOME mine; Fiber.park mine end)
        val (e, its) = apart (fn () => Int.toString (D.force t))
        val () = Fiber.drain ()
        val those = List.tabulate (5, fn _ => apart (fn () => Int.toString (D.force t)))
        val () = Fiber.drain ()
        val () = List.app (fn i => Fiber.interrupt (#1 (List.nth (those, i)))) cuts
        val () = if evaluator then Fiber.interrupt e else ignore (Fiber.unpark (valOf (!w), 7))
        val () = Fiber.drain ()
      in say (name ^ ": " ^ !its ^ ";" ^ String.concat (List.map (fn (_, said) => " " ^ !said) those) ^ ", later " ^ result (fn () => Int.toString (D.force t))) end
  in
    one ("the first of five", [0], false); one ("the last", [4], false); one ("one in the middle", [2], false);
    one ("three of them", [4, 1, 2], false); one ("all", [0, 1, 2, 3, 4], false); one ("who evaluates", [], true); one ("and two", [3, 0], true)
  end
val () = say (Int.toString (Fiber.stat Fiber.live) ^ " fiber is left")
