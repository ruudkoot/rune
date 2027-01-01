(* print, a stream on the standard output that is not flushed, and print again:
   what each writes comes in the order of the calls. A child writes into a
   pipe, which its parent reads: after each print all that was written before
   is there. *)
structure P = Posix.Process
structure IO = Posix.IO
structure FS = Posix.FileSys

val output = fn s => TextIO.output (TextIO.stdOut, s)
val asked = IO.pipe () and told = IO.pipe ()
fun wait () = ignore (IO.readVec (#infd asked, 1))
fun child () =
  (ignore (IO.dup2 {old = #outfd told, new = FS.stdout});
   print "1 "; wait ();
   output "2 "; print "3 "; wait ();
   output "4 "; TextIO.output1 (TextIO.stdOut, #"5"); output " "; print ""; wait ();
   print "6 "; output "7"; print "\n"; output "8, at the end\n";
   OS.Process.exit OS.Process.success)
fun parent pid =
  let
    val () = IO.close (#outfd told)
    val desc = OS.IO.pollIn (valOf (OS.IO.pollDesc (FS.fdToIOD (#infd told))))
    fun read () =
      case OS.IO.poll ([desc], SOME (Time.fromSeconds 20)) of
        [] => "nothing within 20 seconds"
      | _ => Byte.bytesToString (IO.readVec (#infd told, 100))
    fun next () = ignore (IO.writeVec (#outfd asked, Word8VectorSlice.full (Byte.stringToBytes "x")))
    fun rest () = case read () of "" => "" | s => s ^ rest ()
    val a = read () val () = next ()
    val b = read () val () = next ()
    val c = read () val () = next ()
    (* the child is over before the rest is read, so that the program does the
       same however the pipe had it (its counts are compared) *)
    val _ = P.waitpid (P.W_CHILD pid, [])
    val d = rest ()
  in List.app (fn s => print (String.toString s ^ "\n")) [a, b, c, d] end
val () = case P.fork () of NONE => child () | SOME pid => parent pid
