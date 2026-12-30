(* libraries: test/unit net/addr *)
(* Tcp, NetConn and UnixSocket on the sockets of the system, over the
   loopback interfaces: echo, the end of a stream and half-close, abort and
   reset, refused connections, an address in use, deadlines on reads,
   writes and accepts, the options, listenAny over both families, Happy
   Eyeballs over a table of names, the streams of a connection (NetStream:
   readers, writers, limits, BinIO and TextIO), sendFile, the pools of
   NetBuffer and NetCompat's passage between the Basis and the library. *)
structure TcpTest =
struct
  val check = Expect.that
  val lo4 = SockAddr.ip (IpAddr.loopbackV4, 0)
  val lo6 = SockAddr.ip (IpAddr.loopbackV6, 0)

  fun kindOf f = (ignore (f ()); NONE) handle NetError.Error {kind, ...} => SOME kind
  fun raisesKind (label, k, f) =
    let val got = kindOf f
    in check (label ^ ": expected " ^ NetError.kindToString k ^ ", got "
              ^ (case got of SOME g => NetError.kindToString g | NONE => "no failure"), got = SOME k)
    end
  fun str s = Word8VectorSlice.full (Byte.stringToBytes s)
  fun text v = Byte.bytesToString v

  (* a listener, a connection to it and the connection it accepted *)
  fun pair at =
    let
      val l = Tcp.listen at
      val c = Tcp.connect (hd (NetConn.listenerAddresses l))
      val s = NetConn.accept l
    in (l, c, s) end
  fun closeAll (l, c, s) = (NetConn.close c; NetConn.close s; NetConn.closeListener l)

  fun hasV6 () =
    (NetConn.closeListener (Tcp.listen lo6); true) handle NetError.Error _ => false

  fun echo at () =
    let
      val p as (l, c, s) = pair at
      val () = NetConn.writeString (c, "hello")
      val got = NetConn.readVec (s, 100)
      val () = NetConn.writeAll (s, [str "wor", str "", str "ld"])
      val buf = Word8Array.array (5, 0w0)
      val () = NetConn.readExactly (c, Word8ArraySlice.full buf)
    in
      check ("the bytes sent", text got = "hello");
      check ("the bytes sent back, gathered", Byte.unpackString (Word8ArraySlice.full buf) = "world");
      check ("the peer is the other's local address", SockAddr.compare (NetConn.peerAddr s, NetConn.localAddr c) = EQUAL);
      closeAll p
    end

  fun halfClose () =
    let
      val p as (l, c, s) = pair lo4
      val () = NetConn.writeString (c, "last words")
      val () = NetConn.shutdownWrite c
      val got = NetConn.readVec (s, 100)
      val ended = NetConn.readVec (s, 100)
      val () = NetConn.writeString (s, "still heard")
      val back = NetConn.readVec (c, 100)
    in
      check ("the bytes before the end", text got = "last words");
      check ("then the end", Word8Vector.length ended = 0);
      check ("the other direction goes on", text back = "still heard");
      raisesKind ("readExactly past the end", NetError.UnexpectedEnd,
                  fn () => NetConn.readExactly (s, Word8ArraySlice.full (Word8Array.array (1, 0w0))));
      closeAll p
    end

  fun abort () =
    let
      val (l, c, s) = pair lo4
      val () = NetConn.abort c
      val () = OS.Process.sleep (Time.fromMilliseconds 20)
    in
      check ("the aborted connection is closed", NetConn.isClosed c);
      raisesKind ("the peer sees a reset", NetError.Reset, fn () => NetConn.readVec (s, 10));
      NetConn.close s;
      NetConn.closeListener l
    end

  fun closed () =
    let
      val p as (l, c, s) = pair lo4
      val () = NetConn.close c
    in
      raisesKind ("a read after close", NetError.Closed, fn () => NetConn.readVec (c, 1));
      raisesKind ("a write after close", NetError.Closed, fn () => NetConn.writeString (c, "x"));
      raisesKind ("empty write after close", NetError.Closed, fn () => NetConn.write (c, []));
      raisesKind ("empty writeArr after close", NetError.Closed, fn () => NetConn.writeArr (c, Word8ArraySlice.full (Word8Array.array (0, 0w0))));
      raisesKind ("empty writeAll after close", NetError.Closed, fn () => NetConn.writeAll (c, []));
      check ("close twice does nothing", (NetConn.close c; true));
      NetConn.close s;
      NetConn.closeListener l;
      raisesKind ("accept on a closed listener", NetError.Closed, fn () => NetConn.accept l)
    end

  fun refused () =
    let
      val l = Tcp.listen lo4
      val a = hd (NetConn.listenerAddresses l)
      val () = NetConn.closeListener l
    in
      raisesKind ("nothing listens", NetError.Refused, fn () => Tcp.connect a);
      let val l2 = Tcp.listen lo4
      in
        raisesKind ("the address in use", NetError.AddressInUse,
                    fn () => Tcp.listen' {addr = hd (NetConn.listenerAddresses l2), backlog = 1,
                                          settings = [SockOpt.set (SockOpt.reuseAddress, false)]});
        NetConn.closeListener l2
      end
    end

  fun deadlines () =
    let
      val p as (l, c, s) = pair lo4
      val () = NetConn.setReadDeadline (s, NetDeadline.after (Time.fromMilliseconds 30))
      val t0 = Time.now ()
      val () = raisesKind ("a read that waits too long", NetError.TimedOut, fn () => NetConn.readVec (s, 10))
      val waited = Time.- (Time.now (), t0)
      val () = NetConn.setReadDeadline (s, NetDeadline.now ())
      val () = NetConn.writeString (c, "x")
      val () = OS.Process.sleep (Time.fromMilliseconds 10)
      val () = raisesKind ("a deadline that passed, even with bytes there", NetError.TimedOut,
                           fn () => NetConn.readVec (s, 10))
      val () = NetConn.setReadDeadline (s, NetDeadline.never)
      val got = NetConn.readVec (s, 10)
      val () = NetConn.setWriteDeadline (c, NetDeadline.after (Time.fromMilliseconds 50))
      (* the peer reads nothing, so that the queues fill and a write waits *)
      val big = Word8Vector.tabulate (1048576, fn i => Word8.fromInt i)
      val moved =
        (let fun go n = if n > 64 then ~1 else (NetConn.writeAll (c, [Word8VectorSlice.full big]); go (n + 1))
         in go 0 end)
        handle NetError.Error {kind = NetError.TimedOut, transferred, ...} => transferred
    in
      check ("the read waited about as long", Time.>= (waited, Time.fromMilliseconds 25) andalso Time.< (waited, Time.fromSeconds 5));
      check ("the byte was kept for a later read", text got = "x");
      check ("a write that cannot finish times out, saying what moved", moved >= 0 andalso moved < 1048576);
      raisesKind ("accept by a deadline", NetError.TimedOut, fn () => NetConn.accept' (l, NetDeadline.after (Time.fromMilliseconds 20)));
      raisesKind ("connect with past deadline fails untried", NetError.TimedOut,
                  fn () => Tcp.connect' {remote = hd (NetConn.listenerAddresses l), source = NONE,
                                         deadline = NetDeadline.now (), settings = []});
      raisesKind ("connectHost with past deadline fails untried", NetError.TimedOut,
                  fn () => Tcp.connectHost' {host = "localhost",
                                             port = valOf (SockAddr.port (hd (NetConn.listenerAddresses l))),
                                             resolver = NetResolver.system, family = NetResolver.AnyFamily,
                                             deadline = NetDeadline.now (), attemptDelay = Tcp.defaultAttemptDelay,
                                             settings = []});
      closeAll p
    end

  fun options () =
    let
      val p as (l, c, s) = pair lo4
    in
      NetConn.set (c, SockOpt.noDelay, true);
      check ("noDelay", NetConn.get (c, SockOpt.noDelay));
      NetConn.set (c, SockOpt.keepAlive, true);
      check ("keepAlive", NetConn.get (c, SockOpt.keepAlive));
      NetConn.set (c, SockOpt.linger, SOME (Time.fromSeconds 2));
      check ("linger", NetConn.get (c, SockOpt.linger) = SOME (Time.fromSeconds 2));
      NetConn.set (c, SockOpt.linger, SOME (Time.fromSeconds ~1));
      check ("negative linger clamps to 0 instead of off", NetConn.get (c, SockOpt.linger) = SOME Time.zeroTime);
      NetConn.set (c, SockOpt.linger, NONE);
      check ("no error waits", NetConn.get (c, SockOpt.pendingError) = NONE);
      check ("the listener's address is reusable", NetConn.getListener (l, SockOpt.reuseAddress));
      check ("info, where the system gives it",
             case Tcp.info c of SOME {segmentSize, ...} => segmentSize > 0 | NONE => true);
      closeAll p
    end

  fun listenAny () =
    let
      val l = Tcp.listenAny 0
      val port = valOf (SockAddr.port (hd (NetConn.listenerAddresses l)))
      fun via a =
        let val c = Tcp.connect (SockAddr.ip (a, port))
            val s = NetConn.accept l
        in NetConn.writeString (c, "v"); text (NetConn.readVec (s, 1)) = "v" before (NetConn.close c; NetConn.close s) end
    in
      check ("every address has one port",
             List.all (fn a => SockAddr.port a = SOME port) (NetConn.listenerAddresses l));
      check ("reached over IPv4", via IpAddr.loopbackV4);
      check ("reached over IPv6", not (hasV6 ()) orelse via IpAddr.loopbackV6);
      NetConn.closeListener l
    end

  (* Happy Eyeballs over a table: the first address of the other family is
     refused, so the connection is made to the second *)
  fun eyeballs () =
    let
      val l = Tcp.listen lo4
      val port = valOf (SockAddr.port (hd (NetConn.listenerAddresses l)))
      val dead = Tcp.listen lo6 handle NetError.Error _ => Tcp.listen lo4
      val deadAddr = hd (NetConn.listenerAddresses dead)
      val () = NetConn.closeListener dead
      val names = NetResolver.static [("twice.test", [valOf (SockAddr.addr deadAddr), IpAddr.loopbackV4])]
      val c = Tcp.connectHost' {host = "twice.test", port = port, resolver = names, family = NetResolver.AnyFamily,
                                deadline = NetDeadline.after (Time.fromSeconds 10), attemptDelay = Tcp.defaultAttemptDelay,
                                settings = []}
      val s = NetConn.accept l
    in
      check ("connected to the address that listens",
             SockAddr.addr (NetConn.peerAddr c) = SOME IpAddr.loopbackV4);
      raisesKind ("a name the table does not have", NetError.NameNotFound,
                  fn () => Tcp.connectHost' {host = "absent.test", port = port, resolver = names, family = NetResolver.AnyFamily,
                                             deadline = NetDeadline.never, attemptDelay = Tcp.defaultAttemptDelay, settings = []});
      check ("localhost needs no resolver",
             let val c2 = Tcp.connectHost ("localhost", port) val s2 = NetConn.accept l
             in NetConn.close c2; NetConn.close s2; true end);
      NetConn.close c;
      NetConn.close s;
      NetConn.closeListener l
    end

  fun unixSockets () =
    let
      val path = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove path handle OS.SysErr _ => ()
      val l = UnixSocket.listen path
      val c = UnixSocket.connect path
      val s = NetConn.accept l
      val () = NetConn.writeString (c, "over a path")
      val got = text (NetConn.readVec (s, 100))
      val (a, b) = UnixSocket.pair ()
      val () = NetConn.writeString (a, "paired")
      val got2 = text (NetConn.readVec (b, 100))
    in
      check ("a stream over a path", got = "over a path");
      check ("a pair", got2 = "paired");
      List.app NetConn.close [c, s, a, b];
      NetConn.closeListener l;
      OS.FileSys.remove path handle OS.SysErr _ => ()
    end

  fun streams () =
    let
      val p as (l, c, s) = pair lo4
      val out = NetConn.toStream c
      val r = NetStream.Reader.new (NetConn.toStream s, 4)
      val w = NetStream.Writer.new (out, 64)
      val () = NetStream.Writer.writeString (w, "GET / HTTP/1.1\r\nHost: x\r\n\r\nBODY")
      val held = NetStream.Writer.buffered w
      val () = NetStream.Writer.flush w
      val first = NetStream.Reader.line (r, 100)
      val second = NetStream.Reader.line (r, 100)
      val blank = NetStream.Reader.line (r, 100)
      val body = NetStream.Reader.exactly (r, 4)
      val () = NetStream.writeString (out, "0123456789")
      val () = raisesKind ("a line longer than allowed", NetError.LimitExceeded, fn () => NetStream.Reader.line (r, 5))
      val () = NetStream.shutdownWrite out
      val rest = NetStream.readAll {maxBytes = 1024} (NetStream.limit (NetStream.Reader.rest r, 3))
      val p2 as (l2, c2, s2) = pair lo4
      val () = NetConn.writeString (c2, "0123456789")
      val () = NetConn.shutdownWrite c2
      val () = raisesKind ("B16: NetStream.readAll enforces maxBytes", NetError.LimitExceeded,
                           fn () => NetStream.readAll {maxBytes = 4} (NetConn.toStream s2))
      val () = closeAll p2
      (* Regression tests for NetStream bounds, OOM safety, KMP until, flush recovery, and >1024 slices *)
      val (sMax, _) = NetStream.scripted [Byte.stringToBytes "ok"]
      val maxRead = NetStream.readAll {maxBytes = valOf Int.maxInt} sMax
      val (sOom, _) = NetStream.scripted [Byte.stringToBytes "short"]
      val rOom = NetStream.Reader.new (sOom, 8)
      val peeked = NetStream.Reader.peek (rOom, 1000000000)
      val exactFail =
        (ignore (NetStream.Reader.exactly (rOom, 1000000000)); ~1)
        handle NetError.Error {kind = NetError.UnexpectedEnd, transferred, ...} => transferred
      val (sKmp, _) = NetStream.scripted [Byte.stringToBytes "aaaaaaaaaaaaaaaaaaaabTAIL"]
      val rKmp = NetStream.Reader.new (sKmp, 4)
      val kmpDelim = Byte.stringToBytes "aaaaaaaaaaaaaaaaaab"
      val kmpFound = NetStream.Reader.until (rKmp, kmpDelim, valOf Int.maxInt)
      val (sNeg, _) = NetStream.scripted [Byte.stringToBytes "x\n"]
      val rNeg = NetStream.Reader.new (sNeg, 4)
      val lineNegDom = (ignore (NetStream.Reader.line (rNeg, ~1)); false) handle Domain => true | _ => false
      val untilNegDom = (ignore (NetStream.Reader.until (rNeg, Byte.stringToBytes "\n", ~1)); false) handle Domain => true | _ => false
      (* Writer.flush preserves unsent buffered bytes on partial TimedOut failure *)
      val failOnce = ref true
      val sentChunks = ref ([] : Word8Vector.vector list)
      val flakyStream = NetStream.make {
        name = "flaky",
        read = fn _ => 0,
        write = fn slices =>
          let val v = Word8VectorSlice.concat slices
          in
            if !failOnce then
              (failOnce := false;
               sentChunks := Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 2)) :: !sentChunks;
               raise NetError.Error {kind = NetError.TimedOut, operation = "write", address = NONE, transferred = 2})
            else (sentChunks := v :: !sentChunks; Word8Vector.length v)
          end,
        shutdownWrite = fn () => (),
        close = fn () => (),
        setReadDeadline = fn _ => (),
        setWriteDeadline = fn _ => ()
      }
      val fw = NetStream.Writer.new (flakyStream, 16)
      val () = NetStream.Writer.writeString (fw, "abcdef")
      val firstFlushTimedOut =
        (NetStream.Writer.flush fw; false)
        handle NetError.Error {kind = NetError.TimedOut, transferred = 2, ...} => true | _ => false
      val leftAfterFail = NetStream.Writer.buffered fw
      val () = NetStream.Writer.flush fw
      val flushRecovered = Byte.bytesToString (Word8Vector.concat (List.rev (!sentChunks)))
      (* writeAll on 0-returning stream raises UnexpectedEnd instead of spinning forever *)
      val zeroWriteStream = NetStream.make {
        name = "zero",
        read = fn _ => 0,
        write = fn _ => 0,
        shutdownWrite = fn () => (),
        close = fn () => (),
        setReadDeadline = fn _ => (),
        setWriteDeadline = fn _ => ()
      }
      val zeroWriteRej =
        (NetStream.writeString (zeroWriteStream, "abc"); false)
        handle NetError.Error {kind = NetError.UnexpectedEnd, ...} => true | _ => false
      (* NetConn.write handles > 1024 slices without Subscript *)
      val p3 as (_, c3, _) = pair lo4
      val manySlices = List.tabulate (1200, fn _ => str "a")
      val nMany = NetConn.write (c3, manySlices)
      val () = closeAll p3
    in
      check ("the writer held the bytes", held = 31);
      check ("lines", first = SOME "GET / HTTP/1.1" andalso second = SOME "Host: x" andalso blank = SOME "");
      check ("a length", text body = "BODY");
      check ("a limit", Word8Vector.length rest <= 3);
      check ("readAll with maxBytes=Int.maxInt does not overflow", text maxRead = "ok");
      check ("Reader.peek/exactly with huge length do not OOM", text peeked = "short" andalso exactFail = 5);
      check ("Reader.until handles KMP (>16B delim) and max=Int.maxInt",
             Option.map text kmpFound = SOME "aa");
      check ("Reader.line/until reject negative max with Domain", lineNegDom andalso untilNegDom);
      check ("Writer.flush retains unsent bytes across partial TimedOut",
             firstFlushTimedOut andalso leftAfterFail = 4
             andalso NetStream.Writer.buffered fw = 0
             andalso flushRecovered = "abcdef");
      check ("writeAll rejects 0-byte progress instead of spinning", zeroWriteRej);
      check ("NetConn.write handles >1024 slices safely", nMany > 0);
      check ("Icmp.checksum RFC 1071 empty and example",
             Icmp.checksum (Word8Vector.fromList []) = 0wxFFFF
             andalso Icmp.checksum (Word8Vector.fromList [0wx08, 0w0, 0w0, 0w0, 0w0, 0w1, 0w0, 0w1]) = 0wxF7FD);
      closeAll p
    end

  fun binIO () =
    let
      val p as (l, c, s) = pair lo4
      val (_, bout) = NetStream.toBinIO (NetConn.toStream c)
      val (tin, _) = NetStream.toTextIO (NetConn.toStream s)
      val () = BinIO.output (bout, Byte.stringToBytes "one\ntwo\n")
      val () = BinIO.flushOut bout
      val one = TextIO.inputLine tin
      val two = TextIO.inputLine tin
      val () = NetConn.setReadDeadline (s, NetDeadline.after (Time.fromMilliseconds 20))
      val cause = (ignore (TextIO.inputLine tin); "none")
                  handle IO.Io {cause = NetError.Error {kind, ...}, ...} => NetError.kindToString kind
                       | IO.Io _ => "another cause"
    in
      check ("lines through TextIO", one = SOME "one\n" andalso two = SOME "two\n");
      check ("a deadline arrives as IO.Io with NetError.Error: " ^ cause, cause = NetError.kindToString NetError.TimedOut);
      closeAll p
    end

  (* sendFile: by the system's copy where there is one, by reading and
     writing where not (Windows) *)
  fun sendFile () =
    let
      val name = OS.FileSys.tmpName ()
      val content = Word8Vector.tabulate (200000, fn i => Word8.fromInt (i mod 251))
      val out = BinIO.openOut name
      val () = (BinIO.output (out, content); BinIO.closeOut out)
      val fd = Posix.FileSys.openf (name, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
      val p as (l, c, s) = pair lo4
      val sent = NetConn.sendFile (c, {file = fd, offset = 10, length = 150000})
      val () = NetConn.shutdownWrite c
      val got = NetStream.readAll {maxBytes = 1048576} (NetConn.toStream s)
      val past = NetConn.sendFile (s, {file = fd, offset = 199990, length = 100})
    in
      check ("all asked for went", sent = 150000);
      check ("the bytes, from the offset", got = Word8VectorSlice.vector (Word8VectorSlice.slice (content, 10, SOME 150000)));
      check ("fewer at the file's end", past = 10);
      Posix.IO.close fd;
      OS.FileSys.remove name;
      closeAll p
    end

  fun buffers () =
    let
      val p = NetBuffer.pool {size = 1000, count = 2}
      val a = NetBuffer.take p
      val b = NetBuffer.take p
      val () = NetBuffer.give (p, a)
      val () = NetBuffer.give (p, a) (* duplicate give must be ignored to prevent aliasing *)
      val () = NetBuffer.give (p, b)
      val () = NetBuffer.give (p, Word8Array.array (NetBuffer.size p, 0w0))
      val again = NetBuffer.take p
      val again2 = NetBuffer.take p
    in
      check ("at least the size asked for", Word8Array.length a >= 1000 andalso NetBuffer.size p = Word8Array.length a);
      check ("at least the length that never moves", NetBuffer.size p >= NetBuffer.stableSize ());
      check ("no more than count kept and duplicate give prevented aliasing",
             NetBuffer.available p = 0 andalso again <> again2);
      check ("an array used again", again = b orelse again = a);
      Expect.raises ("a negative size", fn Size => true | _ => false, fn () => NetBuffer.pool {size = ~1, count = 1})
    end

  (* NetCompat: the Basis's sockets as the library's and back *)
  fun compat () =
    let
      val lb : Socket.passive INetSock.stream_sock = INetSock.TCP.socket ()
      val () = Socket.bind (lb, INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), 0))
      val () = Socket.listen (lb, 4)
      val l = NetCompat.listenerFromSocket lb
      val c = Tcp.connect (hd (NetConn.listenerAddresses l))
      val s = NetConn.accept l
      val basis : Socket.active INetSock.stream_sock = NetCompat.toSocket c
      val _ = Socket.sendVec (basis, str "from the Basis")
      val got = text (NetConn.readVec (s, 100))
      val back = NetCompat.fromSocket basis
      val () = NetConn.writeString (back, "and back")
      val again = text (NetConn.readVec (s, 100))
      val u : INetSock.dgram_sock = INetSock.UDP.socket ()
      val () = Socket.bind (u, INetSock.toAddr (valOf (NetHostDB.fromString "127.0.0.1"), 0))
      val lib = NetCompat.udpFromSocket u
      val bound = SockAddr.port (Udp.localAddr lib) <> SOME 0
    in
      check ("a listener of the Basis accepts", got = "from the Basis");
      check ("the connection given up was not closed", NetConn.isClosed c);
      check ("and taken back", again = "and back");
      check ("a datagram socket of the Basis", bound);
      check ("no systemd here", null (NetCompat.activated ()));
      NetConn.close back;
      NetConn.close s;
      Udp.close lib;
      NetConn.closeListener l
    end

  val tests =
    Test.describe "net/tcp"
      [Test.it "echo-v4" (echo lo4),
       Test.it "echo-v6" (fn () => if hasV6 () then echo lo6 () else ()),
       Test.it "half-close" halfClose, Test.it "abort" abort, Test.it "closed" closed,
       Test.it "refused" refused, Test.it "deadlines" deadlines, Test.it "options" options,
       Test.it "listenAny" listenAny, Test.it "happy-eyeballs" eyeballs, Test.it "unix" unixSockets,
       Test.it "streams" streams, Test.it "binio" binIO, Test.it "send-file" sendFile, Test.it "buffers" buffers, Test.it "compat" compat]
end

structure TcpMain = Main (struct val name = "net/tcp" val tests = TcpTest.tests end)
val () = TcpMain.main ()
