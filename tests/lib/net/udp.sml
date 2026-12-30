(* libraries: test/unit net/addr *)
(* Udp on the sockets of the system, over the loopback interfaces: sendTo
   and recvFrom, a connected socket, a datagram cut to the buffer, one too
   long to send, a read deadline, the control data of recvMsg (the address a
   datagram came to, its hop limit and traffic class), batches, multicast on
   the loopback interface, broadcast, and the datagram sockets of the file
   system. *)
structure UdpTest =
struct
  val check = Expect.that
  val lo4 = SockAddr.ip (IpAddr.loopbackV4, 0)
  val lo6 = SockAddr.ip (IpAddr.loopbackV6, 0)
  val linux = List.exists (fn (k, v) => k = "sysname" andalso v = "Linux") (Posix.ProcEnv.uname ())

  fun kindOf f = (ignore (f ()); NONE) handle NetError.Error {kind, ...} => SOME kind
  fun raisesKind (label, k, f) =
    let val got = kindOf f
    in check (label ^ ": expected " ^ NetError.kindToString k ^ ", got "
              ^ (case got of SOME g => NetError.kindToString g | NONE => "no failure"), got = SOME k)
    end
  fun str s = Word8VectorSlice.full (Byte.stringToBytes s)
  fun hasV6 () = (Udp.close (Udp.bind lo6); true) handle NetError.Error _ => false

  fun exchange at () =
    let
      val a = Udp.bind at
      val b = Udp.bind at
      val () = Udp.sendTo (a, Udp.localAddr b, str "ping")
      val buf = Word8Array.array (100, 0w0)
      val (n, from) = Udp.recvFrom (b, Word8ArraySlice.full buf)
      val first = Byte.unpackString (Word8ArraySlice.slice (buf, 0, SOME n))
      val () = Udp.connect (b, from)
      val () = Udp.send (b, str "pong")
      val m = Udp.recv (a, Word8ArraySlice.full buf)
    in
      check ("the datagram", first = "ping");
      check ("its source", SockAddr.compare (from, Udp.localAddr a) = EQUAL);
      check ("the answer over the connected socket", m = 4);
      Udp.close a;
      Udp.close b
    end

  fun limits () =
    let
      val a = Udp.bind lo4
      val b = Udp.bind lo4
      val () = Udp.sendTo (a, Udp.localAddr b, str "0123456789")
      val small = Word8Array.array (4, 0w0)
      val (n, info) = Udp.recvMsg (b, Word8ArraySlice.full small)
      val () = Udp.setReadDeadline (b, NetDeadline.after (Time.fromMilliseconds 20))
    in
      check ("a datagram cut to the buffer", n = 4 andalso #truncated info);
      raisesKind ("one too long to send", NetError.MessageTooLong,
                  fn () => Udp.sendTo (a, Udp.localAddr b, Word8VectorSlice.full (Word8Vector.tabulate (70000, fn _ => 0w0))));
      raisesKind ("a read deadline", NetError.TimedOut, fn () => Udp.recvFrom (b, Word8ArraySlice.full small));
      Udp.close a;
      Udp.close b;
      raisesKind ("closed", NetError.Closed, fn () => Udp.recvFrom (b, Word8ArraySlice.full small))
    end

  fun control () =
    let
      val a = Udp.bind lo4
      val b = Udp.bind lo4
      val () = Udp.set (b, SockOpt.receivePacketInfo, true)
      val () = Udp.set (b, SockOpt.receiveHopLimit, true)
      val () = Udp.set (b, SockOpt.receiveTrafficClass, true)
      val () = Udp.sendMsg (a, {destination = SOME (Udp.localAddr b), source = NONE, interface = NONE,
                                trafficClass = if linux then SOME 0x10 else NONE, segmentSize = NONE},
                           [str "with ", str "control"])
      val buf = Word8Array.array (100, 0w0)
      val (n, info) = Udp.recvMsg (b, Word8ArraySlice.full buf)
    in
      check ("the gathered datagram", Byte.unpackString (Word8ArraySlice.slice (buf, 0, SOME n)) = "with control");
      check ("the address it came to", #destination info = SOME IpAddr.loopbackV4);
      check ("the interface it came in on", isSome (#interface info));
      check ("its hop limit", case #hopLimit info of SOME h => h > 0 andalso h <= 255 | NONE => not linux);
      check ("its traffic class", not linux orelse #trafficClass info = SOME 0x10);
      check ("not cut", not (#truncated info));
      Udp.close a;
      Udp.close b
    end

  (* segmentation by the system (GSO, Linux): one send of 300 bytes cut into
     datagrams of 100, which arrive apart where nothing joins them *)
  fun segments () =
    if not linux then ()
    else
      let
        val a = Udp.bind lo4
        val b = Udp.bind lo4
        val () = Udp.sendMsg (a, {destination = SOME (Udp.localAddr b), source = NONE, interface = NONE,
                                  trafficClass = NONE, segmentSize = SOME 100},
                              [Word8VectorSlice.full (Word8Vector.tabulate (300, fn i => Word8.fromInt (i div 100)))])
        val buf = Word8Array.array (400, 0w0)
        val () = Udp.setReadDeadline (b, NetDeadline.after (Time.fromSeconds 2))
        val got = List.tabulate (3, fn _ => let val n = Udp.recv (b, Word8ArraySlice.full buf) in (n, Word8Array.sub (buf, 0)) end)
      in
        check ("three datagrams of 100", got = [(100, 0w0), (100, 0w1), (100, 0w2)]);
        check ("the option reads back", (Udp.set (a, SockOpt.udpSegment, 200); Udp.get (a, SockOpt.udpSegment) = 200));
        Udp.close a;
        Udp.close b
      end

  fun batches () =
    let
      val a = Udp.bind lo4
      val b = Udp.bind lo4
      val to = Udp.localAddr b
      val sent = Udp.sendBatch (a, [(to, str "one"), (to, str "two"), (to, str "three")])
      val () = OS.Process.sleep (Time.fromMilliseconds 20)
      val buf = Word8Array.array (300, 0w0)
      val slices = List.tabulate (3, fn i => Word8ArraySlice.slice (buf, 100 * i, SOME 100))
      val got = Udp.recvBatch (b, slices)
      val texts = ListPair.map (fn ((n, _), sl) => Byte.unpackString (Word8ArraySlice.subslice (sl, 0, SOME n))) (got, slices)
    in
      check ("all were sent", sent = 3);
      check ("received in order: " ^ String.concatWith "," texts, texts = ["one", "two", "three"]);
      check ("each from the sender", List.all (fn (_, from) => SockAddr.compare (from, Udp.localAddr a) = EQUAL) got);
      (* Regression: >64 batch size and >1024 sendMsg slices do not raise Subscript *)
      let
        val sent70 = Udp.sendBatch (a, List.tabulate (70, fn _ => (to, str "z")))
        val () = OS.Process.sleep (Time.fromMilliseconds 20)
        val buf70 = Word8Array.array (70 * 4, 0w0)
        val slices70 = List.tabulate (70, fn i => Word8ArraySlice.slice (buf70, i * 4, SOME 4))
        val got70 = Udp.recvBatch (b, slices70)
        val c = Udp.bind lo4
        val manySlices = List.tabulate (1100, fn _ => str "x")
        val () = Udp.sendMsg (a, {destination = SOME (Udp.localAddr c), source = NONE, interface = NONE,
                                  trafficClass = NONE, segmentSize = NONE}, manySlices)
        val bigBuf = Word8Array.array (1200, 0w0)
        val (nBig, _) = Udp.recvFrom (c, Word8ArraySlice.full bigBuf)
        val () = Udp.close c
      in
        check ("sendBatch/recvBatch handle >64 datagrams", sent70 > 0 andalso not (null got70));
        check ("sendMsg handles >1024 slices atomically", nBig = 1100)
      end;
      Udp.close a;
      Udp.close b;
      raisesKind ("empty recvBatch on closed socket raises Closed", NetError.Closed, fn () => Udp.recvBatch (b, []));
      raisesKind ("empty sendBatch on closed socket raises Closed", NetError.Closed, fn () => Udp.sendBatch (a, []))
    end

  (* a group of the administratively scoped range (RFC 2365), sent with
     IP_MULTICAST_LOOP over an interface that multicasts (the loopback one
     where it does, which Linux's does not by default), so that it comes
     back to this host; a machine with no such interface checks nothing *)
  fun multicastInterface () =
    let
      val all = NetInterface.list ()
      fun usable (i : NetInterface.t) =
        #up i andalso #multicast i
        andalso List.exists (fn {addr, ...} => IpAddr.version addr = IpAddr.V4) (#addresses i)
    in
      case List.filter (fn i => usable i andalso #loopback i) all of
        i :: _ => SOME i
      | [] => (case List.filter usable all of i :: _ => SOME i | [] => NONE)
    end

  fun multicast () =
    case multicastInterface () of
      NONE => ()
    | SOME i =>
        let
          val group = valOf (IpAddr.fromString "239.255.42.99")
          val r = Udp.bind' {addr = SockAddr.ip (IpAddr.anyV4, 0), settings = [SockOpt.set (SockOpt.reuseAddress, true)]}
          val port = valOf (SockAddr.port (Udp.localAddr r))
          val () = Udp.join (r, {group = group, interface = SOME (#index i), source = NONE})
          val s = Udp.unbound IpAddr.V4
          val () = Udp.set (s, SockOpt.multicastInterface, #index i)
          val () = Udp.set (s, SockOpt.multicastLoop, true)
          val () = Udp.set (s, SockOpt.multicastTtl, 1)
          val () = Udp.sendTo (s, SockAddr.ip (group, port), str "to the group")
          val () = Udp.setReadDeadline (r, NetDeadline.after (Time.fromSeconds 2))
          val buf = Word8Array.array (100, 0w0)
          val got = (SOME (#1 (Udp.recvFrom (r, Word8ArraySlice.full buf)))) handle NetError.Error _ => NONE
        in
          check ("the group's datagram came back over " ^ #name i, got = SOME 12);
          check ("the loop is on", Udp.get (s, SockOpt.multicastLoop));
          Udp.leave (r, {group = group, interface = SOME (#index i), source = NONE});
          Udp.close s;
          Udp.close r
        end

  fun broadcast () =
    let
      val s = Udp.bind lo4
    in
      Udp.set (s, SockOpt.broadcast, true);
      check ("broadcast", Udp.get (s, SockOpt.broadcast));
      Udp.set (s, SockOpt.ttl, 9);
      check ("ttl", Udp.get (s, SockOpt.ttl) = 9);
      Udp.close s
    end

  fun local' () =
    if not linux then ()
    else
      let
        val path = OS.FileSys.tmpName ()
        val () = OS.FileSys.remove path handle OS.SysErr _ => ()
        val r = UnixSocket.bindDgram path
        val s = UnixSocket.bindDgram (path ^ "-sender")
        val () = UnixSocket.sendTo (s, path, str "by path")
        val buf = Word8Array.array (100, 0w0)
        val (n, from) = UnixSocket.recvFrom (r, Word8ArraySlice.full buf)
      in
        check ("a datagram by path", n = 7);
        check ("from the sender's path", from = path ^ "-sender");
        UnixSocket.closeDgram r;
        UnixSocket.closeDgram s;
        OS.FileSys.remove path handle OS.SysErr _ => ();
        OS.FileSys.remove (path ^ "-sender") handle OS.SysErr _ => ()
      end

  val tests =
    Test.describe "net/udp"
      [Test.it "exchange-v4" (exchange lo4),
       Test.it "exchange-v6" (fn () => if hasV6 () then exchange lo6 () else ()),
       Test.it "limits" limits, Test.it "control" control, Test.it "segments" segments, Test.it "batches" batches,
       Test.it "multicast" multicast, Test.it "broadcast" broadcast, Test.it "unix" local']
end

structure UdpMain = Main (struct val name = "net/udp" val tests = UdpTest.tests end)
val () = UdpMain.main ()
