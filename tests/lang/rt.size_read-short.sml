(* A read's count is the most the caller takes, not what it asks the heap
   for (docs/runtime.md, What a program may have): under --heap-limit (its
   .vmargs: 4 MiB) a count of 50,000,000 bytes, more than the heap may
   hold, gives what a short file, a pipe or a socket has, through every
   layer that reads: a stream's inputN, a reader's readVec, Posix.IO.readVec,
   a socket's recvVec. *)
val huge = 50000000
val text = CharVector.tabulate (10000, fn i => Char.chr (97 + i mod 26))
val path = OS.FileSys.tmpName ()
val () = let val out = BinIO.openOut path in BinIO.output (out, Byte.stringToBytes text); BinIO.closeOut out end
fun report (what, got) =
  print (what ^ ": " ^ Int.toString (size got) ^ " " ^ Bool.toString (String.isPrefix got text) ^ "\n")
fun tried what f = report (what, f ()) handle Size => print (what ^ ": Size\n")

val () = tried "BinIO.inputN" (fn () =>
  let val f = BinIO.openIn path in Byte.bytesToString (BinIO.inputN (f, huge)) before BinIO.closeIn f end)
val () = tried "TextIO.inputN" (fn () =>
  let val f = TextIO.openIn path in TextIO.inputN (f, huge) before TextIO.closeIn f end)
val () = tried "TextIO.inputAll" (fn () =>
  let val f = TextIO.openIn path in TextIO.inputAll f before TextIO.closeIn f end)
val () = tried "BinPrimIO readVec" (fn () =>
  case BinIO.StreamIO.getReader (BinIO.getInstream (BinIO.openIn path)) of
    (BinPrimIO.RD {readVec = SOME readVec, close, ...}, _) =>
      let val first = readVec huge val second = readVec huge
      in close (); Byte.bytesToString first ^ Byte.bytesToString second end
  | _ => "no readVec")
val () = tried "TextPrimIO readVec" (fn () =>
  case TextIO.StreamIO.getReader (TextIO.getInstream (TextIO.openIn path)) of
    (TextPrimIO.RD {readVec = SOME readVec, close, ...}, _) => readVec huge before close ()
  | _ => "no readVec")
val () = tried "Posix.IO.readVec" (fn () =>
  let val fd = Posix.FileSys.openf (path, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
  in Byte.bytesToString (Posix.IO.readVec (fd, huge)) before Posix.IO.close fd end)
val () = tried "a pipe" (fn () =>
  let
    val {infd, outfd} = Posix.IO.pipe ()
    val _ = Posix.IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes (String.substring (text, 0, 1000))))
    val () = Posix.IO.close outfd
  in Byte.bytesToString (Posix.IO.readVec (infd, huge)) before Posix.IO.close infd end)
val () = OS.FileSys.remove path

val loopback = valOf (NetHostDB.fromString "127.0.0.1")
val () = tried "Socket.recvVec" (fn () =>
  let
    val server : Socket.passive INetSock.stream_sock = INetSock.TCP.socket ()
    val () = Socket.bind (server, INetSock.any 0)
    val () = Socket.listen (server, 1)
    val (_, port) = INetSock.fromAddr (Socket.Ctl.getSockName server)
    val client : Socket.active INetSock.stream_sock = INetSock.TCP.socket ()
    val () = Socket.connect (client, INetSock.toAddr (loopback, port))
    val (session, _) = Socket.accept server
    val _ = Socket.sendVec (client, Word8VectorSlice.full (Byte.stringToBytes (String.substring (text, 0, 1000))))
    val () = Socket.close client
    (* the bytes as they come, to the end *)
    fun all acc = let val v = Socket.recvVec (session, huge)
                  in if Word8Vector.length v = 0 then String.concat (rev acc) else all (Byte.bytesToString v :: acc) end
  in all [] before (Socket.close session; Socket.close server) end)
val () = tried "Socket.recvVecFrom" (fn () =>
  let
    val udp : INetSock.dgram_sock = INetSock.UDP.socket ()
    val () = Socket.bind (udp, INetSock.any 0)
    val (_, port) = INetSock.fromAddr (Socket.Ctl.getSockName udp)
    val () = Socket.sendVecTo (udp, INetSock.toAddr (loopback, port),
                               Word8VectorSlice.full (Byte.stringToBytes (String.substring (text, 0, 1000))))
  in Byte.bytesToString (#1 (Socket.recvVecFrom (udp, huge))) before Socket.close udp end)
