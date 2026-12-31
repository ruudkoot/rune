(* Used by a fiber of uses.in: a declaration that waits, as it runs, for a
   fiber that uses a file *)
val waited =
  let
    val w = Fiber.wait ()
  in
    ignore (Fiber.spawn (fn () => (use "tests/repl/together/answer.sml"; ignore (Fiber.unpark (w, "answered")))));
    Fiber.park w
  end;
val waits = waited ^ " by " ^ Int.toString answer;
