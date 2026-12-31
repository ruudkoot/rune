(* An action of OS.Process.atExit that calls exit: "Calls to exit do not
   return, but should cause the remainder of the functions registered with
   atExit to be executed." The program ends with the status of the last call,
   and what a stream over a writer of its own holds is flushed after all. *)
val out = TextIO.mkOutstream (TextIO.StreamIO.mkOutstream
  (TextPrimIO.WR {name = "own", chunkSize = 100, writeVec = SOME (fn s => (print ("written: " ^ CharVectorSlice.vector s); CharVectorSlice.length s)),
                  writeArr = NONE, writeVecNB = NONE, writeArrNB = NONE, block = NONE, canOutput = NONE,
                  getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE, close = fn () => (), ioDesc = NONE},
   IO.BLOCK_BUF))
val () = OS.Process.atExit (fn () => (print "first registered, last run\n"; TextIO.output (out, "held\n")))
val () = OS.Process.atExit (fn () => (print "exits with 7\n"; Unix.exit 0w7; print "not reached\n"))
val () = OS.Process.atExit (fn () => (print "exits with 5\n"; Unix.exit 0w5; print "not reached\n"))
val () = OS.Process.atExit (fn () => print "last registered, first run\n")
val () = print "main\n"
val () = OS.Process.exit OS.Process.success
