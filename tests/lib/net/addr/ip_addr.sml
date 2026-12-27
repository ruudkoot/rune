(* libraries: test/unit *)
(* IpAddr: the forms of RFC 4291, section 2.2, and the text of RFC 5952,
   section 4, both ways; the strict text of IPv4 and the legacy forms of
   inet_aton; bytes, words and order; reverse names (RFC 1035, RFC 3596);
   and one check for every row of the IANA special-purpose registries. *)
structure IpAddrTest =
struct
  val check = Expect.that

  fun addr s = case IpAddr.fromString s of SOME a => a | NONE => Expect.fail ("not an address: " ^ s)
  fun text s = Option.map IpAddr.toString (IpAddr.fromString s)
  fun legacy s = Option.map IpAddr.toString (IpAddr.fromStringLegacy s)
  fun show NONE = "NONE" | show (SOME s) = s

  fun same (label, got, expected) =
    check (label ^ ": expected " ^ show expected ^ ", got " ^ show got, got = expected)

  (* RFC 5952, section 4: the text written *)
  fun rfc5952 () =
    List.app (fn (input, out) => same ("RFC 5952 " ^ input, text input, SOME out))
      [("2001:0db8::0001", "2001:db8::1"),                    (* 4.1, leading zeros *)
       ("2001:db8:0:0:0:0:2:1", "2001:db8::2:1"),             (* 4.2.1, as short as can be *)
       ("2001:db8:0:1:1:1:1:1", "2001:db8:0:1:1:1:1:1"),      (* 4.2.2, no :: for one group *)
       ("2001:db8::1:1:1:1:1", "2001:db8:0:1:1:1:1:1"),
       ("2001:0:0:1:0:0:0:1", "2001:0:0:1::1"),               (* 4.2.3, the longest run *)
       ("2001:db8:0:0:1:0:0:1", "2001:db8::1:0:0:1"),         (* 4.2.3, the first of two *)
       ("2001:DB8::1", "2001:db8::1"),                        (* 4.3, lower case *)
       (* section 2's texts of one address *)
       ("2001:db8:0:0:0:0:0:1", "2001:db8::1"),
       ("2001:db8:0:0:0::1", "2001:db8::1"),
       ("2001:db8:0:0::1", "2001:db8::1"),
       ("2001:db8:0::1", "2001:db8::1"),
       ("2001:db8::0:1", "2001:db8::1"),
       ("2001:db8:aaaa:bbbb:cccc:dddd:eeee:0001", "2001:db8:aaaa:bbbb:cccc:dddd:eeee:1"),
       ("2001:db8:aaaa:bbbb:cccc:dddd:eeee:001", "2001:db8:aaaa:bbbb:cccc:dddd:eeee:1"),
       ("2001:db8:aaaa:bbbb:cccc:dddd:eeee:01", "2001:db8:aaaa:bbbb:cccc:dddd:eeee:1"),
       ("2001:db8:aaaa:bbbb:cccc:dddd:eeee:AaAa", "2001:db8:aaaa:bbbb:cccc:dddd:eeee:aaaa"),
       ("2001:db8:0:0:aaaa::1", "2001:db8::aaaa:0:0:1"),
       ("2001:db8::aaaa:0:0:1", "2001:db8::aaaa:0:0:1"),
       (* section 5: mixed notation, where inet_ntop writes it and only there *)
       ("::ffff:c000:0201", "::ffff:192.0.2.1"),
       ("0:0:0:0:0:ffff:192.0.2.1", "::ffff:192.0.2.1"),
       ("::c000:201", "::192.0.2.1"),
       ("::1:0", "::0.1.0.0"),
       ("::2", "::2"),
       ("::ffff", "::ffff"),
       ("::ffff:0:0", "::ffff:0.0.0.0"),
       ("::ffff:0:c000:201", "::ffff:0:c000:201"),
       ("64:ff9b::192.0.2.1", "64:ff9b::c000:201"),
       ("::1:ffff:c000:201", "::1:ffff:c000:201"),
       (* the ends *)
       ("1:0:0:0:0:0:0:0", "1::"),
       ("0:0:0:0:0:0:0:1", "::1"),
       ("1:0:0:0:0:0:0:1", "1::1"),
       ("0:1:0:1:0:1:0:1", "0:1:0:1:0:1:0:1"),
       ("ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff", "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff")]

  (* RFC 4291, section 2.2: the three forms *)
  fun rfc4291 () =
    (List.app (fn (input, out) => same ("RFC 4291 " ^ input, text input, SOME out))
       [("ABCD:EF01:2345:6789:ABCD:EF01:2345:6789", "abcd:ef01:2345:6789:abcd:ef01:2345:6789"),
        ("2001:DB8:0:0:8:800:200C:417A", "2001:db8::8:800:200c:417a"),
        ("2001:DB8::8:800:200C:417A", "2001:db8::8:800:200c:417a"),
        ("FF01:0:0:0:0:0:0:101", "ff01::101"),
        ("FF01::101", "ff01::101"),
        ("0:0:0:0:0:0:0:1", "::1"),
        ("::1", "::1"),
        ("0:0:0:0:0:0:0:0", "::"),
        ("::", "::"),
        ("0:0:0:0:0:0:13.1.68.3", "::13.1.68.3"),
        ("0:0:0:0:0:FFFF:129.144.52.38", "::ffff:129.144.52.38"),
        ("::13.1.68.3", "::13.1.68.3"),
        ("::FFFF:129.144.52.38", "::ffff:129.144.52.38"),
        ("1:2:3:4:5:6:1.2.3.4", "1:2:3:4:5:6:102:304"),
        ("1::1.2.3.4", "1::102:304"),
        ("1::2:3:4:5:6:7", "1:0:2:3:4:5:6:7"),
        ("1:2:3:4:5:6:7::", "1:2:3:4:5:6:7:0"),
        ("::2:3:4:5:6:7:8", "0:2:3:4:5:6:7:8"),
        ("0000:0000:0000:0000:0000:0000:0000:0000", "::")];
     check ("::ffff:a.b.c.d is IPv6", IpAddr.version (addr "::ffff:1.2.3.4") = IpAddr.V6);
     check ("1.2.3.4 is IPv4", IpAddr.version (addr "1.2.3.4") = IpAddr.V4);
     check ("mapped is not the IPv4 address", IpAddr.fromString "::ffff:1.2.3.4" <> IpAddr.fromString "1.2.3.4"))

  (* what fromString refuses *)
  fun strict () =
    (List.app (fn s => same ("refused " ^ s, text s, NONE))
       ["", " 1.2.3.4", "1.2.3.4 ", "01.2.3.4", "1.2.3.04", "00.0.0.0", "1.2.3.00", "1.2.3", "1.2", "1",
        "1.2.3.4.5", "256.0.0.0", "1.2.3.256", "1.2.3.-1", "1..2.3", ".1.2.3", "1.2.3.", "0x1.2.3.4", "1.2.3.4/32",
        "1.2.3.4:80", "1234.1.1.1", "+1.2.3.4", "1.2.3.4\n", "\2265.1.1.1",
        "12345::", "1:2:3:4:5:6:7:8:9", "1:2:3:4:5:6:7", "1::2::3", ":1::", "::1:", ":1:2:3:4:5:6:7:8",
        "1:2:3:4:5:6:7:8:", "1:::2", ":::", "::1%eth0", "fe80::1%1", "[::1]", "::1.2.3", "::1.2.3.4.5", "::01.2.3.4",
        "::1.02.3.4", "::1.2.3.04", "1.2.3.4::", "::ffff:1.2.3.256", "g::1", "1:2:3:4:5:6:7:8::",
        "::1:2:3:4:5:6:7:8", "1:2:3:4:5:6:1.2.3.4:5", "1:2:3:4:5:6:7:1.2.3.4", "1:2:3:4:5:1.2.3.4",
        "::1.2.3.4:5", "-1::", "::-1", "1 ::", "1:: 2", "::0x1",
        "010.0.0.1", "192.168.001.1", "::ffff:010.0.0.1", "::00.0.0.0", "::ffff:0.0.0.00"];
     check ("oversized IPv6 input rejected",
            IpAddr.fromString (CharVector.tabulate (20000, fn i => if i mod 2 = 0 then #"1" else #":")) = NONE);
     check ("oversized numeric input rejected",
            IpAddr.fromString (CharVector.tabulate (20000, fn _ => #"9")) = NONE);
     check ("oversized dotted input rejected",
            IpAddr.fromString ("1.2.3.4" ^ CharVector.tabulate (20000, fn _ => #"0")) = NONE))

  (* inet_aton's forms, which glibc reads the same way *)
  fun legacyForms () =
    (List.app (fn (input, out) => same ("legacy " ^ input, legacy input, out))
       [("0x7f.1", SOME "127.0.0.1"), ("127.1", SOME "127.0.0.1"), ("1", SOME "0.0.0.1"), ("0", SOME "0.0.0.0"),
        ("4294967295", SOME "255.255.255.255"), ("4294967296", NONE), ("1.2.3", SOME "1.2.0.3"),
        ("1.256", SOME "1.0.1.0"), ("1.16777215", SOME "1.255.255.255"), ("1.16777216", NONE),
        ("1.2.65535", SOME "1.2.255.255"), ("1.2.65536", NONE), ("256.1", NONE), ("08", NONE), ("09.1.1.1", NONE),
        ("0x", NONE), ("0x.1", NONE), ("192.0.2.010", SOME "192.0.2.8"), ("017700000001", SOME "127.0.0.1"),
        ("0X7F.0.0.1", SOME "127.0.0.1"), ("0xffffffff", SOME "255.255.255.255"), ("0x100000000", NONE),
        ("00", SOME "0.0.0.0"), ("0x0", SOME "0.0.0.0"), ("1.2.3.4.", NONE), ("1..2", NONE), ("", NONE),
        ("1.2.3.4 ", NONE), ("00x1", NONE), ("1.2.3.0x", NONE), ("99999999999999999999999", NONE),
        ("037777777777", SOME "255.255.255.255"), ("040000000000", NONE),
        ("1.0xffffff", SOME "1.255.255.255"), ("1.0x1000000", NONE),
        ("1.2.0xffff", SOME "1.2.255.255"), ("1.2.0x10000", NONE),
        ("0x000000000000000000000001", SOME "0.0.0.1"),
        ("192.0.2.1", SOME "192.0.2.1"), ("::ffff:1.2.3.4", SOME "::ffff:1.2.3.4"), ("::1.2.3.04", NONE)];
     check ("legacy oversized inputs rejected",
            IpAddr.fromStringLegacy (CharVector.tabulate (20000, fn _ => #"9")) = NONE
            andalso IpAddr.fromStringLegacy (CharVector.tabulate (20000, fn _ => #".")) = NONE
            andalso IpAddr.fromStringLegacy (CharVector.tabulate (20000, fn _ => #"a") ^ ":") = NONE);
     check ("legacy agrees with fromString on strict text",
            List.all (fn s => IpAddr.fromStringLegacy s = IpAddr.fromString s)
                     ["0.0.0.0", "192.0.2.1", "255.255.255.255", "::", "2001:db8::1", "::ffff:10.0.0.1"]))

  fun scanning () =
    let
      fun scan s =
        case IpAddr.scan Substring.getc (Substring.full s) of
          SOME (a, rest) => SOME (IpAddr.toString a ^ "|" ^ Substring.string rest)
        | NONE => NONE
    in
      List.app (fn (input, out) => same ("scan " ^ input, scan input, out))
        [("192.0.2.1:80", SOME "192.0.2.1|:80"), ("192.0.2.1", SOME "192.0.2.1|"),
         ("1.2.3.4.5", SOME "1.2.3.4|.5"), ("1.2.3.400", NONE), ("1.2.3.4abc", NONE), ("1.2.3.4 abc", SOME "1.2.3.4| abc"),
         ("fe80::1%eth0", SOME "fe80::1|%eth0"), ("::1]:80", SOME "::1|]:80"), ("1:2:3:4:5:6:7:8:9", SOME "1:2:3:4:5:6:7:8|:9"),
         ("::ffff:1.2.3.4/96", SOME "::ffff:1.2.3.4|/96"), (" 1.2.3.4", NONE), ("", NONE), ("::", SOME "::|"),
         ("1::", SOME "1::|"), ("1::x", SOME "1::|x"),
         ("ffff:ffff:ffff:ffff:ffff:ffff:255.255.255.255", SOME "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff|"),
         ("ffff:ffff:ffff:ffff:ffff:ffff:255.255.255.2550", NONE),
         ("1:2:3:4:5:6:7:8:9:a:b:c:d:e:f:1:2:3:4:5:6:7:8", SOME "1:2:3:4:5:6:7:8|:9:a:b:c:d:e:f:1:2:3:4:5:6:7:8")]
    end

  fun bytesAndWords () =
    let
      val a = addr "2001:db8:1:2:3:4:5:6"
    in
      check ("v4 makes the dotted quad", IpAddr.v4 (0w192, 0w0, 0w2, 0w1) = addr "192.0.2.1");
      check ("fromWord32", IpAddr.fromWord32 0wxC0000201 = addr "192.0.2.1");
      check ("toWord32 of IPv4", IpAddr.toWord32 (addr "255.255.255.255") = SOME 0wxFFFFFFFF);
      check ("toWord32 of IPv6", IpAddr.toWord32 a = NONE);
      check ("v6", IpAddr.v6 (0wx20010DB8, 0wx00010002, 0wx00030004, 0wx00050006) = a);
      check ("toWords of IPv6", IpAddr.toWords a = (0wx20010DB8, 0wx00010002, 0wx00030004, 0wx00050006));
      check ("toWords of IPv4 is mapped", IpAddr.toWords (addr "192.0.2.1") = IpAddr.toWords (addr "::ffff:192.0.2.1"));
      check ("toBytes of IPv4", IpAddr.toBytes (addr "192.0.2.1") = Word8Vector.fromList [0w192, 0w0, 0w2, 0w1]);
      check ("toBytes of IPv6",
             IpAddr.toBytes a = Word8Vector.fromList [0wx20, 0wx01, 0wx0d, 0wxb8, 0w0, 0w1, 0w0, 0w2, 0w0, 0w3, 0w0, 0w4, 0w0, 0w5, 0w0, 0w6]);
      check ("fromBytes back", IpAddr.fromBytes (IpAddr.toBytes a) = SOME a
                               andalso IpAddr.fromBytes (IpAddr.toBytes IpAddr.broadcast) = SOME IpAddr.broadcast);
      check ("fromBytes of other lengths",
             List.all (fn n => IpAddr.fromBytes (Word8Vector.tabulate (n, fn _ => 0w0)) = NONE) [0, 1, 3, 5, 15, 17, 32]);
      check ("expanded", IpAddr.toExpandedString a = "2001:0db8:0001:0002:0003:0004:0005:0006"
                         andalso IpAddr.toExpandedString (addr "::ffff:1.2.3.4") = "0000:0000:0000:0000:0000:ffff:0102:0304"
                         andalso IpAddr.toExpandedString (addr "10.0.0.1") = "10.0.0.1");
      check ("well-known", IpAddr.toString IpAddr.anyV4 = "0.0.0.0" andalso IpAddr.toString IpAddr.anyV6 = "::"
                           andalso IpAddr.toString IpAddr.loopbackV4 = "127.0.0.1" andalso IpAddr.toString IpAddr.loopbackV6 = "::1"
                           andalso IpAddr.toString IpAddr.broadcast = "255.255.255.255");
      check ("toMapped and unmap", IpAddr.toMapped (addr "192.0.2.1") = addr "::ffff:192.0.2.1"
                                   andalso IpAddr.unmap (addr "::ffff:192.0.2.1") = addr "192.0.2.1"
                                   andalso IpAddr.unmap (addr "::192.0.2.1") = addr "::192.0.2.1"
                                   andalso IpAddr.unmap (addr "192.0.2.1") = addr "192.0.2.1"
                                   andalso IpAddr.toMapped a = a)
    end

  fun reverseNames () =
    (same ("RFC 1035 3.5", SOME (IpAddr.toReverseName (addr "10.2.0.52")), SOME "52.0.2.10.in-addr.arpa");
     same ("RFC 3596 2.5", SOME (IpAddr.toReverseName (addr "4321:0:1:2:3:4:567:89ab")),
           SOME "b.a.9.8.7.6.5.0.4.0.0.0.3.0.0.0.2.0.0.0.1.0.0.0.0.0.0.0.1.2.3.4.ip6.arpa");
     same ("192.0.2.1", SOME (IpAddr.toReverseName (addr "192.0.2.1")), SOME "1.2.0.192.in-addr.arpa");
     same ("::1", SOME (IpAddr.toReverseName IpAddr.loopbackV6),
           SOME "1.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.ip6.arpa"))

  fun order () =
    (check ("IPv4 before IPv6", IpAddr.compare (IpAddr.broadcast, IpAddr.anyV6) = LESS
                                andalso IpAddr.compare (IpAddr.anyV6, IpAddr.broadcast) = GREATER);
     check ("numeric IPv4", IpAddr.compare (addr "9.255.255.255", addr "10.0.0.0") = LESS
                            andalso IpAddr.compare (addr "128.0.0.0", addr "127.255.255.255") = GREATER);
     check ("numeric IPv6", IpAddr.compare (addr "::ffff:ffff", addr "::1:0:0") = LESS
                            andalso IpAddr.compare (addr "8000::", addr "7fff:ffff:ffff:ffff:ffff:ffff:ffff:ffff") = GREATER
                            andalso IpAddr.compare (addr "1::1", addr "1::1") = EQUAL);
     check ("hash of equal addresses", IpAddr.hash (addr "2001:db8::1") = IpAddr.hash (addr "2001:DB8:0::1"));
     check ("hash tells versions apart", IpAddr.hash (addr "1.2.3.4") <> IpAddr.hash (addr "::ffff:1.2.3.4"));
     check ("hash diffuses bit 31 and upper bits",
            IpAddr.hash (addr "10.0.0.1") <> IpAddr.hash (addr "138.0.0.1")
            andalso IpAddr.hash (addr "0.0.0.1") <> IpAddr.hash (addr "128.0.0.1")
            andalso Word.>> (IpAddr.hash (addr "10.0.0.0"), 0w16) <> Word.>> (IpAddr.hash (addr "10.0.0.1"), 0w16));
     check ("succ", IpAddr.succ (addr "192.0.2.255") = SOME (addr "192.0.3.0")
                    andalso IpAddr.succ IpAddr.broadcast = NONE
                    andalso IpAddr.succ (addr "::ffff:ffff:ffff") = SOME (addr "::1:0:0:0")
                    andalso IpAddr.succ (addr "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff") = NONE);
     check ("pred", IpAddr.pred (addr "192.0.3.0") = SOME (addr "192.0.2.255") andalso IpAddr.pred IpAddr.anyV4 = NONE
                    andalso IpAddr.pred (addr "1::") = SOME (addr "0:ffff:ffff:ffff:ffff:ffff:ffff:ffff")
                    andalso IpAddr.pred IpAddr.anyV6 = NONE))

  (* one check for each row of the registries: an address that the row's
     block holds and no smaller block does, the row it is given, and the
     two columns the predicates read *)
  val rows =
    [("0.1.2.3", "\"This network\"", false, true),
     ("0.0.0.0", "\"This host on this network\"", false, true),
     ("10.20.30.40", "Private-Use", false, false),
     ("100.127.255.254", "Shared Address Space", false, false),
     ("127.0.0.1", "Loopback", false, true),
     ("169.254.169.254", "Link Local", false, true),
     ("172.20.0.1", "Private-Use", false, false),
     ("192.0.0.100", "IETF Protocol Assignments", false, false),
     ("192.0.0.5", "IPv4 Service Continuity Prefix", false, false),
     ("192.0.0.8", "IPv4 dummy address", false, false),
     ("192.0.0.9", "Port Control Protocol Anycast", true, false),
     ("192.0.0.10", "Traversal Using Relays around NAT Anycast", true, false),
     ("192.0.0.170", "NAT64/DNS64 Discovery", false, true),
     ("192.0.0.171", "NAT64/DNS64 Discovery", false, true),
     ("192.0.2.200", "Documentation (TEST-NET-1)", false, false),
     ("192.31.196.1", "AS112-v4", true, false),
     ("192.52.193.7", "AMT", true, false),
     ("192.88.99.1", "Deprecated (6to4 Relay Anycast)", true, false),
     ("192.88.99.2", "6a44-relay anycast address", false, false),
     ("192.168.1.1", "Private-Use", false, false),
     ("192.175.48.6", "Direct Delegation AS112 Service", true, false),
     ("198.19.255.255", "Benchmarking", false, false),
     ("198.51.100.7", "Documentation (TEST-NET-2)", false, false),
     ("203.0.113.9", "Documentation (TEST-NET-3)", false, false),
     ("250.1.2.3", "Reserved", false, true),
     ("255.255.255.255", "Limited Broadcast", false, true),
     ("::1", "Loopback Address", false, true),
     ("::", "Unspecified Address", false, true),
     ("::ffff:192.0.2.1", "IPv4-mapped Address", false, true),
     ("64:ff9b::192.0.2.1", "IPv4-IPv6 Translat.", true, false),
     ("64:ff9b:1::1", "IPv4-IPv6 Translat.", false, false),
     ("100::1", "Discard-Only Address Block", false, false),
     ("100:0:0:1::1", "Dummy IPv6 Prefix", false, false),
     ("2001:100::1", "IETF Protocol Assignments", false, false),
     ("2001::1", "TEREDO", false, false),
     ("2001:1::1", "Port Control Protocol Anycast", true, false),
     ("2001:1::2", "Traversal Using Relays around NAT Anycast", true, false),
     ("2001:1::3", "DNS-SD Service Registration Protocol Anycast", true, false),
     ("2001:2::1", "Benchmarking", false, false),
     ("2001:3::1", "AMT", true, false),
     ("2001:4:112::1", "AS112-v6", true, false),
     ("2001:10::1", "Deprecated (previously ORCHID)", false, false),
     ("2001:20::1", "ORCHIDv2", true, false),
     ("2001:30::1", "Drone Remote ID Protocol Entity Tags (DETs) Prefix", true, false),
     ("2001:db8::1", "Documentation", false, false),
     ("2002:c000:201::1", "6to4", true, false),
     ("2620:4f:8000::1", "Direct Delegation AS112 Service", true, false),
     ("3fff:fff::1", "Documentation", false, false),
     ("5f00::1", "Segment Routing (SRv6) SIDs", false, false),
     ("fd12:3456::1", "Unique-Local", false, false),
     ("fe80::1", "Link-Local Unicast", false, true)]

  fun registry () =
    (check ("one row for each entry", List.length rows = List.length IpAddr.registry);
     List.app (fn (a, name, global, reserved) =>
                 check ("row " ^ name ^ " holds " ^ a,
                        Option.map #name (IpAddr.special (addr a)) = SOME name
                        andalso IpAddr.isGlobal (addr a) = global andalso IpAddr.isReserved (addr a) = reserved))
              rows;
     check ("the rows of the registry are each checked",
            List.all (fn r : IpAddr.special =>
                        List.exists (fn (a, _, _, _) =>
                                       case IpAddr.special (addr a) of
                                         SOME s => #network s = #network r andalso #length s = #length r
                                       | NONE => false) rows)
                     IpAddr.registry);
     List.app (fn a => check ("outside the registries " ^ a,
                              IpAddr.special (addr a) = NONE andalso IpAddr.isGlobal (addr a)
                              andalso not (IpAddr.isReserved (addr a))))
              ["8.8.8.8", "1.1.1.1", "11.0.0.0", "100.63.255.255", "100.128.0.0", "172.15.255.255", "172.32.0.0",
               "192.0.1.255", "192.0.3.0", "192.167.255.255", "192.169.0.0", "198.17.255.255", "198.20.0.0",
               "223.255.255.255", "224.0.0.1", "239.255.255.255", "2606:4700::1111", "2001:200::1", "fec0::1", "ff02::1",
               "::2", "::ffff:0:1.2.3.4", "64:ff9b::1:0:0", "2003::1", "fbff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"])

  fun predicates () =
    let
      fun all (label, p, yes, no) =
        (check (label ^ " holds", List.all (p o addr) yes);
         List.app (fn a => check (label ^ " does not hold of " ^ a, not (p (addr a)))) no)
    in
      all ("isUnspecified", IpAddr.isUnspecified, ["0.0.0.0", "::"], ["0.0.0.1", "::1", "::ffff:0.0.0.0"]);
      all ("isLoopback", IpAddr.isLoopback, ["127.0.0.0", "127.255.255.255", "::1"],
           ["128.0.0.1", "126.255.255.255", "::ffff:127.0.0.1", "::127.0.0.1", "::2"]);
      all ("isPrivate", IpAddr.isPrivate,
           ["10.0.0.0", "10.255.255.255", "172.16.0.0", "172.31.255.255", "192.168.0.0", "192.168.255.255", "fc00::",
            "fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"],
           ["9.255.255.255", "11.0.0.0", "172.15.255.255", "172.32.0.0", "192.167.255.255", "192.169.0.0", "100.64.0.1",
            "fe00::", "fbff::1", "::ffff:10.0.0.1"]);
      all ("isLinkLocal", IpAddr.isLinkLocal, ["169.254.0.0", "169.254.255.255", "fe80::", "febf:ffff::1"],
           ["169.253.255.255", "169.255.0.0", "fec0::", "fe7f::1", "ff02::1", "224.0.0.1"]);
      all ("isSharedAddressSpace", IpAddr.isSharedAddressSpace, ["100.64.0.0", "100.127.255.255"],
           ["100.63.255.255", "100.128.0.0", "::ffff:100.64.0.1"]);
      all ("isDocumentation", IpAddr.isDocumentation,
           ["192.0.2.0", "192.0.2.255", "198.51.100.1", "203.0.113.254", "2001:db8::", "2001:db8:ffff::1", "3fff::",
            "3fff:0fff:ffff::1"],
           ["192.0.3.0", "198.51.101.0", "203.0.112.255", "2001:db9::", "3fff:1000::", "3ffe::1"]);
      all ("isBenchmarking", IpAddr.isBenchmarking, ["198.18.0.0", "198.19.255.255", "2001:2::", "2001:2:0:ffff::1"],
           ["198.17.255.255", "198.20.0.0", "2001:2:1::", "2001:3::"]);
      all ("isMulticast", IpAddr.isMulticast, ["224.0.0.0", "239.255.255.255", "ff00::", "ff02::1", "ffff::"],
           ["223.255.255.255", "240.0.0.0", "feff::", "::ffff:224.0.0.1"]);
      all ("isBroadcast", IpAddr.isBroadcast, ["255.255.255.255"], ["255.255.255.254", "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"])
    end

  fun scopes () =
    List.app (fn (a, s) => check ("multicastScope " ^ a, IpAddr.multicastScope (addr a) = s))
      [("ff01::1", SOME 1), ("ff02::1", SOME 2), ("ff03::1", SOME 3), ("ff04::1", SOME 4), ("ff05::2", SOME 5),
       ("ff08::1", SOME 8), ("ff0e::1", SOME 14), ("ff1e::1", SOME 14), ("ff32:40:2001:db8::1", SOME 2), ("ff0f::", SOME 15),
       ("224.0.0.1", SOME 2), ("224.0.0.255", SOME 2), ("224.0.1.1", SOME 14), ("232.1.2.3", SOME 14),
       ("239.255.255.250", SOME 5), ("239.255.0.0", SOME 5), ("239.192.0.1", SOME 8), ("239.195.255.255", SOME 8),
       ("239.196.0.0", SOME 4), ("239.0.0.1", SOME 4), ("239.191.255.255", SOME 4), ("238.255.255.255", SOME 14),
       ("192.0.2.1", NONE), ("fe80::1", NONE), ("::ffff:224.0.0.1", NONE)]

  val tests =
    Test.describe "ip_addr"
      [Test.it "RFC 5952" rfc5952, Test.it "RFC 4291" rfc4291, Test.it "strict text" strict,
       Test.it "legacy text" legacyForms, Test.it "scan" scanning, Test.it "bytes and words" bytesAndWords,
       Test.it "reverse names" reverseNames, Test.it "order" order, Test.it "registry rows" registry,
       Test.it "predicates" predicates, Test.it "multicast scopes" scopes]
end

structure IpAddrMain = Main (struct val name = "net/addr/ip_addr" val tests = IpAddrTest.tests end)
val () = IpAddrMain.main ()
