(* libraries: test/unit binary compress io gis gis/io *)
(* Unit tests for PmTiles (PMTiles v3 Hilbert TileIDs, compression codecs,
   payload deduplication, RLE, leaf directories, O(log n) ByteSource lookups,
   and bomb resistance) (docs/plans/lib/gis.md, M11). *)
structure GisPmTilesTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testHilbertTileId () =
    let
      val cases = [
        ({z = 0, x = 0, y = 0}, 0w0),
        ({z = 1, x = 0, y = 0}, 0w1),
        ({z = 1, x = 0, y = 1}, 0w2),
        ({z = 1, x = 1, y = 1}, 0w3),
        ({z = 1, x = 1, y = 0}, 0w4),
        ({z = 2, x = 0, y = 0}, 0w5)
      ]
      val deepCases = [
        {z = 5, x = 17, y = 11},
        {z = 12, x = 2048, y = 1365},
        {z = 20, x = 524288, y = 349525}
      ]
    in
      List.app (fn (zxy, expectedId) =>
        (check ("zxyToTileId matches spec", PmTiles.zxyToTileId zxy = expectedId);
         check ("tileIdToZxy roundtrip", PmTiles.tileIdToZxy expectedId = zxy))) cases;
      List.app (fn zxy =>
        check ("deep zoom Hilbert roundtrip",
          PmTiles.tileIdToZxy (PmTiles.zxyToTileId zxy) = zxy)) deepCases;
      raises ("reject z=30", isCode E.InvalidGridCell, fn () =>
        ignore (PmTiles.zxyToTileId {z = 30, x = 0, y = 0}))
    end

  fun testCompressionsAndDedup () =
    let
      val t0 = Byte.stringToBytes "ocean-tile-payload"
      val t1 = Byte.stringToBytes "land-tile-payload-1"
      val t2 = Byte.stringToBytes "land-tile-payload-2"
      (* Contiguous Hilbert tiles (1,0,0),(1,0,1),(1,1,1),(1,1,0) all share ocean payload -> RLE runLength=4! *)
      val tiles = [
        ({z = 0, x = 0, y = 0}, t1),
        ({z = 1, x = 0, y = 0}, t0),
        ({z = 1, x = 0, y = 1}, t0),
        ({z = 1, x = 1, y = 1}, t0),
        ({z = 1, x = 1, y = 0}, t0),
        ({z = 2, x = 2, y = 2}, t2)
      ]
      val comps = [
        ("None", PmTiles.None),
        ("Gzip", PmTiles.Gzip),
        ("Brotli", PmTiles.Brotli),
        ("Zstd", PmTiles.Zstd)
      ]
    in
      List.app (fn (label, c) =>
        let
          val wopts : PmTiles.write_options = {
            internalCompression = c,
            tileCompression = c,
            tileType = PmTiles.Mvt,
            metadataJson = "{\"name\":\"test-archive\"}",
            clustered = true,
            maxRootDirBytes = 16384,
            minZoom = NONE,
            maxZoom = NONE,
            bounds = NONE,
            center = NONE
          }
          val bytes = PmTiles.encode wopts tiles
          val r = PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes bytes)
          val hdr = PmTiles.readerHeader r
          val all = PmTiles.foldTiles r (op ::) []
        in
          check (label ^ " addressedTilesCount = 6", IntInf.toInt (#addressedTilesCount hdr) = 6);
          check (label ^ " deduplicated tileContentsCount = 3", IntInf.toInt (#tileContentsCount hdr) = 3);
          check (label ^ " RLE merged tileEntriesCount = 3", IntInf.toInt (#tileEntriesCount hdr) = 3);
          check (label ^ " metadata JSON roundtrip", PmTiles.readMetadata r = "{\"name\":\"test-archive\"}");
          check (label ^ " getTile present", PmTiles.getTile (r, {z = 1, x = 1, y = 1}) = SOME t0);
          check (label ^ " getTile missing", PmTiles.getTile (r, {z = 3, x = 0, y = 0}) = NONE);
          check (label ^ " foldTiles count = 6", length all = 6);
          PmTiles.closeReader r
        end) comps
    end

  fun testLeafDirsAndOlogNReads () =
    let
      (* 600 distinct tiles with small maxRootDirBytes forces leaf directories! *)
      val tiles = List.tabulate (600, fn i =>
        let
          val zxy = {z = 10, x = i, y = (i * 37) mod 1024}
          val payload = Byte.stringToBytes ("tile-content-" ^ Int.toString i ^ "-abcdefghijklmnopqrstuvwxyz")
        in
          (zxy, payload)
        end)
      val wopts : PmTiles.write_options = {
        internalCompression = PmTiles.Gzip,
        tileCompression = PmTiles.Gzip,
        tileType = PmTiles.Png,
        metadataJson = "{\"layers\":[]}",
        clustered = true,
        maxRootDirBytes = 256,
        minZoom = NONE,
        maxZoom = NONE,
        bounds = NONE,
        center = NONE
      }
      val bytes = PmTiles.encode wopts tiles
      val totalBytes = Word8Vector.length bytes
      val bytesRead = ref 0
      val countingSrc = ByteSource.fromReader {
        size = IntInf.fromInt totalBytes,
        readAt = fn (off, len) =>
          let
            val iOff = IntInf.toInt off
            val avail = Int.max (0, Int.min (len, totalBytes - iOff))
          in
            bytesRead := !bytesRead + avail;
            Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, iOff, SOME avail))
          end,
        close = fn () => ()
      }
      val r = PmTiles.openReader PmTiles.defaultReadOptions countingSrc
      val hdr = PmTiles.readerHeader r
      val targetZxy = {z = 10, x = 337, y = (337 * 37) mod 1024}
      val expectedPayload = Byte.stringToBytes ("tile-content-337-abcdefghijklmnopqrstuvwxyz")
      val got = PmTiles.getTileFromSource PmTiles.defaultReadOptions countingSrc targetZxy
      val tmpPath = "/tmp/m11_test.pmtiles"
      val () = PmTiles.writeFile wopts tmpPath tiles
      val rf = PmTiles.openFile PmTiles.defaultReadOptions tmpPath
      val gotFile = PmTiles.getTile (rf, targetZxy)
      val () = PmTiles.closeReader rf
      val () = PmTiles.closeReader r
      val () = FileIo.removeTree tmpPath
    in
      check ("leaf directories emitted", #leafDirsBytes hdr > IntInf.fromInt 0);
      check ("getTileFromSource recovers exact tile via leaf dir", got = SOME expectedPayload);
      check ("O(log n) lookup reads small fraction of archive", !bytesRead * 3 < totalBytes * 2);
      check ("file-backed openFile/getTile matches", gotFile = SOME expectedPayload)
    end

  fun testBombsAndMalformed () =
    let
      (* Directory claiming 1000000 entries inside tiny gzipped buffer *)
      val dirBuf = ByteBuf.new 16
      val () = Leb128.pushUnsigned (dirBuf, IntInf.fromInt 1000000)
      val () = ByteBuf.pushZeros (dirBuf, 16)
      val gzDir = Gzip.compress Deflate.Default (ByteBuf.toVector dirBuf)
      val hdrArr = Word8Array.array (127, 0w0)
      val () = Word8Array.copyVec {src = Byte.stringToBytes "PMTiles", dst = hdrArr, di = 0}
      val () = Binary.setU8 (hdrArr, 7, 3)
      val () = Binary.setU64LE (hdrArr, 8, IntInf.fromInt 127)
      val () = Binary.setU64LE (hdrArr, 16, IntInf.fromInt (Word8Vector.length gzDir))
      val () = Binary.setU8 (hdrArr, 97, 2)  (* Gzip internal *)
      val () = Binary.setU8 (hdrArr, 98, 2)  (* Gzip tiles *)
      val dirBomb = Word8Vector.concat [Word8Array.vector hdrArr, gzDir]

      (* Gzip decompression bomb exceeding strict maxInputBytes *)
      val bigZero = Word8Vector.tabulate (16384, fn _ => 0w0)
      val gzBomb = Gzip.compress Deflate.Best bigZero
      val hdrArr2 = Word8Array.array (127, 0w0)
      val () = Word8Array.copyVec {src = Byte.stringToBytes "PMTiles", dst = hdrArr2, di = 0}
      val () = Binary.setU8 (hdrArr2, 7, 3)
      val () = Binary.setU64LE (hdrArr2, 8, IntInf.fromInt 127)
      val () = Binary.setU64LE (hdrArr2, 16, IntInf.fromInt (Word8Vector.length gzBomb))
      val () = Binary.setU8 (hdrArr2, 97, 2)
      val zipBomb = Word8Vector.concat [Word8Array.vector hdrArr2, gzBomb]
      val strictLim : GisLimits.limits = {
        maxCoords = 100, maxRings = 32, maxParts = 32, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }

      (* Helper to craft a single-entry uncompressed PMTiles v3 archive *)
      fun makeSingleEntryArchive (tid : IntInf.int, runLen : IntInf.int) =
        let
          val dBuf = ByteBuf.new 32
          val () = Leb128.pushUnsigned (dBuf, IntInf.fromInt 1)  (* n = 1 *)
          val () = Leb128.pushUnsigned (dBuf, tid)
          val () = Leb128.pushUnsigned (dBuf, runLen)
          val () = Leb128.pushUnsigned (dBuf, IntInf.fromInt 1)  (* length = 1 *)
          val () = Leb128.pushUnsigned (dBuf, IntInf.fromInt 1)  (* offset = 0 => encoded 1 *)
          val dirBytes = ByteBuf.toVector dBuf
          val hArr = Word8Array.array (127, 0w0)
          val () = Word8Array.copyVec {src = Byte.stringToBytes "PMTiles", dst = hArr, di = 0}
          val () = Binary.setU8 (hArr, 7, 3)
          val () = Binary.setU64LE (hArr, 8, IntInf.fromInt 127)
          val () = Binary.setU64LE (hArr, 16, IntInf.fromInt (Word8Vector.length dirBytes))
          val () = Binary.setU64LE (hArr, 56, IntInf.fromInt (127 + Word8Vector.length dirBytes))
          val () = Binary.setU64LE (hArr, 64, IntInf.fromInt 1)
          val () = Binary.setU8 (hArr, 97, 1)  (* None internal *)
          val () = Binary.setU8 (hArr, 98, 1)  (* None tile *)
          val () = Binary.setU8 (hArr, 99, 1)  (* Mvt *)
        in
          Word8Vector.concat [Word8Array.vector hArr, dirBytes, Word8Vector.fromList [0wxAA]]
        end
      val runWrapBomb =
        makeSingleEntryArchive (IntInf.fromInt 1, IntInf.<< (IntInf.fromInt 1, 0w63))
      val runFoldBomb =
        makeSingleEntryArchive (IntInf.fromInt 0, IntInf.fromInt 1000000)
      val rfBomb = PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes runFoldBomb)
    in
      raises ("reject invalid magic", isCode E.FormatError, fn () =>
        ignore (PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes (Byte.stringToBytes "BAD_ARCHIVE_MAGIC_BYTES_12345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890"))));
      raises ("reject directory entry count bomb", isCode E.LimitExceeded, fn () =>
        ignore (PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes dirBomb)));
      raises ("reject gzip root dir bomb", isCode E.LimitExceeded, fn () =>
        ignore (PmTiles.openReader {limits = strictLim} (ByteSource.fromBytes zipBomb)));
      raises ("reject runLength Word64 wrap / zoom > 29 bomb", isCode E.FormatError, fn () =>
        ignore (PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes runWrapBomb)));
      raises ("reject foldTiles runLength > maxGridCells bomb", isCode E.LimitExceeded, fn () =>
        ignore (PmTiles.foldTiles rfBomb (fn (_, n) => n + 1) 0));
      PmTiles.closeReader rfBomb
    end

  fun testAuditRegressions () =
    let
      (* 1. Self-referential leaf directory cycle *)
      val leafBuf = ByteBuf.new 32
      val () = (
        Leb128.pushUnsigned (leafBuf, IntInf.fromInt 1);
        Leb128.pushUnsigned (leafBuf, IntInf.fromInt 0);
        Leb128.pushUnsigned (leafBuf, IntInf.fromInt 0);  (* runLength=0 -> leaf *)
        Leb128.pushUnsigned (leafBuf, IntInf.fromInt 5);  (* length=5 (self!) *)
        Leb128.pushUnsigned (leafBuf, IntInf.fromInt 1)   (* offset=0 => encoded 1 *)
      )
      val leafDirBytes = ByteBuf.toVector leafBuf
      val hCyc = Word8Array.array (127, 0w0)
      val () = (
        Word8Array.copyVec {src = Byte.stringToBytes "PMTiles", dst = hCyc, di = 0};
        Binary.setU8 (hCyc, 7, 3);
        Binary.setU64LE (hCyc, 8, IntInf.fromInt 127);
        Binary.setU64LE (hCyc, 16, IntInf.fromInt (Word8Vector.length leafDirBytes));
        Binary.setU64LE (hCyc, 40, IntInf.fromInt 127);
        Binary.setU64LE (hCyc, 48, IntInf.fromInt (Word8Vector.length leafDirBytes));
        Binary.setU8 (hCyc, 97, 1);
        Binary.setU8 (hCyc, 98, 1);
        Binary.setU8 (hCyc, 99, 1)
      )
      val cycArchive = Word8Vector.concat [Word8Array.vector hCyc, leafDirBytes]
      val rCyc = PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes cycArchive)

      (* 2. Tile entry extending past declared tileDataBytes section *)
      val dBuf = ByteBuf.new 32
      val () = (
        Leb128.pushUnsigned (dBuf, IntInf.fromInt 1);
        Leb128.pushUnsigned (dBuf, IntInf.fromInt 0);
        Leb128.pushUnsigned (dBuf, IntInf.fromInt 1);
        Leb128.pushUnsigned (dBuf, IntInf.fromInt 10);  (* length=10 > tileDataBytes=2 *)
        Leb128.pushUnsigned (dBuf, IntInf.fromInt 1)    (* offset=0 *)
      )
      val dBytes = ByteBuf.toVector dBuf
      val hSec = Word8Array.array (127, 0w0)
      val () = (
        Word8Array.copyVec {src = Byte.stringToBytes "PMTiles", dst = hSec, di = 0};
        Binary.setU8 (hSec, 7, 3);
        Binary.setU64LE (hSec, 8, IntInf.fromInt 127);
        Binary.setU64LE (hSec, 16, IntInf.fromInt (Word8Vector.length dBytes));
        Binary.setU64LE (hSec, 56, IntInf.fromInt (127 + Word8Vector.length dBytes));
        Binary.setU64LE (hSec, 64, IntInf.fromInt 2);   (* tileDataBytes = 2 *)
        Binary.setU8 (hSec, 97, 1);
        Binary.setU8 (hSec, 98, 1);
        Binary.setU8 (hSec, 99, 1)
      )
      val secArchive = Word8Vector.concat [Word8Array.vector hSec, dBytes, Word8Vector.tabulate (16, fn _ => 0wx42)]
      val rSec = PmTiles.openReader PmTiles.defaultReadOptions (ByteSource.fromBytes secArchive)
    in
      raises ("rejects cyclic leaf directory on getTile", isCode E.FormatError, fn () =>
        ignore (PmTiles.getTile (rCyc, {z = 0, x = 0, y = 0})));
      raises ("rejects cyclic leaf directory on foldTiles", isCode E.FormatError, fn () =>
        ignore (PmTiles.foldTiles rCyc (fn (_, n) => n + 1) 0));
      PmTiles.closeReader rCyc;
      raises ("rejects tile payload extending past tileDataBytes", isCode E.FormatError, fn () =>
        ignore (PmTiles.getTile (rSec, {z = 0, x = 0, y = 0})));
      PmTiles.closeReader rSec;
      raises ("rejects minZoom > maxZoom on encode", isCode E.FormatError, fn () =>
        ignore (PmTiles.encode {
          internalCompression = PmTiles.None, tileCompression = PmTiles.None,
          tileType = PmTiles.Mvt, metadataJson = "{}", clustered = true,
          maxRootDirBytes = 16384, minZoom = SOME 5, maxZoom = SOME 2,
          bounds = NONE, center = NONE
        } []));
      raises ("rejects non-finite header bounds on encode", isCode E.FormatError, fn () =>
        ignore (PmTiles.encode {
          internalCompression = PmTiles.None, tileCompression = PmTiles.None,
          tileType = PmTiles.Mvt, metadataJson = "{}", clustered = true,
          maxRootDirBytes = 16384, minZoom = NONE, maxZoom = NONE,
          bounds = SOME {minX = Real.posInf, minY = 0.0, maxX = 1.0, maxY = 1.0}, center = NONE
        } []))
    end

  val tests =
    Test.describe "gis/io/pmtiles"
      [Test.it "hilbert-tile-id" testHilbertTileId,
       Test.it "compressions-and-dedup" testCompressionsAndDedup,
       Test.it "leaf-dirs-and-ologn-reads" testLeafDirsAndOlogNReads,
       Test.it "bombs-and-malformed" testBombsAndMalformed,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisPmTilesMain = Main (struct val name = "gis/io/pmtiles" val tests = GisPmTilesTests.tests end)
val () = GisPmTilesMain.main ()
