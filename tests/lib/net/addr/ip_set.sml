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

  val tests =
    Test.describe "ip_set"
      [Test.it "one form" forms, Test.it "membership" membership, Test.it "operations" operations, Test.it "size" sizes]
end

structure IpSetMain = Main (struct val name = "net/addr/ip_set" val tests = IpSetTest.tests end)
val () = IpSetMain.main ()
