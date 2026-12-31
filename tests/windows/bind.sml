(* Fibers for every worker, and one on a thread of its own, which compute for
   three seconds: tests/windows/limits.c looks meanwhile where each thread is held
   (tests/runner/windowschecks.sml, limits; docs/runtime.md, Workers). *)
val until = Time.+ (Runtime.clock (), Time.fromSeconds 3)
fun compute () = if Time.< (Runtime.clock (), until) then compute () else ()
val () = List.app (fn _ => ignore (Fiber.spawn compute)) (List.tabulate (4 * Fiber.workers (), fn i => i))
val () = Fiber.bound (Fiber.Own, compute)
