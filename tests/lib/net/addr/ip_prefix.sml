(* libraries: test/unit *)
(* IpPrefix: text strict and loose, containment, the ends and the mask of
   a prefix, splitting, the examples of RFC 4632 (the prefixes of a range,
   aggregation and the table of section 3.1), at the edges of both
   versions. *)
structure IpPrefixTest =
struct
  val check = Expect.that

  fun addr s = valOf (IpAddr.fromString s)
  fun pre s = case IpPrefix.fromString s of SOME p => p | NONE => Expect.fail ("not a prefix: " ^ s)
  fun texts ps = String.concatWith " " (List.map IpPrefix.toString ps)
  fun same (label, got, expected) = check (label ^ ": expected " ^ expected ^ ", got " ^ got, got = expected)

  fun text () =
    (List.app (fn (s, out) => check ("fromString " ^ s, Option.map IpPrefix.toString (IpPrefix.fromString s) = out))
       [("192.0.2.0/24", SOME "192.0.2.0/24"), ("0.0.0.0/0", SOME "0.0.0.0/0"), ("255.255.255.255/32", SOME "255.255.255.255/32"),
        ("2001:DB8::/32", SOME "2001:db8::/32"), ("::/0", SOME "::/0"), ("::1/128", SOME "::1/128"),
        ("::ffff:0.0.0.0/96", SOME "::ffff:0.0.0.0/96"), ("10.0.0.0/7", SOME "10.0.0.0/7"), ("11.0.0.0/7", NONE), ("192.0.2.1/24", NONE), ("192.0.2.0", NONE),
        ("192.0.2.0/", NONE), ("192.0.2.0/33", NONE), ("::/129", NONE), ("192.0.2.0/024", NONE), ("192.0.2.0/+24", NONE),
        ("192.0.2.0/-1", NONE), ("192.0.2.0/24 ", NONE), (" 192.0.2.0/24", NONE), ("192.0.2.0/24/24", NONE),
        ("/24", NONE), ("192.0.02.0/24", NONE), ("fe80::%1/64", NONE), ("0.0.0.0/00", NONE),
        ("192.0.2.0/99999999999999999999", NONE), ("2001:db8::1/64", NONE), ("2001:db8::/0", NONE)];
     List.app (fn (s, out) => check ("fromStringLoose " ^ s, Option.map IpPrefix.toString (IpPrefix.fromStringLoose s) = out))
       [("192.0.2.1/24", SOME "192.0.2.0/24"), ("192.0.2.255/31", SOME "192.0.2.254/31"), ("10.1.2.3/0", SOME "0.0.0.0/0"),
        ("2001:db8::1/64", SOME "2001:db8::/64"), ("2001:db8:ffff::/31", SOME "2001:db8::/31"),
        ("192.0.2.1/33", NONE), ("192.0.2.1", NONE), ("192.0.2.01/24", NONE)];
     check ("oversized prefix lengths rejected",
            IpPrefix.fromString ("192.0.2.0/" ^ CharVector.tabulate (20000, fn _ => #"9")) = NONE
            andalso IpPrefix.fromString ("192.0.2.0/" ^ CharVector.tabulate (20000, fn _ => #"0") ^ "24") = NONE
            andalso IpPrefix.fromStringLoose ("::/" ^ CharVector.tabulate (20000, fn _ => #"9")) = NONE);
     check ("make clears", Option.map IpPrefix.toString (IpPrefix.make (addr "192.0.2.77", 24)) = SOME "192.0.2.0/24");
     check ("make lengths", IpPrefix.make (addr "192.0.2.77", ~1) = NONE andalso IpPrefix.make (addr "192.0.2.77", 33) = NONE
                            andalso isSome (IpPrefix.make (addr "192.0.2.77", 32)) andalso IpPrefix.make (addr "::", 129) = NONE
                            andalso isSome (IpPrefix.make (addr "::", 128)) andalso isSome (IpPrefix.make (addr "::", 0))
                            andalso (case Int.minInt of SOME m => IpPrefix.make (addr "::", m) = NONE | NONE => true)
                            andalso (case Int.maxInt of SOME m => IpPrefix.make (addr "::", m) = NONE | NONE => true));
     check ("network, length and version",
            IpPrefix.network (pre "10.0.0.0/8") = addr "10.0.0.0" andalso IpPrefix.length (pre "10.0.0.0/8") = 8
            andalso IpPrefix.version (pre "10.0.0.0/8") = IpAddr.V4 andalso IpPrefix.version (pre "::/0") = IpAddr.V6))

  fun containment () =
    (check ("contains", IpPrefix.contains (pre "10.0.0.0/8", addr "10.255.255.255")
                        andalso not (IpPrefix.contains (pre "10.0.0.0/8", addr "11.0.0.0"))
                        andalso IpPrefix.contains (pre "0.0.0.0/0", addr "1.2.3.4")
                        andalso not (IpPrefix.contains (pre "0.0.0.0/0", addr "::ffff:1.2.3.4"))
                        andalso not (IpPrefix.contains (pre "::/0", addr "1.2.3.4"))
                        andalso IpPrefix.contains (pre "::ffff:0.0.0.0/96", addr "::ffff:1.2.3.4")
                        andalso IpPrefix.contains (pre "192.0.2.1/32", addr "192.0.2.1")
                        andalso not (IpPrefix.contains (pre "192.0.2.1/32", addr "192.0.2.0"))
                        andalso IpPrefix.contains (pre "2001:db8::/32", addr "2001:db8:ffff:ffff:ffff:ffff:ffff:ffff"));
     check ("subsumes", IpPrefix.subsumes (pre "10.0.0.0/8", pre "10.1.0.0/16")
                        andalso IpPrefix.subsumes (pre "10.0.0.0/8", pre "10.0.0.0/8")
                        andalso not (IpPrefix.subsumes (pre "10.1.0.0/16", pre "10.0.0.0/8"))
                        andalso not (IpPrefix.subsumes (pre "0.0.0.0/0", pre "::/0")));
     check ("overlaps", IpPrefix.overlaps (pre "10.0.0.0/8", pre "10.1.0.0/16")
                        andalso IpPrefix.overlaps (pre "10.1.0.0/16", pre "10.0.0.0/8")
                        andalso not (IpPrefix.overlaps (pre "10.0.0.0/9", pre "10.128.0.0/9"))
                        andalso not (IpPrefix.overlaps (pre "0.0.0.0/0", pre "::/0"))))

  fun ends () =
    let
      fun row (p, first, last, mask) =
        check ("ends of " ^ p, IpPrefix.first (pre p) = addr first andalso IpPrefix.last (pre p) = addr last
                               andalso IpPrefix.netmask (pre p) = addr mask)
    in
      List.app row
        [("192.0.2.0/24", "192.0.2.0", "192.0.2.255", "255.255.255.0"),
         ("0.0.0.0/0", "0.0.0.0", "255.255.255.255", "0.0.0.0"),
         ("10.0.0.0/8", "10.0.0.0", "10.255.255.255", "255.0.0.0"),
         ("172.16.0.0/12", "172.16.0.0", "172.31.255.255", "255.240.0.0"),
         ("192.0.2.1/32", "192.0.2.1", "192.0.2.1", "255.255.255.255"),
         ("192.0.2.4/31", "192.0.2.4", "192.0.2.5", "255.255.255.254"),
         ("::/0", "::", "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff", "::"),
         ("2001:db8::/32", "2001:db8::", "2001:db8:ffff:ffff:ffff:ffff:ffff:ffff", "ffff:ffff::"),
         ("fe80::/10", "fe80::", "febf:ffff:ffff:ffff:ffff:ffff:ffff:ffff", "ffc0::"),
         ("2001:db8::/63", "2001:db8::", "2001:db8:0:1:ffff:ffff:ffff:ffff", "ffff:ffff:ffff:fffe::"),
         ("::1/128", "::1", "::1", "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"),
         ("::ffff:0.0.0.0/96", "::ffff:0.0.0.0", "::ffff:255.255.255.255", "ffff:ffff:ffff:ffff:ffff:ffff::")]
    end

  fun two n = IntInf.pow (IntInf.fromInt 2, n)

  (* the table of RFC 4632, section 3.1, in part, and the ends of IPv6 *)
  fun sizes () =
    List.app (fn (p, n) => check ("size " ^ p, IpPrefix.size (pre p) = n))
      [("0.0.0.0/0", two 32), ("10.0.0.0/8", IntInf.fromInt 16777216), ("192.24.0.0/13", IntInf.fromInt 524288),
       ("172.16.0.0/16", IntInf.fromInt 65536), ("192.24.0.0/21", IntInf.fromInt 2048), ("192.0.2.0/24", IntInf.fromInt 256),
       ("192.0.2.0/30", IntInf.fromInt 4), ("192.0.2.0/32", IntInf.fromInt 1), ("::/0", two 128),
       ("2001:db8::/32", two 96), ("2001:db8::/64", two 64), ("::1/128", IntInf.fromInt 1)]

  fun splitting () =
    let
      fun pair NONE = "NONE"
        | pair (SOME (a, b)) = IpPrefix.toString a ^ " " ^ IpPrefix.toString b
      fun opt NONE = "NONE"
        | opt (SOME p) = IpPrefix.toString p
    in
      same ("split /8", pair (IpPrefix.split (pre "10.0.0.0/8")), "10.0.0.0/9 10.128.0.0/9");
      same ("split /0", pair (IpPrefix.split (pre "0.0.0.0/0")), "0.0.0.0/1 128.0.0.0/1");
      same ("split /31", pair (IpPrefix.split (pre "192.0.2.4/31")), "192.0.2.4/32 192.0.2.5/32");
      same ("split /32", pair (IpPrefix.split (pre "192.0.2.4/32")), "NONE");
      same ("split ::/0", pair (IpPrefix.split (pre "::/0")), "::/1 8000::/1");
      same ("split /127", pair (IpPrefix.split (pre "2001:db8::/127")), "2001:db8::/128 2001:db8::1/128");
      same ("split /128", pair (IpPrefix.split (pre "::1/128")), "NONE");
      same ("split /95", pair (IpPrefix.split (pre "::fffe:0:0/95")), "::fffe:0:0/96 ::ffff:0.0.0.0/96");
      same ("supernet", opt (IpPrefix.supernet (pre "10.128.0.0/9")), "10.0.0.0/8");
      same ("supernet /32", opt (IpPrefix.supernet (pre "192.0.2.5/32")), "192.0.2.4/31");
      same ("supernet /0", opt (IpPrefix.supernet (pre "0.0.0.0/0")), "NONE");
      same ("supernet ::/0", opt (IpPrefix.supernet (pre "::/0")), "NONE");
      same ("supernet /1", opt (IpPrefix.supernet (pre "8000::/1")), "::/0")
    end

  fun ranges () =
    let
      fun range (lo, hi) = texts (IpPrefix.fromRange (addr lo, addr hi))
    in
      (* RFC 4632, section 3.1: 2048 contiguous networks of 256 *)
      same ("RFC 4632 192.24/13", range ("192.24.0.0", "192.31.255.255"), "192.24.0.0/13");
      same ("RFC 4632 192.24.0/21", range ("192.24.0.0", "192.24.7.255"), "192.24.0.0/21");
      same ("RFC 4632 192.24.8-15", range ("192.24.8.0", "192.24.15.255"), "192.24.8.0/21");
      same ("RFC 4632 192.24.12-15/22", range ("192.24.12.0", "192.24.15.255"), "192.24.12.0/22");
      same ("unaligned", range ("192.0.2.1", "192.0.2.6"), "192.0.2.1/32 192.0.2.2/31 192.0.2.4/31 192.0.2.6/32");
      same ("one address", range ("192.0.2.7", "192.0.2.7"), "192.0.2.7/32");
      same ("everything", range ("0.0.0.0", "255.255.255.255"), "0.0.0.0/0");
      same ("all but the first", range ("0.0.0.1", "255.255.255.255"),
            "0.0.0.1/32 0.0.0.2/31 0.0.0.4/30 0.0.0.8/29 0.0.0.16/28 0.0.0.32/27 0.0.0.64/26 0.0.0.128/25 0.0.1.0/24 "
            ^ "0.0.2.0/23 0.0.4.0/22 0.0.8.0/21 0.0.16.0/20 0.0.32.0/19 0.0.64.0/18 0.0.128.0/17 0.1.0.0/16 0.2.0.0/15 "
            ^ "0.4.0.0/14 0.8.0.0/13 0.16.0.0/12 0.32.0.0/11 0.64.0.0/10 0.128.0.0/9 1.0.0.0/8 2.0.0.0/7 4.0.0.0/6 "
            ^ "8.0.0.0/5 16.0.0.0/4 32.0.0.0/3 64.0.0.0/2 128.0.0.0/1");
      same ("the last", range ("255.255.255.255", "255.255.255.255"), "255.255.255.255/32");
      same ("everything of IPv6", range ("::", "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"), "::/0");
      same ("the last of IPv6", range ("ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff", "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"),
            "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff/128");
      check ("IPv6 all but the last",
             let val ps = IpPrefix.fromRange (addr "::", addr "ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe")
             in List.length ps = 128 andalso IpPrefix.toString (hd ps) = "::/1"
                andalso IpPrefix.toString (List.last ps) = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe/128" end);
      same ("IPv6 halves", range ("8000::", "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"), "8000::/1");
      same ("IPv6 across words", range ("::ffff:ffff", "::1:0:0"), "::255.255.255.255/128 ::1:0:0/128");
      same ("IPv6 unaligned", range ("2001:db8::1", "2001:db8::6"), "2001:db8::1/128 2001:db8::2/127 2001:db8::4/127 2001:db8::6/128");
      same ("the wrong way round", range ("192.0.2.6", "192.0.2.1"), "");
      same ("two versions", range ("0.0.0.0", "::ffff:255.255.255.255"), "")
    end

  fun aggregation () =
    let
      fun agg ss = texts (IpPrefix.aggregate (List.map pre ss))
    in
      same ("RFC 4632 halves", agg ["192.24.12.0/22", "192.24.8.0/22"], "192.24.8.0/21");
      same ("cascades", agg ["10.0.0.0/25", "10.0.0.192/26", "10.0.0.128/26", "10.0.1.0/24"], "10.0.0.0/23");
      same ("inside", agg ["10.0.0.0/8", "10.1.0.0/16", "10.255.255.255/32"], "10.0.0.0/8");
      same ("duplicates", agg ["192.0.2.0/24", "192.0.2.0/24"], "192.0.2.0/24");
      same ("not neighbours", agg ["10.0.1.0/24", "10.0.2.0/24"], "10.0.1.0/24 10.0.2.0/24");
      same ("versions apart", agg ["::/1", "0.0.0.0/1", "8000::/1", "128.0.0.0/1"], "0.0.0.0/0 ::/0");
      same ("mapped stays IPv6", agg ["::ffff:0.0.0.0/97", "0.0.0.0/1", "::ffff:128.0.0.0/97"], "0.0.0.0/1 ::ffff:0.0.0.0/96");
      same ("empty", agg [], "");
      same ("sorted", agg ["192.0.2.0/24", "10.0.0.0/8", "2001:db8::/32", "172.16.0.0/12"],
            "10.0.0.0/8 172.16.0.0/12 192.0.2.0/24 2001:db8::/32")
    end

  fun order () =
    (check ("by network then length", IpPrefix.compare (pre "10.0.0.0/8", pre "10.0.0.0/16") = LESS
                                      andalso IpPrefix.compare (pre "10.0.0.0/16", pre "10.0.0.0/8") = GREATER
                                      andalso IpPrefix.compare (pre "10.0.0.0/16", pre "10.1.0.0/16") = LESS
                                      andalso IpPrefix.compare (pre "10.255.0.0/16", pre "11.0.0.0/8") = LESS
                                      andalso IpPrefix.compare (pre "255.255.255.255/32", pre "::/0") = LESS
                                      andalso IpPrefix.compare (pre "::/0", pre "::/0") = EQUAL);
     check ("equality", IpPrefix.fromString "192.0.2.0/24" = IpPrefix.fromStringLoose "192.0.2.99/24"
                        andalso IpPrefix.fromString "192.0.2.0/24" <> IpPrefix.fromString "192.0.2.0/25"))

  val tests =
    Test.describe "ip_prefix"
      [Test.it "text" text, Test.it "containment" containment, Test.it "ends and masks" ends, Test.it "sizes" sizes,
       Test.it "split and supernet" splitting, Test.it "ranges" ranges, Test.it "aggregation" aggregation,
       Test.it "order" order]
end

structure IpPrefixMain = Main (struct val name = "net/addr/ip_prefix" val tests = IpPrefixTest.tests end)
val () = IpPrefixMain.main ()
