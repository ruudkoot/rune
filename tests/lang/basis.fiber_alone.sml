(* Fiber: what a fiber sees that is alone, which every VM answers alike.
   Every wait is given its value before it is parked on. *)
fun line s = print (s ^ "\n")
fun why f = (f (); "no exception") handle Fail s => s

val me = Fiber.self ()
val () = line ("itself: " ^ Bool.toString (me = Fiber.self ()))
val () = (Fiber.yield (); line "yielded to nobody")

(* one wait, one value *)
val w = Fiber.wait ()
val a = Fiber.unpark (w, "the first")
val b = Fiber.unpark (w, "the second")
val () = line (Bool.toString a ^ ", " ^ Bool.toString b ^ ": " ^ Fiber.park w)
val () = line (why (fn () => ignore (Fiber.park w)))

(* a wait is over where its fiber begins another, whatever it was given *)
val old = Fiber.wait ()
val a = Fiber.unpark (old, 1.5)
val new = Fiber.wait ()
val () = line (Bool.toString a ^ ", " ^ Bool.toString (Fiber.unpark (old, 2.5)))
val () = line (why (fn () => ignore (Fiber.park old)))
val () = line (Bool.toString (Fiber.unpark (new, #"n")) ^ ": " ^ str (Fiber.park new))

(* waits that are over, and one in a wait, through collections *)
val overs = List.tabulate (100, fn i => let val w = Fiber.wait () in ignore (Fiber.unpark (w, i)); w end)
val () = Runtime.collect ()
val w = Fiber.wait ()
val _ = Fiber.unpark (w, (overs, fn x => x * 2.0))
val () = Runtime.collect ()
val () = line (Int.toString (length (List.filter (fn w => Fiber.unpark (w, 0)) (#1 (Fiber.park w)))) ^ " of a hundred take another")

(* a value of each type under a key of its own *)
val number : int Fiber.key = Fiber.key ()
val function : (int -> int) Fiber.key = Fiber.key ()
fun show NONE = "nothing"
  | show (SOME n) = Int.toString n
val () = line (show (Fiber.getLocal number))
val () = Fiber.setLocal (number, 1)
val () = Fiber.setLocal (function, fn x => x + valOf (Fiber.getLocal number))
val () = Fiber.setLocal (number, 41)
val () = Runtime.collect ()
val () = line (show (Fiber.getLocal number) ^ ", " ^ Int.toString (valOf (Fiber.getLocal function) 1))
val () = line (show (Fiber.getLocal (Fiber.key ())))
