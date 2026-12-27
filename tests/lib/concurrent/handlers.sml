(* libraries: concurrent/lock concurrent/sync concurrent/scope *)
(* A handler that masks the interrupt first, as LOCK has it at `mask`, where one
   waits as it begins (tests/runner/concurrent.sml, `handlers`). `stopped` sends
   one to this fiber, which catches the user's, and raises an exception before
   the fiber comes to a poll: the interrupt is raised at the first poll after
   that. A line is PASS where that is after the mask, so that the handler did
   what it is there for, and FAIL where it left the handler before. Compiled at
   -O0 each is FAIL. *)
exception Stop
val _ = Runtime.catchInterrupt ()
val me = Fiber.self ()
fun stopped () = (Fiber.interrupt me; raise Stop)
fun cut f = f () handle SML90.Interrupt => ()
fun says (what, b) = print ((if b then "PASS" else "FAIL") ^ " handlers/" ^ what ^ "\n")

(* a handler of the program's *)
val masked = ref false
val () = cut (fn () => stopped () handle Stop => (ignore (Lock.mask ()); masked := true; Lock.unmask false))
val () = says ("masked", !masked)

(* those of the libraries: the mutex is let go *)
val mutex = Mutex.new ()
val () = cut (fn () => Mutex.protect (mutex, stopped))
val () = says ("mutex", Mutex.tryLock mutex)

(* the value is put back *)
val full = MVar.new 1
val () = cut (fn () => MVar.modify (full, fn _ => stopped ()))
val () = says ("mvar", MVar.tryTake full = SOME 1)

(* the scope's fiber is over *)
val over = ref false
fun waits () = ((Fiber.yield (); Fiber.yield ()) handle SML90.Interrupt => (); over := true)
val () = cut (fn () => Scope.run (fn s => (Scope.fork (s, waits); Fiber.yield (); stopped ())))
val () = says ("scope", !over)
