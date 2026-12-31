(* An uncaught exception loses nothing that the program wrote: not what a
   stream on a file holds, not what waits for the standard output, not what a
   stream over a writer of the program's own holds. The actions of atExit do
   not run. The same of the ends in order, whose actions run. *)
val names = ["text", "bytes", "own"]
fun file n = "rt.exn.uncaught_flushes." ^ n ^ ".tmp"
fun child how =
  let
    val text = TextIO.openOut (file "text")
    val bytes = BinIO.openOut (file "bytes")
    val under = TextIO.openOut (file "own")
    val writer =
      TextPrimIO.WR {name = "own", chunkSize = 1000,
                     writeVec = SOME (fn sl => (TextIO.output (under, "<" ^ CharVectorSlice.vector sl ^ ">"); CharVectorSlice.length sl)),
                     writeArr = NONE, writeVecNB = NONE, writeArrNB = NONE, block = NONE, canOutput = NONE,
                     getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE, close = fn () => (), ioDesc = NONE}
    (* a writer that fails stops none of the others *)
    val broken =
      TextPrimIO.WR {name = "broken", chunkSize = 1000, writeVec = SOME (fn _ => raise Fail "broken"),
                     writeArr = NONE, writeVecNB = NONE, writeArrNB = NONE, block = NONE, canOutput = NONE,
                     getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE, close = fn () => (), ioDesc = NONE}
    fun stream w = TextIO.mkOutstream (TextIO.StreamIO.mkOutstream (w, IO.BLOCK_BUF))
    val own = stream writer
    val () = TextIO.output (stream broken, "lost")
    fun deep 0 = raise Fail "nobody handles this" | deep n = 1 + deep (n - 1)
  in
    OS.Process.atExit (fn () => print "  an action ran\n");
    TextIO.output (text, "a line and 5,000 characters:\n");
    TextIO.output (text, String.implode (List.tabulate (5000, fn _ => #"x")));
    TextIO.output (text, "\nthe last line");
    BinIO.output (bytes, Byte.stringToBytes "bytes");
    BinIO.output1 (bytes, 0w33);
    TextIO.output (own, "own");
    TextIO.output (TextIO.stdOut, "  child ");
    print (how ^ "\n");
    case how of
      "raises" => print (Int.toString (deep 1000))
    | "exits" => OS.Process.exit OS.Process.failure
    | _ => ()
  end
fun contents n = let val i = TextIO.openIn (file n) in TextIO.inputAll i before TextIO.closeIn i end
fun try how =
  (print (how ^ ":\n");
   case Posix.Process.fork () of
     NONE => (child how; OS.Process.exit OS.Process.success)
   | SOME pid =>
       let
         val (_, status) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
         val text = contents "text"
       in
         print ("  status " ^ (case status of
                                 Posix.Process.W_EXITED => "0"
                               | Posix.Process.W_EXITSTATUS w => Int.toString (Word8.toInt w)
                               | _ => "?") ^ "\n");
         print ("  text " ^ Int.toString (size text) ^ ", its end \"" ^ String.extract (text, size text - 13, NONE) ^ "\"\n");
         print ("  bytes " ^ contents "bytes" ^ ", own " ^ contents "own" ^ "\n")
       end)
val () = List.app try ["raises", "exits", "ends"]
val () = List.app (OS.FileSys.remove o file) names
