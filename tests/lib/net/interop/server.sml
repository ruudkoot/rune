(* The SML side of bin/rune-protocol-check interop net: NetLoop serves, on
   127.0.0.1, a TCP port that echoes each connection's bytes until its peer
   half-closes, then sends "bytes N" and closes; a UDP port that answers each
   datagram reversed; and a TCP port where it waits for Python's server port
   and then connects to it as a client (Tcp.connect), sends "hello from SML"
   and half-closes, reading what comes back. It writes the three ports to
   the file its argument names, and ends when told "quit" on the UDP port
   or after thirty seconds. *)
datatype outcome = datatype NetError.outcome
val portFile = case CommandLine.arguments () of [f] => f | _ => "net-ports"
val loop = NetLoop.create ()
val lo = SockAddr.ip (IpAddr.loopbackV4, 0)
val echo = Tcp.listen lo
val udp = Udp.bind lo
val control = Tcp.listen lo
fun portOf a = Int.toString (valOf (SockAddr.port a))
val () =
  let val out = TextIO.openOut (portFile ^ ".new")
  in
    TextIO.output (out, String.concatWith " " [portOf (hd (NetConn.listenerAddresses echo)), portOf (Udp.localAddr udp),
                                               portOf (hd (NetConn.listenerAddresses control))] ^ "\n");
    TextIO.closeOut out;
    OS.FileSys.rename {old = portFile ^ ".new", new = portFile}
  end

fun say s = (print ("server: " ^ s ^ "\n"); TextIO.flushOut TextIO.stdOut)

(* the echo: every byte back, then a count after the peer's end *)
fun serve conn =
  let
    val buffer = Word8Array.array (65536, 0w0)
    val total = ref 0
    fun next () =
      ignore (NetLoop.read (loop, conn, Word8ArraySlice.full buffer, fn
          Done 0 => ignore (NetLoop.write (loop, conn, [Word8VectorSlice.full (Byte.stringToBytes ("bytes " ^ Int.toString (!total)))],
                                           fn _ => NetConn.close conn))
        | Done n => (total := !total + n;
                     ignore (NetLoop.write (loop, conn, [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (buffer, 0, SOME n)))],
                                            fn Done () => next () | Failed e => (say (NetError.toString e); NetConn.close conn))))
        | Failed e => (say ("echo: " ^ NetError.toString e); NetConn.close conn)))
  in next () end
val _ = NetLoop.acceptEach (loop, echo, fn Done c => serve c | Failed e => say ("accept: " ^ NetError.toString e))

(* the datagrams *)
val dbuf = Word8Array.array (2048, 0w0)
fun datagrams () =
  ignore (NetLoop.recvFrom (loop, udp, Word8ArraySlice.full dbuf, fn
      Done (n, from) =>
        let val text = Byte.unpackString (Word8ArraySlice.slice (dbuf, 0, SOME n))
        in
          if text = "quit" then (say "done"; NetLoop.stop loop)
          else ignore (NetLoop.sendTo (loop, udp, from, Word8VectorSlice.full (Byte.stringToBytes (implode (rev (explode text)))),
                                       fn _ => datagrams ()))
        end
    | Failed e => say ("udp: " ^ NetError.toString e)))
val () = datagrams ()

(* the client: Python names its port on the control connection *)
val cbuf = Word8Array.array (64, 0w0)
val _ = NetLoop.accept (loop, control, fn
    Done c =>
      ignore (NetLoop.read (loop, c, Word8ArraySlice.full cbuf, fn
          Done n =>
            let
              val port = valOf (Int.fromString (Byte.unpackString (Word8ArraySlice.slice (cbuf, 0, SOME n))))
              val conn = Tcp.connect (SockAddr.ip (IpAddr.loopbackV4, port))
              val () = NetConn.writeString (conn, "hello from SML")
              val () = NetConn.shutdownWrite conn
              val () = NetConn.setReadDeadline (conn, NetDeadline.after (Time.fromSeconds 5))
              val reader = NetStream.Reader.new (NetConn.toStream conn, 64)
              val answer = NetStream.Reader.line (reader, 1024)
            in
              say ("Python answered: " ^ getOpt (answer, "nothing"));
              NetConn.close conn;
              NetConn.close c
            end
        | Failed e => say ("control: " ^ NetError.toString e)))
  | Failed e => say ("control accept: " ^ NetError.toString e))

val () = NetLoop.runUntil (loop, NetDeadline.after (Time.fromSeconds 30))
