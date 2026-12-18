(* libraries: test/unit net/addr net *)
(* The sockets of the system on a network that delays and loses packets: run
   by the runner (tests/runner/tools.sml, libNetNamespace) in a network
   namespace whose loopback interface tc netem shapes (E6 of
   docs/plans/lib/net.md). In the phase "delay", IPv4 packets wait 100 ms
   each way and IPv6 ones are all lost; in the phase "loss", IPv4 packets
   wait 5 ms and three in ten are lost. *)
structure NetemTest =
struct
  val check = Expect.that
  fun kindOf f = (ignore (f ()); NONE) handle NetError.Error {kind, ...} => SOME kind
  fun since t0 = Time.- (Time.now (), t0)
  fun ms t = Int.toString (LargeInt.toInt (Time.toMilliseconds t))
  val lo4 = SockAddr.ip (IpAddr.loopbackV4, 0)

  fun connectDeadline () =
    let
      val l = Tcp.listen lo4
      val a = hd (NetConn.listenerAddresses l)
      val t0 = Time.now ()
      val early = kindOf (fn () => Tcp.connect' {remote = a, source = NONE, deadline = NetDeadline.after (Time.fromMilliseconds 50), settings = []})
      val t1 = Time.now ()
      val c = Tcp.connect' {remote = a, source = NONE, deadline = NetDeadline.after (Time.fromSeconds 5), settings = []}
      val took = since t1
    in
      check ("a deadline shorter than the round trip", early = SOME NetError.TimedOut);
      check ("given up at the deadline: " ^ ms (Time.- (t1, t0)), Time.< (Time.- (t1, t0), Time.fromMilliseconds 190));
      check ("one longer: " ^ ms took, Time.>= (took, Time.fromMilliseconds 190) andalso Time.< (took, Time.fromSeconds 3));
      NetConn.close c;
      NetConn.closeListener l
    end

  fun readDeadline () =
    let
      val l = Tcp.listen lo4
      val c = Tcp.connect (hd (NetConn.listenerAddresses l))
      val s = NetConn.accept l
      val () = NetConn.writeString (c, "slow")
      val () = NetConn.setReadDeadline (s, NetDeadline.after (Time.fromMilliseconds 20))
      val early = kindOf (fn () => NetConn.readVec (s, 10))
      val () = NetConn.setReadDeadline (s, NetDeadline.after (Time.fromSeconds 2))
      val got = Byte.bytesToString (NetConn.readVec (s, 10))
    in
      check ("the bytes in flight are not there yet", early = SOME NetError.TimedOut);
      check ("and nothing was lost by the timeout", got = "slow");
      NetConn.close c;
      NetConn.close s;
      NetConn.closeListener l
    end

  (* RFC 8305 on a real network: the IPv6 address never answers, so that the
     IPv4 attempt begins after the attempt delay and wins *)
  fun eyeballs () =
    let
      val l = Tcp.listen lo4
      val port = valOf (SockAddr.port (hd (NetConn.listenerAddresses l)))
      val names = NetResolver.static [("both.test", [IpAddr.loopbackV6, IpAddr.loopbackV4])]
      val t0 = Time.now ()
      val c = Tcp.connectHost' {host = "both.test", port = port, resolver = names, family = NetResolver.AnyFamily,
                                deadline = NetDeadline.after (Time.fromSeconds 10), attemptDelay = Tcp.defaultAttemptDelay,
                                settings = []}
      val took = since t0
    in
      check ("over IPv4", SockAddr.addr (NetConn.peerAddr c) = SOME IpAddr.loopbackV4);
      check ("after the attempt delay and a round trip: " ^ ms took,
             Time.>= (took, Time.fromMilliseconds 440) andalso Time.< (took, Time.fromMilliseconds 1500));
      NetConn.close c;
      NetConn.closeListener l
    end

  fun loopEyeballs () =
    let
      val loop = NetLoop.create ()
      val l = Tcp.listen lo4
      val port = valOf (SockAddr.port (hd (NetConn.listenerAddresses l)))
      val names = NetResolver.static [("both.test", [IpAddr.loopbackV6, IpAddr.loopbackV4])]
      val t0 = Time.now ()
      val result = ref NONE
      val _ = NetLoop.connectHost (loop, {host = "both.test", port = port, resolver = names, deadline = NetDeadline.after (Time.fromSeconds 10)},
                                   fn NetError.Done c => (result := SOME (NetConn.peerAddr c, since t0); NetConn.close c)
                                    | NetError.Failed _ => ())
      val () = NetLoop.runUntil (loop, NetDeadline.after (Time.fromSeconds 10))
    in
      case !result of
        NONE => check ("the loop connected", false)
      | SOME (peer, took) =>
          (check ("the loop's over IPv4", SockAddr.addr peer = SOME IpAddr.loopbackV4);
           check ("the loop's after the attempt delay: " ^ ms took,
                  Time.>= (took, Time.fromMilliseconds 440) andalso Time.< (took, Time.fromMilliseconds 1500)));
      NetConn.closeListener l
    end

  (* three datagrams in ten are lost: about as many arrive as should *)
  fun datagramLoss () =
    let
      val a = Udp.bind lo4
      val b = Udp.bind lo4
      val sent = 400
      val () = List.app (fn i => Udp.sendTo (a, Udp.localAddr b, Word8VectorSlice.full (Byte.stringToBytes (Int.toString i))))
                        (List.tabulate (sent, fn i => i))
      val buf = Word8Array.array (16, 0w0)
      fun count n =
        (Udp.setReadDeadline (b, NetDeadline.after (Time.fromMilliseconds 300));
         ignore (Udp.recvFrom (b, Word8ArraySlice.full buf));
         count (n + 1))
        handle NetError.Error {kind = NetError.TimedOut, ...} => n
      val got = count 0
    in
      check ("between a half and nine tenths arrived: " ^ Int.toString got, got >= sent div 2 andalso got <= sent * 9 div 10);
      Udp.close a;
      Udp.close b
    end

  (* a stream is whole whatever is lost on the way *)
  fun streamLoss () =
    let
      val l = Tcp.listen lo4
      val c = Tcp.connect (hd (NetConn.listenerAddresses l))
      val s = NetConn.accept l
      val data = Word8Vector.tabulate (262144, fn i => Word8.fromInt (i * 7))
      val loop = NetLoop.create ()
      val _ = NetLoop.write (loop, c, [Word8VectorSlice.full data], fn _ => NetConn.shutdownWrite c)
      val received = ref []
      val buf = Word8Array.array (65536, 0w0)
      fun drain () =
        ignore (NetLoop.read (loop, s, Word8ArraySlice.full buf, fn
            NetError.Done 0 => ()
          | NetError.Done k => (received := Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME k)) :: !received; drain ())
          | NetError.Failed _ => ()))
      val () = drain ()
      val () = NetLoop.runUntil (loop, NetDeadline.after (Time.fromSeconds 60))
    in
      check ("every byte, in order", Word8Vector.concat (List.rev (!received)) = data);
      NetConn.close c;
      NetConn.close s;
      NetConn.closeListener l
    end

  val tests =
    Test.describe "net/netem"
      [Test.describe "delay" [Test.it "connect" connectDeadline, Test.it "read" readDeadline,
                              Test.it "eyeballs" eyeballs, Test.it "loop-eyeballs" loopEyeballs],
       Test.describe "loss" [Test.it "datagrams" datagramLoss, Test.it "stream" streamLoss]]
end

structure NetemMain = Main (struct val name = "net/netem" val tests = NetemTest.tests end)
val () = NetemMain.main ()
