(* libraries: test/unit *)
(* IpSet: sets of both versions, their one form, membership at the edges of
   their prefixes, union, intersection and difference, and the number of
   addresses. *)
structure IpSetTest =
struct
  val check = Expect.that

  fun addr s = valOf (IpAddr.fromString s)
  fun set ss = IpSet.fromPrefixes (List.map (fn s => case IpPrefix.fromString s of SOME p => p
                                                                                 | NONE => Expect.fail ("not a prefix: " ^ s)) ss)
  fun texts s = String.concatWith " " (List.map IpPrefix.toString (IpSet.toPrefixes s))
  fun same (label, got, expected) = check (label ^ ": expected " ^ expected ^ ", got " ^ got, got = expected)

  fun forms () =
    (same ("aggregated", texts (set ["10.0.1.0/24", "10.0.0.0/24", "10.0.0.128/25", "2001:db8::/33", "2001:db8:8000::/33"]),
           "10.0.0.0/23 2001:db8::/32");
     check ("one form", set ["10.0.0.0/9", "10.128.0.0/9"] = set ["10.0.0.0/8"]
                        andalso set ["10.0.0.0/8", "10.1.0.0/16"] = set ["10.0.0.0/8"]
                        andalso set [] = IpSet.empty
                        andalso set ["10.0.0.0/8"] <> set ["10.0.0.0/9"]);
     check ("empty", IpSet.isEmpty IpSet.empty andalso IpSet.toPrefixes IpSet.empty = []
                     andalso not (IpSet.isEmpty (set ["192.0.2.1/32"]))))

  fun membership () =
    let
      val s = set ["10.0.0.0/8", "192.0.2.0/25", "192.0.2.200/32", "2001:db8::/32", "::ffff:0.0.0.0/96"]
      fun yes a = check ("member " ^ a, IpSet.member (s, addr a))
      fun no a = check ("not member " ^ a, not (IpSet.member (s, addr a)))
    in
      List.app yes ["10.0.0.0", "10.255.255.255", "192.0.2.0", "192.0.2.127", "192.0.2.200", "2001:db8::",
                    "2001:db8:ffff:ffff:ffff:ffff:ffff:ffff", "::ffff:1.2.3.4"];
      List.app no ["9.255.255.255", "11.0.0.0", "192.0.2.128", "192.0.2.199", "192.0.2.201", "0.0.0.0",
                   "255.255.255.255", "2001:db7:ffff:ffff:ffff:ffff:ffff:ffff", "2001:db9::", "::", "::1",
                   "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"];
      check ("nothing in the empty set", not (IpSet.member (IpSet.empty, addr "1.2.3.4")))
    end

  fun operations () =
    let
      val a = set ["10.0.0.0/8", "192.0.2.0/24", "2001:db8::/32"]
      val b = set ["10.1.0.0/16", "192.0.2.128/25", "198.51.100.0/24", "2001:db8:1::/48", "fe80::/10"]
    in
      same ("union", texts (IpSet.union (a, b)), "10.0.0.0/8 192.0.2.0/24 198.51.100.0/24 2001:db8::/32 fe80::/10");
      same ("intersection", texts (IpSet.intersection (a, b)), "10.1.0.0/16 192.0.2.128/25 2001:db8:1::/48");
      same ("difference", texts (IpSet.difference (a, b)),
            "10.0.0.0/16 10.2.0.0/15 10.4.0.0/14 10.8.0.0/13 10.16.0.0/12 10.32.0.0/11 10.64.0.0/10 10.128.0.0/9 "
            ^ "192.0.2.0/25 2001:db8::/48 2001:db8:2::/47 2001:db8:4::/46 2001:db8:8::/45 2001:db8:10::/44 "
            ^ "2001:db8:20::/43 2001:db8:40::/42 2001:db8:80::/41 2001:db8:100::/40 2001:db8:200::/39 "
            ^ "2001:db8:400::/38 2001:db8:800::/37 2001:db8:1000::/36 2001:db8:2000::/35 2001:db8:4000::/34 "
            ^ "2001:db8:8000::/33");
      same ("the other difference", texts (IpSet.difference (b, a)), "198.51.100.0/24 fe80::/10");
      same ("difference of two holes", texts (IpSet.difference (set ["10.0.0.0/8"], set ["10.0.0.0/9", "10.192.0.0/10"])),
            "10.128.0.0/10");
      same ("difference to nothing", texts (IpSet.difference (a, a)), "");
      same ("difference of all", texts (IpSet.difference (a, set ["0.0.0.0/0", "::/0"])), "");
      same ("complement of a point", texts (IpSet.difference (set ["0.0.0.0/0"], set ["128.0.0.0/32"])),
            "0.0.0.0/1 128.0.0.1/32 128.0.0.2/31 128.0.0.4/30 128.0.0.8/29 128.0.0.16/28 128.0.0.32/27 128.0.0.64/26 "
            ^ "128.0.0.128/25 128.0.1.0/24 128.0.2.0/23 128.0.4.0/22 128.0.8.0/21 128.0.16.0/20 128.0.32.0/19 "
            ^ "128.0.64.0/18 128.0.128.0/17 128.1.0.0/16 128.2.0.0/15 128.4.0.0/14 128.8.0.0/13 128.16.0.0/12 "
            ^ "128.32.0.0/11 128.64.0.0/10 128.128.0.0/9 129.0.0.0/8 130.0.0.0/7 132.0.0.0/6 136.0.0.0/5 144.0.0.0/4 "
            ^ "160.0.0.0/3 192.0.0.0/2");
      check ("laws on these sets",
             IpSet.union (a, b) = IpSet.union (b, a)
             andalso IpSet.intersection (a, b) = IpSet.intersection (b, a)
             andalso IpSet.union (IpSet.difference (a, b), IpSet.intersection (a, b)) = a
             andalso IpSet.intersection (IpSet.difference (a, b), b) = IpSet.empty
             andalso IpSet.union (a, IpSet.empty) = a andalso IpSet.intersection (a, IpSet.empty) = IpSet.empty)
    end

  fun sizes () =
    let fun two n = IntInf.pow (IntInf.fromInt 2, n)
    in
      check ("size", IpSet.size (set ["10.0.0.0/8", "10.1.0.0/16", "192.0.2.0/24"]) = IntInf.fromInt (16777216 + 256));
      check ("size of everything", IpSet.size (set ["0.0.0.0/0", "::/0"]) = IntInf.+ (two 32, two 128));
      check ("size of nothing", IpSet.size IpSet.empty = IntInf.fromInt 0)
    end

  fun boundariesAndStress () =
    let
      val all6 = set ["::/0"]
      val min6 = set ["::/128"]
      val max6 = set ["ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff/128"]
      val dMin6 = IpSet.difference (all6, min6)
      val dMax6 = IpSet.difference (all6, max6)
      val dBoth6 = IpSet.difference (all6, IpSet.union (min6, max6))
      val dBoth4 = IpSet.difference (set ["0.0.0.0/0"], set ["0.0.0.0/32", "255.255.255.255/32"])
      (* 256 scattered /128 holes inside 2001:db8::/112 *)
      val holes =
        IpSet.fromPrefixes
          (List.tabulate (256, fn i =>
             valOf (IpPrefix.make (IpAddr.v6 (0wx20010DB8, 0w0, 0w0, Word32.fromInt (i * 251 + 7)), 128))))
      val base6 = set ["2001:db8::/112"]
      val carved = IpSet.difference (base6, holes)
      val psMin6 = IpSet.toPrefixes dMin6
      val psMax6 = IpSet.toPrefixes dMax6
      val psBoth6 = IpSet.toPrefixes dBoth6
      val psBoth4 = IpSet.toPrefixes dBoth4
    in
      check ("::/0 minus ::/128 has 128 prefixes",
             List.length psMin6 = 128 andalso IpPrefix.toString (hd psMin6) = "::1/128"
             andalso IpPrefix.toString (List.last psMin6) = "8000::/1"
             andalso not (IpSet.member (dMin6, addr "::"))
             andalso IpSet.member (dMin6, addr "::1")
             andalso IpSet.union (dMin6, min6) = all6);
      check ("::/0 minus ffff..ffff/128 has 128 prefixes",
             List.length psMax6 = 128 andalso IpPrefix.toString (hd psMax6) = "::/1"
             andalso IpPrefix.toString (List.last psMax6) = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe/128"
             andalso not (IpSet.member (dMax6, addr "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"))
             andalso IpSet.member (dMax6, addr "ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe")
             andalso IpSet.union (dMax6, max6) = all6);
      check ("::/0 minus both endpoints has 254 prefixes",
             List.length psBoth6 = 254 andalso IpPrefix.toString (hd psBoth6) = "::1/128"
             andalso IpPrefix.toString (List.last psBoth6) = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe/128"
             andalso IpSet.union (dBoth6, IpSet.union (min6, max6)) = all6);
      check ("0.0.0.0/0 minus both endpoints has 62 prefixes",
             List.length psBoth4 = 62 andalso IpPrefix.toString (hd psBoth4) = "0.0.0.1/32"
             andalso IpPrefix.toString (List.last psBoth4) = "255.255.255.254/32"
             andalso IpSet.union (dBoth4, set ["0.0.0.0/32", "255.255.255.255/32"]) = set ["0.0.0.0/0"]);
      check ("256 scattered /128 holes in /112",
             IpSet.size carved = IntInf.fromInt (65536 - 256)
             andalso IpSet.union (carved, holes) = base6
             andalso IpSet.isEmpty (IpSet.intersection (carved, holes))
             andalso IpSet.fromPrefixes (IpSet.toPrefixes carved) = carved);
      check ("union cascading across halves of both versions",
             IpSet.union (set ["0.0.0.0/1", "::/1"], set ["128.0.0.0/1", "8000::/1"]) = set ["0.0.0.0/0", "::/0"]);
      check ("union and difference with empty",
             IpSet.union (IpSet.empty, base6) = base6 andalso IpSet.union (base6, IpSet.empty) = base6
             andalso IpSet.difference (IpSet.empty, base6) = IpSet.empty
             andalso IpSet.difference (base6, IpSet.empty) = base6)
    end

  val tests =
    Test.describe "ip_set"
      [Test.it "one form" forms, Test.it "membership" membership, Test.it "operations" operations, Test.it "size" sizes,
       Test.it "boundaries and stress" boundariesAndStress]
end

structure IpSetMain = Main (struct val name = "net/addr/ip_set" val tests = IpSetTest.tests end)
val () = IpSetMain.main ()
