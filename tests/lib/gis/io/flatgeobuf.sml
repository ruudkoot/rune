(* libraries: test/unit binary io gis gis/io *)
(* Unit tests for FlatGeobuf (.fgb v3 streaming, packed Hilbert R-tree
   O(log n + k) spatial range queries verified via counting ByteSource, and
   bomb limits) (docs/plans/lib/gis.md, M11). *)
structure GisFlatGeobufTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testAllGeomsAndColumnTypes () =
    let
      val cols = Vector.fromList [
        FlatGeobuf.makeColumn ("b", FlatGeobuf.Byte),
        FlatGeobuf.makeColumn ("ub", FlatGeobuf.UByte),
        FlatGeobuf.makeColumn ("flag", FlatGeobuf.Bool),
        FlatGeobuf.makeColumn ("s", FlatGeobuf.Short),
        FlatGeobuf.makeColumn ("us", FlatGeobuf.UShort),
        FlatGeobuf.makeColumn ("i", FlatGeobuf.Int),
        FlatGeobuf.makeColumn ("ui", FlatGeobuf.UInt),
        FlatGeobuf.makeColumn ("l", FlatGeobuf.Long),
        FlatGeobuf.makeColumn ("ul", FlatGeobuf.ULong),
        FlatGeobuf.makeColumn ("f", FlatGeobuf.Float),
        FlatGeobuf.makeColumn ("d", FlatGeobuf.Double),
        FlatGeobuf.makeColumn ("str", FlatGeobuf.String),
        FlatGeobuf.makeColumn ("js", FlatGeobuf.Json),
        FlatGeobuf.makeColumn ("dt", FlatGeobuf.DateTime),
        FlatGeobuf.makeColumn ("bin", FlatGeobuf.Binary)
      ]
      val props1 = [
        ("b", FlatGeobuf.PropByte ~5),
        ("ub", FlatGeobuf.PropUByte 200),
        ("flag", FlatGeobuf.PropBool true),
        ("s", FlatGeobuf.PropShort ~1234),
        ("us", FlatGeobuf.PropUShort 50000),
        ("i", FlatGeobuf.PropInt (Int32.fromInt ~99999)),
        ("ui", FlatGeobuf.PropUInt 0w123456),
        ("l", FlatGeobuf.PropLong (IntInf.fromInt 987654321)),
        ("ul", FlatGeobuf.PropULong (IntInf.fromInt 1234567890)),
        ("f", FlatGeobuf.PropFloat 2.5),
        ("d", FlatGeobuf.PropDouble 3.1415926535),
        ("str", FlatGeobuf.PropString "hello"),
        ("js", FlatGeobuf.PropJson "{\"a\":1}"),
        ("dt", FlatGeobuf.PropDateTime "2026-06-15T12:00:00Z"),
        ("bin", FlatGeobuf.PropBinary (Word8Vector.fromList [0wxDE, 0wxAD, 0wxBE, 0wxEF]))
      ]
      val polyWithHole = G.polygon {
        exterior = Vector.fromList [
          G.xyzm (0.0, 0.0, 10.0, 1.0), G.xyzm (10.0, 0.0, 10.0, 2.0),
          G.xyzm (10.0, 10.0, 10.0, 3.0), G.xyzm (0.0, 10.0, 10.0, 4.0),
          G.xyzm (0.0, 0.0, 10.0, 1.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [
            G.xyzm (2.0, 2.0, 10.0, 0.0), G.xyzm (2.0, 4.0, 10.0, 0.0),
            G.xyzm (4.0, 4.0, 10.0, 0.0), G.xyzm (4.0, 2.0, 10.0, 0.0),
            G.xyzm (2.0, 2.0, 10.0, 0.0)
          ]
        ]
      }
      val mp = G.multiPolygon (Vector.fromList [
        {exterior = Vector.fromList [G.xy (20.0, 20.0), G.xy (22.0, 20.0), G.xy (22.0, 22.0), G.xy (20.0, 22.0), G.xy (20.0, 20.0)],
         holes = Vector.fromList []},
        {exterior = Vector.fromList [G.xy (25.0, 25.0), G.xy (27.0, 25.0), G.xy (27.0, 27.0), G.xy (25.0, 27.0), G.xy (25.0, 25.0)],
         holes = Vector.fromList []}
      ])
      val ml = G.multiLineString (Vector.fromList [
        Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 1.0)],
        Vector.fromList [G.xy (2.0, 2.0), G.xy (3.0, 3.0)]
      ])
      val feats : FlatGeobuf.feature list = [
        {geometry = SOME polyWithHole, properties = props1},
        {geometry = SOME mp, properties = [("str", FlatGeobuf.PropString "mp")]},
        {geometry = SOME ml, properties = [("str", FlatGeobuf.PropString "ml")]},
        {geometry = NONE, properties = [("str", FlatGeobuf.PropString "nullgeom")]}
      ]
      val wopts : FlatGeobuf.write_options = {
        name = SOME "mixed",
        geometryType = NONE,
        indexNodeSize = 16,
        crs = SOME Crs.wgs84,
        title = SOME "Test Layer",
        description = SOME "Mixed geometries",
        metadata = NONE,
        columns = SOME cols
      }
      val bytes = FlatGeobuf.encode wopts feats
      val (hdr, decFs) = FlatGeobuf.decode bytes
      val tmpPath = "/tmp/m11_fgb_test.fgb"
      val () = FlatGeobuf.writeFile wopts tmpPath feats
      val (fhdr, ffs) = FlatGeobuf.readFile tmpPath
      val () = FileIo.removeTree tmpPath
      fun findFeatByStr target fs =
        List.find (fn f =>
          List.exists (fn (k, v) => k = "str" andalso FlatGeobuf.propValueEqual (v, FlatGeobuf.PropString target)) (#properties f)) fs
    in
      check ("header metadata and CRS preserved",
        #name hdr = SOME "mixed" andalso #hasZ hdr andalso #hasM hdr
        andalso IntInf.toInt (#featuresCount hdr) = 4
        andalso (case #crs hdr of SOME {code = 4326, ...} => true | _ => false));
      check ("all 15 column types round-tripped",
        case findFeatByStr "hello" decFs of
          SOME f =>
            List.all (fn (k, v) =>
              case List.find (fn (dk, _) => dk = k) (#properties f) of
                SOME (_, dv) => FlatGeobuf.propValueEqual (v, dv)
              | NONE => false) props1
            andalso (case #geometry f of
                       SOME g => G.geomTypeName g = "Polygon" andalso G.ringCount g = 2 andalso #srid g = SOME 4326
                     | NONE => false)
        | NONE => false);
      check ("MultiPolygon preserved",
        case findFeatByStr "mp" decFs of
          SOME {geometry = SOME g, ...} => G.geomTypeName g = "MultiPolygon" andalso G.partCount g = 2
        | _ => false);
      check ("MultiLineString preserved",
        case findFeatByStr "ml" decFs of
          SOME {geometry = SOME g, ...} => G.geomTypeName g = "MultiLineString" andalso G.partCount g = 2
        | _ => false);
      check ("file roundtrip preserved",
        IntInf.toInt (#featuresCount fhdr) = 4 andalso length ffs = 4)
    end

  fun testSpatialQueryOlogN () =
    let
      (* Build 400 features on a 20x20 grid so packed R-tree has multiple levels (nodeSize=16). *)
      val feats = List.tabulate (400, fn idx =>
        let
          val gx = idx mod 20
          val gy = idx div 20
          val x0 = Real.fromInt gx * 10.0
          val y0 = Real.fromInt gy * 10.0
          val poly = G.polygon {
            exterior = Vector.fromList [
              G.xy (x0, y0), G.xy (x0 + 5.0, y0),
              G.xy (x0 + 5.0, y0 + 5.0), G.xy (x0, y0 + 5.0), G.xy (x0, y0)
            ],
            holes = Vector.fromList []
          }
        in
          {geometry = SOME poly, properties = [("id", FlatGeobuf.PropInt (Int32.fromInt idx))]}
        end)
      val bytes = FlatGeobuf.encode FlatGeobuf.defaultWriteOptions feats
      val totalBytes = Word8Vector.length bytes
      val bytesRead = ref 0
      val readCalls = ref 0
      val countingSrc = ByteSource.fromReader {
        size = IntInf.fromInt totalBytes,
        readAt = fn (off, len) =>
          let
            val iOff = IntInf.toInt off
            val avail = Int.max (0, Int.min (len, totalBytes - iOff))
          in
            bytesRead := !bytesRead + avail;
            readCalls := !readCalls + 1;
            Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, iOff, SOME avail))
          end,
        close = fn () => ()
      }
      val r = FlatGeobuf.openReader FlatGeobuf.defaultReadOptions countingSrc
      val afterOpenBytes = !bytesRead
      val qbox : G.bbox = {minX = 51.0, minY = 71.0, maxX = 62.0, maxY = 82.0}
      val hits = FlatGeobuf.queryBbox r qbox
      val queryBytes = !bytesRead - afterOpenBytes
      val () = FlatGeobuf.closeReader r

      (* Unindexed fallback check *)
      val unidxOpts : FlatGeobuf.write_options = {
        name = NONE, geometryType = NONE, indexNodeSize = 0,
        crs = NONE, title = NONE, description = NONE, metadata = NONE, columns = NONE
      }
      val unidxBytes = FlatGeobuf.encode unidxOpts feats
      val ru = FlatGeobuf.openReader FlatGeobuf.defaultReadOptions (ByteSource.fromBytes unidxBytes)
      val unidxHits = FlatGeobuf.queryBbox ru qbox
      val () = FlatGeobuf.closeReader ru
    in
      (* Grid cells (5,7), (6,7), (5,8), (6,8) intersect [51,62]x[71,82] *)
      check ("Hilbert R-tree query returns exact 4 hits", length hits = 4);
      check ("O(log n + k) query reads < 20% of file bytes",
        queryBytes > 0 andalso queryBytes * 5 < totalBytes);
      check ("unindexed fallback matches hit count", length unidxHits = 4)
    end

  fun testBombsAndMalformed () =
    let
      val badMagic = Byte.stringToBytes "NOT_FGB_HEADER_BYTES"
      (* Valid magic + header claiming 10^9 features *)
      val b = Word8Array.array (12, 0w0)
      val magic = Word8Vector.fromList [0wx66, 0wx67, 0wx62, 0wx03, 0wx66, 0wx67, 0wx62, 0wx00]
      val () = Word8Array.copyVec {src = magic, dst = b, di = 0}
      val () = Binary.setU32LE (b, 8, 0w2000000000)
      val strictLim : GisLimits.limits = {
        maxCoords = 100, maxRings = 32, maxParts = 32, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
    in
      raises ("reject bad FlatGeobuf magic", isCode E.FormatError, fn () =>
        ignore (FlatGeobuf.decode badMagic));
      raises ("reject huge header size bomb", isCode E.LimitExceeded, fn () =>
        ignore (FlatGeobuf.decodeWith {limits = strictLim} (Word8Array.vector b)))
    end

  fun testAuditRegressions () =
    let
      (* 1. Build a valid 2-level R-tree (5 features, nodeSize = 2 -> bounds [(0,1),(1,3),(3,6),(6,11)])
         and corrupt internal node 2 to alias the same child index as node 1 *)
      val feats5 = List.tabulate (5, fn i =>
        {geometry = SOME (G.point (G.xy (Real.fromInt i, Real.fromInt i))),
         properties = [("id", FlatGeobuf.PropInt (Int32.fromInt i))]})
      val opts2 : FlatGeobuf.write_options = {
        name = NONE, geometryType = SOME FlatGeobuf.Point, indexNodeSize = 2,
        crs = NONE, title = NONE, description = NONE, metadata = NONE, columns = NONE
      }
      val validBytes = FlatGeobuf.encode opts2 feats5
      val hdrSize =
        case Binary.u32ToInt (Binary.getU32LE (validBytes, 8)) of
          SOME n => n
        | NONE => 0
      val idxOff = 12 + hdrSize
      val arr = Word8Array.array (Word8Vector.length validBytes, 0w0)
      val () = Word8Array.copyVec {src = validBytes, dst = arr, di = 0}
      (* Level 1 node at index 1 has childIdx at idxOff + 1*40 + 32; node 2 at idxOff + 2*40 + 32 *)
      val child1 = Binary.getU64LE (validBytes, idxOff + 40 + 32)
      val () = Binary.setU64LE (arr, idxOff + 80 + 32, child1)
      val aliasedBytes = Word8Array.vector arr
      val rAlias = FlatGeobuf.openReader FlatGeobuf.defaultReadOptions (ByteSource.fromBytes aliasedBytes)

      (* 2. Cumulative maxCoords across multiple features in decodeWith *)
      val tightLim : GisLimits.limits = {
        maxCoords = 3, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }

      (* 3. Out-of-range integer property on encode *)
      val badByteOpts : FlatGeobuf.write_options = {
        name = NONE, geometryType = NONE, indexNodeSize = 0,
        crs = NONE, title = NONE, description = NONE, metadata = NONE,
        columns = SOME (Vector.fromList [FlatGeobuf.makeColumn ("b", FlatGeobuf.Byte)])
      }
    in
      raises ("rejects R-tree aliased-node DAG amplification", isCode E.FormatError, fn () =>
        ignore (FlatGeobuf.queryBbox rAlias {minX = ~10.0, minY = ~10.0, maxX = 100.0, maxY = 100.0}));
      FlatGeobuf.closeReader rAlias;
      raises ("enforces cumulative maxCoords across features in decodeWith", isCode E.LimitExceeded, fn () =>
        ignore (FlatGeobuf.decodeWith {limits = tightLim} validBytes));
      raises ("rejects out-of-range PropByte on encode", isCode E.FormatError, fn () =>
        ignore (FlatGeobuf.encode badByteOpts [{geometry = NONE, properties = [("b", FlatGeobuf.PropByte 200)]}]));
      raises ("rejects indexNodeSize = 1 on encode", isCode E.FormatError, fn () =>
        ignore (FlatGeobuf.encode {
          name = NONE, geometryType = NONE, indexNodeSize = 1,
          crs = NONE, title = NONE, description = NONE, metadata = NONE, columns = NONE
        } []))
    end

  val tests =
    Test.describe "gis/io/flatgeobuf"
      [Test.it "all-geoms-and-column-types" testAllGeomsAndColumnTypes,
       Test.it "spatial-query-ologn" testSpatialQueryOlogN,
       Test.it "bombs-and-malformed" testBombsAndMalformed,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisFlatGeobufMain = Main (struct val name = "gis/io/flatgeobuf" val tests = GisFlatGeobufTests.tests end)
val () = GisFlatGeobufMain.main ()
