(* print is TextIO.print, which flushes: what a child prints into a pipe is
   there while the child waits at another pipe, and when it ends by
   Posix.Process.exit, which writes nothing; and what cannot be written raises
   Io. The program does not name TextIO, which is then not loaded. *)
structure P = Posix.Process
structure IO = Posix.IO
structure FS = Posix.FileSys

fun child (toChild, fromChild) =
  (ignore (IO.dup2 {old = #outfd fromChild, new = FS.stdout});
   IO.close (#outfd fromChild);
   print "first\n";
   (* (no read of the standard input, before which the VM writes what waits) *)
   ignore (IO.readVec (#infd toChild, 1));
   print "sec"; print "ond\n";
   P.exit 0w0)

fun parent (toChild, fromChild, pid) =
  let
    val () = IO.close (#outfd fromChild)
    val from = #infd fromChild
    val desc = OS.IO.pollIn (valOf (OS.IO.pollDesc (FS.fdToIOD from)))
    fun read () =
      case OS.IO.poll ([desc], SOME (Time.fromSeconds 20)) of
        [] => "nothing within 20 seconds\n"
      | _ => Byte.bytesToString (IO.readVec (from, 100))
    fun rest () = case read () of "" => "" | s => s ^ rest ()
    val first = read ()
    val () = ignore (IO.writeVec (#outfd toChild, Word8VectorSlice.full (Byte.stringToBytes "x")))
    (* the child is over before the rest is read, so that the program does the
       same however the pipe had it (its counts are compared) *)
    val _ = P.waitpid (P.W_CHILD pid, [])
    val last = rest ()
  in print first; print last end

val () =
  let val toChild = IO.pipe () and fromChild = IO.pipe ()
  in case P.fork () of NONE => child (toChild, fromChild) | SOME pid => parent (toChild, fromChild, pid) end

(* a child with no standard output *)
val () =
  case P.fork () of
    NONE => (IO.close FS.stdout; (print "never\n"; P.exit 0w1) handle _ => P.exit 0w2)
  | SOME pid =>
      print (case P.waitpid (P.W_CHILD pid, []) of
               (_, P.W_EXITSTATUS 0w2) => "no standard output: an exception\n"
             | _ => "no standard output: nothing is said of it\n")
