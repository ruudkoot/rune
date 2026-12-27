(* An image whose fiber somebody has written over (runtime/image.c,
   fiber_sound): what it is known by, the wait it has begun and what is to be
   done at its end are looked at before anything reads them as such. The
   runner finds the place in the image by the fiber's own value, a number
   that is nowhere else, and writes there (tests/runner/fibers.sml, damaged). *)
val me = Fiber.self ()
fun number (0, n) = n | number (k, n) = number (k - 1, 10 * n + k)
val () = (_prim "fiber_local_set" : int -> unit) (number (9, 0))   (* 987654321 *)
val given : string Fiber.wait = Fiber.wait ()
val _ = Fiber.unpark (given, "given")
val () =
  case Runtime.save "damaged.img" of
    Runtime.Saved => print "saved\n"
  | Runtime.Restored => print ("restored, " ^ Bool.toString (me = Fiber.self ()) ^ ", " ^ Fiber.park given ^ "\n")
