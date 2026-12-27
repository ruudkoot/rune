(* libraries: test/unit binary calendar compress io gis gis/io *)
(* Unit tests for Osm (.osm.pbf and .osm XML codecs, streaming, geometry
   assembly, and bomb resistance) (docs/plans/lib/gis.md, M11). *)
structure GisOsmTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun approx (a : real, b : real) = Real.abs (a - b) <= 1.0e~6

  fun sampleDoc () : Osm.document =
    let
      val ts = DateTime.instantFromUtcPlain
        (DateTime.makePlain
          (CivilDate.fromYmd {year = 2026, month = 6, day = 15},
           TimeOfDay.fromHms {hour = 10, minute = 20, second = 30}))
      val inf : Osm.info = {
        version = SOME 3,
        timestamp = SOME ts,
        changeset = SOME (IntInf.fromInt 987654),
        uid = SOME 42,
        user = SOME "mapper",
        visible = SOME true
      }
      val bigId = IntInf.fromLarge (IntInf.<< (IntInf.fromInt 1, 0w35) + IntInf.fromInt 123)
      val n1 : Osm.node = {id = bigId, lat = 52.3702, lon = 4.8952, tags = [("amenity", "cafe"), ("name", "Dam")], info = SOME inf}
      val n2 : Osm.node = {id = bigId + IntInf.fromInt 1, lat = 52.3702, lon = 4.8962, tags = [], info = SOME inf}
      val n3 : Osm.node = {id = bigId + IntInf.fromInt 2, lat = 52.3712, lon = 4.8962, tags = [], info = NONE}
      val n4 : Osm.node = {id = bigId + IntInf.fromInt 3, lat = 52.3712, lon = 4.8952, tags = [], info = NONE}
      val w1 : Osm.way = {
        id = IntInf.fromInt 5001,
        refs = Vector.fromList [bigId, bigId + IntInf.fromInt 1, bigId + IntInf.fromInt 2, bigId + IntInf.fromInt 3, bigId],
        tags = [("building", "yes")],
        info = SOME inf
      }
      val rel : Osm.relation = {
        id = IntInf.fromInt 9001,
        members = [{memberType = Osm.WayMember, refId = IntInf.fromInt 5001, role = "outer"}],
        tags = [("type", "multipolygon"), ("building", "yes")],
        info = SOME inf
      }
      val hdr : Osm.header = {
        bbox = SOME {left = 4.89, right = 4.90, top = 52.38, bottom = 52.36},
        requiredFeatures = ["OsmSchema-V0.6", "DenseNodes"],
        optionalFeatures = [],
        writingProgram = SOME "RuneTest",
        source = SOME "unit",
        osmosisReplicationTimestamp = NONE,
        osmosisReplicationSeqNum = NONE,
        osmosisReplicationBaseUrl = NONE
      }
    in
      {header = SOME hdr, nodes = [n1, n2, n3, n4], ways = [w1], relations = [rel], changesets = []}
    end

  fun testPbfCompressionsAndDense () =
    let
      val doc = sampleDoc ()
      val modes = [
        ("Raw-Dense", {compression = Osm.Raw, useDenseNodes = true, granularity = 100, dateGranularity = 1000, blockSize = 8000}),
        ("Zlib-Dense", {compression = Osm.Zlib, useDenseNodes = true, granularity = 100, dateGranularity = 1000, blockSize = 8000}),
        ("Lz4-Dense", {compression = Osm.Lz4, useDenseNodes = true, granularity = 100, dateGranularity = 1000, blockSize = 8000}),
        ("Zstd-Dense", {compression = Osm.Zstd, useDenseNodes = true, granularity = 100, dateGranularity = 1000, blockSize = 8000}),
        ("Zlib-Sparse", {compression = Osm.Zlib, useDenseNodes = false, granularity = 100, dateGranularity = 1000, blockSize = 2})
      ]
    in
      List.app (fn (label, wopts) =>
        let
          val bytes = Osm.encodePbfWith wopts doc
          val dec = Osm.decodePbf bytes
          val n0 = hd (#nodes dec)
          val n0Orig = hd (#nodes doc)
        in
          check (label ^ " node count", length (#nodes dec) = 4);
          check (label ^ " way count", length (#ways dec) = 1);
          check (label ^ " relation count", length (#relations dec) = 1);
          check (label ^ " 64-bit node id preserved", #id n0 = #id n0Orig);
          check (label ^ " lat/lon preserved",
            approx (#lat n0, #lat n0Orig) andalso approx (#lon n0, #lon n0Orig));
          check (label ^ " node tags preserved", #tags n0 = #tags n0Orig);
          check (label ^ " info preserved",
            case (#info n0, #info n0Orig) of
              (SOME a, SOME b) => #version a = #version b andalso #user a = #user b andalso #timestamp a = #timestamp b
            | _ => false);
          check (label ^ " header bbox preserved",
            case #header dec of
              SOME {bbox = SOME bb, ...} => approx (#left bb, 4.89) andalso approx (#top bb, 52.38)
            | _ => false)
        end) modes
    end

  fun testXmlAndCrossFormat () =
    let
      val doc = sampleDoc ()
      val xml = Osm.encodeXmlWith {pretty = true, writeXmlDecl = true, generator = "RuneTest"} doc
      val dec = Osm.decodeXml xml
      val pbf = Osm.encodePbf dec
      val dec2 = Osm.decodePbf pbf
      val tmpPbf = "/tmp/m11_osm_test.osm.pbf"
      val tmpXml = "/tmp/m11_osm_test.osm"
      val () = Osm.writePbfFile Osm.defaultPbfWriteOptions tmpPbf doc
      val () = Osm.writeXmlFile Osm.defaultXmlWriteOptions tmpXml doc
      val fPbf = Osm.readFile Osm.Pbf tmpPbf
      val fXml = Osm.readFile Osm.OsmXml tmpXml
      val () = FileIo.removeTree tmpPbf
      val () = FileIo.removeTree tmpXml
    in
      check ("XML round-trip node count", length (#nodes dec) = 4);
      check ("XML round-trip way refs", Vector.length (#refs (hd (#ways dec))) = 5);
      check ("XML->PBF cross-format relation count", length (#relations dec2) = 1);
      check ("PBF file round-trip", length (#nodes fPbf) = 4 andalso length (#ways fPbf) = 1);
      check ("XML file round-trip", length (#nodes fXml) = 4 andalso length (#relations fXml) = 1)
    end

  fun testStreamingAndMultipolygonAssembly () =
    let
      val doc = sampleDoc ()
      val pbf = Osm.encodePbfWith {compression = Osm.Zlib, useDenseNodes = true, granularity = 100, dateGranularity = 1000, blockSize = 2} doc
      val count = Osm.foldElements {format = Osm.Pbf, options = Osm.defaultReadOptions}
        (ByteSource.fromBytes pbf) (fn (_, acc) => acc + 1) 0

      (* Multi-segment multipolygon relation with reversed way + inner hole *)
      val nodes : Osm.node list = [
        {id = IntInf.fromInt 1, lat = 0.0, lon = 0.0, tags = [], info = NONE},
        {id = IntInf.fromInt 2, lat = 0.0, lon = 10.0, tags = [], info = NONE},
        {id = IntInf.fromInt 3, lat = 10.0, lon = 10.0, tags = [], info = NONE},
        {id = IntInf.fromInt 4, lat = 10.0, lon = 0.0, tags = [], info = NONE},
        {id = IntInf.fromInt 5, lat = 2.0, lon = 2.0, tags = [], info = NONE},
        {id = IntInf.fromInt 6, lat = 2.0, lon = 4.0, tags = [], info = NONE},
        {id = IntInf.fromInt 7, lat = 4.0, lon = 4.0, tags = [], info = NONE},
        {id = IntInf.fromInt 8, lat = 4.0, lon = 2.0, tags = [], info = NONE}
      ]
      val wOutA : Osm.way = {
        id = IntInf.fromInt 10,
        refs = Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 2, IntInf.fromInt 3],
        tags = [], info = NONE
      }
      (* Reversed segment 3 <- 4 <- 1 to exercise ring reversal stitching *)
      val wOutB : Osm.way = {
        id = IntInf.fromInt 11,
        refs = Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 4, IntInf.fromInt 3],
        tags = [], info = NONE
      }
      val wHole : Osm.way = {
        id = IntInf.fromInt 12,
        refs = Vector.fromList [IntInf.fromInt 5, IntInf.fromInt 6, IntInf.fromInt 7, IntInf.fromInt 8, IntInf.fromInt 5],
        tags = [], info = NONE
      }
      val rel : Osm.relation = {
        id = IntInf.fromInt 20,
        members = [
          {memberType = Osm.WayMember, refId = IntInf.fromInt 10, role = "outer"},
          {memberType = Osm.WayMember, refId = IntInf.fromInt 11, role = "outer"},
          {memberType = Osm.WayMember, refId = IntInf.fromInt 12, role = "inner"}
        ],
        tags = [("type", "multipolygon"), ("natural", "wood")],
        info = NONE
      }
      val mpDoc : Osm.document = {header = NONE, nodes = nodes, ways = [wOutA, wOutB, wHole], relations = [rel], changesets = []}
      val feats = Osm.assembleFeatures mpDoc
    in
      check ("streaming element count matches", count = 6);
      check ("assembled multipolygon feature produced",
        case feats of
          [{geometry = SOME g, ...}] =>
            G.geomTypeName g = "Polygon" andalso GeoGeom.ringCount g = 2
            andalso Real.abs (GeoTopo.area g - 96.0) < 1.0e~6
        | _ => false)
    end

  fun testBombsAndErrors () =
    let
      (* Zlib decompression bomb claiming huge raw_size *)
      val bigZero = Word8Vector.tabulate (8192, fn _ => 0w0)
      val zData = Zlib.compress Deflate.Best bigZero
      val blobBuf = ByteBuf.new 64
      val () = Leb128.pushUnsigned (blobBuf, IntInf.fromInt 16)  (* field 2 raw_size = 1000000000 *)
      val () = Leb128.pushUnsigned (blobBuf, IntInf.fromInt 1000000000)
      val () = Leb128.pushUnsigned (blobBuf, IntInf.fromInt 26)  (* field 3 zlib_data *)
      val () = Leb128.pushUnsigned (blobBuf, IntInf.fromInt (Word8Vector.length zData))
      val () = ByteBuf.pushBytes (blobBuf, zData)
      val blobBytes = ByteBuf.toVector blobBuf
      val hdrBuf = ByteBuf.new 32
      val () = Leb128.pushUnsigned (hdrBuf, IntInf.fromInt 10)
      val () = Leb128.pushUnsigned (hdrBuf, IntInf.fromInt 7)
      val () = ByteBuf.pushString (hdrBuf, "OSMData")
      val () = Leb128.pushUnsigned (hdrBuf, IntInf.fromInt 24)
      val () = Leb128.pushUnsigned (hdrBuf, IntInf.fromInt (Word8Vector.length blobBytes))
      val hdrBytes = ByteBuf.toVector hdrBuf
      val lenArr = Word8Array.array (4, 0w0)
      val () = Binary.setU32BE (lenArr, 0, Word32.fromInt (Word8Vector.length hdrBytes))
      val rawSizeBomb = Word8Vector.concat [Word8Array.vector lenArr, hdrBytes, blobBytes]

      (* Bogus huge BlobHeader datasize before allocation *)
      val hdrBombBuf = ByteBuf.new 32
      val () = Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 10)
      val () = Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 7)
      val () = ByteBuf.pushString (hdrBombBuf, "OSMData")
      val () = Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 24)
      val () = Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 100000000)
      val hbBytes = ByteBuf.toVector hdrBombBuf
      val lenArr2 = Word8Array.array (4, 0w0)
      val () = Binary.setU32BE (lenArr2, 0, Word32.fromInt (Word8Vector.length hbBytes))
      val dataSizeBomb = Word8Vector.concat [Word8Array.vector lenArr2, hbBytes]

      val strictLim : GisLimits.limits = {
        maxCoords = 100, maxRings = 32, maxParts = 32, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val xxeXml =
        "<?xml version=\"1.0\"?><!DOCTYPE osm [<!ENTITY x SYSTEM \"file:///etc/passwd\">]><osm version=\"0.6\"><node id=\"1\" lat=\"0\" lon=\"0\"><tag k=\"a\" v=\"&x;\"/></node></osm>"
    in
      raises ("reject PBF Blob.raw_size bomb", isCode E.LimitExceeded, fn () =>
        ignore (Osm.decodePbf rawSizeBomb));
      raises ("reject PBF BlobHeader.datasize bomb", isCode E.LimitExceeded, fn () =>
        ignore (Osm.decodePbfWith {limits = strictLim, includeInfo = true} dataSizeBomb));
      raises ("reject bad XML lat > 90", isCode E.FormatError, fn () =>
        ignore (Osm.decodeXml "<osm version=\"0.6\"><node id=\"1\" lat=\"95.0\" lon=\"0.0\"/></osm>"));
      raises ("reject XXE entity in OSM XML", isCode E.FormatError, fn () =>
        ignore (Osm.decodeXml xxeXml))
    end

  val tests =
    Test.describe "gis/io/osm"
      [Test.it "pbf-compressions-and-dense" testPbfCompressionsAndDense,
       Test.it "xml-and-cross-format" testXmlAndCrossFormat,
       Test.it "streaming-and-multipolygon-assembly" testStreamingAndMultipolygonAssembly,
       Test.it "bombs-and-errors" testBombsAndErrors]
end

structure GisOsmMain = Main (struct val name = "gis/io/osm" val tests = GisOsmTests.tests end)
val () = GisOsmMain.main ()
