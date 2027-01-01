(* A prompt that waits in stdOut is seen before the read of its answer waits: a
   child whose standard input and output are pipes asks, and its parent
   answers what it has read. A child that kept its question would never have
   the answer, so the parent waits for 20 seconds and no longer. *)
structure P = Posix.Process
structure IO = Posix.IO
structure FS = Posix.FileSys

fun ask s = TextIO.output (TextIO.stdOut, s)
fun child (toChild, fromChild) =
  (ignore (IO.dup2 {old = #infd toChild, new = FS.stdin});
   ignore (IO.dup2 {old = #outfd fromChild, new = FS.stdout});
   List.app IO.close [#infd toChild, #outfd toChild, #infd fromChild, #outfd fromChild];
   (* a line, by inputLine *)
   ask "name? ";
   (case TextIO.inputLine TextIO.stdIn of
      SOME name => print ("hello " ^ name)
    | NONE => print "no name\n");
   (* what waits is a stream's too, and more than one piece; a character *)
   print "again"; ask "? ";
   (case TextIO.input1 TextIO.stdIn of
      SOME c => print ("it was " ^ str c ^ "\n")
    | NONE => print "no character\n");
   (* all there is *)
   ignore (TextIO.inputLine TextIO.stdIn);
   ask "and the rest? ";
   print ("of " ^ Int.toString (size (TextIO.inputAll TextIO.stdIn)) ^ " characters\n");
   TextIO.flushOut TextIO.stdOut;
   Posix.Process.exit 0w0   (* (which writes no line of --count) *))

fun parent (toChild, fromChild, pid) =
  let
    val () = List.app IO.close [#infd toChild, #outfd fromChild]
    val from = #infd fromChild and to = #outfd toChild
    val desc = OS.IO.pollIn (valOf (OS.IO.pollDesc (FS.fdToIOD from)))
    (* what comes until it ends in s, a character at a time, so that the program
       does the same however the pipe has it (its counts are compared) *)
    fun until s =
      let
        fun more got =
          if String.isSuffix s got then got
          else
            case OS.IO.poll ([desc], SOME (Time.fromSeconds 20)) of
              [] => got ^ "<nothing more within 20 seconds>"
            | _ => case Byte.bytesToString (IO.readVec (from, 1)) of "" => got ^ "<the end>" | t => more (got ^ t)
      in more "" end
    fun answer s = ignore (IO.writeVec (to, Word8VectorSlice.full (Byte.stringToBytes s)))
    val first = until "name? "
    val () = answer "Ada\n"
    val second = until "again? "
    val () = answer "y\n"
    val third = until "rest? "
    val () = answer "one\ntwo\n"
    val () = IO.close to
    val last = until "characters\n"
  in
    ignore (P.waitpid (P.W_CHILD pid, []));
    IO.close from;
    List.app (fn s => print (String.toString s ^ "\n")) [first, second, third, last]
  end

val () =
  let val toChild = IO.pipe () and fromChild = IO.pipe ()
  in case P.fork () of NONE => child (toChild, fromChild) | SOME pid => parent (toChild, fromChild, pid) end
