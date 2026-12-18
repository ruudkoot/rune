(* libraries: test/unit net/addr net *)
(* What the sockets of the system do where a test sets the network up: run
   by the runner (tests/runner/tools.sml, libNetNamespace) in a network
   namespace of its own (unshare -rnm), whose loopback interface
   multicasts, whose /etc/hosts gives the name many.test a hundred
   addresses, and whose net.ipv4.ping_group_range the runner sets for the
   second run (RUNE_NETNS_PING=dgram), the first having none, so that Icmp
   falls back to a raw socket. *)
structure NetnsTest =
struct
  val check = Expect.that
  val mode = getOpt (OS.Process.getEnv "RUNE_NETNS_PING", "raw")
  fun kindOf f = (ignore (f ()); NONE) handle NetError.Error {kind, ...} => SOME kind

  fun echoes () =
    let
      val r4 = Icmp.echo {to = IpAddr.loopbackV4, payload = Byte.stringToBytes "hello", deadline = NetDeadline.after (Time.fromSeconds 2)}
      val r6 = Icmp.echo {to = IpAddr.loopbackV6, payload = Byte.stringToBytes "hello", deadline = NetDeadline.after (Time.fromSeconds 2)}
      val again = Icmp.echo {to = IpAddr.loopbackV4, payload = Word8Vector.fromList [], deadline = NetDeadline.after (Time.fromSeconds 2)}
    in
      check ("IPv4 answered by " ^ mode ^ " socket", #from r4 = IpAddr.loopbackV4);
      check ("IPv6 answered", #from r6 = IpAddr.loopbackV6);
      check ("the round trip is short", Time.< (#rtt r4, Time.fromSeconds 1));
      check ("the hop limit of the answer", #hopLimit r4 = SOME 64 orelse #hopLimit r4 = NONE);
      check ("each echo its own sequence number", #sequence again <> #sequence r4);
      check ("a network without a route",
             kindOf (fn () => Icmp.echo {to = valOf (IpAddr.fromString "10.255.255.1"), payload = Word8Vector.fromList [],
                                         deadline = NetDeadline.after (Time.fromMilliseconds 300)})
             = SOME NetError.NetworkUnreachable)
    end

  (* F6: every address of a host, where gethostbyname kept the first, or as
     many as fitted in 1024 bytes *)
  fun manyAddresses () =
    let
      val expected = List.tabulate (100, fn i => "10.9." ^ Int.toString ((i + 1) div 250) ^ "." ^ Int.toString ((i + 1) mod 250 + 1))
      val entry = valOf (NetHostDB.getByName "many.test")
      val got = List.map NetHostDB.toString (NetHostDB.addrs entry)
      val looked = List.map IpAddr.toString (NetResolver.lookup (NetResolver.system, {host = "many.test", family = NetResolver.OnlyV4,
                                                                                       deadline = NetDeadline.never}))
      fun sameSet (a, b) = List.length a = List.length b andalso List.all (fn x => List.exists (fn y => x = y) b) a
    in
      check ("NetHostDB has all hundred: " ^ Int.toString (List.length got), sameSet (got, expected));
      check ("and so does NetResolver: " ^ Int.toString (List.length looked), sameSet (looked, expected))
    end

  (* multicast on the loopback interface, which run.sh made able to *)
  fun multicast () =
    let
      val lo = valOf (NetInterface.loopback ())
      val group = valOf (IpAddr.fromString "239.255.42.99")
      val r = Udp.bind' {addr = SockAddr.ip (IpAddr.anyV4, 0), settings = [SockOpt.set (SockOpt.reuseAddress, true)]}
      val port = valOf (SockAddr.port (Udp.localAddr r))
      val () = Udp.join (r, {group = group, interface = SOME (#index lo), source = NONE})
      val s = Udp.unbound IpAddr.V4
      val () = Udp.set (s, SockOpt.multicastInterface, #index lo)
      val () = Udp.sendTo (s, SockAddr.ip (group, port), Word8VectorSlice.full (Byte.stringToBytes "to the group"))
      val () = Udp.setReadDeadline (r, NetDeadline.after (Time.fromSeconds 2))
      val buf = Word8Array.array (100, 0w0)
      val got = (SOME (#1 (Udp.recvFrom (r, Word8ArraySlice.full buf)))) handle NetError.Error _ => NONE
      val () = Udp.leave (r, {group = group, interface = SOME (#index lo), source = NONE})
      val () = Udp.sendTo (s, SockAddr.ip (group, port), Word8VectorSlice.full (Byte.stringToBytes "after leaving"))
      val () = Udp.setReadDeadline (r, NetDeadline.after (Time.fromMilliseconds 100))
      val after = kindOf (fn () => Udp.recvFrom (r, Word8ArraySlice.full buf))
    in
      check ("the loopback interface multicasts", #multicast lo);
      check ("the group's datagram", got = SOME 12);
      check ("none after leaving", after = SOME NetError.TimedOut);
      Udp.close s;
      Udp.close r
    end

  val tests =
    Test.describe "net/netns"
      [Test.it "icmp" echoes, Test.it "many-addresses" manyAddresses, Test.it "multicast" multicast]
end

structure NetnsMain = Main (struct val name = "net/netns" val tests = NetnsTest.tests end)
val () = NetnsMain.main ()
