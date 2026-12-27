(* M20 capped-heap bomb-resistance proof for lib/gis/io inside a hard 16 MiB
   VM heap cap (--heap-size 16777216 --heap-limit 16777216):
     1. geojson-bombs: deep array/object nesting (> maxNestingDepth) & coord flood
     2. shapefile-bombs: 1e9 part/point count .shp, .shp.zip zip-bomb, overlap bomb
     3. xml-gpx-kml-gml-bombs: billion-laughs entity bomb, XXE, deep nesting, kmz zip bomb
     4. osm-pbf-xml-bombs: PBF Blob.raw_size=1e9, datasize=1e8, zlib bomb, XML XXE
     5. mvt-command-bombs: bogus MoveTo repeat-count 1e6 & malformed varint bomb
     6. fgb-pmtiles-bombs: FlatGeobuf huge feature/offset & PMTiles dir-count/gzip bombs *)
structure GisIoBombBound =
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

  fun testGeoJsonBombs () : bool =
    let
      val deepArr =
        "{\"type\":\"GeometryCollection\",\"geometries\":["
        ^ BombHarness.repeatStr ("{\"type\":\"GeometryCollection\",\"geometries\":[", 80)
        ^ "{\"type\":\"Point\",\"coordinates\":[1,2]}"
        ^ BombHarness.repeatStr ("]}", 80)
        ^ "]}"
      val deepJsonArr =
        "{\"type\":\"Point\",\"coordinates\":"
        ^ BombHarness.repeatStr ("[", 200) ^ "1" ^ BombHarness.repeatStr ("]", 200) ^ "}"
      val strictLim : L.limits = {
        maxCoords = 16, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 4096, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val tinyOpts : GeoJson.options = {
        limits = strictLim, normalizeWinding = false, splitAntimeridian = false,
        emitBbox = false, precision = NONE
      }
      val manyCoords =
        "{\"type\":\"LineString\",\"coordinates\":["
        ^ BombHarness.repeatStr ("[0,0],", 30) ^ "[1,1]]}"
    in
      raisesGis ("geojson-deep-geom-collection", [E.LimitExceeded, E.FormatError], fn () =>
        GeoJson.decode deepArr)
      andalso raisesGis ("geojson-deep-json-arrays", [E.LimitExceeded, E.FormatError], fn () =>
        GeoJson.decode deepJsonArr)
      andalso raisesGis ("geojson-maxCoords", [E.LimitExceeded], fn () =>
        GeoJson.decodeWith tinyOpts manyCoords)
    end

  fun makeOverlapZipBomb (count : int) : Word8Vector.vector =
    let
      val payload = Byte.stringToBytes "shared.shp kernel"
      val comp = Deflate.compress Deflate.Default payload
      val out = BB.new 2048
      val name0 = Byte.stringToBytes "f0.shp"
      val () = (
        BB.pushU32LE (out, 0wx04034B50);
        BB.pushU16LE (out, 20); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, 8); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0x0021);
        BB.pushU32LE (out, 0w0);
        BB.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
        BB.pushU32LE (out, Word32.fromInt (Word8Vector.length payload));
        BB.pushU16LE (out, Word8Vector.length name0); BB.pushU16LE (out, 0);
        BB.pushBytes (out, name0);
        BB.pushBytes (out, comp)
      )
      val cdStart = BB.length out
      fun pushCd i =
        if i >= count then ()
        else
          let val nm = Byte.stringToBytes ("f" ^ Int.toString i ^ ".shp")
          in
            BB.pushU32LE (out, 0wx02014B50);
            BB.pushU16LE (out, 20); BB.pushU16LE (out, 20); BB.pushU16LE (out, 0);
            BB.pushU16LE (out, 8); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0x0021);
            BB.pushU32LE (out, 0w0);
            BB.pushU32LE (out, Word32.fromInt (Word8Vector.length comp));
            BB.pushU32LE (out, Word32.fromInt (Word8Vector.length payload));
            BB.pushU16LE (out, Word8Vector.length nm); BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
            BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
            BB.pushU32LE (out, 0w0); BB.pushU32LE (out, 0w0);
            BB.pushBytes (out, nm);
            pushCd (i + 1)
          end
      val () = pushCd 0
      val cdSize = BB.length out - cdStart
      val () = (
        BB.pushU32LE (out, 0wx06054B50);
        BB.pushU16LE (out, 0); BB.pushU16LE (out, 0);
        BB.pushU16LE (out, count); BB.pushU16LE (out, count);
        BB.pushU32LE (out, Word32.fromInt cdSize);
        BB.pushU32LE (out, Word32.fromInt cdStart);
        BB.pushU16LE (out, 0)
      )
    in
      BB.toVector out
    end

  fun testShapefileBombs () : bool =
    let
      (* Polygon record claiming numParts = 1e9, numPoints = 1e9 *)
      val recBuf = BB.new 44
      val () = (
        BB.pushU32LE (recBuf, 0w5);
        BB.pushF64LE (recBuf, 0.0); BB.pushF64LE (recBuf, 0.0);
        BB.pushF64LE (recBuf, 1.0); BB.pushF64LE (recBuf, 1.0);
        BB.pushU32LE (recBuf, 0w1000000000);
        BB.pushU32LE (recBuf, 0w1000000000)
      )
      val recBytes = BB.toVector recBuf
      val shpBuf = BB.new 160
      val totalWords = 50 + 4 + (Word8Vector.length recBytes div 2)
      val () = (
        BB.pushU32BE (shpBuf, 0w9994);
        BB.pushZeros (shpBuf, 20);
        BB.pushU32BE (shpBuf, Word32.fromInt totalWords);
        BB.pushU32LE (shpBuf, 0w1000);
        BB.pushU32LE (shpBuf, 0w5);
        BB.pushF64LE (shpBuf, 0.0); BB.pushF64LE (shpBuf, 0.0);
        BB.pushF64LE (shpBuf, 1.0); BB.pushF64LE (shpBuf, 1.0);
        BB.pushZeros (shpBuf, 32);
        BB.pushU32BE (shpBuf, 0w1);
        BB.pushU32BE (shpBuf, Word32.fromInt (Word8Vector.length recBytes div 2));
        BB.pushBytes (shpBuf, recBytes)
      )
      val bogusShpZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "bomb.shp", data = BB.toVector shpBuf}
      ]
      val bigZeros = Word8Vector.tabulate (131072, fn _ => 0w0)
      val zipExpansionBomb = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "bomb.shp", data = bigZeros}
      ]
      val overlapShpZip = makeOverlapZipBomb 40
      val strictLim : L.limits = {
        maxCoords = 100, maxRings = 100, maxParts = 100, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 4096, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val strictOpts : Shapefile.read_options = {
        limits = strictLim,
        defaultEncoding = #defaultEncoding Shapefile.defaultReadOptions,
        includeDeleted = false
      }
    in
      raisesGis ("shp-1e9-parts-pts", [E.LimitExceeded, E.FormatError], fn () =>
        Shapefile.readZipBytes bogusShpZip)
      andalso raisesGis ("shp-zip-expansion", [E.LimitExceeded], fn () =>
        Shapefile.readZipBytesWith strictOpts zipExpansionBomb)
      andalso raisesGis ("shp-zip-overlap", [E.FormatError, E.LimitExceeded], fn () =>
        Shapefile.readZipBytes overlapShpZip)
    end

  fun testXmlGpxKmlGmlBombs () : bool =
    let
      val billionLaughsHeader =
        "<?xml version=\"1.0\"?>\n"
        ^ "<!DOCTYPE root [<!ENTITY a \"aaaaaaaaaa\">"
        ^ "<!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;\">"
        ^ "<!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;\">"
        ^ "<!ENTITY d \"&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;\">]>\n"
      val gpxEntityBomb =
        billionLaughsHeader ^ "<gpx version=\"1.1\" creator=\"x\"><metadata><name>&d;</name></metadata></gpx>"
      val kmlEntityBomb =
        billionLaughsHeader ^ "<kml><Document><name>&d;</name></Document></kml>"
      val gmlEntityBomb =
        billionLaughsHeader
        ^ "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"CRS:84\"><gml:pos>&d;</gml:pos></gml:Point>"
      val kmlXxeBomb =
        "<?xml version=\"1.0\"?><!DOCTYPE kml [<!ENTITY ext SYSTEM \"file:///etc/passwd\">]><kml><Placemark id=\"&ext;\"/></kml>"
      val deepKml =
        "<kml><Placemark>"
        ^ BombHarness.repeatStr ("<MultiGeometry>", 70)
        ^ "<Point><coordinates>1,2</coordinates></Point>"
        ^ BombHarness.repeatStr ("</MultiGeometry>", 70)
        ^ "</Placemark></kml>"
      val deepGml =
        BombHarness.repeatStr ("<gml:MultiGeometry xmlns:gml=\"http://www.opengis.net/gml/3.2\"><gml:geometryMember>", 70)
        ^ "<gml:Point srsName=\"CRS:84\"><gml:pos>1 2</gml:pos></gml:Point>"
        ^ BombHarness.repeatStr ("</gml:geometryMember></gml:MultiGeometry>", 70)
      val kmzZipBomb = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "doc.kml",
         data = Byte.stringToBytes (
           "<kml><Document>"
           ^ BombHarness.repeatStr ("<Placemark><Point><coordinates>1,2</coordinates></Point></Placemark>", 4000)
           ^ "</Document></kml>")}
      ]
    in
      raisesGis ("gpx-entity-bomb", [E.LimitExceeded, E.FormatError], fn () =>
        Gpx.parse gpxEntityBomb)
      andalso raisesGis ("kml-entity-bomb", [E.LimitExceeded, E.FormatError], fn () =>
        Kml.parse kmlEntityBomb)
      andalso raisesGis ("gml-entity-bomb", [E.LimitExceeded, E.FormatError], fn () =>
        GeoGml.parseGeom gmlEntityBomb)
      andalso raisesGis ("kml-xxe-bomb", [E.FormatError, E.LimitExceeded], fn () =>
        Kml.parse kmlXxeBomb)
      andalso raisesGis ("kml-depth-70", [E.LimitExceeded], fn () =>
        Kml.parse deepKml)
      andalso raisesGis ("gml-depth-70", [E.LimitExceeded], fn () =>
        GeoGml.parseGeom deepGml)
      andalso raisesGis ("kmz-zip-bomb", [E.LimitExceeded], fn () =>
        Kml.fromKmzBytesWith {limits = L.strict} kmzZipBomb)
    end

  fun testOsmAndMvtBombs () : bool =
    let
      (* OSM PBF Blob claiming raw_size = 1e9 with 8 KiB compressed zero payload *)
      val zData = Zlib.compress Deflate.Best (Word8Vector.tabulate (8192, fn _ => 0w0))
      val blobBuf = BB.new 64
      val () = (
        Leb128.pushUnsigned (blobBuf, IntInf.fromInt 16);
        Leb128.pushUnsigned (blobBuf, IntInf.fromInt 1000000000);
        Leb128.pushUnsigned (blobBuf, IntInf.fromInt 26);
        Leb128.pushUnsigned (blobBuf, IntInf.fromInt (Word8Vector.length zData));
        BB.pushBytes (blobBuf, zData)
      )
      val blobBytes = BB.toVector blobBuf
      val hdrBuf = BB.new 32
      val () = (
        Leb128.pushUnsigned (hdrBuf, IntInf.fromInt 10);
        Leb128.pushUnsigned (hdrBuf, IntInf.fromInt 7);
        BB.pushString (hdrBuf, "OSMData");
        Leb128.pushUnsigned (hdrBuf, IntInf.fromInt 24);
        Leb128.pushUnsigned (hdrBuf, IntInf.fromInt (Word8Vector.length blobBytes))
      )
      val hdrBytes = BB.toVector hdrBuf
      val lenArr = Word8Array.array (4, 0w0)
      val () = Binary.setU32BE (lenArr, 0, Word32.fromInt (Word8Vector.length hdrBytes))
      val rawSizeBomb = Word8Vector.concat [Word8Array.vector lenArr, hdrBytes, blobBytes]

      (* OSM PBF BlobHeader claiming datasize = 100,000,000 *)
      val hdrBombBuf = BB.new 32
      val () = (
        Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 10);
        Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 7);
        BB.pushString (hdrBombBuf, "OSMData");
        Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 24);
        Leb128.pushUnsigned (hdrBombBuf, IntInf.fromInt 100000000)
      )
      val hbBytes = BB.toVector hdrBombBuf
      val lenArr2 = Word8Array.array (4, 0w0)
      val () = Binary.setU32BE (lenArr2, 0, Word32.fromInt (Word8Vector.length hbBytes))
      val dataSizeBomb = Word8Vector.concat [Word8Array.vector lenArr2, hbBytes]

      (* Malformed unterminated varint in OSM PBF header length / field *)
      val badVarint = Word8Vector.fromList [
        0w0, 0w0, 0w0, 0w8,
        0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wxFF
      ]
      val osmXxe =
        "<?xml version=\"1.0\"?><!DOCTYPE osm [<!ENTITY x SYSTEM \"file:///etc/passwd\">]><osm version=\"0.6\"><node id=\"1\" lat=\"0\" lon=\"0\"><tag k=\"a\" v=\"&x;\"/></node></osm>"

      (* MVT Feature claiming MoveTo count = 1,000,000 *)
      val fb = BB.new 32
      val () = (
        BB.pushIntByte (fb, 24); BB.pushIntByte (fb, 1);
        BB.pushIntByte (fb, 34)
      )
      val cmds = BB.new 16
      val () = (
        Leb128.pushUnsigned (cmds, IntInf.fromInt (1000000 * 8 + 1));
        Leb128.pushUnsigned (cmds, IntInf.fromInt 0);
        Leb128.pushUnsigned (cmds, IntInf.fromInt 0);
        Leb128.pushUnsigned (fb, IntInf.fromInt (BB.length cmds));
        BB.pushSlice (fb, BB.toSlice cmds)
      )
      val lb = BB.new 64
      val () = (
        BB.pushIntByte (lb, 120); BB.pushIntByte (lb, 2);
        BB.pushIntByte (lb, 10); BB.pushIntByte (lb, 1); BB.pushString (lb, "x");
        BB.pushIntByte (lb, 18);
        Leb128.pushUnsigned (lb, IntInf.fromInt (BB.length fb));
        BB.pushSlice (lb, BB.toSlice fb)
      )
      val tb = BB.new 64
      val () = (
        BB.pushIntByte (tb, 26);
        Leb128.pushUnsigned (tb, IntInf.fromInt (BB.length lb));
        BB.pushSlice (tb, BB.toSlice lb)
      )
      val mvtBomb = BB.toVector tb
    in
      raisesGis ("osm-pbf-raw-size-bomb", [E.LimitExceeded], fn () =>
        Osm.decodePbf rawSizeBomb)
      andalso raisesGis ("osm-pbf-datasize-bomb", [E.LimitExceeded, E.FormatError], fn () =>
        Osm.decodePbf dataSizeBomb)
      andalso raisesGis ("osm-pbf-bad-varint", [E.FormatError, E.LimitExceeded], fn () =>
        Osm.decodePbf badVarint)
      andalso raisesGis ("osm-xml-xxe", [E.FormatError, E.LimitExceeded], fn () =>
        Osm.decodeXml osmXxe)
      andalso raisesGis ("mvt-moveto-1e6-bomb", [E.LimitExceeded], fn () =>
        Mvt.decode mvtBomb)
    end

  fun testFlatGeobufAndPmTilesBombs () : bool =
    let
      (* FlatGeobuf magic + header claiming 2,000,000,000 header length *)
      val fgbArr = Word8Array.array (12, 0w0)
      val fgbMagic = Word8Vector.fromList [0wx66, 0wx67, 0wx62, 0wx03, 0wx66, 0wx67, 0wx62, 0wx00]
      val () = Word8Array.copyVec {src = fgbMagic, dst = fgbArr, di = 0}
      val () = Binary.setU32LE (fgbArr, 8, 0w2000000000)
      val fgbHdrBomb = Word8Array.vector fgbArr

      (* PMTiles v3 directory entry count bomb (1,000,000 entries) *)
      val dirBuf = BB.new 24
      val () = (
        Leb128.pushUnsigned (dirBuf, IntInf.fromInt 1000000);
        BB.pushZeros (dirBuf, 16)
      )
      val gzDir = Gzip.compress Deflate.Default (BB.toVector dirBuf)
      val pmArr = Word8Array.array (127, 0w0)
      val () = (
        Word8Array.copyVec {src = Byte.stringToBytes "PMTiles", dst = pmArr, di = 0};
        Binary.setU8 (pmArr, 7, 3);
        Binary.setU64LE (pmArr, 8, IntInf.fromInt 127);
        Binary.setU64LE (pmArr, 16, IntInf.fromInt (Word8Vector.length gzDir));
        Binary.setU8 (pmArr, 97, 2);
        Binary.setU8 (pmArr, 98, 2)
      )
      val pmDirBomb = Word8Vector.concat [Word8Array.vector pmArr, gzDir]

      (* PMTiles v3 out-of-bounds rootDirOffset *)
      val pmOobArr = Word8Array.array (127, 0w0)
      val () = (
        Word8Array.copyVec {src = Byte.stringToBytes "PMTiles", dst = pmOobArr, di = 0};
        Binary.setU8 (pmOobArr, 7, 3);
        Binary.setU64LE (pmOobArr, 8, IntInf.fromInt 99999999);
        Binary.setU64LE (pmOobArr, 16, IntInf.fromInt 100);
        Binary.setU8 (pmOobArr, 97, 1)
      )
      val pmOob = Word8Array.vector pmOobArr

      val tmpPm1 = "/tmp/m20_pm_dir_bomb.pmtiles"
      val tmpPm2 = "/tmp/m20_pm_oob.pmtiles"
      fun writeBin (path, v) =
        let val os = BinIO.openOut path
        in (BinIO.output (os, v); BinIO.closeOut os)
           handle ex => ((BinIO.closeOut os handle _ => ()); raise ex)
        end
      val () = writeBin (tmpPm1, pmDirBomb)
      val () = writeBin (tmpPm2, pmOob)
      val ok =
        raisesGis ("fgb-huge-header-bomb", [E.LimitExceeded, E.FormatError], fn () =>
          FlatGeobuf.decode fgbHdrBomb)
        andalso raisesGis ("fgb-strict-size", [E.LimitExceeded, E.FormatError], fn () =>
          FlatGeobuf.decodeWith {limits = L.strict} fgbHdrBomb)
        andalso raisesGis ("pmtiles-dir-count-bomb", [E.LimitExceeded], fn () =>
          PmTiles.openFile PmTiles.defaultReadOptions tmpPm1)
        andalso raisesGis ("pmtiles-oob-dir-offset", [E.FormatError, E.LimitExceeded], fn () =>
          PmTiles.openFile PmTiles.defaultReadOptions tmpPm2)
      val () = (
        OS.FileSys.remove tmpPm1 handle OS.SysErr _ => ();
        OS.FileSys.remove tmpPm2 handle OS.SysErr _ => ()
      )
    in
      ok
    end

  fun main () : unit =
    BombHarness.runSuite {
      suite = "gis-io-bomb-bound",
      checks = [
        ("geojson-bombs", testGeoJsonBombs),
        ("shapefile-bombs", testShapefileBombs),
        ("xml-gpx-kml-gml-bombs", testXmlGpxKmlGmlBombs),
        ("osm-and-mvt-bombs", testOsmAndMvtBombs),
        ("fgb-and-pmtiles-bombs", testFlatGeobufAndPmTilesBombs)
      ]
    }
end

val () = GisIoBombBound.main ()
