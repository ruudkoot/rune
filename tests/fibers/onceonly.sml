(* The user's interrupt, sent again and again, each time for another fiber,
   which has just asked for it: every one is raised in its fiber once. Whichever
   worker finds it gives it to that fiber, which may see it for itself at that
   moment; and the fiber that had the one before is ending as the next asks. An
   interrupt that is left over as its fiber ends, or that nobody catches then,
   ends the program (docs/runtime.md, Interrupts). *)
structure P = Posix
val me = P.ProcEnv.getpid ()
fun once _ =
  let
    val asked = Atomic.new false and had = Atomic.new false
    fun until c = if Atomic.get c then () else (Fiber.yield (); until c)
    fun runs () = runs ()
    fun catches () = (ignore (Runtime.catchInterrupt ()); Atomic.set (asked, true); runs ()) handle SML90.Interrupt => Atomic.set (had, true)
  in
    ignore (Fiber.spawn catches);
    until asked;
    P.Process.kill (P.Process.K_PROC me, P.Signal.int);
    until had
  end
(* one worker comes to the next fiber as a turn ends *)
val () = List.app once (List.tabulate (if Fiber.workers () > 1 then 2000 else 20, fn i => i))
val () = print "every interrupt was raised once\n"
