(* The user's interrupt, caught, ends a sleep of a program of one fiber and is
   raised there (Runtime.catchInterrupt; docs/runtime.md, Interrupts): of
   OS.Process.sleep and of Posix.Process.sleep, which wait for 20 s. A process
   of Windows cannot interrupt another, whose kill ends it, so there the program
   prints what it checks on POSIX without waiting. *)
structure P = Posix.Process
val windows = List.exists (fn (k, v) => k = "sysname" andalso v = "Windows") (Posix.ProcEnv.uname ())
val _ = Runtime.catchInterrupt ()
val parent = Posix.ProcEnv.getpid ()

fun interrupted (name, sleep) =
  let
    val result =
      if windows then "interrupted"
      else
        case P.fork () of
          NONE => (sleep (Time.fromMilliseconds 100); P.kill (P.K_PROC parent, Posix.Signal.int); P.exit 0w0)
        | SOME child =>
            ((sleep (Time.fromSeconds 20); "slept on") handle SML90.Interrupt => "interrupted")
            before ignore (P.waitpid (P.W_CHILD child, []))
  in print (name ^ ": " ^ result ^ "\n") end

val () = interrupted ("OS.Process.sleep", OS.Process.sleep)
val () = interrupted ("Posix.Process.sleep", ignore o P.sleep)
val () = print ("a sleep to its end leaves " ^ Time.toString (P.sleep (Time.fromMilliseconds 2)) ^ "\n")
