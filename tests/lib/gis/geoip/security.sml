(* libraries: test/unit binary net/addr gis gis/geoip *)
(* Adversarial 16 MiB heap bomb-resistance & malformed MMDB security tests (docs/plans/lib/gis.md, M15). *)
structure GisGeoIpSecurityTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure BB = ByteBuf

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun isFormatOrLimit (E.GisError {code = E.FormatError, ...}) = true
    | isFormatOrLimit (E.GisError {code = E.LimitExceeded, ...}) = true
    | isFormatOrLimit _ = false

  val marker =
    Word8Vector.fromList
      [0wxAB, 0wxCD, 0wxEF,
       0wx4D, 0wx61, 0wx78, 0wx4D, 0wx69, 0wx6E, 0wx64, 0wx2E, 0wx63, 0wx6F, 0wx6D]

  fun mkValidMetaBytes (nodeCount : int, recSize : int, ipVer : int, majorVer : int) : Word8Vector.vector =
    let
      val b = BB.new 128
    in
      BB.pushIntByte (b, 7 * 32 + 4); (* Map of 4 *)
      BB.pushIntByte (b, 2 * 32 + 10); BB.pushString (b, "node_count");
      BB.pushIntByte (b, 5 * 32 + 2); BB.pushU16BE (b, nodeCount);
      BB.pushIntByte (b, 2 * 32 + 11); BB.pushString (b, "record_size");
      BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, recSize);
      BB.pushIntByte (b, 2 * 32 + 10); BB.pushString (b, "ip_version");
      BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, ipVer);
      BB.pushIntByte (b, 2 * 32 + 27); BB.pushString (b, "binary_format_major_version");
      BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, majorVer);
      BB.toVector b
    end

  (* Build a 1-node IPv4 24-bit DB whose right branch points to data section offset 0 *)
  fun wrapSingleDataRecord (dataBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val b = BB.new (64 + Word8Vector.length dataBytes)
    in
      BB.pushU24BE (b, 1);          (* left = nodeCount = 1 (not found) *)
      BB.pushU24BE (b, 1 + 16 + 0); (* right = data offset 0 *)
      BB.pushZeros (b, 16);
      BB.pushBytes (b, dataBytes);
      BB.pushBytes (b, marker);
      BB.pushBytes (b, mkValidMetaBytes (1, 24, 4, 2));
      BB.toVector b
    end

  val probeIp = IpAddr.v4 (0w128, 0w0, 0w0, 0w1)

  fun testMetadataMarkerBombs () =
    let
      val validDb = Mmdb.toBytes (Mmdb.build ({
        ipVersion = 4, recordSize = SOME 24, databaseType = "T",
        languages = [], description = [], buildEpoch = NONE
      }, []))
      (* Place metadata > 128 KiB from EOF by appending 132 KiB of trailing junk *)
      val tooFarBuf = BB.new (Word8Vector.length validDb + 132000)
      val _ = (BB.pushBytes (tooFarBuf, validDb); BB.pushZeros (tooFarBuf, 132000))
      (* Exceed GisLimits.strict maxInputBytes = 262144 *)
      val overStrictBuf = BB.new 270000
      val _ = (BB.pushBytes (overStrictBuf, validDb); BB.pushZeros (overStrictBuf, 265000))

      fun withMeta (nc, rs, iv, mv) =
        let val b = BB.new 128
        in
          BB.pushZeros (b, 6 + 16);
          BB.pushBytes (b, marker);
          BB.pushBytes (b, mkValidMetaBytes (nc, rs, iv, mv));
          BB.toVector b
        end
    in
      raises ("empty bytes rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (Word8Vector.fromList [])));
      raises ("garbage without marker rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (Byte.stringToBytes "not an mmdb file")));
      raises ("marker beyond 128 KiB EOF scan window rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (BB.toVector tooFarBuf)));
      raises ("bad record_size=16 rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (withMeta (1, 16, 4, 2))));
      raises ("bad ip_version=5 rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (withMeta (1, 24, 5, 2))));
      raises ("bad major_version=3 rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (withMeta (1, 24, 4, 3))));
      raises ("node_count=0 rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (withMeta (0, 24, 4, 2))));
      raises ("node_count exceeding file bytes rejected before lookup", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (withMeta (50000, 24, 4, 2))));
      raises ("strict limits reject oversized input", isCode E.LimitExceeded, fn () =>
        ignore (Mmdb.fromBytesWith GisLimits.strict (BB.toVector overStrictBuf)))
    end

  fun testSearchTreeCyclesAndBounds () =
    let
      (* 1-node tree with node 0 -> node 0 cycle *)
      val cycleTreeBuf = BB.new 128
      val _ = (
        BB.pushU24BE (cycleTreeBuf, 0);
        BB.pushU24BE (cycleTreeBuf, 0);
        BB.pushZeros (cycleTreeBuf, 16);
        BB.pushBytes (cycleTreeBuf, marker);
        BB.pushBytes (cycleTreeBuf, mkValidMetaBytes (1, 24, 4, 2))
      )
      val cycleDb = Mmdb.fromBytes (BB.toVector cycleTreeBuf)

      (* Record pointing into 16-byte separator (nodeCount + 5) *)
      val sepTreeBuf = BB.new 128
      val _ = (
        BB.pushU24BE (sepTreeBuf, 1);
        BB.pushU24BE (sepTreeBuf, 1 + 5);
        BB.pushZeros (sepTreeBuf, 16);
        BB.pushBytes (sepTreeBuf, marker);
        BB.pushBytes (sepTreeBuf, mkValidMetaBytes (1, 24, 4, 2))
      )
      val sepDb = Mmdb.fromBytes (BB.toVector sepTreeBuf)

      (* Record pointing past data section end *)
      val oobTreeBuf = BB.new 128
      val _ = (
        BB.pushU24BE (oobTreeBuf, 1);
        BB.pushU24BE (oobTreeBuf, 1 + 16 + 9999);
        BB.pushZeros (oobTreeBuf, 16);
        BB.pushIntByte (oobTreeBuf, 2 * 32 + 1); BB.pushString (oobTreeBuf, "x");
        BB.pushBytes (oobTreeBuf, marker);
        BB.pushBytes (oobTreeBuf, mkValidMetaBytes (1, 24, 4, 2))
      )
      val oobDb = Mmdb.fromBytes (BB.toVector oobTreeBuf)

      (* 32-node DAG in IPv4 tree: node i -> (i+1, i+1), 2^32 paths *)
      val dagBuf = BB.new 512
      val _ = (
        List.tabulate (32, fn i =>
          if i < 31 then (BB.pushU24BE (dagBuf, i + 1); BB.pushU24BE (dagBuf, i + 1))
          else (BB.pushU24BE (dagBuf, 32 + 16 + 0); BB.pushU24BE (dagBuf, 32 + 16 + 0)));
        BB.pushZeros (dagBuf, 16);
        BB.pushIntByte (dagBuf, 2 * 32 + 1); BB.pushString (dagBuf, "a");
        BB.pushBytes (dagBuf, marker);
        BB.pushBytes (dagBuf, mkValidMetaBytes (32, 24, 4, 2))
      )
      val dagDb = Mmdb.fromBytes (BB.toVector dagBuf)
    in
      raises ("search tree cycle rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.lookup (cycleDb, probeIp)));
      raises ("foldNetworks on cycle rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.foldNetworks (fn (_, _, n) => n + 1) 0 cycleDb));
      raises ("record inside 16-byte separator rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.lookup (sepDb, probeIp)));
      raises ("record past data section end rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.lookup (oobDb, probeIp)));
      raises ("exponential search-tree DAG bomb stopped cleanly", isCode E.LimitExceeded, fn () =>
        ignore (Mmdb.foldNetworks (fn (_, _, n) => n + 1) 0 dagDb))
    end

  fun testPointerAndContainerBombs () =
    let
      (* Self-pointer at offset 0 -> 0 *)
      val selfPtrDb = Mmdb.fromBytes (wrapSingleDataRecord (Word8Vector.fromList [0wx20, 0wx00]))

      (* Chain of 34 pointers (exceeds maxPointerDepth = 32) *)
      val chainBuf = BB.new 128
      val _ = (
        List.tabulate (34, fn i =>
          (BB.pushIntByte (chainBuf, 0x20); BB.pushIntByte (chainBuf, (i + 1) * 2)));
        BB.pushIntByte (chainBuf, 2 * 32 + 2); BB.pushString (chainBuf, "ok")
      )
      val deepPtrDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector chainBuf))

      (* Out-of-bounds pointer *)
      val oobPtrDb = Mmdb.fromBytes (wrapSingleDataRecord (Word8Vector.fromList [0wx27, 0wxFF]))

      (* Bogus Array claiming 1,000,000 elements (ext type 4, size=31 + 3-byte size) *)
      val arrSize = 1000000 - 65821
      val bogusArrBuf = BB.new 16
      val _ = (
        BB.pushIntByte (bogusArrBuf, 31); (* ctrl=0, sizeBits=31 *)
        BB.pushIntByte (bogusArrBuf, 4);  (* ext=4 => Array *)
        BB.pushU24BE (bogusArrBuf, arrSize);
        BB.pushIntByte (bogusArrBuf, 0)
      )
      val bogusArrDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector bogusArrBuf))

      (* Bogus Map claiming 1,000,000 entries (type 7, size=31 + 3-byte size) *)
      val bogusMapBuf = BB.new 16
      val _ = (
        BB.pushIntByte (bogusMapBuf, 7 * 32 + 31);
        BB.pushU24BE (bogusMapBuf, arrSize);
        BB.pushIntByte (bogusMapBuf, 0)
      )
      val bogusMapDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector bogusMapBuf))

      (* Bogus Bytes claiming 10,000,000 bytes *)
      val bytesSize = 10000000 - 65821
      val bogusBytesBuf = BB.new 16
      val _ = (
        BB.pushIntByte (bogusBytesBuf, 4 * 32 + 31);
        BB.pushU24BE (bogusBytesBuf, bytesSize);
        BB.pushIntByte (bogusBytesBuf, 0)
      )
      val bogusBytesDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector bogusBytesBuf))

      (* Exponential pointer-DAG Array bomb: 22 levels of [ptr(next), ptr(next)] = 2^22 items *)
      val dagDataBuf = BB.new 256
      val _ = (
        List.tabulate (22, fn i =>
          let val nextOff = (i + 1) * 6
          in
            BB.pushIntByte (dagDataBuf, 2); BB.pushIntByte (dagDataBuf, 4); (* Array[2] *)
            BB.pushIntByte (dagDataBuf, 0x20); BB.pushIntByte (dagDataBuf, nextOff);
            BB.pushIntByte (dagDataBuf, 0x20); BB.pushIntByte (dagDataBuf, nextOff)
          end);
        BB.pushIntByte (dagDataBuf, 2 * 32 + 1); BB.pushString (dagDataBuf, "z")
      )
      val dagDataDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector dagDataBuf))

      (* Non-string Map key *)
      val badKeyDb = Mmdb.fromBytes (wrapSingleDataRecord (Word8Vector.fromList [
        0wxE1,       (* Map of 1 *)
        0wxA0,       (* Uint16(0) as key! *)
        0wx40        (* "" as value *)
      ]))

      (* Pointer-DAG byte amplification bomb: 32 KiB string referenced 64 times (2 MiB > 256 KiB strict) *)
      val bigStrLen = 32768
      val ampBuf = BB.new (bigStrLen + 256)
      val _ = (
        (* Offset 0: Array[64] of pointers to string at offset 3 + 64*2 = 131 *)
        BB.pushIntByte (ampBuf, 29); BB.pushIntByte (ampBuf, 4); BB.pushIntByte (ampBuf, 64 - 29);
        ignore (List.tabulate (64, fn _ => (BB.pushIntByte (ampBuf, 0x20); BB.pushIntByte (ampBuf, 131))));
        (* Offset 131: Utf8String of length 32768 (sizeBits=30, u16 = 32768 - 285 = 32483) *)
        BB.pushIntByte (ampBuf, 2 * 32 + 30);
        BB.pushU16BE (ampBuf, bigStrLen - 285);
        BB.pushString (ampBuf, CharVector.tabulate (bigStrLen, fn _ => #"A"))
      )
      val ampDbStrict = Mmdb.fromBytesWith GisLimits.strict (wrapSingleDataRecord (BB.toVector ampBuf))

      (* Non-zero 16-byte separator rejected *)
      val badSepBuf = BB.new 128
      val _ = (
        BB.pushU24BE (badSepBuf, 1);
        BB.pushU24BE (badSepBuf, 1);
        BB.pushZeros (badSepBuf, 15);
        BB.pushIntByte (badSepBuf, 1); (* corrupt last separator byte *)
        BB.pushBytes (badSepBuf, marker);
        BB.pushBytes (badSepBuf, mkValidMetaBytes (1, 24, 4, 2))
      )

      (* node_count = 2^24 with record_size = 24 rejected *)
      val overCapMeta =
        let val b = BB.new 128
        in
          BB.pushIntByte (b, 7 * 32 + 4);
          BB.pushIntByte (b, 2 * 32 + 10); BB.pushString (b, "node_count");
          BB.pushIntByte (b, 6 * 32 + 4); BB.pushU32BE (b, 0wx01000000); (* 2^24 *)
          BB.pushIntByte (b, 2 * 32 + 11); BB.pushString (b, "record_size");
          BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, 24);
          BB.pushIntByte (b, 2 * 32 + 10); BB.pushString (b, "ip_version");
          BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, 4);
          BB.pushIntByte (b, 2 * 32 + 27); BB.pushString (b, "binary_format_major_version");
          BB.pushIntByte (b, 5 * 32 + 1); BB.pushIntByte (b, 2);
          BB.toVector b
        end
      val overCapDbBytes =
        let val b = BB.new 128
        in
          BB.pushZeros (b, 6 + 16);
          BB.pushBytes (b, marker);
          BB.pushBytes (b, overCapMeta);
          BB.toVector b
        end

      (* 28-bit middle-nibble bit-splitting: left high nibble vs right high nibble *)
      fun mk28BitNibbleDb (midByte : int) =
        let val b = BB.new 128
        in
          (* Node 0 (7 bytes): left lo = 17 (1+16+0), mid = midByte, right lo = 17 (1+16+0) *)
          BB.pushU24BE (b, 17);
          BB.pushIntByte (b, midByte);
          BB.pushU24BE (b, 17);
          BB.pushZeros (b, 16);
          BB.pushIntByte (b, 2 * 32 + 2); BB.pushString (b, "ok");
          BB.pushBytes (b, marker);
          BB.pushBytes (b, mkValidMetaBytes (1, 28, 4, 2));
          Mmdb.fromBytes (BB.toVector b)
        end
      val db28RightHi = mk28BitNibbleDb 0x01 (* left = 17 (ok), right = 0x01000011 (OOB) *)
      val db28LeftHi = mk28BitNibbleDb 0x10  (* left = 0x01000011 (OOB), right = 17 (ok) *)
      val leftIp = IpAddr.v4 (0w0, 0w0, 0w0, 0w1)
    in
      raises ("cyclic pointer loop rejected", isCode E.LimitExceeded, fn () =>
        ignore (Mmdb.lookup (selfPtrDb, probeIp)));
      raises ("pointer chain > maxPointerDepth=32 rejected", isCode E.LimitExceeded, fn () =>
        ignore (Mmdb.lookup (deepPtrDb, probeIp)));
      raises ("out-of-bounds pointer rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.lookup (oobPtrDb, probeIp)));
      raises ("bogus 1M-entry Array rejected before allocation", isFormatOrLimit, fn () =>
        ignore (Mmdb.lookup (bogusArrDb, probeIp)));
      raises ("bogus 1M-entry Map rejected before allocation", isFormatOrLimit, fn () =>
        ignore (Mmdb.lookup (bogusMapDb, probeIp)));
      raises ("bogus 10M-byte Bytes rejected before allocation", isFormatOrLimit, fn () =>
        ignore (Mmdb.lookup (bogusBytesDb, probeIp)));
      raises ("exponential pointer-DAG array bomb stopped inside 16 MiB", isCode E.LimitExceeded, fn () =>
        ignore (Mmdb.lookup (dagDataDb, probeIp)));
      raises ("non-Utf8String Map key rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.lookup (badKeyDb, probeIp)));
      raises ("pointer-DAG byte amplification stopped by cumulative byte budget", isCode E.LimitExceeded, fn () =>
        ignore (Mmdb.lookup (ampDbStrict, probeIp)));
      raises ("non-zero 16-byte separator rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes (BB.toVector badSepBuf)));
      raises ("node_count >= 2^record_size rejected", isCode E.FormatError, fn () =>
        ignore (Mmdb.fromBytes overCapDbBytes));
      check ("28-bit mid=0x01 left branch resolves ok",
        case Mmdb.lookup (db28RightHi, leftIp) of SOME (Mmdb.Utf8String "ok") => true | _ => false);
      raises ("28-bit mid=0x01 right branch high nibble detected OOB", isCode E.FormatError, fn () =>
        ignore (Mmdb.lookup (db28RightHi, probeIp)));
      check ("28-bit mid=0x10 right branch resolves ok",
        case Mmdb.lookup (db28LeftHi, probeIp) of SOME (Mmdb.Utf8String "ok") => true | _ => false);
      raises ("28-bit mid=0x10 left branch high nibble detected OOB", isCode E.FormatError, fn () =>
        ignore (Mmdb.lookup (db28LeftHi, leftIp)))
    end

  val tests =
    Test.describe "gis/geoip/security"
      [Test.it "metadata-marker-bombs" testMetadataMarkerBombs,
       Test.it "search-tree-cycles-and-bounds" testSearchTreeCyclesAndBounds,
       Test.it "pointer-and-container-bombs" testPointerAndContainerBombs]
end

structure GisGeoIpSecurityMain =
  Main (struct val name = "gis/geoip/security" val tests = GisGeoIpSecurityTests.tests end)
val () = GisGeoIpSecurityMain.main ()
