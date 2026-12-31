(* Fibers are made and end on every worker at once, each in the place of one
   that has ended, and are interrupted by their names at about the moment that
   they do: before it, or after, when that place is another's. The interrupt is
   for no other. Every maker has a fiber end and interrupts it, and then has one
   that nobody interrupts, which waits in every way there is; it goes on when
   both are over. *)
val makers = 4 and times = 20000
val wrong = Atomic.new 0 and made = Atomic.new 0
fun innocent over () =
  ((Fiber.yield ();
    let val w = Fiber.wait () in ignore (Fiber.spawn (fn () => ignore (Fiber.unpark (w, ())))); Fiber.park w end;
    Fiber.yield ()) handle SML90.Interrupt => ignore (Atomic.fetchAdd (wrong, 1));
   ignore (Atomic.fetchAdd (made, 1));
   ignore (Fiber.unpark (over, ())))
fun again (f, n) = if n = 0 then () else (Fiber.interrupt f; again (f, n - 1))
fun make (m, k) = if k = times then () else
  let
    val f = Fiber.spawn (fn () => if (m + k) mod 3 = 0 then Fiber.yield () handle SML90.Interrupt => () else ())
    val () = if k mod 2 = 0 then Fiber.yield () else ()
    val () = again (f, k mod 30)
    val over = Fiber.wait ()
    val _ = Fiber.spawn (innocent over)
    val () = again (f, 30 - k mod 30)
  in Fiber.park over; make (m, k + 1) end
val left = Atomic.new makers and all : unit Fiber.wait = Fiber.wait ()
val () = List.app (fn m => ignore (Fiber.spawn (fn () => (make (m, 0); if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ()))))
                  (List.tabulate (makers, fn m => m))
val () = Fiber.park all
val () = print (Int.toString (Atomic.get made) ^ " made, " ^ Int.toString (Atomic.get wrong) ^ " of them interrupted\n")
