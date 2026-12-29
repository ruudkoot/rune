(* libraries: test/unit *)
(* IpTrie: a routing table of both versions, its longest-prefix matches,
   replacing and removing, and the order of foldl; that the old map is
   unchanged by what is made from it; and a larger table against a scan of
   its prefixes. *)
structure IpTrieTest =
struct
  val check = Expect.that

  fun addr s = valOf (IpAddr.fromString s)
  fun pre s = case IpPrefix.fromString s of SOME p => p | NONE => Expect.fail ("not a prefix: " ^ s)
  fun build pairs = List.foldl (fn ((p, v), m) => IpTrie.insert (m, pre p, v)) IpTrie.empty pairs
  fun showMatch NONE = "NONE"
    | showMatch (SOME (p, v)) = IpPrefix.toString p ^ "=" ^ v
  fun same (label, got, expected) = check (label ^ ": expected " ^ expected ^ ", got " ^ got, got = expected)

  val table =
    build [("0.0.0.0/0", "default4"), ("10.0.0.0/8", "ten"), ("10.1.0.0/16", "ten-one"), ("10.1.2.0/24", "ten-one-two"),
           ("10.1.2.3/32", "host"), ("192.0.2.0/24", "doc"), ("192.0.2.128/25", "doc-high"), ("::/0", "default6"),
           ("2001:db8::/32", "doc6"), ("2001:db8:1::/48", "site"), ("::ffff:0.0.0.0/96", "mapped"), ("fe80::/10", "link")]

  fun matching () =
    let
      fun lm a = showMatch (IpTrie.longestMatch (table, addr a))
    in
      same ("a host", lm "10.1.2.3", "10.1.2.3/32=host");
      same ("its neighbour", lm "10.1.2.4", "10.1.2.0/24=ten-one-two");
      same ("a /16", lm "10.1.200.1", "10.1.0.0/16=ten-one");
      same ("a /8", lm "10.200.0.1", "10.0.0.0/8=ten");
      same ("the default", lm "8.8.8.8", "0.0.0.0/0=default4");
      same ("the upper half", lm "192.0.2.200", "192.0.2.128/25=doc-high");
      same ("the lower half", lm "192.0.2.1", "192.0.2.0/24=doc");
      same ("IPv6 site", lm "2001:db8:1::1", "2001:db8:1::/48=site");
      same ("IPv6 doc", lm "2001:db8:2::1", "2001:db8::/32=doc6");
      same ("IPv6 default", lm "2606:4700::1", "::/0=default6");
      same ("mapped is IPv6", lm "::ffff:10.1.2.3", "::ffff:0.0.0.0/96=mapped");
      same ("link-local", lm "fe80::1", "fe80::/10=link");
      same ("all matches", String.concatWith " " (List.map (fn (p, v) => IpPrefix.toString p ^ "=" ^ v)
                                                           (IpTrie.matches (table, addr "10.1.2.3"))),
            "10.1.2.3/32=host 10.1.2.0/24=ten-one-two 10.1.0.0/16=ten-one 10.0.0.0/8=ten 0.0.0.0/0=default4");
      same ("no match", showMatch (IpTrie.longestMatch (build [("10.0.0.0/8", "x")], addr "11.0.0.0")), "NONE");
      same ("no match of the other version", showMatch (IpTrie.longestMatch (build [("::/0", "x")], addr "1.2.3.4")), "NONE");
      check ("empty", IpTrie.longestMatch (IpTrie.empty : string IpTrie.t, addr "1.2.3.4") = NONE
                      andalso null (IpTrie.matches (IpTrie.empty : string IpTrie.t, addr "::1")))
    end

  fun finding () =
    (check ("find exact", IpTrie.find (table, pre "10.1.0.0/16") = SOME "ten-one");
     check ("find a prefix not in it", IpTrie.find (table, pre "10.1.0.0/17") = NONE
                                       andalso IpTrie.find (table, pre "10.0.0.0/7") = NONE
                                       andalso IpTrie.find (table, pre "10.1.2.0/23") = NONE);
     check ("size", IpTrie.size table = 12 andalso IpTrie.size (IpTrie.empty : int IpTrie.t) = 0))

  fun changing () =
    let
      val replaced = IpTrie.insert (table, pre "10.1.0.0/16", "new")
      val removed = IpTrie.remove (table, pre "10.1.2.0/24")
      val removedAll = List.foldl (fn (p, m) => IpTrie.remove (m, p)) table
                                  (IpTrie.foldl (fn (p, _, acc) => p :: acc) [] table)
    in
      check ("replace", IpTrie.find (replaced, pre "10.1.0.0/16") = SOME "new" andalso IpTrie.size replaced = 12);
      check ("the old map is unchanged", IpTrie.find (table, pre "10.1.0.0/16") = SOME "ten-one"
                                         andalso IpTrie.find (table, pre "10.1.2.0/24") = SOME "ten-one-two");
      check ("remove", IpTrie.find (removed, pre "10.1.2.0/24") = NONE andalso IpTrie.size removed = 11);
      same ("after remove", showMatch (IpTrie.longestMatch (removed, addr "10.1.2.4")), "10.1.0.0/16=ten-one");
      same ("still the host", showMatch (IpTrie.longestMatch (removed, addr "10.1.2.3")), "10.1.2.3/32=host");
      check ("remove what is not there", IpTrie.size (IpTrie.remove (table, pre "10.1.0.0/17")) = 12
                                         andalso IpTrie.size (IpTrie.remove (table, pre "10.0.0.0/7")) = 12);
      check ("remove everything", IpTrie.size removedAll = 0
                                  andalso IpTrie.longestMatch (removedAll, addr "10.1.2.3") = NONE
                                  andalso IpTrie.foldl (fn (_, _, n) => n + 1) 0 removedAll = 0)
    end

  fun folding () =
    same ("in the order of IpPrefix.compare",
          String.concatWith " " (IpTrie.foldl (fn (p, _, acc) => acc @ [IpPrefix.toString p]) [] table),
          "0.0.0.0/0 10.0.0.0/8 10.1.0.0/16 10.1.2.0/24 10.1.2.3/32 192.0.2.0/24 192.0.2.128/25 ::/0 "
          ^ "::ffff:0.0.0.0/96 2001:db8::/32 2001:db8:1::/48 fe80::/10")

  (* a table of every prefix of a few lengths under 10.0.0.0/8, matched
     against a scan of the list *)
  fun scanned () =
    let
      val prefixes = List.concat (List.tabulate (16, fn i =>
                       List.mapPartial (fn len => IpPrefix.make (IpAddr.v4 (0w10, Word8.fromInt (16 * i), Word8.fromInt (i * 7), 0w0), len))
                                       [8, 12, 16, 20, 24, 28]))
      val m = List.foldl (fn (p, m) => IpTrie.insert (m, p, IpPrefix.toString p)) IpTrie.empty prefixes
      fun scan a = List.foldl (fn (p, best) =>
                                 if IpPrefix.contains (p, a)
                                    andalso (case best of NONE => true | SOME q => IpPrefix.length p > IpPrefix.length q)
                                 then SOME p else best) NONE prefixes
      val probes = List.tabulate (256, fn i => IpAddr.v4 (0w10, Word8.fromInt i, Word8.fromInt ((i * 37) mod 256), Word8.fromInt i))
    in
      check ("size of the table",
             IpTrie.size m = List.length (List.foldl (fn (p, acc) => if List.exists (fn q => q = p) acc then acc else p :: acc)
                                                     [] prefixes));
      check ("longestMatch is the scan",
             List.all (fn a => Option.map #1 (IpTrie.longestMatch (m, a)) = scan a) probes)
    end

  fun boundaries () =
    let
      (* Internal NONE branch node at 0.0.0.0/0 created by inserting both /1 halves. *)
      val halves = build [("128.0.0.0/1", "hi"), ("0.0.0.0/1", "lo")]
      val afterRemNone = IpTrie.remove (halves, pre "0.0.0.0/0")
      val collapsed = IpTrie.remove (halves, pre "128.0.0.0/1")
      (* Reverse nesting order: /32 host inserted before /0 default. *)
      val revNest = build [("10.1.2.3/32", "host"), ("0.0.0.0/0", "def")]
      (* Extreme IPv6 bit 0 and bit 127 endpoints with ::/0 default. *)
      val v6Ends = build [("ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff/128", "max"),
                          ("::/128", "min"), ("::/0", "def6")]
    in
      check ("internal NONE node not found", IpTrie.find (halves, pre "0.0.0.0/0") = NONE);
      check ("removing absent internal node keeps size", IpTrie.size afterRemNone = 2);
      same ("longestMatch skips internal node (lo)", showMatch (IpTrie.longestMatch (halves, addr "1.2.3.4")), "0.0.0.0/1=lo");
      same ("longestMatch skips internal node (hi)", showMatch (IpTrie.longestMatch (halves, addr "200.0.0.1")), "128.0.0.0/1=hi");
      check ("removing sibling collapses internal node",
             IpTrie.size collapsed = 1 andalso IpTrie.longestMatch (collapsed, addr "200.0.0.1") = NONE
             andalso showMatch (IpTrie.longestMatch (collapsed, addr "1.2.3.4")) = "0.0.0.0/1=lo");
      same ("host before default: host", showMatch (IpTrie.longestMatch (revNest, addr "10.1.2.3")), "10.1.2.3/32=host");
      same ("host before default: other", showMatch (IpTrie.longestMatch (revNest, addr "10.1.2.4")), "0.0.0.0/0=def");
      same ("IPv6 min /128", showMatch (IpTrie.longestMatch (v6Ends, addr "::")), "::/128=min");
      same ("IPv6 max /128", showMatch (IpTrie.longestMatch (v6Ends, addr "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff")),
            "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff/128=max");
      same ("IPv6 mid hits ::/0", showMatch (IpTrie.longestMatch (v6Ends, addr "8000::")), "::/0=def6");
      check ("IPv6 matches order at max",
             List.map #2 (IpTrie.matches (v6Ends, addr "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff")) = ["max", "def6"])
    end

  val tests =
    Test.describe "ip_trie"
      [Test.it "longest match" matching, Test.it "find and size" finding, Test.it "insert and remove" changing,
       Test.it "foldl" folding, Test.it "against a scan" scanned, Test.it "boundaries" boundaries]
end

structure IpTrieMain = Main (struct val name = "net/addr/ip_trie" val tests = IpTrieTest.tests end)
val () = IpTrieMain.main ()
