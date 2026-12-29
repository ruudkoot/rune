(* libraries: test/unit *)
(* HostPort: names, IPv4 and bracketed IPv6 hosts with and without ports,
   zones kept as text, bare IPv6 literals, and what is refused: bad ports,
   empty hosts and labels, the characters WHATWG forbids, and names that
   end in a number. *)
structure HostPortTest =
struct
  val check = Expect.that

  fun addr s = valOf (IpAddr.fromString s)

  fun describe ({host, port} : HostPort.t) =
    (case host of
       HostPort.Name n => "name " ^ n
     | HostPort.Addr (a, NONE) => "addr " ^ IpAddr.toString a
     | HostPort.Addr (a, SOME z) => "addr " ^ IpAddr.toString a ^ " zone " ^ z)
    ^ (case port of SOME p => " port " ^ Int.toString p | NONE => "")

  fun read s = case HostPort.fromString s of SOME hp => describe hp | NONE => "NONE"

  fun same (label, got, expected) = check (label ^ ": expected " ^ expected ^ ", got " ^ got, got = expected)

  fun accepted () =
    (List.app (fn (s, out) => same ("fromString " ^ s, read s, out))
      [("example.com", "name example.com"),
       ("example.com:443", "name example.com port 443"),
       ("example.com.", "name example.com."),
       ("example.com.:80", "name example.com. port 80"),
       ("localhost", "name localhost"),
       ("a-b_c.example", "name a-b_c.example"),
       ("EXAMPLE.COM", "name EXAMPLE.COM"),
       ("xn--nxasmq6b.example", "name xn--nxasmq6b.example"),
       ("b\195\188cher.example", "name b\195\188cher.example"),
       ("1.2.3.example", "name 1.2.3.example"),
       ("example.123x", "name example.123x"),
       ("example.0xg", "name example.0xg"),
       ("192.0.2.1", "addr 192.0.2.1"),
       ("192.0.2.1:80", "addr 192.0.2.1 port 80"),
       ("192.0.2.1:0", "addr 192.0.2.1 port 0"),
       ("192.0.2.1:65535", "addr 192.0.2.1 port 65535"),
       ("example.com:00443", "name example.com port 443"),
       ("[::1]:80", "addr ::1 port 80"),
       ("[::1]", "addr ::1"),
       ("[2001:DB8::1]:443", "addr 2001:db8::1 port 443"),
       ("[fe80::1%eth0]:80", "addr fe80::1 zone eth0 port 80"),
       ("[fe80::1%3]:80", "addr fe80::1 zone 3 port 80"),
       ("[fe80::1%eth0.100]", "addr fe80::1 zone eth0.100"),
       ("[::ffff:192.0.2.1]:80", "addr ::ffff:192.0.2.1 port 80"),
       ("::1", "addr ::1"),
       ("2001:db8::1", "addr 2001:db8::1"),
       ("2001:db8::1:80", "addr 2001:db8::1:80"),
       ("fe80::1%eth0", "addr fe80::1 zone eth0"),
       ("::ffff:192.0.2.1", "addr ::ffff:192.0.2.1"),
       ("[::1]:0", "addr ::1 port 0"),
       ("[::1]:65535", "addr ::1 port 65535"),
       ("a.", "name a.")];
     check ("long leading-zero port",
            read ("example.com:" ^ CharVector.tabulate (2000, fn _ => #"0") ^ "80") = "name example.com port 80"))

  fun refused () =
    (List.app (fn s => same ("refused " ^ s, read s, "NONE"))
       ["", ":80", ":", "example.com:", "example.com:65536", "example.com:99999999999999999999", "example.com:-1",
        "example.com:+80", "example.com:8o", "example.com: 80", "example.com:80:80", "example..com", ".example.com",
        "example.com..", ".", "..", "exa mple.com", "example.com/", "user@example.com", "example.com#x", "ex%61mple.com",
        "[example.com]", "[example.com]:80", "example.com]", "[::1", "[::1]]", "[::1]:", "[::1]:x", "[::1]80",
        "[::1]:65536", "[192.0.2.1]:80", "[fe80::1%]:80", "[fe80::1%eth0%1]:80", "[fe80::1%eth 0]:80",
        "fe80::1%eth0:80", "fe80::1%", "1:2:3:4:5:6:7:8:80", "::1::80", "192.0.2.1%eth0",
        "192.0.2.01", "192.0.2.01:80", "1.2.3", "1.2.3:80", "256.1.1.1", "0x7f.1", "example.123", "example.0x7f",
        "example.0x", "example.123.", "127.0.0.1.", "4294967295", "a\000b", "a\tb", "ex<ample", "ex>ample", "ex?ample",
        "ex\\ample", "ex^ample", "ex|ample", "ex\127ample",
        "010.0.0.1", "127.0.0.01:80", "[::ffff:192.0.2.01]:80", "example.0X", "example.0X1F", "0x", ".a.", "a..",
        "[::1]:-1", "[::1]:+80", "[::1]: 80", "[::1]:80 "];
     check ("oversized ports rejected",
            HostPort.fromString ("example.com:" ^ CharVector.tabulate (20000, fn _ => #"9")) = NONE
            andalso HostPort.fromString ("[::1]:" ^ CharVector.tabulate (20000, fn _ => #"9")) = NONE))

  fun writing () =
    (List.app (fn (hp, out) => same ("toString " ^ out, HostPort.toString hp, out))
       [({host = HostPort.Name "example.com", port = NONE}, "example.com"),
        ({host = HostPort.Name "example.com", port = SOME 443}, "example.com:443"),
        ({host = HostPort.Addr (addr "192.0.2.1", NONE), port = SOME 80}, "192.0.2.1:80"),
        ({host = HostPort.Addr (addr "192.0.2.1", SOME "eth0"), port = NONE}, "192.0.2.1"),
        ({host = HostPort.Addr (addr "::1", NONE), port = SOME 80}, "[::1]:80"),
        ({host = HostPort.Addr (addr "::1", NONE), port = NONE}, "[::1]"),
        ({host = HostPort.Addr (addr "fe80::1", SOME "eth0"), port = SOME 80}, "[fe80::1%eth0]:80"),
        ({host = HostPort.Addr (addr "fe80::1", SOME ""), port = SOME 80}, "[fe80::1]:80")];
     check ("read back",
            List.all (fn s => Option.map HostPort.toString (HostPort.fromString s) = SOME s)
                     ["example.com", "example.com:443", "192.0.2.1:80", "[::1]:80", "[::1]", "[fe80::1%eth0]:80",
                      "example.com.:1"]))

  fun defaults () =
    (check ("a port given", HostPort.withDefaultPort (valOf (HostPort.fromString "example.com:8443"), 443)
                            = {host = HostPort.Name "example.com", port = 8443});
     check ("none given", HostPort.withDefaultPort (valOf (HostPort.fromString "[::1]"), 443)
                          = {host = HostPort.Addr (addr "::1", NONE), port = 443});
     Expect.raises ("not a port", fn Domain => true | _ => false,
                    fn () => HostPort.withDefaultPort (valOf (HostPort.fromString "example.com"), 65536)))

  val tests =
    Test.describe "host_port"
      [Test.it "accepted" accepted, Test.it "refused" refused, Test.it "toString" writing,
       Test.it "withDefaultPort" defaults]
end

structure HostPortMain = Main (struct val name = "net/addr/host_port" val tests = HostPortTest.tests end)
val () = HostPortMain.main ()
