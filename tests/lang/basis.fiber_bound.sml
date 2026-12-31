(* Fiber.bound: a fiber on one thread, which a program sees of no value of its
   own: what it gives, what it raises, and what is refused. *)
fun line s = print (s ^ "\n")
fun why f = (ignore (f ()); "no exception") handle Fail s => s | Subscript => "Subscript"
val () = line (Fiber.bound (Fiber.Main, fn () => "on the first"))
val () = line (Fiber.bound (Fiber.Own, fn () => "on its own"))
(* the same place inside, and another *)
val () = line (Fiber.bound (Fiber.Own, fn () => Fiber.bound (Fiber.Own, fn () => "twice")))
val () = line (why (fn () => Fiber.bound (Fiber.Own, fn () => Fiber.bound (Fiber.Main, fn () => "NOT REACHED"))))
val () = line (why (fn () => Fiber.bound (Fiber.Main, fn () => Fiber.bound (Fiber.Own, fn () => "NOT REACHED"))))
(* an exception ends it *)
val () = line (why (fn () => Fiber.bound (Fiber.Main, fn () => raise Subscript)))
val () = line (Fiber.bound (Fiber.Own, fn () => "and then another"))
(* it is the fiber's: one that waits in it goes on in it, and a value that is
   there is taken *)
val () = line (Fiber.bound (Fiber.Own, fn () => let val w = Fiber.wait () in ignore (Fiber.unpark (w, "given")); Fiber.yield (); Fiber.park w end))
(* the program's exit from inside is an exit *)
val () = OS.Process.atExit (fn () => line "at the exit")
val () = Fiber.bound (Fiber.Main, fn () => OS.Process.exit OS.Process.success)
val () = line "NOT REACHED"
