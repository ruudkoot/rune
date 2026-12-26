(* what is given to a fiber that waits is of the type its wait is of *)
val w : int Fiber.wait = Fiber.wait ()
val _ = Fiber.spawn (fn () => ignore (Fiber.unpark (w, "one")))
val () = print (Int.toString (Fiber.park w))
