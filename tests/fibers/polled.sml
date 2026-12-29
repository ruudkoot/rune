(* An interrupt that comes just as its fiber finds that what it was to wait
   for is there already. Among several workers the fiber is nobody's while it
   says that it parks, and who interrupts it then can tell no worker of it;
   where it does not park after all its own looks (runtime/fiber.c,
   parks_at_once). From there on it only computes, and comes to no wait that
   would tell it: it hears of the interrupt all the same, once each round. *)
val rounds = 2000
(* this fiber has an interrupt raised at any poll, and not only where it waits *)
val _ = (_prim "rt_interrupt_catch" : exn -> bool) SML90.Interrupt
val it = Fiber.self ()
val now : (int * unit Fiber.wait) Atomic.t = Atomic.new (0, Fiber.wait ())   (* the round, and its wait *)
val through = Atomic.new 0   (* the round whose interrupt was sent *)
val heard = ref 0 and late = ref 0

(* gives the wait its value and interrupts at once *)
fun gives last =
  let val (n, w) = Atomic.get now
  in
    if n = last then (Fiber.yield (); gives last)
    else if n < 0 then ()
    else (ignore (Fiber.unpark (w, ())); Fiber.interrupt it; Atomic.set (through, n); gives n)
  end
val _ = Fiber.spawn (fn () => gives 0)

fun burn 0 = () | burn k = burn (k - 1)
fun sent n = Atomic.get through = n
fun until n = if sent n then () else until n
(* long after it was sent, in which nothing is asked of the scheduler *)
fun computes till = if Time.< (Runtime.clock (), till) then computes till else ()
fun round n =
  if n > rounds then ()
  else
    let
      val w = Fiber.wait ()
      fun waits () = (burn (n mod 64); Fiber.park w; until n; computes (Time.+ (Runtime.clock (), Time.fromMilliseconds 200)); late := !late + 1)
      val () = (Atomic.set (now, (n, w)); waits ()) handle SML90.Interrupt => heard := !heard + 1
      fun rests () = if sent n then () else (Fiber.yield (); rests ())
    in rests (); (if !late > 3 then () else round (n + 1)) end
val () = round 1
val () = Atomic.set (now, (~1, Fiber.wait ()))
val () = print (Int.toString (!heard) ^ " heard, " ^ Int.toString (!late) ^ " late\n")
