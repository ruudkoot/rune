(* Socket: acceptNB and connectNB make one attempt and leave the socket in
   non-blocking mode; the functions that wait, on the same sockets, wait all
   the same. The other end is a child that lets each wait begin first. *)
val loopback = valOf (NetHostDB.fromString "127.0.0.1")
val server : Socket.passive INetSock.stream_sock = INetSock.TCP.socket ()
val () = Socket.bind (server, INetSock.toAddr (loopback, 0))
val () = Socket.listen (server, 4)
val there = Socket.Ctl.getSockName server
val bytes = Word8VectorSlice.full o Byte.stringToBytes
fun later () = OS.Process.sleep (Time.fromMilliseconds 200)

val () = print ("acceptNB with nobody waiting: " ^ (case Socket.acceptNB server of NONE => "NONE" | SOME _ => "SOME") ^ "\n")
val child =
  case Posix.Process.fork () of
    SOME pid => pid
  | NONE =>
      let
        val s : Socket.active INetSock.stream_sock = INetSock.TCP.socket ()
        val () = later ()
        (* a connection that is being made is made once the socket can be written *)
        val () = if Socket.connectNB (s, there) then ()
                 else ignore (Socket.select {rds = [], wrs = [Socket.sockDesc s], exs = [], timeout = NONE})
        val () = later ()
        val _ = Socket.sendVec (s, bytes "one")
        (* nothing has come yet: this waits, on the socket of connectNB *)
        val got = Byte.bytesToString (Socket.recvVec (s, 16))
        val _ = Socket.sendVec (s, bytes (got ^ "!"))
      in Socket.close s; Posix.Process.exit 0w0 end
val (session, _) = Socket.accept server
val () = print "accept waited\n"
val () = print ("recvVec waited: " ^ Byte.bytesToString (Socket.recvVec (session, 16)) ^ "\n")
val () = later ()
val _ = Socket.sendVec (session, bytes "two")
val () = print ("recvVec: " ^ Byte.bytesToString (Socket.recvVec (session, 16)) ^ "\n")
val () = print ("recvVec at the end: " ^ Int.toString (Word8Vector.length (Socket.recvVec (session, 16))) ^ "\n")
val () = (Socket.close session; Socket.close server)
val _ = Posix.Process.waitpid (Posix.Process.W_CHILD child, [])
