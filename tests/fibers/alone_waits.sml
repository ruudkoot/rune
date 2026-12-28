(* The first fiber waits for ever before the program has spawned another, when
   of several workers its own is the only one that runs: no fiber can run, and
   the program is told so as it is on one worker. By itself with the argument
   "first"; and else in the child of a fork, where the other workers begin
   again with the child's first spawn: of a parent that has spawned none yet,
   and of one whose workers all run. *)
structure P = Posix.Process
fun waits () = Fiber.park (Fiber.wait ()) : unit
fun how P.W_EXITED = "exited" | how (P.W_EXITSTATUS w) = "exited " ^ Word8.toString w
  | how (P.W_SIGNALED s) = "by signal " ^ SysWord.toString (Posix.Signal.toWord s)
  | how (P.W_STOPPED s) = "stopped by " ^ SysWord.toString (Posix.Signal.toWord s)
(* how the child ends, for which ten seconds are enough *)
fun ends (pid, looks) =
  case P.waitpid_nh (P.W_CHILD pid, []) of
    SOME (_, s) => how s
  | NONE =>
      if looks = 0 then (P.kill (P.K_PROC pid, Posix.Signal.kill); ignore (P.waitpid (P.W_CHILD pid, [])); "does not end")
      else (OS.Process.sleep (Time.fromMilliseconds 10); ends (pid, looks - 1))
fun child () = case P.fork () of NONE => (waits (); "goes on") | SOME pid => ends (pid, 1000)
val () =
  case CommandLine.arguments () of
    ["first"] => (print "begins\n"; waits (); print "NOT REACHED\n")
  | _ =>
      let
        val () = print ("before a spawn: " ^ child () ^ "\n")
        val w = Fiber.wait ()
        val _ = Fiber.spawn (fn () => ignore (Fiber.unpark (w, ())))
        val () = Fiber.park w
      in print ("after one: " ^ child () ^ "\n") end
