(* Socket: every socket the Basis makes -- by socket, by socketPair and by
   accept -- is close-on-exec, so that a child the program starts does not
   inherit it (F3 of docs/plans/lib/net.md). *)
fun cloexec (iod : OS.IO.iodesc) =
  case Posix.FileSys.iodToFD iod of
    SOME fd => Posix.IO.FD.anySet (Posix.IO.FD.cloexec, Posix.IO.getfd fd)
  | NONE => false
fun say (what, iod) = print (what ^ ": " ^ Bool.toString (cloexec iod) ^ "\n")

val lo = valOf (NetHostDB.fromString "127.0.0.1")
val l : Socket.passive INetSock.stream_sock = INetSock.TCP.socket ()
val () = say ("a stream socket", Socket.ioDesc l)
val () = Socket.bind (l, INetSock.toAddr (lo, 0))
val () = Socket.listen (l, 1)
val c : Socket.active INetSock.stream_sock = INetSock.TCP.socket ()
val () = Socket.connect (c, Socket.Ctl.getSockName l)
val (a, _) = Socket.accept l
val () = say ("an accepted socket", Socket.ioDesc a)
val u = INetSock.UDP.socket ()
val () = say ("a datagram socket", Socket.ioDesc u)
val (p, q) : Socket.active UnixSock.stream_sock * Socket.active UnixSock.stream_sock = UnixSock.Strm.socketPair ()
val () = say ("the two ends of a pair", Socket.ioDesc p)
val () = say ("and the other", Socket.ioDesc q)
val () = List.app Socket.close [c, a]
val () = List.app Socket.close [p, q]
val () = Socket.close l
val () = Socket.close u
