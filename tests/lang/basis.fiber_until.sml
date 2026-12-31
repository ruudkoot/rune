(* Fiber.parkUntil: a park that a time ends, for a fiber that is alone, which
   every VM answers alike. *)
fun line s = print (s ^ "\n")
fun why f = (f (); "no exception") handle Fail s => s
fun show NONE = "nothing"
  | show (SOME s) = s
fun after ms = Time.+ (Runtime.clock (), Time.fromMilliseconds ms)

(* a value that is there is taken, whatever the time *)
val w = Fiber.wait ()
val _ = Fiber.unpark (w, "early")
val () = line (show (Fiber.parkUntil (w, after 60000)))
val w = Fiber.wait ()
val _ = Fiber.unpark (w, "before a time that is past")
val () = line (show (Fiber.parkUntil (w, Time.zeroTime)))

(* the time ends the wait: nobody gives it a value, nor is it parked on *)
val w : string Fiber.wait = Fiber.wait ()
val until = after 30
val got = Fiber.parkUntil (w, until)
val () = line (show got ^ ", " ^ (if Time.>= (Runtime.clock (), until) then "in time" else "too early"))
val () = line (Bool.toString (Fiber.unpark (w, "late")))
val () = line (why (fn () => ignore (Fiber.park w)))
val () = line (why (fn () => ignore (Fiber.parkUntil (w, until))))

(* and the fiber's next is another *)
val w = Fiber.wait ()
val a = Fiber.unpark (w, "the next")
val () = line (Bool.toString a ^ ": " ^ Fiber.park w)
val () = line (show (Fiber.parkUntil (Fiber.wait (), Runtime.clock ())))
