(* An echo server for many clients at once, on one thread: NetLoop accepts
   every connection and echoes what each sends, while forty clients of the
   same loop connect, send a line, check the echo and hang up. Timers keep
   time for the clients that are slow to start, and the server stops once
   the last has gone. *)
structure EchoServer =
struct
  datatype outcome = datatype NetError.outcome

  fun str s = Word8VectorSlice.full (Byte.stringToBytes s)

  fun main () =
    let
      val loop = NetLoop.create ()
      val listener = Tcp.listen (SockAddr.ip (IpAddr.loopbackV4, 0))
      val addr = hd (NetConn.listenerAddresses listener)
      val clients = 40
      val served = ref 0
      val echoed = ref 0
      val bytes = ref 0

      (* the server: one read at a time per connection, each echoed whole *)
      fun serve conn =
        let
          val buffer = Word8Array.array (4096, 0w0)
          fun next () =
            ignore (NetLoop.read (loop, conn, Word8ArraySlice.full buffer, fn
                Done 0 => (served := !served + 1; NetConn.close conn)
              | Done n =>
                  (bytes := !bytes + n;
                   ignore (NetLoop.write (loop, conn, [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (buffer, 0, SOME n)))],
                                          fn Done () => next () | Failed _ => NetConn.close conn)))
              | Failed e => (print ("server: " ^ NetError.toString e ^ "\n"); NetConn.close conn)))
        in next () end
      val acceptor = NetLoop.acceptEach (loop, listener, fn
                       Done conn => serve conn
                     | Failed {kind = NetError.Cancelled, ...} => ()
                     | Failed e => print ("accept: " ^ NetError.toString e ^ "\n"))

      (* a client: connect, send a line, read it back, say goodbye *)
      fun client i =
        ignore (NetLoop.connect (loop, {remote = addr, deadline = NetDeadline.after (Time.fromSeconds 5), settings = []}, fn
            Done conn =>
              let
                val line = "hello from client " ^ Int.toString i ^ "\n"
                val buffer = Word8Array.array (64, 0w0)
                fun finish () =
                  (NetConn.shutdownWrite conn;
                   ignore (NetLoop.read (loop, conn, Word8ArraySlice.full buffer, fn _ =>
                     (NetConn.close conn;
                      if !echoed = clients then NetLoop.cancel acceptor else ()))))
              in
                ignore (NetLoop.write (loop, conn, [str line], fn _ =>
                  ignore (NetLoop.read (loop, conn, Word8ArraySlice.full buffer, fn
                      Done n => (if Byte.unpackString (Word8ArraySlice.slice (buffer, 0, SOME n)) = line
                                 then echoed := !echoed + 1 else print "a wrong echo\n";
                                 finish ())
                    | Failed e => print ("client: " ^ NetError.toString e ^ "\n")))))
              end
          | Failed e => print ("connect: " ^ NetError.toString e ^ "\n")))

      (* half the clients at once, the rest a few milliseconds apart *)
      val () = List.app client (List.tabulate (clients div 2, fn i => i))
      val () = List.app (fn i => ignore (NetLoop.after (loop, Time.fromMilliseconds (Int.toLarge (2 * i)), fn () => client i)))
                        (List.tabulate (clients div 2, fn i => clients div 2 + i))
    in
      NetLoop.runUntil (loop, NetDeadline.after (Time.fromSeconds 30));
      NetConn.closeListener listener;
      print ("clients echoed: " ^ Int.toString (!echoed) ^ " of " ^ Int.toString clients ^ "\n");
      print ("connections the server saw end: " ^ Int.toString (!served) ^ "\n");
      print ("bytes echoed: " ^ Int.toString (!bytes) ^ "\n")
    end
end

val () = EchoServer.main ()
