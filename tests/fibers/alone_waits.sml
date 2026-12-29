(* The first fiber waits for ever before the program has spawned another, when
   of several workers its own is the only one that runs: no fiber can run, and
   the program is told so as it is on one worker. By itself with the argument
   "first"; and else in the child of a fork, where the other workers begin
   again with the child's first spawn: of a parent that has spawned none yet,
   and of one whose workers all run. And it waits for ever once all others have
   ended, some of them after a sleep, so that whichever worker is the last to
   have none has to say so: with the argument "last", and in a child. That
   may be the thread of a fiber that has one of its own ("bound", "bounds").
   And a lock that a fiber of the child's has is not free there: it is named by
   its fiber's number, and those of the parent's fibers are nobody's in the child. *)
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
fun others () =
  List.app (fn i => ignore (Fiber.spawn (fn () => if i mod 3 = 0 then OS.Process.sleep (Time.fromMilliseconds (IntInf.fromInt i)) else Fiber.yield ())))
           (List.tabulate (20, fn i => i))
fun child before' = case P.fork () of NONE => (before' (); waits (); "goes on") | SOME pid => ends (pid, 1000)
fun locked () =
  let
    val l = ref 0 and has = Fiber.wait ()
    val _ = Fiber.spawn (fn () =>
      ((_prim "lock_take" : int ref * (exn * exn) -> unit) (l, (Fail "alone", Fail "its own"));
       ignore (Fiber.unpark (has, ()));
       waits ()))
  in Fiber.park has; if (_prim "lock_try" : int ref -> bool) l then P.exit 0w1 else P.exit 0w0 end
val () =
  case CommandLine.arguments () of
    ["first"] => (print "begins\n"; waits (); print "NOT REACHED\n")
  | ["last"] => (print "begins\n"; others (); waits (); print "NOT REACHED\n")
  | ["bound"] => (print "begins\n"; others (); Fiber.bound (Fiber.Own, waits); print "NOT REACHED\n")
  | ["bounds"] =>
      (print "begins\n";
       List.app (fn p => ignore (Fiber.spawn (fn () => Fiber.bound (p, fn () => (others (); waits ()))))) [Fiber.Own, Fiber.Main, Fiber.Own];
       waits (); print "NOT REACHED\n")
  | _ =>
      let
        val () = print ("before a spawn: " ^ child (fn () => ()) ^ "\n")
        val w = Fiber.wait ()
        val _ = Fiber.spawn (fn () => ignore (Fiber.unpark (w, ())))
        val () = Fiber.park w
        val () = print ("after one: " ^ child (fn () => ()) ^ "\n")
        val () = print ("after others of its own: " ^ child others ^ "\n")
        val _ = Fiber.spawn (fn () => ())   (* (so that the worker which forks has numbers left) *)
      in print ("a lock of a fiber of its own: " ^ child locked ^ "\n") end
