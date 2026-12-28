(* libraries: test/unit binary net/addr io gis gis/geoip *)
(* Unit tests for Mmdb (MaxMind DB v2.0 reader, writer, all 15 types, 24/28/32-bit
   trees, IPv4-in-IPv6 semantics, pointer deduplication, IpTrie bridge) (docs/plans/lib/gis.md, M15). *)
structure GisMmdbTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure BB = ByteBuf

  fun mkSpec (ipVer, recOpt) : Mmdb.metadata_spec = {
    ipVersion = ipVer,
    recordSize = recOpt,
    databaseType = "Rune-GeoIP-Test",
    languages = ["en", "de"],
    description = [("en", "Test MMDB"), ("de", "Testdatenbank")],
    buildEpoch = SOME (Word64.fromInt 1700000000)
  }

  fun pfx s =
    case IpPrefix.fromString s of
      SOME p => p
    | NONE => Expect.fail ("invalid prefix: " ^ s)

  fun addr s =
    case IpAddr.fromString s of
      SOME a => a
    | NONE => Expect.fail ("invalid addr: " ^ s)

  fun expectLookupEq (label, db, a, expected) =
    case Mmdb.lookup (db, a) of
      NONE => Expect.fail (label ^ ": expected SOME, got NONE")
    | SOME got => check (label, Mmdb.equalValue (got, expected))

  fun testAll15DataTypes () =
    let
      val big128 = IntInf.- (IntInf.pow (IntInf.fromInt 2, 128), IntInf.fromInt 1)
      val longStr = CharVector.tabulate (320, fn i => Char.chr (65 + (i mod 26)))
      val manyMap =
        Mmdb.Map (List.tabulate (35, fn i =>
          ("k" ^ Int.toString i, Mmdb.Uint16 (i * 10))))
      val allTypesVal =
        Mmdb.Map [
          ("str_empty", Mmdb.Utf8String ""),
          ("str_utf8", Mmdb.Utf8String "caf\195\169"),
          ("str_long", Mmdb.Utf8String longStr),
          ("dbl", Mmdb.Double ~123.456789),
          ("flt", Mmdb.Float 1.5),
          ("bytes", Mmdb.Bytes (Word8Vector.fromList [0wx00, 0wxAB, 0wxFF])),
          ("u16_zero", Mmdb.Uint16 0),
          ("u16_max", Mmdb.Uint16 65535),
          ("u32_zero", Mmdb.Uint32 0w0),
          ("u32_max", Mmdb.Uint32 0wxFFFFFFFF),
          ("i32_zero", Mmdb.Int32 (Int32.fromInt 0)),
          ("i32_pos", Mmdb.Int32 (Int32.fromInt 123456)),
          ("i32_neg", Mmdb.Int32 (Int32.fromInt ~1)),
          ("i32_min", Mmdb.Int32 (valOf Int32.minInt)),
          ("u64_zero", Mmdb.Uint64 0w0),
          ("u64_big", Mmdb.Uint64 0wx123456789ABCDEF0),
          ("u128_zero", Mmdb.Uint128 (IntInf.fromInt 0)),
          ("u128_max", Mmdb.Uint128 big128),
          ("bool_t", Mmdb.Boolean true),
          ("bool_f", Mmdb.Boolean false),
          ("arr", Mmdb.Array [Mmdb.Utf8String "a", Mmdb.Uint16 7, Mmdb.Boolean true, manyMap]),
          ("cache", Mmdb.DataCacheContainer),
          ("endm", Mmdb.EndMarker)
        ]
      val db = Mmdb.build (mkSpec (4, SOME 24), [(pfx "192.0.2.0/24", allTypesVal)])
      val rt = Mmdb.fromBytes (Mmdb.toBytes db)
      val meta = Mmdb.metadata rt
    in
      expectLookupEq ("all 15 types roundtrip", rt, addr "192.0.2.99", allTypesVal);
      check ("metadata fields preserved",
        #ipVersion meta = 4
        andalso #recordSize meta = 24
        andalso #databaseType meta = "Rune-GeoIP-Test"
        andalso #languages meta = ["en", "de"]
        andalso #binaryFormatMajorVersion meta = 2
        andalso #binaryFormatMinorVersion meta = 0
        andalso #buildEpoch meta = Word64.fromInt 1700000000
        andalso #description meta = [("en", "Test MMDB"), ("de", "Testdatenbank")])
    end

  fun testRecordSizesAndIpVersions () =
    let
      val v4Entries = [
        (pfx "10.0.0.0/8", Mmdb.Utf8String "ten"),
        (pfx "10.1.0.0/16", Mmdb.Utf8String "ten-one"),
        (pfx "10.1.2.3/32", Mmdb.Utf8String "host"),
        (pfx "0.0.0.0/0", Mmdb.Utf8String "default4")
      ]
      val v6Entries = [
        (pfx "::/0", Mmdb.Utf8String "default6"),
        (pfx "192.0.2.0/24", Mmdb.Utf8String "v4-in-v6"),
        (pfx "2001:db8::/32", Mmdb.Utf8String "doc6"),
        (pfx "2001:db8:1::/48", Mmdb.Utf8String "site6")
      ]
    in
      List.app (fn rs =>
        let
          val db4 = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec (4, SOME rs), v4Entries)))
          val db6 = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec (6, SOME rs), v6Entries)))
        in
          check ("v4 recordSize=" ^ Int.toString rs,
            #recordSize (Mmdb.metadata db4) = rs);
          expectLookupEq ("v4 /32", db4, addr "10.1.2.3", Mmdb.Utf8String "host");
          expectLookupEq ("v4 /16", db4, addr "10.1.9.9", Mmdb.Utf8String "ten-one");
          expectLookupEq ("v4 /8", db4, addr "10.9.9.9", Mmdb.Utf8String "ten");
          expectLookupEq ("v4 /0", db4, addr "8.8.8.8", Mmdb.Utf8String "default4");
          expectLookupEq ("v4 mapped in v4 db", db4, addr "::ffff:10.1.2.3", Mmdb.Utf8String "host");
          check ("v6 in v4 db returns NONE", not (isSome (Mmdb.lookup (db4, addr "2001:db8::1"))));

          check ("v6 recordSize=" ^ Int.toString rs,
            #recordSize (Mmdb.metadata db6) = rs);
          expectLookupEq ("v6 site", db6, addr "2001:db8:1::5", Mmdb.Utf8String "site6");
          expectLookupEq ("v6 doc", db6, addr "2001:db8:2::5", Mmdb.Utf8String "doc6");
          expectLookupEq ("v6 default", db6, addr "2606:4700::1", Mmdb.Utf8String "default6");
          expectLookupEq ("v4 in v6 ::/96 direct", db6, addr "192.0.2.7", Mmdb.Utf8String "v4-in-v6");
          expectLookupEq ("v4 compat ::192.0.2.7", db6, addr "::192.0.2.7", Mmdb.Utf8String "v4-in-v6");
          expectLookupEq ("v4 mapped ::ffff:192.0.2.7", db6, addr "::ffff:192.0.2.7", Mmdb.Utf8String "v4-in-v6")
        end) [24, 28, 32]
    end

  fun testIpv4InIpv6ExplicitAndLookupPrefix () =
    let
      val entries = [
        (pfx "203.0.113.0/24", Mmdb.Utf8String "compat-v4"),
        (pfx "::ffff:203.0.113.0/120", Mmdb.Utf8String "explicit-mapped")
      ]
      val db = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec (6, NONE), entries)))
      val a4 = addr "203.0.113.55"
      val aMapped = addr "::ffff:203.0.113.55"
      val aCompat = addr "::203.0.113.55"
      val aOtherMapped = addr "::ffff:198.51.100.1"
      val dbCompatOnly = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec (6, NONE),
        [(pfx "198.51.100.0/24", Mmdb.Utf8String "only-compat")])))
    in
      expectLookupEq ("V4 hits ::/96", db, a4, Mmdb.Utf8String "compat-v4");
      expectLookupEq ("V6 mapped hits explicit ::ffff:0:0/96", db, aMapped, Mmdb.Utf8String "explicit-mapped");
      expectLookupEq ("V6 compat hits ::/96", db, aCompat, Mmdb.Utf8String "compat-v4");
      expectLookupEq ("V6 mapped falls back to ::/96 when unmapped in tree",
        dbCompatOnly, aOtherMapped, Mmdb.Utf8String "only-compat");
      (case Mmdb.lookupPrefix (db, a4) of
         SOME (p, _) => check ("lookupPrefix V4 contains addr", p = pfx "203.0.113.0/24" andalso IpPrefix.contains (p, a4))
       | NONE => Expect.fail "expected prefix for a4");
      (case Mmdb.lookupPrefix (dbCompatOnly, aOtherMapped) of
         SOME (p, _) => check ("lookupPrefix V6 fallback contains mapped addr",
           IpPrefix.contains (p, aOtherMapped) andalso IpPrefix.length p = 120)
       | NONE => Expect.fail "expected prefix for fallback mapped addr");

      (* Non-IPv4 prefixes ::/88 and ::8000:0:0/81 must NOT bleed across ::/96 <-> ::ffff:0:0/96 *)
      let
        val dbLowCompat = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec (6, NONE),
          [(pfx "::/88", Mmdb.Utf8String "low-compat")])))
        val dbHighMapped = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec (6, NONE),
          [(pfx "::8000:0:0/81", Mmdb.Utf8String "high-non-v4")])))
        val dbAllV4InV6 = Mmdb.fromBytes (Mmdb.toBytes (Mmdb.build (mkSpec (6, NONE),
          [(pfx "0.0.0.0/0", Mmdb.Utf8String "all-v4")])))
      in
        check ("::/88 does not falsely match ::ffff:192.0.2.1",
          not (isSome (Mmdb.lookup (dbLowCompat, addr "::ffff:192.0.2.1"))));
        check ("::8000:0:0/81 does not falsely match IPv4 192.0.2.1",
          not (isSome (Mmdb.lookup (dbHighMapped, addr "192.0.2.1"))));
        (case Mmdb.lookupPrefix (dbAllV4InV6, addr "::ffff:192.0.2.1") of
           SOME (p, v) =>
             check ("::/96 fallback for ::ffff: returns ::ffff:0:0/96 (length 96)",
               p = pfx "::ffff:0:0/96" andalso Mmdb.equalValue (v, Mmdb.Utf8String "all-v4"))
         | NONE => Expect.fail "expected ::ffff:0:0/96 prefix match")
      end;

      (* Spec-compliant 2002::/16 (6to4) search-tree alias pointing to IPv4 subtree *)
      let
        val nodeCount = 40
        val dataRec = nodeCount + 16
        val b = BB.new 512
        val prefix16 = Word32.fromInt 0x2002
        val prefix24 = Word32.fromInt 0xC00002
        fun emitChain (bits : Word32.word, nBits : int, baseNode : int, leafRec : int) =
          let
            fun lp i =
              if i >= nBits then ()
              else
                let
                  val bit = Word32.toInt (Word32.andb (Word32.>> (bits, Word.fromInt (nBits - 1 - i)), 0w1))
                  val target = if i = nBits - 1 then leafRec else baseNode + i + 1
                  val (l, r) = if bit = 0 then (target, nodeCount) else (nodeCount, target)
                in
                  BB.pushU24BE (b, l);
                  BB.pushU24BE (b, r);
                  lp (i + 1)
                end
          in lp 0 end
        val _ = emitChain (prefix16, 16, 0, 16)
        val _ = emitChain (prefix24, 24, 16, dataRec)
        val _ = BB.pushZeros (b, 16)
        val _ = (BB.pushIntByte (b, 2 * 32 + 11); BB.pushString (b, "six-to-four"))
        val _ = BB.pushBytes (b, Word8Vector.fromList
          [0wxAB, 0wxCD, 0wxEF, 0wx4D, 0wx61, 0wx78, 0wx4D, 0wx69, 0wx6E, 0wx64, 0wx2E, 0wx63, 0wx6F, 0wx6D])
        val _ = (
          BB.pushIntByte (b, 7 * 32 + 4);
          BB.pushIntByte (b, 2 * 32 + 10); BB.pushString (b, "node_count");
          BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, nodeCount);
          BB.pushIntByte (b, 2 * 32 + 11); BB.pushString (b, "record_size");
          BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, 24);
          BB.pushIntByte (b, 2 * 32 + 10); BB.pushString (b, "ip_version");
          BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, 6);
          BB.pushIntByte (b, 2 * 32 + 27); BB.pushString (b, "binary_format_major_version");
          BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, 2)
        )
        val db6to4 = Mmdb.fromBytes (BB.toVector b)
      in
        (case Mmdb.lookupPrefix (db6to4, addr "2002:c000:0201::1") of
           SOME (p, v) =>
             check ("2002::/16 6to4 alias lookupPrefix returns /40",
               p = pfx "2002:c000:0200::/40" andalso Mmdb.equalValue (v, Mmdb.Utf8String "six-to-four"))
         | NONE => Expect.fail "expected 6to4 alias match");
        check ("2002::/16 6to4 non-matching address returns NONE",
          not (isSome (Mmdb.lookup (db6to4, addr "2002:c000:0301::1"))))
      end
    end

  fun testPointerDeduplicationAndRawPointers () =
    let
      val sharedCountry =
        Mmdb.Map [("iso_code", Mmdb.Utf8String "US"),
                  ("names", Mmdb.Map [("en", Mmdb.Utf8String "United States of America")])]
      val entries =
        List.tabulate (200, fn i =>
          let
            val b1 = Word8.fromInt (i div 256)
            val b2 = Word8.fromInt (i mod 256)
            val net = IpAddr.v4 (0w11, b1, b2, 0w0)
            val p = valOf (IpPrefix.make (net, 24))
            val recVal = Mmdb.Map [
              ("country", sharedCountry),
              ("city", Mmdb.Map [("names", Mmdb.Map [("en", Mmdb.Utf8String ("City-" ^ Int.toString i))])])
            ]
          in
            (p, recVal)
          end)
      val db = Mmdb.build (mkSpec (4, SOME 24), entries)
      val bytes = Mmdb.toBytes db
      val rt = Mmdb.fromBytes bytes

      (* Hand-craft an MMDB with explicit multi-hop pointer and s=1 (>2048) pointer *)
      val dataBuf = BB.new 4096
      (* Offset 0: Utf8String "target-val" (1 + 10 = 11 bytes) *)
      val _ = (BB.pushIntByte (dataBuf, 2 * 32 + 10); BB.pushString (dataBuf, "target-val"))
      (* Offset 11: Pointer to 0 (s=0: 0x20 0x00, 2 bytes) *)
      val ptr0Off = BB.length dataBuf
      val _ = (BB.pushIntByte (dataBuf, 0x20); BB.pushIntByte (dataBuf, 0x00))
      (* Pad to offset 2060 so we can test s=1 pointer (2060 - 2048 = 12) *)
      val _ = BB.pushZeros (dataBuf, 2060 - BB.length dataBuf)
      (* Offset 2060: Utf8String "far-val" (1 + 7 = 8 bytes) *)
      val farOff = BB.length dataBuf
      val _ = (BB.pushIntByte (dataBuf, 2 * 32 + 7); BB.pushString (dataBuf, "far-val"))
      (* Offset 2068: Array [Pointer(ptr0Off), Pointer(farOff)] *)
      val arrOff = BB.length dataBuf
      val _ = (
        BB.pushIntByte (dataBuf, 2); (* ext array: ctrl = 0*32 + 2 = 2 elements, ext = 4 *)
        BB.pushIntByte (dataBuf, 4);
        BB.pushIntByte (dataBuf, 0x20); BB.pushIntByte (dataBuf, ptr0Off);
        (* s=1 pointer to farOff (2060): adj = 2060 - 2048 = 12 *)
        BB.pushIntByte (dataBuf, 0x28); BB.pushIntByte (dataBuf, 0); BB.pushIntByte (dataBuf, farOff - 2048)
      )
      val dataVec = BB.toVector dataBuf
      val metaBuf = BB.new 128
      val _ = (
        BB.pushIntByte (metaBuf, 7 * 32 + 4); (* Map of 4 *)
        BB.pushIntByte (metaBuf, 2 * 32 + 10); BB.pushString (metaBuf, "node_count");
        BB.pushIntByte (metaBuf, 5 * 32 + 1); BB.pushIntByte (metaBuf, 1);
        BB.pushIntByte (metaBuf, 2 * 32 + 11); BB.pushString (metaBuf, "record_size");
        BB.pushIntByte (metaBuf, 5 * 32 + 1); BB.pushIntByte (metaBuf, 24);
        BB.pushIntByte (metaBuf, 2 * 32 + 10); BB.pushString (metaBuf, "ip_version");
        BB.pushIntByte (metaBuf, 5 * 32 + 1); BB.pushIntByte (metaBuf, 4);
        BB.pushIntByte (metaBuf, 2 * 32 + 27); BB.pushString (metaBuf, "binary_format_major_version");
        BB.pushIntByte (metaBuf, 5 * 32 + 1); BB.pushIntByte (metaBuf, 2)
      )
      val rawDbBuf = BB.new 4096
      (* 1 node (nodeCount = 1): left = 1 (not found), right = 1 + 16 + arrOff *)
      val _ = (
        BB.pushU24BE (rawDbBuf, 1);
        BB.pushU24BE (rawDbBuf, 1 + 16 + arrOff);
        BB.pushZeros (rawDbBuf, 16);
        BB.pushBytes (rawDbBuf, dataVec);
        BB.pushBytes (rawDbBuf, Word8Vector.fromList
          [0wxAB, 0wxCD, 0wxEF, 0wx4D, 0wx61, 0wx78, 0wx4D, 0wx69, 0wx6E, 0wx64, 0wx2E, 0wx63, 0wx6F, 0wx6D]);
        BB.pushBytes (rawDbBuf, BB.toVector metaBuf)
      )
      val rawDb = Mmdb.fromBytes (BB.toVector rawDbBuf)
    in
      (* Without dedup, 200 entries * ~80 bytes + tree would be > 18 KB; with dedup it's compact *)
      check ("pointer deduplication keeps 200-entry DB compact", Word8Vector.length bytes < 11000);
      expectLookupEq ("dedup lookup #0", rt, addr "11.0.0.5",
        Mmdb.Map [("country", sharedCountry),
                  ("city", Mmdb.Map [("names", Mmdb.Map [("en", Mmdb.Utf8String "City-0")])])]);
      expectLookupEq ("dedup lookup #199", rt, addr "11.0.199.5",
        Mmdb.Map [("country", sharedCountry),
                  ("city", Mmdb.Map [("names", Mmdb.Map [("en", Mmdb.Utf8String "City-199")])])]);
      expectLookupEq ("raw multi-hop s=0 and s=1 pointers", rawDb, addr "128.0.0.1",
        Mmdb.Array [Mmdb.Utf8String "target-val", Mmdb.Utf8String "far-val"])
    end

  fun testIpTrieAndFileRoundtrip () =
    let
      val t0 =
        List.foldl (fn ((s, v), acc) => IpTrie.insert (acc, pfx s, v)) IpTrie.empty
          [("192.0.2.0/24", Mmdb.Utf8String "net1"),
           ("192.0.2.128/25", Mmdb.Utf8String "net1-hi"),
           ("2001:db8::/32", Mmdb.Uint32 0w100)]
      val db = Mmdb.fromIpTrie (mkSpec (6, NONE), t0)
      val tmpPath = "/tmp/rune_mmdb_test_" ^ Int.toString (Word8Vector.length (Mmdb.toBytes db)) ^ ".mmdb"
      val _ = Mmdb.writeFile (tmpPath, db)
      val dbDisk = Mmdb.fromFile tmpPath
      val _ = OS.FileSys.remove tmpPath handle _ => ()
      val t1 = Mmdb.toIpTrie dbDisk
      val foldedCount = Mmdb.foldNetworks (fn (_, _, n) => n + 1) 0 dbDisk
    in
      check ("foldNetworks yields disjoint split prefixes", foldedCount = 3);
      check ("toIpTrie preserves size", IpTrie.size t1 = 3);
      check ("roundtripped trie matches original longestMatch on 192.0.2.200",
        case (IpTrie.longestMatch (t1, addr "192.0.2.200"), IpTrie.longestMatch (t0, addr "192.0.2.200")) of
          (SOME (_, v1), SOME (_, v2)) => Mmdb.equalValue (v1, v2)
        | _ => false);
      check ("roundtripped trie matches original longestMatch on 192.0.2.1",
        case (IpTrie.longestMatch (t1, addr "192.0.2.1"), IpTrie.longestMatch (t0, addr "192.0.2.1")) of
          (SOME (_, v1), SOME (_, v2)) => Mmdb.equalValue (v1, v2)
        | _ => false);
      check ("roundtripped trie matches original longestMatch on 2001:db8::1",
        case (IpTrie.longestMatch (t1, addr "2001:db8::1"), IpTrie.longestMatch (t0, addr "2001:db8::1")) of
          (SOME (_, v1), SOME (_, v2)) => Mmdb.equalValue (v1, v2)
        | _ => false)
    end

  val tests =
    Test.describe "gis/geoip/mmdb"
      [Test.it "all-15-data-types" testAll15DataTypes,
       Test.it "record-sizes-and-ip-versions" testRecordSizesAndIpVersions,
       Test.it "ipv4-in-ipv6-and-lookup-prefix" testIpv4InIpv6ExplicitAndLookupPrefix,
       Test.it "pointer-dedup-and-raw-pointers" testPointerDeduplicationAndRawPointers,
       Test.it "iptrie-and-file-roundtrip" testIpTrieAndFileRoundtrip]
end

structure GisMmdbMain = Main (struct val name = "gis/geoip/mmdb" val tests = GisMmdbTests.tests end)
val () = GisMmdbMain.main ()
