(* All who may end a wait, at once: two that give it a value, one that
   interrupts its fiber, the time until which that waits, and the fiber, which
   may leave it for another. Whoever ends it, one does: what the fiber got is
   what one of the two gave, who alone was told that it was taken; where it got
   nothing, both were told that the wait was over, but where the fiber had left
   it before it looked. *)
val rounds = 3000
val wrong = Atomic.new 0
fun check b = if b then () else ignore (Atomic.fetchAdd (wrong, 1))

(* the round that goes on: its number, its wait, and who is through with it *)
type round = {n : int, wait : int Fiber.wait}
val now : round option Atomic.t = Atomic.new NONE
val said = Atomic.Array.array (2, false)
val through = Atomic.new 0
val it = Fiber.self ()
fun helper what =
  let
    fun go last =
      case Atomic.get now of
        SOME {n, wait} => if n = ~1 then () else if n = last then (Fiber.yield (); go last) else (what (n, wait); ignore (Atomic.fetchAdd (through, 1)); go n)
      | NONE => (Fiber.yield (); go last)
  in Fiber.spawn (fn () => go 0) end
fun giver i = helper (fn (n, wait) => (if n mod 5 = i then Fiber.yield () else (); Atomic.Array.set (said, i, Fiber.unpark (wait, 2 * n + i))))
val _ = List.app (ignore o giver) [0, 1]
val _ = helper (fn (n, _) => if n mod 3 = 0 then (if n mod 2 = 0 then Fiber.yield () else (); Fiber.interrupt it) else ())

fun helped () = if Atomic.get through = 3 then () else (Fiber.yield () handle SML90.Interrupt => (); helped ())
(* an interrupt that came after that, of which nothing is to be left to the next *)
fun drained () = ignore (Fiber.parkUntil (Fiber.wait () : unit Fiber.wait, Time.zeroTime)) handle SML90.Interrupt => ()
datatype got = Value of int | Nothing | Left
fun waits (n, w) =
  (case n mod 4 of
     0 => Value (Fiber.park w)
   | 1 => (case Fiber.parkUntil (w, Time.+ (Runtime.clock (), Time.fromMicroseconds (Int.toLarge (n mod 7 * 20)))) of SOME v => Value v | NONE => Nothing)
   | 2 => (ignore (Fiber.wait () : unit Fiber.wait); Left)
   | _ => (Fiber.yield (); Value (Fiber.park w))) handle SML90.Interrupt => Nothing
fun round n =
  if n > rounds then ()
  else
    let
      val w = Fiber.wait ()
      val () = (Atomic.Array.set (said, 0, false); Atomic.Array.set (said, 1, false); Atomic.set (through, 0); Atomic.set (now, SOME {n = n, wait = w}))
      val got = waits (n, w)
      val () = helped ()
      val (a, b) = (Atomic.Array.get (said, 0), Atomic.Array.get (said, 1))
    in
      check (not (a andalso b));
      (case got of Value v => check (v = 2 * n andalso a orelse v = 2 * n + 1 andalso b) | Nothing => check (n mod 4 = 3 orelse not (a orelse b)) | Left => ());
      drained ();
      round (n + 1)
    end
val () = round 1
val () = Atomic.set (now, SOME {n = ~1, wait = Fiber.wait ()})
val () = print (Int.toString rounds ^ " waits, " ^ Int.toString (Atomic.get wrong) ^ " ended otherwise than by one\n")
