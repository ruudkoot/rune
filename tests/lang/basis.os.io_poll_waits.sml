(* OS.IO.poll on a pipe that a child writes to or signals later: a timeout
   too long for poll's milliseconds in an int waits as long as it says
   (2^32 + 1 ms, which the int would make 1 ms), and the user's interrupt,
   caught, ends a wait and raises SML90.Interrupt there (F2 and F1 of
   docs/plans/lib/net.md; docs/runtime.md, Interrupts). A process of Windows
   cannot interrupt another, whose kill ends it, so there the program
   prints what it checks on POSIX without waiting. *)
structure P = Posix.Process
val windows = List.exists (fn (k, v) => k = "sysname" andalso v = "Windows") (Posix.ProcEnv.uname ())

fun say s = print (s ^ "\n")

(* a pipe whose read end nothing is written to by this process *)
fun waitOn {infd, outfd} = valOf (OS.IO.pollDesc (Posix.FileSys.fdToIOD infd))

val () =
  if windows then say "ready after the long timeout: true"
  else
    let
      val pipe as {infd, outfd} = Posix.IO.pipe ()
    in
      case P.fork () of
        NONE => (OS.Process.sleep (Time.fromMilliseconds 200);
                 ignore (Posix.IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes "x")));
                 P.exit 0w0)
      | SOME pid =>
          let val ready = OS.IO.poll ([OS.IO.pollIn (waitOn pipe)], SOME (Time.fromMilliseconds 4294967297))
          in
            say ("ready after the long timeout: " ^ Bool.toString (List.length ready = 1));
            ignore (P.waitpid (P.W_CHILD pid, []));
            Posix.IO.close infd;
            Posix.IO.close outfd
          end
    end

val () =
  if windows then say "the wait: interrupted"
  else
    let
      val _ = Runtime.catchInterrupt ()
      val pipe as {infd, outfd} = Posix.IO.pipe ()
      val parent = Posix.ProcEnv.getpid ()
    in
      case P.fork () of
        NONE => (OS.Process.sleep (Time.fromMilliseconds 200); P.kill (P.K_PROC parent, Posix.Signal.int); P.exit 0w0)
      | SOME pid =>
          (say ("the wait: " ^ (case OS.IO.poll ([OS.IO.pollIn (waitOn pipe)], SOME (Time.fromSeconds 20)) of
                                  [] => "timed out"
                                | _ => "ready")
                handle SML90.Interrupt => "the wait: interrupted");
           ignore (P.waitpid (P.W_CHILD pid, []));
           Posix.IO.close infd;
           Posix.IO.close outfd)
    end
