(* libraries: test/unit net/addr net *)
(* SimNet: streams, datagrams with loss and reordering, partitions,
   deadlines and Happy Eyeballs on the virtual clock, at the exact instants
   the model gives; refusals, resets, back-pressure, bandwidth, names,
   interfaces and echoes; servers of the shared loop with many clients; and
   the same seed giving the same trace. The scenarios the system's driver
   shares are in tests/lib/net/conformance.sml. *)
structure SimTest =
struct
  structure E = NetError

  val ms = Time.fromMilliseconds
  val ip = valOf o IpAddr.fromString
  fun msOf t = IntInf.toInt (Time.toMilliseconds t)
  fun bytes s = Word8VectorSlice.full (Byte.stringToBytes s)
  fun text (arr, n) = Byte.bytesToString (Word8ArraySlice.vector (Word8ArraySlice.slice (arr, 0, SOME n)))
  fun kindText NONE = "no error"
    | kindText (SOME k) = E.kindToString k
  fun kindOf f = (ignore (f ()); NONE) handle E.Error {kind, ...} => SOME kind
  fun expectKind (label, kind, f) = Expect.eq kindText (label, SOME kind, fn () => kindOf f)
  fun clock (label, w, expected) = Expect.eq Int.toString (label, expected, fn () => msOf (SimNet.now w))
  fun lines (label, expected, actual) = Expect.eq (String.concatWith "\n") (label, expected, fn () => actual)

  (* a world of fixed latency, 10 milliseconds a way *)
  fun fixed () = SimNet.world {seed = 0w1, latency = (ms 10, ms 10), loss = 0.0, reorder = 0.0, mtu = 1500}
  fun host (w, name, addrs) = SimNet.host (w, {name = name, addresses = List.map ip addrs})
  fun at (w, h) f = NetDriver.using (SimNet.driver (w, h), f)

  fun two () =
    let val w = fixed ()
    in (w, host (w, "a", ["10.0.0.1", "fd00::1"]), host (w, "b", ["10.0.0.2", "fd00::2"])) end

  (* a listener of b on port 80, a's connection to it and b's end of it *)
  fun connected (w, a, b) =
    let
      val l = at (w, b) (fn () => Tcp.listen (SockAddr.ip (ip "10.0.0.2", 80)))
      val c = at (w, a) (fn () => Tcp.connect (SockAddr.ip (ip "10.0.0.2", 80)))
      val s = at (w, b) (fn () => NetConn.accept l)
    in (l, c, s) end

  fun readText (w, h, c, n) =
    at (w, h) (fn () =>
                 let val buf = Word8Array.array (n, 0w0)
                 in NetConn.readExactly (c, Word8ArraySlice.full buf); text (buf, n) end)

  fun streams () =
    let
      val (w, a, b) = two ()
      val (l, c, s) = connected (w, a, b)
      val () = clock ("connected after a round trip", w, 20)
      val () = at (w, a) (fn () => NetConn.writeString (c, "hello"))
      val () = Expect.eq (fn x => x) ("read", "hello", fn () => readText (w, b, s, 5))
      val () = clock ("which arrived after the latency", w, 30)
      val () = Expect.check ("the addresses of the ends",
                             fn () => NetConn.peerAddr s = SockAddr.ip (ip "10.0.0.1", 49152)
                                      andalso NetConn.localAddr c = SockAddr.ip (ip "10.0.0.1", 49152)
                                      andalso NetConn.localAddr s = SockAddr.ip (ip "10.0.0.2", 80))
      val () = lines ("the trace", ["0.000000 b: listen 10.0.0.2:80",
                                    "0.000000 a: connect 10.0.0.1:49152 -> 10.0.0.2:80",
                                    "0.010000 b: syn 10.0.0.1:49152 -> 10.0.0.2:80 accepted",
                                    "0.020000 a: connected 10.0.0.1:49152 -> 10.0.0.2:80",
                                    "0.030000 b: 5 bytes 10.0.0.1:49152 -> 10.0.0.2:80"], SimNet.trace w)
      (* a megabyte, written in direct style while b reads it on the loop *)
      val lp = SimNet.loop w
      val total = 1000000
      val sum = ref 0
      val count = ref 0
      val ended = ref false
      val buf = Word8Array.array (10000, 0w0)
      fun drain () =
        ignore (NetLoop.read (lp, s, Word8ArraySlice.full buf, fn
                  E.Done 0 => ended := true
                | E.Done n => (count := !count + n;
                               Word8ArraySlice.app (fn x => sum := (!sum + Word8.toInt x) mod 1000003)
                                                   (Word8ArraySlice.slice (buf, 0, SOME n));
                               drain ())
                | E.Failed _ => ()))
      val data = Word8Vector.tabulate (total, fn i => Word8.fromInt (i mod 253))
      val expected = Word8Vector.foldl (fn (x, k) => (k + Word8.toInt x) mod 1000003) 0 data
      val () = SimNet.run (w, fn () => (drain (); at (w, a) (fn () => (NetConn.writeAll (c, [Word8VectorSlice.full data]);
                                                                      NetConn.shutdownWrite c))))
    in
      Expect.eq Int.toString ("every byte", total, fn () => !count);
      Expect.eq Int.toString ("in order", expected, fn () => !sum);
      Expect.that ("then the end", !ended);
      List.app NetConn.close [c, s];
      NetConn.closeListener l
    end

  fun refused () =
    let
      val (w, a, b) = two ()
      val _ = at (w, b) (fn () => Tcp.listen (SockAddr.ip (ip "10.0.0.2", 80)))
    in
      expectKind ("nothing listens on 81", E.Refused, fn () => at (w, a) (fn () => Tcp.connect (SockAddr.ip (ip "10.0.0.2", 81))));
      clock ("refused after a round trip", w, 20);
      expectKind ("nor on its other address", E.Refused, fn () => at (w, a) (fn () => Tcp.connect (SockAddr.ip (ip "fd00::2", 80))));
      clock ("another round trip", w, 40);
      (* the loop's connection: the error waits on the socket *)
      let
        val d = SimNet.driver (w, a)
        val h = #socket d (NetDriver.Inet, NetDriver.Stream, 6)
        val started = #startConnect d (h, SockAddr.ip (ip "10.0.0.2", 81))
        val () = SimNet.advance (w, ms 20)
      in
        Expect.that ("a connection begun waits", not started);
        Expect.eq (fn NONE => "none" | SOME k => E.kindToString k)
                  ("the pending error", SOME E.Refused, fn () => SockOpt.read (SockOpt.pendingError, d, h));
        Expect.eq (fn NONE => "none" | SOME k => E.kindToString k)
                  ("read and cleared", NONE, fn () => SockOpt.read (SockOpt.pendingError, d, h));
        #close d h
      end
    end

  fun resets () =
    let
      val (w, a, b) = two ()
      val (l, c, s) = connected (w, a, b)
      val () = at (w, b) (fn () => NetConn.abort s)
      val () = expectKind ("an abort resets the peer", E.Reset,
                           fn () => at (w, a) (fn () => NetConn.read (c, Word8ArraySlice.full (Word8Array.array (4, 0w0)))))
      val () = clock ("after the latency", w, 30)
      val () = Expect.eq Int.toString ("then the end", 0,
                                       fn () => at (w, a) (fn () => NetConn.read (c, Word8ArraySlice.full (Word8Array.array (4, 0w0)))))
      val () = expectKind ("and writes fail", E.Reset, fn () => at (w, a) (fn () => NetConn.writeString (c, "x")))
      val () = NetConn.close c
      (* a close that leaves bytes unread *)
      val c = at (w, a) (fn () => Tcp.connect (SockAddr.ip (ip "10.0.0.2", 80)))
      val s = at (w, b) (fn () => NetConn.accept l)
      val () = at (w, a) (fn () => NetConn.writeString (c, "unread"))
      val () = SimNet.advance (w, ms 10)
      val () = NetConn.close s
      val () = expectKind ("a close with bytes unread resets", E.Reset,
                           fn () => at (w, a) (fn () => NetConn.read (c, Word8ArraySlice.full (Word8Array.array (4, 0w0)))))
      val () = NetConn.close c
      (* bytes that reach a closed socket *)
      val c = at (w, a) (fn () => Tcp.connect (SockAddr.ip (ip "10.0.0.2", 80)))
      val s = at (w, b) (fn () => NetConn.accept l)
      val () = NetConn.close s
      val () = Expect.eq Int.toString ("the end of the stream", 0,
                                       fn () => at (w, a) (fn () => NetConn.read (c, Word8ArraySlice.full (Word8Array.array (4, 0w0)))))
      val () = at (w, a) (fn () => NetConn.writeString (c, "late"))
      val () = SimNet.advance (w, ms 20)
    in
      expectKind ("bytes after the peer closed reset", E.Reset, fn () => at (w, a) (fn () => NetConn.writeString (c, "later")));
      NetConn.close c;
      NetConn.closeListener l
    end

  fun deadlines () =
    let
      val (w, a, b) = two ()
      val (l, c, s) = connected (w, a, b)
      val buf = Word8Array.array (8, 0wxEE)
      val () = at (w, a) (fn () => NetConn.setReadDeadline (c, NetDeadline.after (ms 50)))
      val () = expectKind ("a read", E.TimedOut, fn () => NetConn.read (c, Word8ArraySlice.full buf))
      val () = clock ("at its deadline", w, 70)
      val () = Expect.that ("having moved nothing", Word8Array.all (fn x => x = 0wxEE) buf)
      (* data that arrives at the deadline's instant is read *)
      val () = at (w, b) (fn () => NetConn.writeString (s, "just"))
      val () = at (w, a) (fn () => NetConn.setReadDeadline (c, NetDeadline.after (ms 10)))
      val () = Expect.eq (fn x => x) ("a completion at the deadline wins", "just", fn () => readText (w, a, c, 4))
      val () = clock ("at that instant", w, 80)
      val () = at (w, a) (fn () => NetConn.setReadDeadline (c, NetDeadline.never))
      (* connecting to an address no host has *)
      val () = expectKind ("a connection into the void", E.TimedOut,
                           fn () => at (w, a) (fn () => Tcp.connect' {remote = SockAddr.ip (ip "10.9.9.9", 80), source = NONE,
                                                                       deadline = NetDeadline.after (ms 300), settings = []}))
      val () = clock ("at its deadline", w, 380)
      val () = expectKind ("an accept nobody answers", E.TimedOut,
                           fn () => at (w, b) (fn () => NetConn.accept' (l, NetDeadline.after (ms 70))))
      val () = clock ("at its deadline", w, 450)
      (* a timer of the loop *)
      val fired = ref ~1
      val () = SimNet.run (w, fn () => ignore (NetLoop.after (SimNet.loop w, ms 125, fn () => fired := msOf (SimNet.now w))))
      val () = Expect.eq Int.toString ("a timer of the loop", 575, fn () => !fired)
      val ticks = ref []
      val t = at (w, a) (fn () => NetLoop.every (SimNet.loop w, ms 100, fn () => ticks := msOf (SimNet.now w) :: !ticks))
      val () = SimNet.advance (w, ms 350)
      val () = NetLoop.cancel t
      val () = Expect.eq (String.concatWith " " o List.map Int.toString) ("every 100 milliseconds", [675, 775, 875], fn () => List.rev (!ticks))
      val () = clock ("advanced", w, 925)
      (* a loop of the program's own, which waits in direct style *)
      val own = ref ~1
      val () = SimNet.run (w, fn () =>
                 let val l2 = NetLoop.create ()
                 in ignore (NetLoop.after (l2, ms 30, fn () => own := msOf (SimNet.now w))); NetLoop.run l2 end)
      val () = Expect.eq Int.toString ("a loop of one's own", 955, fn () => !own)
    in
      Expect.raises ("an accept with no deadline that nothing can end is stuck",
                     fn SimNet.Stuck _ => true | _ => false, fn () => at (w, b) (fn () => NetConn.accept l));
      List.app NetConn.close [c, s];
      NetConn.closeListener l
    end

  fun backPressure () =
    let
      val (w, a, b) = two ()
      val (l, c, s) = connected (w, a, b)
      val chunk = Word8VectorSlice.full (Word8Vector.tabulate (16384, fn _ => 0w7))
      fun fill k = if k >= 131072 then k else fill (k + at (w, a) (fn () => NetConn.write (c, [chunk])))
      val written = fill 0
      val () = at (w, a) (fn () => NetConn.setWriteDeadline (c, NetDeadline.after (ms 50)))
      val moved = (ignore (at (w, a) (fn () => NetConn.write (c, [chunk]))); ~1)
                  handle E.Error {kind = E.TimedOut, transferred, ...} => transferred
      val () = clock ("the write waited for its deadline", w, 70)
      val () = Expect.eq Int.toString ("the window, 64 KiB each side", 131072, fn () => written)
      val () = Expect.eq Int.toString ("the write that timed out moved nothing", 0, fn () => moved)
      val _ = at (w, b) (fn () => NetConn.read (s, Word8ArraySlice.full (Word8Array.array (1000, 0w0))))
      val () = at (w, a) (fn () => NetConn.setWriteDeadline (c, NetDeadline.never))
    in
      Expect.eq Int.toString ("a read opens the window by what it read", 1000,
                              fn () => at (w, a) (fn () => NetConn.write (c, [chunk])));
      List.app NetConn.close [c, s];
      NetConn.closeListener l
    end

  fun bandwidth () =
    let
      val (w, a, b) = two ()
      val () = SimNet.link (w, a, b, {latency = ms 5, loss = 0.0, bandwidth = SOME 1000})
      val (l, c, s) = connected (w, a, b)
      val () = clock ("a link's latency", w, 10)
      val () = at (w, a) (fn () => NetConn.writeAll (c, [Word8VectorSlice.full (Word8Vector.tabulate (500, fn _ => 0w1)),
                                                         Word8VectorSlice.full (Word8Vector.tabulate (250, fn _ => 0w2))]))
      val _ = readText (w, b, s, 750)
    in
      clock ("750 bytes at 1000 a second, then the latency", w, 10 + 750 + 5);
      Expect.check ("the round trip", fn () => #rtt (valOf (Tcp.info c)) = ms 10);
      List.app NetConn.close [c, s];
      NetConn.closeListener l
    end

  fun partitions () =
    let
      val (w, a, b) = two ()
      val (l, c, s) = connected (w, a, b)
      val ub = at (w, b) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.2", 53)))
      val ua = at (w, a) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.1", 0)))
      val () = SimNet.partition (w, [a], [b])
      val () = at (w, a) (fn () => (NetConn.writeString (c, "during");
                                    Udp.sendTo (ua, SockAddr.ip (ip "10.0.0.2", 53), bytes "gone")))
      val () = at (w, b) (fn () => NetConn.setReadDeadline (s, NetDeadline.after (ms 100)))
      val () = expectKind ("the stream waits", E.TimedOut, fn () => NetConn.read (s, Word8ArraySlice.full (Word8Array.array (8, 0w0))))
      val () = clock ("for the deadline", w, 120)
      val () = Expect.eq kindText ("an echo across it is not answered", SOME E.TimedOut,
                                   fn () => kindOf (fn () => at (w, a) (fn () => Icmp.echo {to = ip "10.0.0.2", payload = Word8Vector.fromList [],
                                                                                            deadline = NetDeadline.after (ms 100)})))
      val () = SimNet.advance (w, ms 280)
      val () = SimNet.heal w
      val () = at (w, b) (fn () => NetConn.setReadDeadline (s, NetDeadline.never))
      val () = Expect.eq (fn x => x) ("then it arrives", "during", fn () => readText (w, b, s, 6))
      val () = clock ("a latency after the heal", w, 510)
      val () = at (w, b) (fn () => Udp.setReadDeadline (ub, NetDeadline.after (ms 50)))
      val () = expectKind ("the datagram was lost", E.TimedOut, fn () => Udp.recv (ub, Word8ArraySlice.full (Word8Array.array (8, 0w0))))
      val t = SimNet.trace w
      fun has s = List.exists (fn l => String.isSubstring s l) t
    in
      Expect.that ("the trace says so", has "0.020000 partition a | b" andalso has "0.030000 a: 6 bytes 10.0.0.1:49152 -> 10.0.0.2:80 held by a partition"
                                        andalso has "0.030000 b: datagram 4 bytes 10.0.0.1:49153 -> 10.0.0.2:53 lost: partitioned"
                                        andalso has "0.500000 heal" andalso has "0.510000 b: 6 bytes 10.0.0.1:49152 -> 10.0.0.2:80");
      List.app NetConn.close [c, s];
      NetConn.closeListener l;
      List.app Udp.close [ua, ub]
    end

  (* a stream on a path that loses 30%: a segment lost is sent again after
     200 milliseconds, then 400, and those behind it wait for it *)
  fun lossTrace () =
    let
      val w = SimNet.world {seed = 0w3, latency = (ms 10, ms 10), loss = 0.3, reorder = 0.0, mtu = 1500}
      val a = host (w, "a", ["10.0.0.1"])
      val b = host (w, "b", ["10.0.0.2"])
      val (l, c, s) = connected (w, a, b)
      val () = at (w, a) (fn () => List.app (fn t => NetConn.writeString (c, t)) ["one", "two", "three"])
      val () = Expect.eq (fn x => x) ("in order", "onetwothree", fn () => readText (w, b, s, 11))
    in
      lines ("the trace", ["0.000000 b: listen 10.0.0.2:80",
                           "0.000000 a: connect 10.0.0.1:49152 -> 10.0.0.2:80",
                           "0.000000 a: syn 10.0.0.1:49152 -> 10.0.0.2:80 lost, sent again",
                           "0.210000 b: syn 10.0.0.1:49152 -> 10.0.0.2:80 accepted",
                           "0.220000 a: connected 10.0.0.1:49152 -> 10.0.0.2:80",
                           "0.220000 a: 3 bytes 10.0.0.1:49152 -> 10.0.0.2:80 lost, sent again",
                           "0.220000 a: 3 bytes 10.0.0.1:49152 -> 10.0.0.2:80 lost, sent again",
                           "0.220000 a: 3 bytes 10.0.0.1:49152 -> 10.0.0.2:80 lost, sent again",
                           "0.830000 b: 3 bytes 10.0.0.1:49152 -> 10.0.0.2:80",
                           "0.830000 b: 3 bytes 10.0.0.1:49152 -> 10.0.0.2:80",
                           "0.830000 b: 5 bytes 10.0.0.1:49152 -> 10.0.0.2:80"], SimNet.trace w);
      Expect.check ("the segments sent again", fn () => Option.map #retransmits (Tcp.info c) = SOME 4);
      List.app NetConn.close [c, s];
      NetConn.closeListener l
    end

  (* the datagrams of 0 to 99, sent a millisecond apart, as b received them *)
  fun datagramRun (seed, latency, loss, reorder) =
    let
      val w = SimNet.world {seed = seed, latency = latency, loss = loss, reorder = reorder, mtu = 1500}
      val a = host (w, "a", ["10.0.0.1"])
      val b = host (w, "b", ["10.0.0.2"])
      val ub = at (w, b) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.2", 9000)))
      val ua = at (w, a) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.1", 0)))
      val () = List.app (fn i => (at (w, a) (fn () => Udp.sendTo (ua, SockAddr.ip (ip "10.0.0.2", 9000), bytes (Int.toString i)));
                                  SimNet.advance (w, ms 1)))
                        (List.tabulate (100, fn i => i))
      val buf = Word8Array.array (16, 0w0)
      fun receive acc =
        case (SOME (at (w, b) (fn () => (Udp.setReadDeadline (ub, NetDeadline.after (ms 200)); Udp.recv (ub, Word8ArraySlice.full buf))))
              handle E.Error {kind = E.TimedOut, ...} => NONE) of
          SOME n => receive (valOf (Int.fromString (text (buf, n))) :: acc)
        | NONE => List.rev acc
    in (receive [], SimNet.trace w) end

  fun sorted (x :: (rest as y :: _)) = x < y andalso sorted rest
    | sorted _ = true
  fun distinct [] = true
    | distinct (x :: rest) = not (List.exists (fn y => y = x) rest) andalso distinct rest

  fun datagrams () =
    let
      val (lossy, _) = datagramRun (0w5, (ms 10, ms 10), 0.25, 0.0)
      val (shuffled, _) = datagramRun (0w5, (ms 10, ms 10), 0.0, 0.25)
      val (both, trace1) = datagramRun (0w9, (ms 5, ms 25), 0.1, 0.1)
      val (both', trace2) = datagramRun (0w9, (ms 5, ms 25), 0.1, 0.1)
      val (other, trace3) = datagramRun (0w10, (ms 5, ms 25), 0.1, 0.1)
    in
      Expect.that ("loss loses some, in order", length lossy > 50 andalso length lossy < 100 andalso sorted lossy);
      Expect.that ("reordering loses none and shuffles", length shuffled = 100 andalso not (sorted shuffled) andalso distinct shuffled);
      Expect.that ("both", distinct both andalso length both < 100 andalso not (sorted both));
      Expect.that ("the same seed, the same run", both = both' andalso trace1 = trace2);
      Expect.that ("another seed, another", other <> both andalso trace3 <> trace1)
    end

  fun udp () =
    let
      val w = SimNet.world {seed = 0w1, latency = (ms 10, ms 10), loss = 0.0, reorder = 0.0, mtu = 1200}
      val a = host (w, "a", ["10.0.0.1"])
      val b = host (w, "b", ["10.0.0.2"])
      val ub = at (w, b) (fn () => Udp.bind (SockAddr.ip (IpAddr.anyV6, 53)))
      val () = Udp.set (ub, SockOpt.receivePacketInfo, true)
      val () = Udp.set (ub, SockOpt.receiveHopLimit, true)
      val ua = at (w, a) (fn () => Udp.unbound IpAddr.V4)
      val to = SockAddr.ip (ip "10.0.0.2", 53)
      val () = expectKind ("more than the MTU", E.MessageTooLong,
                           fn () => at (w, a) (fn () => Udp.sendTo (ua, to, Word8VectorSlice.full (Word8Vector.tabulate (1201, fn _ => 0w0)))))
      val () = at (w, a) (fn () => Udp.sendTo (ua, to, Word8VectorSlice.full (Word8Vector.tabulate (1200, fn i => Word8.fromInt (i mod 256)))))
      val buf = Word8Array.array (1500, 0w0)
      val (n, info) = at (w, b) (fn () => Udp.recvMsg (ub, Word8ArraySlice.full buf))
    in
      Expect.eq Int.toString ("the MTU itself", 1200, fn () => n);
      Expect.eq (fn x => x) ("an IPv6 socket on :: hears IPv4, mapped", "[::ffff:10.0.0.1]:49152", fn () => SockAddr.toString (#source info));
      Expect.that ("where it was sent", #destination info = SOME (IpAddr.toMapped (ip "10.0.0.2")) andalso #interface info = SOME 2);
      Expect.that ("its hop limit", #hopLimit info = SOME 64 andalso #trafficClass info = NONE andalso not (#truncated info));
      clock ("after the latency", w, 10);
      (* a connected socket hears its peer alone *)
      let
        val uc = at (w, a) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.1", 7000)))
        val () = at (w, a) (fn () => Udp.connect (uc, SockAddr.ip (ip "10.0.0.2", 53)))
        val () = at (w, b) (fn () => Udp.sendTo (ub, SockAddr.ip (ip "10.0.0.1", 7000), bytes "peer"))
        val stranger = at (w, b) (fn () => Udp.bind (SockAddr.ip (ip "10.0.0.2", 54)))
        val () = at (w, b) (fn () => Udp.sendTo (stranger, SockAddr.ip (ip "10.0.0.1", 7000), bytes "stranger"))
        val () = Udp.setReadDeadline (uc, NetDeadline.after (ms 100))
        val k = at (w, a) (fn () => Udp.recv (uc, Word8ArraySlice.full buf))
      in
        Expect.eq (fn x => x) ("its peer", "peer", fn () => text (buf, k));
        expectKind ("not another", E.TimedOut, fn () => at (w, a) (fn () => Udp.recv (uc, Word8ArraySlice.full buf)));
        List.app Udp.close [uc, stranger]
      end;
      List.app Udp.close [ua, ub]
    end

  fun happyEyeballs () =
    let
      fun attempt (blackhole, delay) =
        let
          val w = fixed ()
          val c = host (w, "client", ["10.0.0.1", "fd00::1"])
          val s6 = host (w, "www", ["fd00::2"])
          val s4 = host (w, "www", ["10.0.0.2"])
          val () = if blackhole then (ignore (at (w, s6) (fn () => Tcp.listen (SockAddr.ip (IpAddr.anyV6, 443))));
                                      SimNet.partition (w, [c], [s6]))
                   else ()
          val _ = at (w, s4) (fn () => Tcp.listen (SockAddr.ip (IpAddr.anyV4, 443)))
          val conn = at (w, c) (fn () =>
                                  Tcp.connectHost' {host = "www", port = 443, resolver = NetResolver.system,
                                                    family = NetResolver.AnyFamily, deadline = NetDeadline.never,
                                                    attemptDelay = delay, settings = []})
        in (SockAddr.toString (NetConn.peerAddr conn), msOf (SimNet.now w), SimNet.trace w) end
      val (peer, t, trace) = attempt (true, Tcp.defaultAttemptDelay)
      val (peer', t', _) = attempt (true, ms 100)
      val (peer'', t'', _) = attempt (false, Tcp.defaultAttemptDelay)
    in
      Expect.eq (fn x => x) ("IPv4 wins where IPv6 is cut off", "10.0.0.2:443", fn () => peer);
      Expect.eq Int.toString ("at the attempt delay and a round trip", 270, fn () => t);
      lines ("the trace", ["0.000000 www: listen [::]:443",
                           "0.000000 partition client | www",
                           "0.000000 www: listen 0.0.0.0:443",
                           "0.000000 client: connect [fd00::1]:49152 -> [fd00::2]:443",
                           "0.010000 client: syn [fd00::1]:49152 -> [fd00::2]:443 held by a partition",
                           "0.250000 client: connect 10.0.0.1:49153 -> 10.0.0.2:443",
                           "0.260000 www: syn 10.0.0.1:49153 -> 10.0.0.2:443 accepted",
                           "0.270000 client: connected 10.0.0.1:49153 -> 10.0.0.2:443"], trace);
      Expect.that ("a shorter delay", peer' = peer andalso t' = 120);
      Expect.eq Int.toString ("a refusal starts the next attempt at once", 40, fn () => t'');
      Expect.eq (fn x => x) ("by IPv4", "10.0.0.2:443", fn () => peer'')
    end

  (* fifty clients of the shared loop, each its own host, and an echo
     server of it *)
  fun manyClients () =
    let
      val w = SimNet.world {seed = 0w3, latency = (ms 2, ms 30), loss = 0.05, reorder = 0.0, mtu = 1500}
      val server = host (w, "server", ["10.0.0.1"])
      val lp = SimNet.loop w
      val peers = ref []
      fun serve conn =
        let
          val buf = Word8Array.array (64, 0w0)
          fun again () =
            ignore (NetLoop.read (lp, conn, Word8ArraySlice.full buf, fn
                      E.Done 0 => NetConn.close conn
                    | E.Done n => ignore (NetLoop.write (lp, conn, [Word8VectorSlice.full (Word8ArraySlice.vector (Word8ArraySlice.slice (buf, 0, SOME n)))],
                                                         fn E.Done () => again () | E.Failed _ => NetConn.close conn))
                    | E.Failed _ => NetConn.close conn))
        in peers := NetConn.peerAddr conn :: !peers; again () end
      val l = at (w, server) (fn () => Tcp.listen (SockAddr.ip (ip "10.0.0.1", 7)))
      val _ = at (w, server) (fn () => NetLoop.acceptEach (lp, l, fn E.Done c => serve c | E.Failed _ => ()))
      val answers = ref []
      fun client i =
        let
          val h = host (w, "c" ^ Int.toString i, ["10.1." ^ Int.toString (i div 100) ^ "." ^ Int.toString (i mod 100 + 1)])
          val message = "hello from " ^ Int.toString i
          val buf = Word8Array.array (size message, 0w0)
        in
          at (w, h) (fn () =>
            ignore (NetLoop.connect (lp, {remote = SockAddr.ip (ip "10.0.0.1", 7), deadline = NetDeadline.never, settings = []}, fn
                      E.Done c =>
                        ignore (NetLoop.write (lp, c, [bytes message], fn _ =>
                          ignore (NetLoop.read (lp, c, Word8ArraySlice.full buf, fn
                                    E.Done n => (answers := text (buf, n) :: !answers; NetConn.close c)
                                  | E.Failed _ => NetConn.close c))))
                    | E.Failed _ => ())))
        end
      val result = SimNet.run (w, fn () => (List.app client (List.tabulate (50, fn i => i)); "set up"))
      val expected = List.tabulate (50, fn i => "hello from " ^ Int.toString i)
    in
      Expect.eq (fn x => x) ("run gives what its function gave", "set up", fn () => result);
      Expect.eq Int.toString ("every client answered", 50, fn () => length (!answers));
      Expect.that ("with its own words", List.all (fn m => List.exists (fn a => a = m) (!answers)) expected);
      Expect.eq Int.toString ("from fifty peers", 50, fn () => length (!peers));
      Expect.that ("a lost segment is sent again", List.exists (String.isSubstring "lost, sent again") (SimNet.trace w));
      Expect.that ("and the clock stops when nothing is left", Time.< (SimNet.now w, Time.fromSeconds 10));
      NetConn.closeListener l
    end

  fun backlog () =
    let
      val (w, a, b) = two ()
      val c2 = host (w, "c2", ["10.0.0.3"])
      val l = at (w, b) (fn () => Tcp.listen' {addr = SockAddr.ip (ip "10.0.0.2", 80), backlog = 1, settings = []})
      val c = at (w, a) (fn () => Tcp.connect (SockAddr.ip (ip "10.0.0.2", 80)))
      val accepted = ref []
      val lp = SimNet.loop w
      val _ = at (w, b) (fn () => NetLoop.after (lp, ms 500, fn () => accepted := NetConn.accept l :: !accepted))
      val c' = at (w, c2) (fn () => Tcp.connect (SockAddr.ip (ip "10.0.0.2", 80)))
    in
      clock ("the second is let in when its syn comes again, a second later", w, 1040);
      Expect.that ("the trace says why", List.exists (String.isSubstring "dropped: the backlog is full") (SimNet.trace w));
      expectKind ("a third, which nobody lets in, gives up", E.TimedOut,
                  fn () => at (w, c2) (fn () => Tcp.connect (SockAddr.ip (ip "10.0.0.2", 80))));
      clock ("127 seconds after its syn first came, as Linux's does", w, 1050 + 127000);
      List.app NetConn.close (c :: c' :: !accepted);
      NetConn.closeListener l
    end

  fun local' () =
    let
      val (w, a, b) = two ()
      val (x, y) = at (w, a) (fn () => UnixSocket.pair ())
      val () = NetConn.writeString (x, "pair")
      val () = Expect.eq (fn x => x) ("a pair", "pair", fn () => readText (w, a, y, 4))
      val l = at (w, a) (fn () => UnixSocket.listen "/run/a.sock")
      val c = at (w, a) (fn () => UnixSocket.connect "/run/a.sock")
      val s = NetConn.accept l
      val () = NetConn.writeString (c, "path")
      val () = Expect.eq (fn x => x) ("by a path", "path", fn () => readText (w, a, s, 4))
      val () = clock ("at once", w, 0)
      val () = expectKind ("another host's paths are its own", E.Refused, fn () => at (w, b) (fn () => UnixSocket.connect "/run/a.sock"))
      val d1 = at (w, a) (fn () => UnixSocket.bindDgram "/run/one")
      val d2 = at (w, a) (fn () => UnixSocket.bindDgram "/run/two")
      val () = at (w, a) (fn () => UnixSocket.sendTo (d1, "/run/two", bytes "note"))
      val buf = Word8Array.array (8, 0w0)
      val () = Expect.check ("a datagram by path",
                             fn () => at (w, a) (fn () => UnixSocket.recvFrom (d2, Word8ArraySlice.full buf)) = (4, "/run/one")
                                      andalso text (buf, 4) = "note")
      val () = List.app UnixSocket.closeDgram [d1, d2]
      (* the loopback address *)
      val l4 = at (w, a) (fn () => Tcp.listen (SockAddr.ip (IpAddr.anyV4, 8080)))
      val c4 = at (w, a) (fn () => Tcp.connect (SockAddr.ip (IpAddr.loopbackV4, 8080)))
      val () = clock ("loopback takes no time", w, 0)
      val s4 = NetConn.accept l4
    in
      Expect.check ("its addresses", fn () => NetConn.peerAddr s4 = NetConn.localAddr c4
                                              andalso NetConn.localAddr s4 = SockAddr.ip (IpAddr.loopbackV4, 8080));
      List.app NetConn.close [x, y, c, s, c4, s4];
      List.app NetConn.closeListener [l, l4]
    end

  fun names () =
    let
      val (w, a, b) = two ()
    in
      Expect.check ("a host's name", fn () => at (w, a) (fn () => NetResolver.lookupHost "B.") = [ip "10.0.0.2", ip "fd00::2"]);
      Expect.check ("by family", fn () => at (w, a) (fn () => NetResolver.lookup (NetResolver.system,
                                                     {host = "b", family = NetResolver.OnlyV6, deadline = NetDeadline.never})) = [ip "fd00::2"]);
      Expect.check ("the world's resolver, whatever driver is current",
                    fn () => NetResolver.lookup (SimNet.resolver w, {host = "a", family = NetResolver.OnlyV4, deadline = NetDeadline.never})
                             = [ip "10.0.0.1"]);
      expectKind ("a name no host has", E.NameNotFound, fn () => at (w, a) (fn () => NetResolver.lookupHost "nowhere"));
      Expect.check ("the names of an address", fn () => at (w, a) (fn () => NetResolver.reverse (NetResolver.system, ip "fd00::2", NetDeadline.never)) = ["b"]);
      Expect.check ("interfaces", fn () => List.map #name (at (w, b) NetInterface.list) = ["lo", "eth0"]);
      Expect.check ("the addresses of eth0",
                    fn () => List.map #addr (#addresses (List.nth (at (w, b) NetInterface.list, 1))) = [ip "10.0.0.2", ip "fd00::2"]);
      Expect.check ("an echo, after a round trip",
                    fn () => #rtt (at (w, a) (fn () => Icmp.echo {to = ip "fd00::2", payload = Word8Vector.fromList [0w1],
                                                                   deadline = NetDeadline.after (ms 100)})) = ms 20);
      clock ("echoed", w, 20);
      expectKind ("a host that is not there", E.TimedOut,
                  fn () => at (w, a) (fn () => Icmp.echo {to = ip "10.9.9.9", payload = Word8Vector.fromList [],
                                                           deadline = NetDeadline.after (ms 100)}));
      clock ("waited for its deadline", w, 120);
      expectKind ("an address of another host", E.AddressInUse, fn () => host (w, "c", ["10.0.0.2"]));
      expectKind ("binding an address of another host", E.AddressNotAvailable,
                  fn () => at (w, a) (fn () => Tcp.listen (SockAddr.ip (ip "10.0.0.2", 80))));
      expectKind ("a family the host has not", E.NetworkUnreachable,
                  fn () => at (w, host (w, "v4", ["10.0.0.9"])) (fn () => Tcp.connect (SockAddr.ip (ip "fd00::2", 80))));
      expectKind ("duplicate addresses on one host rejected", E.AddressInUse,
                  fn () => host (w, "dup", ["10.0.0.50", "10.0.0.50"]))
    end

  fun edgeCases () =
    let
      (* 1. Already-expired deadline raises TimedOut even when unread data is already buffered *)
      val (w, a, b) = two ()
      val (l, c, s) = connected (w, a, b)
      val () = at (w, b) (fn () => NetConn.writeString (s, "ready"))
      val () = SimNet.advance (w, ms 10)
      val buf = Word8Array.array (8, 0wxEE)
      val () = at (w, a) (fn () => NetConn.setReadDeadline (c, NetDeadline.now ()))
      val () = expectKind ("past deadline fails even with buffered data", E.TimedOut,
                           fn () => at (w, a) (fn () => NetConn.read (c, Word8ArraySlice.full buf)))
      val () = Expect.that ("buffer untouched on expired deadline", Word8Array.all (fn x => x = 0wxEE) buf)
      val () = at (w, a) (fn () => NetConn.setReadDeadline (c, NetDeadline.never))
      val () = Expect.eq (fn x => x) ("buffered data still readable after clearing deadline", "ready",
                                      fn () => readText (w, a, c, 5))
      (* Past deadline on connect and echo raises TimedOut immediately *)
      val tBefore = SimNet.now w
      val () = expectKind ("past deadline connect fails immediately", E.TimedOut,
                           fn () => at (w, a) (fn () => Tcp.connect' {remote = SockAddr.ip (ip "10.0.0.2", 80),
                                                                       source = NONE, deadline = NetDeadline.now (), settings = []}))
      val () = expectKind ("past deadline echo fails immediately", E.TimedOut,
                           fn () => at (w, a) (fn () => Icmp.echo {to = ip "10.0.0.2", payload = Word8Vector.fromList [],
                                                                   deadline = NetDeadline.now ()}))
      val () = Expect.check ("clock did not advance on expired connect/echo", fn () => SimNet.now w = tBefore)

      (* 2. Chained 0ms -> delayed timer in NetLoop does not falsely raise Stuck *)
      val lp = SimNet.loop w
      val _ = at (w, a) (fn () =>
        NetLoop.after (lp, Time.zeroTime, fn () =>
          ignore (NetLoop.after (lp, ms 25, fn () => NetConn.writeString (s, "wake")))))
      val () = Expect.eq (fn x => x) ("0ms timer chaining delayed write wakes blocking read", "wake",
                                      fn () => readText (w, a, c, 4))

      (* 3. Zero sendBuffer/receiveBuffer clamps cleanly rather than deadlocking *)
      val () = at (w, a) (fn () => NetConn.set (c, SockOpt.sendBuffer, 0))
      val () = at (w, b) (fn () => NetConn.set (s, SockOpt.receiveBuffer, 0))
      val () = at (w, a) (fn () => NetConn.writeString (c, "ok"))
      val () = Expect.eq (fn x => x) ("clamped buffers still deliver", "ok", fn () => readText (w, b, s, 2))
      val () = List.app NetConn.close [c, s]
      val () = NetConn.closeListener l

      (* 4. Low MTU (< 40) Tcp.info does not underflow segmentSize, and high-byte bandwidth does not overflow *)
      val wLow = SimNet.world {seed = 0w1, latency = (ms 5, ms 5), loss = 0.0, reorder = 0.0, mtu = 20}
      val ha = host (wLow, "a", ["10.0.0.1"])
      val hb = host (wLow, "b", ["10.0.0.2"])
      val () = SimNet.link (wLow, ha, hb, {latency = ms 5, loss = 0.0, bandwidth = SOME 10000000})
      val (ll, cl, sl) = connected (wLow, ha, hb)
      val () = Expect.eq Int.toString ("low MTU clamps MSS to 0", 0, fn () => #segmentSize (valOf (Tcp.info cl)))
      val () = List.app NetConn.close [cl, sl]
      val () = NetConn.closeListener ll

      (* 5. Poller closed, max <= 0, and fairness rotation when more sockets ready than max *)
      val (wp, pa, pb) = two ()
      val dp = SimNet.driver (wp, pa)
      val pol = #poller dp ()
      val h1 = #socket dp (NetDriver.Inet, NetDriver.Dgram, 17)
      val h2 = #socket dp (NetDriver.Inet, NetDriver.Dgram, 17)
      val () = #update pol (h1, NetDriver.writable, 101)
      val () = #update pol (h2, NetDriver.writable, 102)
      val () = Expect.that ("poller max <= 0 returns empty",
                            null (#wait pol (NetDeadline.now (), 0)) andalso null (#wait pol (NetDeadline.now (), ~3)))
      val first1 = #wait pol (NetDeadline.now (), 1)
      val second1 = #wait pol (NetDeadline.now (), 1)
      val () = Expect.that ("poller rotates fairly when truncated at max",
                            List.length first1 = 1 andalso List.length second1 = 1
                            andalso #1 (hd first1) <> #1 (hd second1))
      val () = #close pol ()
      val () = expectKind ("closed poller update raises Closed", E.Closed, fn () => #update pol (h1, NetDriver.readable, 1))
      val () = expectKind ("closed poller wait raises Closed", E.Closed, fn () => #wait pol (NetDeadline.now (), 1))
      val () = (#close dp h1; #close dp h2; ignore pb)

      (* 6. Virtual clock advance saturates safely without Time.Time overflow *)
      val wMax = fixed ()
      val huge = Time.fromMicroseconds (IntInf.fromInt (valOf Int.maxInt))
      val () = SimNet.advance (wMax, ms 100)
      val () = SimNet.advance (wMax, huge)
    in
      Expect.that ("virtual clock saturated cleanly", SimNet.now wMax = huge)
    end

  val tests =
    Test.describe "net/sim"
      [Test.it "streams" streams, Test.it "refused" refused, Test.it "resets" resets, Test.it "deadlines" deadlines,
       Test.it "back-pressure" backPressure, Test.it "bandwidth" bandwidth, Test.it "loss" lossTrace,
       Test.it "partitions" partitions,
       Test.it "datagrams" datagrams, Test.it "udp" udp, Test.it "happy eyeballs" happyEyeballs,
       Test.it "many clients" manyClients, Test.it "backlog" backlog, Test.it "local" local', Test.it "names" names,
       Test.it "edge-cases" edgeCases]
end

structure SimMain = Main (struct val name = "net/sim" val tests = SimTest.tests end)
val () = SimMain.main ()
