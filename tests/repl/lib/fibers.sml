(* For tests/repl/fibers.in: a function that is stepped, and one that other
   fibers run meanwhile. *)
fun other n =
  let
    val a = n + 1
    val b = a * 2
    val () = print ("another: " ^ Int.toString b ^ "\n")
    val () = Fiber.yield ()
  in
    b + 1
  end
fun mine x =
  let
    val a = x + 1
    val () = Fiber.yield ()
    val b = a * 2
    val () = Fiber.yield ()
    val c = b + 1
  in
    a + b + c
  end
