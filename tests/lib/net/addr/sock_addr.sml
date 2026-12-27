(* libraries: test/unit *)
(* SockAddr: the text of each kind of address both ways, zones by number
   and by name, ports at their bounds, and the order. *)
structure SockAddrTest =
struct
  val check = Expect.that

  fun addr s = valOf (IpAddr.fromString s)
  fun show NONE = "NONE"
    | show (SOME s) = SockAddr.toString s
  fun same (label, got, expected) = check (label ^ ": expected " ^ expected ^ ", got " ^ got, got = expected)

  fun making () =
    (check ("ip", SockAddr.ip (addr "192.0.2.1", 80) = SockAddr.Ip {addr = addr "192.0.2.1", port = 80, flow = 0w0, scope = 0w0});
     Expect.raises ("ip below 0", fn Domain => true | _ => false, fn () => SockAddr.ip (addr "192.0.2.1", ~1));
     Expect.raises ("ip past 65535", fn Domain => true | _ => false, fn () => SockAddr.ip (addr "192.0.2.1", 65536));
     check ("the ends of ports", SockAddr.port (SockAddr.ip (IpAddr.anyV4, 0)) = SOME 0
                                 andalso SockAddr.port (SockAddr.ip (IpAddr.anyV4, 65535)) = SOME 65535);
     check ("addr and port", SockAddr.addr (SockAddr.ip (addr "::1", 8)) = SOME (addr "::1")
                             andalso SockAddr.addr (SockAddr.Unix "/x") = NONE
                             andalso SockAddr.port (SockAddr.UnixAbstract "x") = NONE);
     check ("withPort", SockAddr.withPort (SockAddr.Ip {addr = addr "fe80::1", port = 1, flow = 0w7, scope = 0w3}, 2)
                        = SockAddr.Ip {addr = addr "fe80::1", port = 2, flow = 0w7, scope = 0w3}
                        andalso SockAddr.withPort (SockAddr.Unix "/x", 2) = SockAddr.Unix "/x");
     Expect.raises ("withPort past 65535", fn Domain => true | _ => false,
                    fn () => SockAddr.withPort (SockAddr.ip (IpAddr.anyV4, 0), 70000)))

  fun writing () =
    List.app (fn (s, out) => same ("toString " ^ out, SockAddr.toString s, out))
      [(SockAddr.ip (addr "192.0.2.1", 80), "192.0.2.1:80"),
       (SockAddr.ip (addr "2001:db8::1", 80), "[2001:db8::1]:80"),
       (SockAddr.Ip {addr = addr "fe80::1", port = 80, flow = 0w0, scope = 0w3}, "[fe80::1%3]:80"),
       (SockAddr.Ip {addr = addr "fe80::1", port = 80, flow = 0w9, scope = 0w4294967295}, "[fe80::1%4294967295]:80"),
       (SockAddr.Ip {addr = addr "10.0.0.1", port = 1, flow = 0w1, scope = 0w1}, "10.0.0.1:1"),
       (SockAddr.ip (addr "::ffff:192.0.2.1", 443), "[::ffff:192.0.2.1]:443"),
       (SockAddr.ip (IpAddr.anyV6, 0), "[::]:0"),
       (SockAddr.Unix "/run/x.sock", "unix:/run/x.sock"),
       (SockAddr.Unix "", "unix:"),
       (SockAddr.UnixAbstract "name", "unix:@name"),
       (SockAddr.UnixAbstract "", "unix:@")]

  fun reading () =
    (List.app (fn (s, out) => same ("fromString " ^ s, show (SockAddr.fromString s), out))
       [("192.0.2.1:80", "192.0.2.1:80"), ("192.0.2.1:0", "192.0.2.1:0"), ("192.0.2.1:65535", "192.0.2.1:65535"),
        ("192.0.2.1:0080", "192.0.2.1:80"), ("[2001:DB8::1]:80", "[2001:db8::1]:80"), ("[fe80::1%3]:80", "[fe80::1%3]:80"),
        ("[fe80::1%0]:80", "[fe80::1]:80"), ("[fe80::1%4294967295]:1", "[fe80::1%4294967295]:1"),
        ("[::ffff:192.0.2.1]:443", "[::ffff:192.0.2.1]:443"), ("unix:/run/x.sock", "unix:/run/x.sock"),
        ("unix:@name", "unix:@name"), ("unix:", "unix:"), ("unix:relative:path", "unix:relative:path"),
        ("192.0.2.1", "NONE"), ("192.0.2.1:", "NONE"), ("192.0.2.1:65536", "NONE"), ("192.0.2.1:-1", "NONE"),
        ("192.0.2.1:+80", "NONE"), ("192.0.2.1:8x", "NONE"), ("192.0.2.01:80", "NONE"), ("2001:db8::1:80", "NONE"),
        ("::1:80", "NONE"), ("[2001:db8::1]", "NONE"), ("[2001:db8::1]80", "NONE"), ("[192.0.2.1]:80", "NONE"),
        ("[fe80::1%]:80", "NONE"), ("[fe80::1%4294967296]:80", "NONE"), ("[fe80::1%eth0]:80", "NONE"),
        ("[fe80::1%3%4]:80", "NONE"), ("192.0.2.1%3:80", "NONE"), ("example.com:80", "NONE"), (":80", "NONE"),
        ("", "NONE"), ("UNIX:/x", "NONE"), (" 192.0.2.1:80", "NONE")];
     check ("oversized port and zone rejected",
            SockAddr.fromString ("192.0.2.1:" ^ CharVector.tabulate (20000, fn _ => #"9")) = NONE
            andalso SockAddr.fromString ("[fe80::1%" ^ CharVector.tabulate (20000, fn _ => #"9") ^ "]:80") = NONE
            andalso SockAddr.fromString ("[" ^ CharVector.tabulate (20000, fn _ => #"a") ^ "]:80") = NONE);
     check ("long leading zeros in port and numeric zone",
            Option.map SockAddr.toString (SockAddr.fromString ("192.0.2.1:" ^ CharVector.tabulate (2000, fn _ => #"0") ^ "80"))
            = SOME "192.0.2.1:80"
            andalso Option.map SockAddr.toString
                      (SockAddr.fromString ("[fe80::1%" ^ CharVector.tabulate (2000, fn _ => #"0") ^ "4294967295]:80"))
                    = SOME "[fe80::1%4294967295]:80");
     check ("flow is not read", SockAddr.fromString "[::1]:80" = SOME (SockAddr.ip (addr "::1", 80))))

  fun zones () =
    let
      fun names "eth0" = SOME 0w2
        | names "lo" = SOME 0w1
        | names _ = NONE
      fun read s = show (SockAddr.fromStringWith names s)
    in
      same ("a name", read "[fe80::1%eth0]:80", "[fe80::1%2]:80");
      same ("another name", read "[fe80::1%lo]:80", "[fe80::1%1]:80");
      same ("an unknown name", read "[fe80::1%wlan0]:80", "NONE");
      same ("a number is not a name", read "[fe80::1%7]:80", "[fe80::1%7]:80");
      same ("a number too large is not a name", show (SockAddr.fromStringWith (fn _ => SOME 0w1) "[fe80::1%99999999999]:80"), "NONE");
      same ("not a zone", read "[fe80::1%eth/0]:80", "NONE");
      same ("numeric prefix with letters is a name",
            show (SockAddr.fromStringWith (fn "4294967296eth0" => SOME 0w9 | _ => NONE) "[fe80::1%4294967296eth0]:80"),
            "[fe80::1%9]:80");
      check ("zone resolver not called on invalid or IPv4 addresses",
             let
               val calls = ref 0
               fun spy _ = (calls := !calls + 1; SOME 0w1)
             in
               SockAddr.fromStringWith spy "[not-an-ip%eth0]:80" = NONE
               andalso SockAddr.fromStringWith spy "[192.0.2.1%eth0]:80" = NONE
               andalso SockAddr.fromStringWith spy "[fe80::1%]:80" = NONE
               andalso SockAddr.fromStringWith spy "[fe80::1%eth/0]:80" = NONE
               andalso SockAddr.fromStringWith spy "[fe80::1%4294967296]:80" = NONE
               andalso isSome (SockAddr.fromStringWith spy "[fe80::1%3]:80")
               andalso !calls = 0
             end);
      check ("fromString knows no names", SockAddr.fromString "[fe80::1%lo]:80" = NONE)
    end

  fun ordering () =
    let
      val xs = [SockAddr.UnixAbstract "a", SockAddr.Unix "/b", SockAddr.Unix "/a",
                SockAddr.Ip {addr = addr "::1", port = 80, flow = 0w1, scope = 0w0},
                SockAddr.Ip {addr = addr "::1", port = 80, flow = 0w0, scope = 0w2},
                SockAddr.Ip {addr = addr "::1", port = 80, flow = 0w0, scope = 0w1},
                SockAddr.ip (addr "::1", 79), SockAddr.ip (addr "10.0.0.1", 80), SockAddr.ip (addr "10.0.0.1", 79)]
      fun sorted [] = true
        | sorted [_] = true
        | sorted (a :: (rest as b :: _)) = SockAddr.compare (a, b) = LESS andalso sorted rest
    in
      check ("the order", sorted (List.rev xs));
      check ("equal", SockAddr.compare (SockAddr.Unix "/a", SockAddr.Unix "/a") = EQUAL)
    end

  val tests =
    Test.describe "sock_addr"
      [Test.it "making" making, Test.it "toString" writing, Test.it "fromString" reading, Test.it "zones" zones,
       Test.it "compare" ordering]
end

structure SockAddrMain = Main (struct val name = "net/addr/sock_addr" val tests = SockAddrTest.tests end)
val () = SockAddrMain.main ()
