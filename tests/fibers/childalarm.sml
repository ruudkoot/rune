(* An alarm in the child of a fork, whose parent has spawned fibers
   (runtime/fiber.c, fiber_alarm): it interrupts the child's one fiber where
   that computes as where it waits, though the child has spawned nothing, and
   ends the child where that catches no interrupt. A child that it does not
   reach is ended by its parent. *)
structure P = Posix.Process
val () = ignore (Fiber.spawn (fn () => ()))
val () = Fiber.yield ()
fun spin n = if n < 0 then "WRONG" else spin ((n + 1) mod 1000003)
fun sleeps () = (OS.Process.sleep (Time.fromSeconds 100000); "slept")
val interrupted = 0w5 : Word8.word
fun how P.W_EXITED = "goes on"
  | how (P.W_EXITSTATUS w) = if w = interrupted then "interrupted" else "exits with " ^ Word8.toString w
  | how (P.W_SIGNALED s) = if s = Posix.Signal.alrm then "ended by the alarm" else "ended by its parent"
  | how (P.W_STOPPED _) = "stopped"
fun ended (pid, until) =
  case P.waitpid_nh (P.W_CHILD pid, []) of
    SOME (_, s) => how s
  | NONE =>
      if Time.< (Runtime.clock (), until) then (OS.Process.sleep (Time.fromMilliseconds 20); ended (pid, until))
      else (P.kill (P.K_PROC pid, Posix.Signal.kill); how (#2 (P.waitpid (P.W_CHILD pid, []))))
(* children that are there at once, each a second *)
fun child (what, catches, f) =
  case P.fork () of
    NONE =>
      (if catches then ignore (Runtime.catchInterrupt ()) else ();
       ignore (P.alarm (Time.fromSeconds 1));
       (ignore (f ()); P.exit 0w0) handle SML90.Interrupt => P.exit interrupted)
  | SOME pid => (what, pid)
val children =
  [child ("computes", false, fn () => spin 0),
   child ("sleeps", false, sleeps),
   child ("computes, and catches", true, fn () => spin 0),
   child ("sleeps, and catches", true, sleeps),
   child ("spawns, and catches", true, fn () => (ignore (Fiber.spawn (fn () => ignore (sleeps ()))); spin 0))]
val until = Time.+ (Runtime.clock (), Time.fromSeconds 60)
val () = List.app (fn (what, pid) => print (what ^ ": " ^ ended (pid, until) ^ "\n")) children
