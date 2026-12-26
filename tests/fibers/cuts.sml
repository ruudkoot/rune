(* Interrupts of one fiber for another (fiber_interrupt; docs/runtime.md,
   Interrupts): raised once, where the fiber waits or next comes to a wait,
   and nowhere else; what it waited by is over then, and what others wait by
   is not. An interrupt of the program's own, the exception Cut. *)
exception Cut and Blocked and Refused
structure Fiber =
struct
  type fiber = unit ref
  type 'a wait = 'a ref
  fun spawn (f : unit -> unit) : fiber = (_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked)
  val self : unit -> fiber = _prim "fiber_self" : unit -> unit ref
  fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
  val wait : unit -> 'a wait = _prim "fiber_wait" : unit -> 'a ref
  fun park (w : 'a wait) = (_prim "fiber_wait_park" : 'a ref * (exn * exn) -> 'a) (w, (Refused, Blocked))
  fun until (w : 'a wait, us) = (_prim "fiber_wait_until" : 'a ref * int * (exn * exn) -> bool) (w, us, (Refused, Blocked))
  val unpark : 'a wait * 'a -> bool = _prim "fiber_wait_unpark" : 'a ref * 'a -> bool
  fun interrupt (f : fiber) = (_prim "fiber_interrupt" : unit ref * exn -> unit) (f, Cut)
  val mask = _prim "rt_interrupt_mask" : bool -> bool
  val stat : int -> int = _prim "fiber_stat" : int -> int
  val live = 0 val ready = 1 val outside = 10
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
val never = 1000000000000000000   (* a time that does not come *)
fun result f = f () handle Cut => "cut" | e => "raised " ^ General.exnName e
(* f in a fiber of its own; what it said, once it has *)
fun apart f = let val said = ref "nothing" in (Fiber.spawn (fn () => said := result f), said) end
fun bool b = if b then "true" else "false"
fun frames 0 f = f () | frames k f = let val r = frames (k - 1) f in if r = "" then "" else r end

(* parked, and with a time; the wait is over, and the next is as any other *)
val () =
  let
    val old : string Fiber.wait option ref = ref NONE and new : string Fiber.wait option ref = ref NONE
    fun waits park () =
      let val w = Fiber.wait () in old := SOME w; frames 20 (fn () => park w) handle Cut => (let val w = Fiber.wait () in new := SOME w; "cut, then " ^ Fiber.park w end) end
    fun one (name, park) =
      let
        val (f, said) = apart (waits park)
        val () = Fiber.drain ()
        val () = Fiber.interrupt f
        val refused = Fiber.unpark (valOf (!old), "too late")
        val () = Fiber.drain ()
        val taken = Fiber.unpark (valOf (!new), "given")
        val () = Fiber.drain ()
      in say (name ^ ": " ^ !said ^ "; " ^ bool refused ^ " " ^ bool taken ^ ", outside " ^ Int.toString (Fiber.stat Fiber.outside)) end
  in one ("parked", Fiber.park); one ("until a time", fn w => (ignore (Fiber.until (w, never)); Fiber.park w)) end

(* in a yield; and where the fiber is ready for another reason it goes on and
   is cut at the next wait: given a value, or new *)
val () =
  let
    val (f, said) = apart (fn () => (Fiber.yield (); "yielded"))
    val () = Fiber.yield ()   (* it gives way, and this one goes on *)
    val () = Fiber.interrupt f
    val () = Fiber.drain ()
    val () = say ("in a yield: " ^ !said)
    val w : string Fiber.wait option ref = ref NONE and got = ref "nothing"
    val (f, said) = apart (fn () => let val mine = Fiber.wait () in w := SOME mine; got := Fiber.park mine; Fiber.yield (); "yielded" end)
    val () = Fiber.drain ()
    val given = Fiber.unpark (valOf (!w), "a value")
    val () = Fiber.interrupt f
    val () = Fiber.drain ()
    val () = say ("given a value before: " ^ bool given ^ " " ^ !got ^ ", " ^ !said)
    val begun = ref false
    val (f, said) = apart (fn () => (begun := true; Fiber.park (Fiber.wait ())))
    val () = Fiber.interrupt f
    val () = Fiber.interrupt f   (* the two are one *)
    val () = Fiber.drain ()
  in say ("before it began: " ^ bool (!begun) ^ ", " ^ !said) end

(* its own: at the wait it comes to, not before; a value that is there already
   needs no wait; and once *)
val () =
  let
    val () = Fiber.interrupt (Fiber.self ())
    val w = Fiber.wait ()
    val a = Fiber.unpark (w, "there")
    val b = result (fn () => Fiber.park w)
    val c = result (fn () => Fiber.park (Fiber.wait ()))
    val d = result (fn () => (Fiber.yield (); "yielded"))
  in say ("its own: " ^ bool a ^ " " ^ b ^ ", " ^ c ^ ", " ^ d) end

(* masked it waits, for a wait after the mask has gone; another's mask is
   another's *)
val () =
  let
    val w : string Fiber.wait option ref = ref NONE and between = ref "nothing"
    val (f, said) =
      apart (fn () =>
        let
          val was = Fiber.mask true
          val mine = Fiber.wait ()
          val () = w := SOME mine
          val got = Fiber.park mine
          val () = Fiber.yield ()
          val () = between := got ^ ", " ^ bool was ^ " " ^ bool (Fiber.mask false)
        in Fiber.yield (); "yielded" end)
    val () = Fiber.drain ()
    val () = Fiber.interrupt f
    val () = Fiber.drain ()
    val still = !said
    val given = Fiber.unpark (valOf (!w), "masked")
    val () = Fiber.drain ()
  in say ("masked: " ^ still ^ " " ^ bool given ^ ", " ^ !between ^ ", " ^ !said) end

(* one that ended: nothing, though its struct is another fiber's now *)
val () =
  let
    val (f, _) = apart (fn () => "over")
    val () = Fiber.drain ()
    val (_, said) = apart (fn () => (Fiber.yield (); "yielded"))
    val () = Fiber.interrupt f
    val () = Fiber.drain ()
    val () = Fiber.interrupt f
  in say ("ended: " ^ !said) end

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
