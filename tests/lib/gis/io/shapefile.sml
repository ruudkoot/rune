(* libraries: test/unit binary encoding zip io gis gis/io *)
(* Unit tests for Shapefile (.shp/.shx/.dbf/.prj/.cpg, .shp.zip, 2D/Z/M/MultiPatch,
   ring winding, streaming, and pre-allocation security) (docs/plans/lib/gis.md, M9). *)
structure GisShapefileTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure SF = Shapefile

  fun attrsEq (xs, ys) =
    ListPair.allEq (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso Dbf.equalValue (v1, v2)) (xs, ys)

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun isLimitOrFormat (E.GisError {code = E.LimitExceeded, ...}) = true
    | isLimitOrFormat (E.GisError {code = E.FormatError, ...}) = true
    | isLimitOrFormat _ = false

  fun testAllShapeTypesAndZipRoundtrip () =
    let
      val featsPtZ = [
        {fid = 1, geometry = SOME (G.point (G.xyzm (10.5, 20.5, 100.0, 1.5))), multiPatch = NONE,
         attributes = [("CITY", Dbf.DbfString "Z\195\188rich"), ("POP", Dbf.DbfInt (IntInf.fromInt 420000))]},
        {fid = 2, geometry = NONE, multiPatch = NONE,
         attributes = [("CITY", Dbf.DbfString "NullPlace"), ("POP", Dbf.DbfNull)]}
      ]
      val wOptsZ : SF.write_options = {
        shapeType = SOME SF.PointZShape,
        crs = SOME Crs.wgs84,
        encoding = Encoding.Utf8,
        fields = NONE,
        layerName = "cities"
      }
      val zBytes = SF.writeZipBytes wOptsZ featsPtZ
      val dsZ = SF.readZipBytes zBytes

      val polyGeom = G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)],
        holes = Vector.fromList [Vector.fromList [G.xy (2.0, 2.0), G.xy (2.0, 4.0), G.xy (4.0, 4.0), G.xy (4.0, 2.0), G.xy (2.0, 2.0)]]
      }
      val featsPoly = [
        {fid = 1, geometry = SOME polyGeom, multiPatch = NONE, attributes = [("NAME", Dbf.DbfString "Parcel")]}
      ]
      val wOptsPoly : SF.write_options = {
        shapeType = SOME SF.PolygonShape,
        crs = SOME Crs.webMercator,
        encoding = Encoding.Windows1252,
        fields = NONE,
        layerName = "parcels"
      }
      val zPoly = SF.writeZipBytes wOptsPoly featsPoly
      val dsPoly = SF.readZipBytes zPoly

      val lineM = G.lineString (Vector.fromList [G.xym (0.0, 0.0, 0.0), G.xym (3.0, 4.0, 5.0)])
      val zLineM = SF.writeZipBytes SF.defaultWriteOptions [
        {fid = 1, geometry = SOME lineM, multiPatch = NONE, attributes = []}
      ]
      val dsLineM = SF.readZipBytes zLineM

      val mp = G.multiPoint (Vector.fromList [G.xyz (1.0, 2.0, 3.0), G.xyz (4.0, 5.0, 6.0)])
      val zMp = SF.writeZipBytes SF.defaultWriteOptions [
        {fid = 1, geometry = SOME mp, multiPatch = NONE, attributes = []}
      ]
      val dsMp = SF.readZipBytes zMp
    in
      check ("PointZ zip feature count = 2", List.length (#features dsZ) = 2);
      check ("PointZ CRS preserved from .prj",
        case #crs (#header dsZ) of SOME c => Crs.isSame (Crs.wgs84, c) | NONE => false);
      (case #features dsZ of
         [f1, f2] =>
           (check ("PointZ geometry preserved",
              case #geometry f1 of
                SOME g => G.equalsExact 1.0e~12 (G.withSrid (SOME 4326) (G.point (G.xyzm (10.5, 20.5, 100.0, 1.5))), g)
              | NONE => false);
            check ("PointZ UTF-8 attributes preserved",
              attrsEq (#attributes f1, [("CITY", Dbf.DbfString "Z\195\188rich"), ("POP", Dbf.DbfInt (IntInf.fromInt 420000))]));
            check ("f2 null geometry preserved", not (isSome (#geometry f2))))
       | _ => check ("PointZ expected 2 features", false));
      check ("Polygon with hole roundtrip area = 96.0",
        case #features dsPoly of
          [f] =>
            (case #geometry f of
               SOME g => Real.abs (GeoTopo.area g - 96.0) < 1.0e~9
             | NONE => false)
        | _ => false);
      check ("Polygon CRS = 3857 from .prj",
        case #crs (#header dsPoly) of SOME c => Crs.isSame (Crs.webMercator, c) | NONE => false);
      check ("PolyLineM preserves M coordinates",
        case #features dsLineM of
          [f] =>
            (case #geometry f of
               SOME g => G.equalsExact 1.0e~12 (lineM, g)
             | NONE => false)
        | _ => false);
      check ("MultiPointZ preserves Z coordinates",
        case #features dsMp of
          [f] =>
            (case #geometry f of
               SOME g => G.partCount g = 2 andalso G.hasZ (#dim g)
             | NONE => false)
        | _ => false)
    end

  fun testMultiPatchStreamingShxAndDisk () =
    let
      val mpParts = Vector.fromList [
        {partType = SF.OuterRing, coords = Vector.fromList [
           G.xyz (0.0, 0.0, 0.0), G.xyz (4.0, 0.0, 0.0),
           G.xyz (4.0, 4.0, 0.0), G.xyz (0.0, 4.0, 0.0), G.xyz (0.0, 0.0, 0.0)
         ]},
        {partType = SF.TriangleStrip, coords = Vector.fromList [
           G.xyz (0.0, 0.0, 1.0), G.xyz (1.0, 0.0, 1.0),
           G.xyz (0.0, 1.0, 1.0), G.xyz (1.0, 1.0, 1.0)
         ]}
      ]
      val mpFeat : SF.feature = {
        fid = 1,
        geometry = SOME (SF.multiPatchToGeoGeom mpParts),
        multiPatch = SOME mpParts,
        attributes = [("BLDG", Dbf.DbfString "Tower")]
      }
      val (shpSink, finShp) = ByteSink.toBytes ()
      val (shxSink, finShx) = ByteSink.toBytes ()
      val (dbfSink, finDbf) = ByteSink.toBytes ()
      val _ = SF.writeSinks {
        shapeType = SOME SF.MultiPatchShape,
        crs = NONE, encoding = Encoding.Utf8, fields = NONE, layerName = "mp"
      } {
        shp = shpSink, shx = SOME shxSink, dbf = SOME dbfSink,
        prj = NONE, cpg = NONE, dbt = NONE
      } [mpFeat]
      val srcs : SF.read_sources = {
        shp = ByteSource.fromBytes (finShp ()),
        shx = SOME (ByteSource.fromBytes (finShx ())),
        dbf = SOME (ByteSource.fromBytes (finDbf ())),
        prj = NONE, cpg = SOME "UTF-8", dbt = NONE
      }
      val r = SF.openReader SF.defaultReadOptions srcs
      val fIndexed = SF.readFeatureAt (r, 0)
      val _ = SF.closeReader r
      val foldCount = SF.foldFeatures SF.defaultReadOptions srcs (fn (_, n) => n + 1) 0

      (* Disk roundtrip in /tmp *)
      val tmpDir = "/tmp/m9_shp_test_dir"
      val _ = FileIo.mkdirs tmpDir
      val stem = tmpDir ^ "/roads.shp"
      val roadFeat : SF.feature = {
        fid = 1,
        geometry = SOME (G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (5.0, 5.0)])),
        multiPatch = NONE,
        attributes = [("NAME", Dbf.DbfString "Main St")]
      }
      val _ = SF.writeFile SF.defaultWriteOptions stem [roadFeat]
      val dsDisk = SF.readFile stem
      val _ = FileIo.removeTree tmpDir
    in
      check ("MultiPatch preserved 2 parts",
        case #multiPatch fIndexed of SOME ps => Vector.length ps = 2 | NONE => false);
      check ("foldFeatures read 1 MultiPatch record", foldCount = 1);
      check ("disk writeFile/readFile roundtrip",
        case #features dsDisk of
          [f] => attrsEq (#attributes f, [("NAME", Dbf.DbfString "Main St")])
        | _ => false)
    end

  fun testSecurityAndPreAllocationBombs () =
    let
      (* Build a .shp with 1 Polygon record claiming numParts = 1e9, numPoints = 1e9 *)
      val recBuf = ByteBuf.new 44
      val _ = (
        ByteBuf.pushU32LE (recBuf, 0w5);
        ByteBuf.pushF64LE (recBuf, 0.0); ByteBuf.pushF64LE (recBuf, 0.0);
        ByteBuf.pushF64LE (recBuf, 1.0); ByteBuf.pushF64LE (recBuf, 1.0);
        ByteBuf.pushU32LE (recBuf, 0w1000000000);
        ByteBuf.pushU32LE (recBuf, 0w1000000000)
      )
      val recBytes = ByteBuf.toVector recBuf
      val shpBuf = ByteBuf.new 160
      val totalWords = 50 + 4 + (Word8Vector.length recBytes div 2)
      val _ = (
        ByteBuf.pushU32BE (shpBuf, 0w9994);
        ByteBuf.pushZeros (shpBuf, 20);
        ByteBuf.pushU32BE (shpBuf, Word32.fromInt totalWords);
        ByteBuf.pushU32LE (shpBuf, 0w1000);
        ByteBuf.pushU32LE (shpBuf, 0w5);
        ByteBuf.pushF64LE (shpBuf, 0.0); ByteBuf.pushF64LE (shpBuf, 0.0);
        ByteBuf.pushF64LE (shpBuf, 1.0); ByteBuf.pushF64LE (shpBuf, 1.0);
        ByteBuf.pushZeros (shpBuf, 32);
        ByteBuf.pushU32BE (shpBuf, 0w1);
        ByteBuf.pushU32BE (shpBuf, Word32.fromInt (Word8Vector.length recBytes div 2));
        ByteBuf.pushBytes (shpBuf, recBytes)
      )
      val bogusShp = ByteBuf.toVector shpBuf

      (* Zip bomb: highly compressible 2 MiB zeros inside .shp.zip with strict 64 KiB maxInputBytes *)
      val bigZeros = Word8Vector.tabulate (131072, fn _ => 0wx00)
      val zipBomb = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "bomb.shp", data = bigZeros}
      ]
      val tinyReadOpts : SF.read_options = {
        limits = {
          maxCoords = 100, maxRings = 100, maxParts = 100, maxNestingDepth = 16,
          maxInputBytes = IntInf.fromInt 4096, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
        },
        defaultEncoding = Encoding.Utf8,
        includeDeleted = false
      }
    in
      raises ("rejects 1e9 numParts/numPoints .shp bomb before allocation", isLimitOrFormat, fn () =>
        ignore (SF.readSources SF.defaultReadOptions {
          shp = ByteSource.fromBytes bogusShp, shx = NONE, dbf = NONE,
          prj = NONE, cpg = NONE, dbt = NONE
        }));
      raises ("rejects .shp.zip exceeding GisLimits.maxInputBytes", isCode E.LimitExceeded, fn () =>
        ignore (SF.readZipBytesWith tinyReadOpts zipBomb));
      raises ("rejects bad .shp magic code", isCode E.FormatError, fn () =>
        ignore (SF.readSources SF.defaultReadOptions {
          shp = ByteSource.fromBytes (Word8Vector.tabulate (100, fn _ => 0wx00)),
          shx = NONE, dbf = NONE, prj = NONE, cpg = NONE, dbt = NONE
        }))
    end

  fun testAuditRegressions () =
    let
      (* 1. PolygonZ without M preserves G.XYZ (not G.XYZM) on roundtrip *)
      val polyZ = G.polygon {
        exterior = Vector.fromList [
          G.xyz (0.0, 0.0, 10.0), G.xyz (4.0, 0.0, 10.0),
          G.xyz (4.0, 4.0, 10.0), G.xyz (0.0, 4.0, 10.0), G.xyz (0.0, 0.0, 10.0)
        ],
        holes = Vector.fromList []
      }
      val zPolyZ = SF.writeZipBytes SF.defaultWriteOptions [
        {fid = 1, geometry = SOME polyZ, multiPatch = NONE,
         attributes = [("LONG_ATTRIBUTE_NAME_123", Dbf.DbfString "preserved")]}
      ]
      val dsPolyZ = SF.readZipBytes zPolyZ
      val fPolyZ = List.hd (#features dsPolyZ)

      (* 2. Nested island inside a hole: outer [0,10]^2, hole [1,9]^2, island [3,7]^2 *)
      val outerShell = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)]
      val holeRing = Vector.fromList [G.xy (1.0, 1.0), G.xy (1.0, 9.0), G.xy (9.0, 9.0), G.xy (9.0, 1.0), G.xy (1.0, 1.0)]
      val islandShell = Vector.fromList [G.xy (3.0, 3.0), G.xy (7.0, 3.0), G.xy (7.0, 7.0), G.xy (3.0, 7.0), G.xy (3.0, 3.0)]
      val nestedMp = G.multiPolygon (Vector.fromList [
        {exterior = outerShell, holes = Vector.fromList [holeRing]},
        {exterior = islandShell, holes = Vector.fromList []}
      ])
      val dsNested = SF.readZipBytes (SF.writeZipBytes SF.defaultWriteOptions [
        {fid = 1, geometry = SOME nestedMp, multiPatch = NONE, attributes = []}
      ])
      val nestedGeom = Option.valOf (#geometry (List.hd (#features dsNested)))

      (* 3. ZIP path traversal rejected *)
      val traversalZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "../evil.shp", data = Word8Vector.tabulate (100, fn _ => 0wx00)}
      ]

      (* 4. Cumulative maxCoords across multiple features in readSources *)
      val manyPts = List.tabulate (10, fn i =>
        {fid = i + 1, geometry = SOME (G.point (G.xy (Real.fromInt i, 0.0))),
         multiPatch = NONE, attributes = []})
      val zManyPts = SF.writeZipBytes SF.defaultWriteOptions manyPts
      val tightOpts : SF.read_options = {
        limits = {
          maxCoords = 5, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
          maxInputBytes = IntInf.fromInt 65536, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
        },
        defaultEncoding = Encoding.Utf8,
        includeDeleted = false
      }
    in
      check ("PolygonZ without M roundtrips as G.XYZ",
        case #geometry fPolyZ of SOME g => #dim g = G.XYZ | NONE => false);
      check ("long attribute name (>11 chars) value preserved under truncated DBF name",
        attrsEq (#attributes fPolyZ, [("LONG_ATTRIB", Dbf.DbfString "preserved")]));
      check ("nested island inside hole preserves exact area (100 - 64 + 16 = 52)",
        Real.abs (GeoTopo.area nestedGeom - 52.0) < 1.0e~9);
      raises ("rejects path traversal entry in .shp.zip", isCode E.FormatError, fn () =>
        ignore (SF.readZipBytes traversalZip));
      raises ("rejects unsafe layerName with ../ on writeZipBytes", isCode E.FormatError, fn () =>
        ignore (SF.writeZipBytes {
          shapeType = NONE, crs = NONE, encoding = Encoding.Utf8,
          fields = NONE, layerName = "../escape"
        } []));
      raises ("enforces cumulative maxCoords across features in readZipBytesWith", isCode E.LimitExceeded, fn () =>
        ignore (SF.readZipBytesWith tightOpts zManyPts))
    end

  val tests =
    Test.describe "gis/io/shapefile"
      [Test.it "all-shape-types-and-zip-roundtrip" testAllShapeTypesAndZipRoundtrip,
       Test.it "multipatch-streaming-shx-and-disk" testMultiPatchStreamingShxAndDisk,
       Test.it "security-and-preallocation-bombs" testSecurityAndPreAllocationBombs,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisShapefileMain = Main (struct val name = "gis/io/shapefile" val tests = GisShapefileTests.tests end)
val () = GisShapefileMain.main ()
