(* M20 capped-heap bomb-resistance proof for lib/gis/geoip inside a hard 16 MiB
   VM heap cap (--heap-size 16777216 --heap-limit 16777216):
     1. cyclic-pointer-bombs: self-pointer loop, > maxPointerDepth=32 chain, pointer DAG
     2. search-tree-oob-and-cycles: search-tree cycle, separator/OOB record, DAG fold
     3. bogus-container-size-bombs: 1M-entry Array/Map, 10M-byte Bytes, OOB pointer
     4. metadata-marker-bombs: missing/distant EOF marker, bogus node_count/record_size *)
structure GisGeoIpBombBound =
struct
  structure E = GisError
  structure L = GisLimits
  structure BB = ByteBuf

  fun raisesGis (name : string, codes : E.error_code list, f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn E.GisError {code, ...} => List.exists (fn c => c = code) codes | _ => false
    }

  val marker : Word8Vector.vector =
    Word8Vector.fromList [
      0wxAB, 0wxCD, 0wxEF,
      0wx4D, 0wx61, 0wx78, 0wx4D, 0wx69, 0wx6E, 0wx64, 0wx2E, 0wx63, 0wx6F, 0wx6D
    ]

  fun mkValidMetaBytes (nodeCount : int, recSize : int, ipVer : int, majorVer : int) : Word8Vector.vector =
    let
      val b = BB.new 128
    in
      BB.pushIntByte (b, 7 * 32 + 4);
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

  fun wrapSingleDataRecord (dataBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val b = BB.new (64 + Word8Vector.length dataBytes)
    in
      BB.pushU24BE (b, 1);
      BB.pushU24BE (b, 1 + 16 + 0);
      BB.pushZeros (b, 16);
      BB.pushBytes (b, dataBytes);
      BB.pushBytes (b, marker);
      BB.pushBytes (b, mkValidMetaBytes (1, 24, 4, 2));
      BB.toVector b
    end

  val probeIp : IpAddr.t = IpAddr.v4 (0w128, 0w0, 0w0, 0w1)

  fun testCyclicPointerBombs () : bool =
    let
      (* Self-pointer at offset 0 -> 0 *)
      val selfPtrDb = Mmdb.fromBytes (wrapSingleDataRecord (Word8Vector.fromList [0wx20, 0wx00]))

      (* Chain of 34 pointers (> maxPointerDepth = 32) *)
      val chainBuf = BB.new 128
      val () = (
        List.tabulate (34, fn i =>
          (BB.pushIntByte (chainBuf, 0x20); BB.pushIntByte (chainBuf, (i + 1) * 2)));
        BB.pushIntByte (chainBuf, 2 * 32 + 2); BB.pushString (chainBuf, "ok")
      )
      val deepPtrDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector chainBuf))

      (* Exponential pointer-DAG Array bomb: 22 levels -> 2^22 items *)
      val dagDataBuf = BB.new 256
      val () = (
        List.tabulate (22, fn i =>
          let val nextOff = (i + 1) * 6
          in
            BB.pushIntByte (dagDataBuf, 2); BB.pushIntByte (dagDataBuf, 4);
            BB.pushIntByte (dagDataBuf, 0x20); BB.pushIntByte (dagDataBuf, nextOff);
            BB.pushIntByte (dagDataBuf, 0x20); BB.pushIntByte (dagDataBuf, nextOff)
          end);
        BB.pushIntByte (dagDataBuf, 2 * 32 + 1); BB.pushString (dagDataBuf, "z")
      )
      val dagDataDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector dagDataBuf))
    in
      raisesGis ("mmdb-self-pointer-loop", [E.LimitExceeded], fn () =>
        Mmdb.lookup (selfPtrDb, probeIp))
      andalso raisesGis ("mmdb-pointer-depth-34", [E.LimitExceeded], fn () =>
        Mmdb.lookup (deepPtrDb, probeIp))
      andalso raisesGis ("mmdb-pointer-dag-explosion", [E.LimitExceeded], fn () =>
        Mmdb.lookup (dagDataDb, probeIp))
    end

  fun testSearchTreeOobAndCycles () : bool =
    let
      val cycleTreeBuf = BB.new 128
      val () = (
        BB.pushU24BE (cycleTreeBuf, 0);
        BB.pushU24BE (cycleTreeBuf, 0);
        BB.pushZeros (cycleTreeBuf, 16);
        BB.pushBytes (cycleTreeBuf, marker);
        BB.pushBytes (cycleTreeBuf, mkValidMetaBytes (1, 24, 4, 2))
      )
      val cycleDb = Mmdb.fromBytes (BB.toVector cycleTreeBuf)

      val sepTreeBuf = BB.new 128
      val () = (
        BB.pushU24BE (sepTreeBuf, 1);
        BB.pushU24BE (sepTreeBuf, 1 + 5);
        BB.pushZeros (sepTreeBuf, 16);
        BB.pushBytes (sepTreeBuf, marker);
        BB.pushBytes (sepTreeBuf, mkValidMetaBytes (1, 24, 4, 2))
      )
      val sepDb = Mmdb.fromBytes (BB.toVector sepTreeBuf)

      val oobTreeBuf = BB.new 128
      val () = (
        BB.pushU24BE (oobTreeBuf, 1);
        BB.pushU24BE (oobTreeBuf, 1 + 16 + 9999);
        BB.pushZeros (oobTreeBuf, 16);
        BB.pushIntByte (oobTreeBuf, 2 * 32 + 1); BB.pushString (oobTreeBuf, "x");
        BB.pushBytes (oobTreeBuf, marker);
        BB.pushBytes (oobTreeBuf, mkValidMetaBytes (1, 24, 4, 2))
      )
      val oobDb = Mmdb.fromBytes (BB.toVector oobTreeBuf)

      val dagBuf = BB.new 512
      val () = (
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
      raisesGis ("mmdb-tree-cycle-lookup", [E.FormatError], fn () =>
        Mmdb.lookup (cycleDb, probeIp))
      andalso raisesGis ("mmdb-tree-cycle-fold", [E.FormatError], fn () =>
        Mmdb.foldNetworks (fn (_, _, n) => n + 1) 0 cycleDb)
      andalso raisesGis ("mmdb-record-in-separator", [E.FormatError], fn () =>
        Mmdb.lookup (sepDb, probeIp))
      andalso raisesGis ("mmdb-record-oob-data", [E.FormatError], fn () =>
        Mmdb.lookup (oobDb, probeIp))
      andalso raisesGis ("mmdb-tree-dag-fold", [E.LimitExceeded], fn () =>
        Mmdb.foldNetworks (fn (_, _, n) => n + 1) 0 dagDb)
    end

  fun testBogusContainerSizeBombs () : bool =
    let
      val arrSize = 1000000 - 65821
      val bogusArrBuf = BB.new 16
      val () = (
        BB.pushIntByte (bogusArrBuf, 31);
        BB.pushIntByte (bogusArrBuf, 4);
        BB.pushU24BE (bogusArrBuf, arrSize);
        BB.pushIntByte (bogusArrBuf, 0)
      )
      val bogusArrDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector bogusArrBuf))

      val bogusMapBuf = BB.new 16
      val () = (
        BB.pushIntByte (bogusMapBuf, 7 * 32 + 31);
        BB.pushU24BE (bogusMapBuf, arrSize);
        BB.pushIntByte (bogusMapBuf, 0)
      )
      val bogusMapDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector bogusMapBuf))

      val bytesSize = 10000000 - 65821
      val bogusBytesBuf = BB.new 16
      val () = (
        BB.pushIntByte (bogusBytesBuf, 4 * 32 + 31);
        BB.pushU24BE (bogusBytesBuf, bytesSize);
        BB.pushIntByte (bogusBytesBuf, 0)
      )
      val bogusBytesDb = Mmdb.fromBytes (wrapSingleDataRecord (BB.toVector bogusBytesBuf))

      val oobPtrDb = Mmdb.fromBytes (wrapSingleDataRecord (Word8Vector.fromList [0wx27, 0wxFF]))
    in
      raisesGis ("mmdb-1M-array", [E.FormatError, E.LimitExceeded], fn () =>
        Mmdb.lookup (bogusArrDb, probeIp))
      andalso raisesGis ("mmdb-1M-map", [E.FormatError, E.LimitExceeded], fn () =>
        Mmdb.lookup (bogusMapDb, probeIp))
      andalso raisesGis ("mmdb-10M-bytes", [E.FormatError, E.LimitExceeded], fn () =>
        Mmdb.lookup (bogusBytesDb, probeIp))
      andalso raisesGis ("mmdb-oob-pointer", [E.FormatError], fn () =>
        Mmdb.lookup (oobPtrDb, probeIp))
    end

  fun testMetadataMarkerBombs () : bool =
    let
      val validDb = Mmdb.toBytes (Mmdb.build ({
        ipVersion = 4, recordSize = SOME 24, databaseType = "T",
        languages = [], description = [], buildEpoch = NONE
      }, []))
      val tooFarBuf = BB.new (Word8Vector.length validDb + 132000)
      val () = (BB.pushBytes (tooFarBuf, validDb); BB.pushZeros (tooFarBuf, 132000))
      val overStrictBuf = BB.new 270000
      val () = (BB.pushBytes (overStrictBuf, validDb); BB.pushZeros (overStrictBuf, 265000))

      fun withMeta (nc, rs, iv, mv) =
        let val b = BB.new 128
        in
          BB.pushZeros (b, 6 + 16);
          BB.pushBytes (b, marker);
          BB.pushBytes (b, mkValidMetaBytes (nc, rs, iv, mv));
          BB.toVector b
        end
    in
      raisesGis ("mmdb-empty", [E.FormatError], fn () =>
        Mmdb.fromBytes (Word8Vector.fromList []))
      andalso raisesGis ("mmdb-missing-marker", [E.FormatError], fn () =>
        Mmdb.fromBytes (Byte.stringToBytes "not an mmdb file"))
      andalso raisesGis ("mmdb-marker-beyond-128KiB", [E.FormatError], fn () =>
        Mmdb.fromBytes (BB.toVector tooFarBuf))
      andalso raisesGis ("mmdb-nodecount-exceeds-bytes", [E.FormatError], fn () =>
        Mmdb.fromBytes (withMeta (50000, 24, 4, 2)))
      andalso raisesGis ("mmdb-bad-record-size", [E.FormatError], fn () =>
        Mmdb.fromBytes (withMeta (1, 16, 4, 2)))
      andalso raisesGis ("mmdb-strict-maxInputBytes", [E.LimitExceeded], fn () =>
        Mmdb.fromBytesWith L.strict (BB.toVector overStrictBuf))
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "gis-geoip-bomb-bound",
      checks = [
        ("cyclic-pointer-bombs", testCyclicPointerBombs),
        ("search-tree-oob-and-cycles", testSearchTreeOobAndCycles),
        ("bogus-container-size-bombs", testBogusContainerSizeBombs),
        ("metadata-marker-bombs", testMetadataMarkerBombs)
      ]
    }
end

val () = GisGeoIpBombBound.main ()
