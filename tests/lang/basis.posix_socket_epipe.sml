(* Posix.IO.writeVec and a BinIO writer on a socket whose peer has gone: the
   write fails with OS.SysErr (EPIPE, or ECONNRESET where the system says
   so) instead of SIGPIPE ending the program (F4 of docs/plans/lib/net.md).
   A pipe keeps the signal, as a program writing to `head` expects. *)
val (a, b) : Socket.active UnixSock.stream_sock * Socket.active UnixSock.stream_sock = UnixSock.Strm.socketPair ()
val fd = valOf (Posix.FileSys.iodToFD (Socket.ioDesc a))
val () = Socket.close b
val connreset = valOf (OS.syserror "connreset")
fun failure f =
  (ignore (f ()); "no failure")
  handle OS.SysErr (_, SOME e) =>
           if e = Posix.Error.pipe orelse e = connreset then "OS.SysErr, the peer gone" else "OS.SysErr " ^ OS.errorName e
       | IO.Io {cause = OS.SysErr (_, SOME e), ...} =>
           if e = Posix.Error.pipe orelse e = connreset then "IO.Io, the peer gone" else "IO.Io " ^ OS.errorName e
val bytes = Word8VectorSlice.full (Byte.stringToBytes "to nobody")
(* the first write may go before the system has seen the end (Windows) *)
fun writes 0 = ()
  | writes n = (ignore (Posix.IO.writeVec (fd, bytes)); OS.Process.sleep (Time.fromMilliseconds 10); writes (n - 1))
val () = print ("writeVec, at the latest the tenth: " ^ failure (fn () => writes 10) ^ "\n")
val () = print ("writeVec again: " ^ failure (fn () => Posix.IO.writeVec (fd, bytes)) ^ "\n")
val writer = Posix.IO.mkBinWriter {fd = fd, name = "socket", appendMode = false, initBlkMode = true, chunkSize = 4096}
val out = BinIO.mkOutstream (BinIO.StreamIO.mkOutstream (writer, IO.NO_BUF))
val () = print ("BinIO.output: " ^ failure (fn () => BinIO.output (out, Byte.stringToBytes "still nobody")) ^ "\n")
val () = print "still running\n"
