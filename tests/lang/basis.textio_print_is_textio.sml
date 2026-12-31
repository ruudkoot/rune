(* The print of the top level is TextIO.print: it writes to whatever
   TextIO.stdOut is, flushes it, and raises Io where that is closed. *)
val written = ref ([] : string list)
val own = TextPrimIO.WR {name = "own", chunkSize = 1024,
                         writeVec = SOME (fn sl => (written := CharVectorSlice.vector sl :: !written; CharVectorSlice.length sl)),
                         writeArr = NONE, writeVecNB = NONE, writeArrNB = NONE, block = NONE, canOutput = NONE,
                         getPos = NONE, setPos = NONE, endPos = NONE, verifyPos = NONE,
                         close = fn () => (), ioDesc = NONE}
val found = TextIO.getOutstream TextIO.stdOut
val () = TextIO.setOutstream (TextIO.stdOut, TextIO.StreamIO.mkOutstream (own, IO.BLOCK_BUF))
val () = print "one"
val () = TextIO.output (TextIO.stdOut, "two ")
val () = print "three"
val inOwn = List.rev (!written)
val () = TextIO.closeOut TextIO.stdOut
val closed =
  (print "four"; "no exception")
  handle IO.Io {name, function, cause = IO.ClosedStream} => "Io of " ^ name ^ ", " ^ function ^ ": ClosedStream"
val () = TextIO.setOutstream (TextIO.stdOut, found)
val () = List.app (fn s => print (s ^ "\n")) (inOwn @ [closed])
