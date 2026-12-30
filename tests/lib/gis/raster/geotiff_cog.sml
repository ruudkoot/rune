(* libraries: test/unit binary collections math/float geom2d image tiff io gis gis/raster *)
(* Unit tests for GeoTiff: OGC GeoTIFF 1.1 GeoKeys <-> Crs.t, all GeoTIFF/GDAL/RPC
   tags, COG validator and pyramid writer, O(1) spatial-bbox tile reader verified
   with a counting ByteSource, and PROJ shift-grid loader (docs/plans/lib/gis.md, M13). *)
structure GisRasterGeoTiffCogTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure C = Crs
  structure P = Proj
  structure GR = GeoRaster
  structure GT = GeoTiff

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun makeCountingSource (bytes : Word8Vector.vector) =
    let
      val len = Word8Vector.length bytes
      val readCalls = ref 0
      val bytesRead = ref (IntInf.fromInt 0)
      fun readAt (off : IntInf.int, n : int) : Word8Vector.vector =
        let
          val offI = IntInf.toInt off
          val avail = Int.max (0, Int.min (n, len - offI))
        in
          readCalls := !readCalls + 1;
          bytesRead := IntInf.+ (!bytesRead, IntInf.fromInt avail);
          Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, offI, SOME avail))
        end
      val src = ByteSource.fromReader {
        size = IntInf.fromInt len,
        readAt = readAt,
        close = fn () => ()
      }
      fun reset () = (readCalls := 0; bytesRead := IntInf.fromInt 0)
    in
      {src = src, readCalls = readCalls, bytesRead = bytesRead, reset = reset}
    end

  fun testGeoKeysAndCrsMapping () =
    let
      val customProj = C.make {
        name = "Custom Albers",
        kind = C.Projected {
          baseCrs = C.nad83Datum,
          method = C.AlbersEqualArea,
          params = {
            lat0Deg = 23.0, lon0Deg = ~96.0, lat1Deg = 29.5, lat2Deg = 45.5,
            k0 = 1.0, x0 = 0.0, y0 = 0.0, aziDeg = 0.0,
            rectifiedGridAngleDeg = 0.0, heightMeters = 0.0,
            south = false, zone = NONE, noUoff = false, sweep = NONE
          },
          unit = C.metre,
          axisOrder = C.EastNorth
        },
        authority = NONE, scope = NONE, area = NONE
      }
      val customGeog = C.make {
        name = "Custom Bessel",
        kind = C.Geographic2D {
          datum = C.dhdnDatum,
          unit = C.degree,
          axisOrder = C.LonLat
        },
        authority = NONE, scope = NONE, area = NONE
      }
      val crsList = [
        C.wgs84,
        C.webMercator,
        C.utmWgs84 (31, true),
        C.utmWgs84 (18, false),
        C.fromEpsg 27700,
        C.fromEpsg 28992,
        customProj,
        customGeog
      ]
      fun roundTripCrs c =
        let
          val keys = GT.crsToGeoKeys (c, GT.PixelIsPoint)
          val tags = GT.encodeGeoKeys (Tiff.BigEndian, keys)
          val keys' = GT.decodeGeoKeys (Tiff.BigEndian, tags)
        in
          case GT.geoKeysToCrs keys' of
            SOME c' => C.isSame (c, c')
          | NONE => false
        end
    in
      List.app (fn c =>
        check ("GeoKey <-> Crs roundtrip: " ^ C.name c, roundTripCrs c)) crsList
    end

  fun testTagsPixelIsPointRpcAndNBands () =
    let
      val gt = GR.northUpGeotransform {
        originX = 500000.0, originY = 4000000.0,
        pixelWidth = 10.0, pixelHeightAbs = 10.0
      }
      val rotGt : GR.geotransform = {
        originX = 100.0, pixelWidth = 5.0, rotX = 1.25,
        originY = 200.0, rotY = ~0.75, pixelHeight = ~5.0
      }
      val rpc : GT.rpc_model = {
        errBias = 1.5, errRand = 0.5,
        lineOffset = 100.0, sampleOffset = 200.0,
        latOffset = 52.0, lonOffset = 5.0, heightOffset = 10.0,
        lineScale = 100.0, sampleScale = 100.0,
        latScale = 0.1, lonScale = 0.1, heightScale = 100.0,
        lineNumCoeff = Vector.tabulate (20, fn i => Real.fromInt i * 0.01),
        lineDenCoeff = Vector.tabulate (20, fn i => if i = 0 then 1.0 else 0.001),
        sampleNumCoeff = Vector.tabulate (20, fn i => Real.fromInt i * ~0.02),
        sampleDenCoeff = Vector.tabulate (20, fn i => if i = 0 then 1.0 else 0.002)
      }
      val r5 = GR.tabulate {
        width = 24, height = 20, bandCount = 5, bandType = GR.F32,
        geotransform = gt, crs = SOME (C.utmWgs84 (31, true)), noData = SOME ~9999.0
      } (fn (b, x, y) => Real.fromInt (b * 10 + x + y) * 0.5)
      val opts : GT.write_options = {
        byteOrder = Tiff.BigEndian,
        bigTiff = true,
        compression = Tiff.Deflate,
        predictor = Tiff.PredFloatingPoint,
        tileWidth = 16,
        tileHeight = 16,
        rasterType = GT.PixelIsPoint,
        overviewFactors = [],
        gdalMetadata = SOME "<GDALMetadata><Item name=\"SENSOR\">MSI</Item></GDALMetadata>",
        rpc = SOME rpc
      }
      val bytes = GT.writeWith opts r5
      val rdr = GT.openReaderFromSource GR.defaultLimits (ByteSource.fromBytes bytes)
      val meta = GT.readerMetadata rdr
      val () = GT.closeReader rdr
      val dec5 = GT.read bytes

      val rRot = GR.constant {
        width = 12, height = 10, bandCount = 3, bandType = GR.U16,
        geotransform = rotGt, crs = SOME (C.fromEpsg 28992), noData = NONE, value = 1234.0
      }
      val rotBytes = GT.writeWith {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Lzw, predictor = Tiff.PredHorizontal,
        tileWidth = 16, tileHeight = 16, rasterType = GT.PixelIsArea,
        overviewFactors = [], gdalMetadata = NONE, rpc = NONE
      } rRot
      val decRot = GT.read rotBytes
      val decRotGt = GR.geotransform decRot
    in
      check ("5-band BigTIFF BE PixelIsPoint metadata preserved",
        #width meta = 24 andalso #height meta = 20 andalso #bandCount meta = 5
        andalso #rasterType meta = GT.PixelIsPoint
        andalso Option.isSome (#gdalMetadata meta)
        andalso Option.isSome (#rpc meta)
        andalso approx (Option.getOpt (#noData meta, 0.0), ~9999.0, 1.0e~9));
      check ("5-band PixelIsPoint geotransform roundtrip exact",
        approx (#originX (GR.geotransform dec5), 500000.0, 1.0e~9)
        andalso approx (#originY (GR.geotransform dec5), 4000000.0, 1.0e~9)
        andalso approx (#pixelWidth (GR.geotransform dec5), 10.0, 1.0e~9));
      check ("5-band F32 samples exact",
        approx (GR.getSample (dec5, 4, 17, 13), 35.0, 1.0e~5));
      check ("RPC coefficients roundtrip",
        case #rpc meta of
          SOME rp => approx (#latOffset rp, 52.0, 1.0e~12)
                     andalso approx (Vector.sub (#lineNumCoeff rp, 5), 0.05, 1.0e~12)
                     andalso approx (Vector.sub (#sampleNumCoeff rp, 3), ~0.06, 1.0e~12)
        | NONE => false);
      check ("ModelTransformationTag rotated 3-band U16 roundtrip",
        approx (#rotX decRotGt, 1.25, 1.0e~12)
        andalso approx (#rotY decRotGt, ~0.75, 1.0e~12)
        andalso Real.== (GR.getSample (decRot, 2, 11, 9), 1234.0))
    end

  fun testCogValidatorAndO1BboxWindow () =
    let
      val w = 512
      val h = 512
      val gt = GR.northUpGeotransform {
        originX = 1000.0, originY = 5000.0, pixelWidth = 2.0, pixelHeightAbs = 2.0
      }
      val big = GR.tabulate {
        width = w, height = h, bandCount = 1, bandType = GR.F32,
        geotransform = gt, crs = SOME (C.utmWgs84 (31, true)), noData = SOME ~9999.0
      } (fn (_, x, y) => Real.fromInt x * 0.5 + Real.fromInt y * 10.0)
      val opts : GT.write_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
        tileWidth = 64, tileHeight = 64, rasterType = GT.PixelIsArea,
        overviewFactors = [2, 4], gdalMetadata = NONE, rpc = NONE
      }
      val cogBytes = GT.writeCogWith opts big
      val nonCogBytes = GT.writeWith opts big
      val cogRep = GT.validateCog cogBytes
      val nonCogRep = GT.validateCog nonCogBytes

      (* Strip TIFF must fail validateCog *)
      val stripImg = Image.fromBytes {
        width = 16, height = 16, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (256, fn _ => 0w1)
      }
      val stripBytes = Tiff.encode stripImg
      val stripRep = GT.validateCog stripBytes

      (* Counting ByteSource proof for O(1) spatial-bbox reads *)
      val cs = makeCountingSource cogBytes
      val rdr = GT.openReaderFromSource GR.defaultLimits (#src cs)
      val openBytes = !(#bytesRead cs)
      val () = #reset cs ()

      (* World bbox intersecting pixels x=60..68, y=60..68 -> straddles 4 tiles: (0,0),(1,0),(0,1),(1,1) *)
      (* pixel x=60..68 => worldX = 1120..1136; pixel y=60..68 => worldY = 4864..4880 *)
      val win = GT.readWindowBbox (rdr, {minX = 1120.0, minY = 4864.0, maxX = 1136.0, maxY = 4880.0})
      val winReads = !(#readCalls cs)
      val winBytes = !(#bytesRead cs)
      val () = #reset cs ()

      (* Coarse resolution request selects overview 2 (factor 4 -> 8m pixels) and reads <= 1 tile *)
      val winOv = GT.readWindowBboxAtResolution (
        rdr,
        {minX = 1120.0, minY = 4864.0, maxX = 1160.0, maxY = 4904.0},
        SOME {targetPixelWidth = 8.0, targetPixelHeight = 8.0})
      val ovReads = !(#readCalls cs)
      val () = GT.closeReader rdr
    in
      check ("COG passes validateCog",
        #isValid cogRep andalso #isTiled cogRep andalso #hasOverviews cogRep
        andalso #ifdsBeforeData cogRep andalso #pageCount cogRep = 3);
      check ("non-COG fails validateCog on ifdsBeforeData",
        not (#isValid nonCogRep) andalso not (#ifdsBeforeData nonCogRep));
      check ("strip TIFF fails validateCog on isTiled",
        not (#isValid stripRep) andalso not (#isTiled stripRep));
      check ("COG openReaderFromSource reads only header/IFD (< 16 KiB)",
        IntInf.< (openBytes, IntInf.fromInt 16384));
      check ("COG 512x512 bbox straddling 4 tiles reads ONLY 4 tiles",
        winReads = 4 andalso IntInf.< (winBytes, IntInf.fromInt 32768));
      check ("COG windowed raster dimensions, geotransform, and sample values exact",
        GR.width win = 8 andalso GR.height win = 8
        andalso approx (#originX (GR.geotransform win), 1120.0, 1.0e~9)
        andalso approx (#originY (GR.geotransform win), 4880.0, 1.0e~9)
        andalso approx (GR.getSample (win, 0, 4, 4), Real.fromInt 64 * 0.5 + Real.fromInt 64 * 10.0, 1.0e~4));
      check ("COG overview bbox selection reads ONLY 1 tile at 4x coarser resolution",
        ovReads = 1 andalso approx (#pixelWidth (GR.geotransform winOv), 8.0, 1.0e~9));
      raises ("disjoint bbox raises InvalidGeometry", isErr E.InvalidGeometry, fn () =>
        let
          val rdr2 = GT.openReaderFromSource GR.defaultLimits (ByteSource.fromBytes cogBytes)
        in
          (GT.readWindowBbox (rdr2, {minX = ~100.0, minY = ~100.0, maxX = ~50.0, maxY = ~50.0})
           before GT.closeReader rdr2)
          handle e => (GT.closeReader rdr2; raise e)
        end)
    end

  fun testShiftGridLoaderAndProj () =
    let
      (* 3x3 shift grid covering lon [~2.0, 0.0], lat [50.0, 52.0] with 1.0 deg step *)
      val gt = GR.northUpGeotransform {
        originX = ~2.5, originY = 52.5, pixelWidth = 1.0, pixelHeightAbs = 1.0
      }
      val gridRaster = GR.tabulate {
        width = 3, height = 3, bandCount = 2, bandType = GR.F32,
        geotransform = gt, crs = SOME C.wgs84, noData = NONE
      } (fn (b, col, row) =>
        let
          val lon = ~2.0 + Real.fromInt col
          val lat = 52.0 - Real.fromInt row
        in
          if b = 0 then 2.0 + lon else lat - 48.0
        end)
      val gtiffBytes = GT.writeWith {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
        tileWidth = 16, tileHeight = 16, rasterType = GT.PixelIsArea,
        overviewFactors = [], gdalMetadata = NONE, rpc = NONE
      } gridRaster
      val sg = GT.loadShiftGrid gtiffBytes
      val info = P.shiftGridInfo sg
      val evalMid = P.evalShiftGrid sg (~1.5, 51.5)
      val evalCorner = P.evalShiftGrid sg (~2.0, 50.0)
      val srcCrs = C.withShift (C.GridShift "uk_grid") C.wgs84
      val pipe = P.createWith {
        gridProvider = P.gridProviderFromList [("uk_grid", sg)],
        epochYear = NONE
      } (srcCrs, C.wgs84)
      val out = P.transformCoord pipe (GeoGeom.xy (~1.0, 51.0))
    in
      check ("shift grid bounds and dimensions",
        #cols info = 3 andalso #rows info = 3
        andalso approx (#lonMinDeg info, ~2.0, 1.0e~9)
        andalso approx (#latMinDeg info, 50.0, 1.0e~9));
      check ("shift grid evaluates north-up flipped rows accurately",
        case (evalMid, evalCorner) of
          (SOME (dlonM, dlatM), SOME (dlonC, dlatC)) =>
            approx (dlonM, 0.5, 1.0e~5) andalso approx (dlatM, 3.5, 1.0e~5)
            andalso approx (dlonC, 0.0, 1.0e~5) andalso approx (dlatC, 2.0, 1.0e~5)
        | _ => false);
      check ("shift grid integrates cleanly into Proj.createWith pipeline",
        approx (#x out, ~1.0 + 1.0 / 3600.0, 1.0e~7)
        andalso approx (#y out, 51.0 + 3.0 / 3600.0, 1.0e~7))
    end

  fun testBombGuards () =
    let
      (* Bogus GeoKey count tag (60000 keys) *)
      val bogusDir = Word8Array.array (8, 0w0)
      val () = (
        Binary.setU16LE (bogusDir, 0, 1);
        Binary.setU16LE (bogusDir, 2, 1);
        Binary.setU16LE (bogusDir, 4, 0);
        Binary.setU16LE (bogusDir, 6, 60000)
      )
      val bogusTag : Tiff.raw_tag = {
        tag = GT.tagGeoKeyDirectory, fieldType = 3, count = 4,
        bytes = Word8Array.vector bogusDir
      }
      val img = Image.fromBytes {
        width = 4, height = 4, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16, fn _ => 0w5)
      }
      val opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Uncompressed, predictor = Tiff.PredNone,
        storage = Tiff.Tiles {tileWidth = 4, tileHeight = 4},
        jpegQuality = 85, dpi = NONE, orientation = NONE,
        exif = NONE, icc = NONE, extraTags = [bogusTag]
      }
      val badGeoKeyTiff = Tiff.encodeWith opts img

      (* Raw TIFF with huge external TileOffsets count exceeding EOF for validateCog *)
      val badCogArr = Word8Array.array (8 + 2 + 12 + 4, 0w0)
      val () = (
        Word8Array.update (badCogArr, 0, 0wx49);
        Word8Array.update (badCogArr, 1, 0wx49);
        Binary.setU16LE (badCogArr, 2, 42);
        Binary.setU32LE (badCogArr, 4, 0w8);
        Binary.setU16LE (badCogArr, 8, 1);
        Binary.setU16LE (badCogArr, 10, 324); (* TileOffsets *)
        Binary.setU16LE (badCogArr, 12, 4);   (* LONG *)
        Binary.setU32LE (badCogArr, 14, 0w10000000); (* 40 MB count in 26-byte file *)
        Binary.setU32LE (badCogArr, 18, 0w26)
      )
      val badCogBytes = Word8Array.vector badCogArr
    in
      raises ("bogus GeoKey count rejected cleanly", isErr E.LimitExceeded, fn () =>
        GT.read badGeoKeyTiff);
      raises ("readWithLimits rejects oversized GeoTIFF input", isErr E.LimitExceeded, fn () =>
        GT.readWithLimits {
          maxWidth = 2, maxHeight = 2, maxPixels = 4,
          maxBands = 4, maxTotalSamples = 4, maxInputBytes = 100
        } badGeoKeyTiff);
      raises ("validateCog rejects OOB TileOffsets count cleanly before allocation",
        isErr E.FormatError, fn () => GT.validateCog badCogBytes)
    end

  fun testHardeningAndEdgeCases () =
    let
      val gt = GR.northUpGeotransform {
        originX = 100.0, originY = 200.0, pixelWidth = 2.0, pixelHeightAbs = 2.0
      }
      val r = GR.constant {
        width = 32, height = 32, bandCount = 1, bandType = GR.F64,
        geotransform = gt, crs = SOME C.wgs84, noData = SOME 1.0e~18, value = 5.0
      }
      (* Unsorted overviewFactors [4, 2] must produce valid descending COG *)
      val cogBytes = GT.writeCogWith {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredNone,
        tileWidth = 16, tileHeight = 16, rasterType = GT.PixelIsArea,
        overviewFactors = [4, 2], gdalMetadata = NONE, rpc = NONE
      } r
      val rep = GT.validateCog cogBytes
      val rdr = GT.openReaderFromSource GR.defaultLimits (ByteSource.fromBytes cogBytes)
      val meta = GT.readerMetadata rdr
      (* Huge bbox must clamp to full raster without Overflow *)
      val fullWin = GT.readWindowBbox (rdr, {
        minX = ~1.0e20, minY = ~1.0e20, maxX = 1.0e20, maxY = 1.0e20
      })
      (* Non-finite GeoKey ellipsoid parameters must fail with InvalidCrs *)
      val badKeys : GT.geokey list = [
        {keyId = 1024, value = GT.GkShort 2},
        {keyId = 2048, value = GT.GkShort 32767},
        {keyId = 2057, value = GT.GkDoubles [Real.posInf]},
        {keyId = 2059, value = GT.GkDoubles [298.25]}
      ]
      (* Truncated ModelTransformationTag (only 8 doubles instead of 16) *)
      val truncArr = Word8Array.array (64, 0w0)
      val truncTag : Tiff.raw_tag = {
        tag = GT.tagModelTransformation, fieldType = 12, count = 8,
        bytes = Word8Array.vector truncArr
      }
      val img4 = Image.fromBytes {
        width = 4, height = 4, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16, fn _ => 0w1)
      }
      val truncTiff = Tiff.encodeWith {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Uncompressed, predictor = Tiff.PredNone,
        storage = Tiff.Tiles {tileWidth = 4, tileHeight = 4},
        jpegQuality = 85, dpi = NONE, orientation = NONE,
        exif = NONE, icc = NONE, extraTags = [truncTag]
      } img4
      val () = GT.closeReader rdr
    in
      check ("unsorted overviewFactors [4, 2] sorted into valid 3-page COG",
        #isValid rep andalso #pageCount rep = 3);
      check ("tiny GDAL_NODATA 1e-18 preserved through write/read",
        case #noData meta of SOME nd => Real.abs (nd - 1.0e~18) < 1.0e~30 | NONE => false);
      check ("huge world bbox clamps cleanly to full 32x32 raster without Overflow",
        GR.width fullWin = 32 andalso GR.height fullWin = 32);
      raises ("non-finite GeoKey ellipsoid raises InvalidCrs",
        isErr E.InvalidCrs, fn () => GT.geoKeysToCrs badKeys);
      raises ("truncated 8-double ModelTransformationTag raises FormatError",
        isErr E.FormatError, fn () => GT.read truncTiff);
      raises ("readWindowPixels rejects out-of-bounds rectangle with InvalidGeometry",
        isErr E.InvalidGeometry, fn () =>
          let
            val r2 = GT.openReaderFromSource GR.defaultLimits (ByteSource.fromBytes cogBytes)
          in
            (GT.readWindowPixels (r2, 0, {x = 20, y = 0, width = 20, height = 10})
             before GT.closeReader r2)
            handle e => (GT.closeReader r2; raise e)
          end);
      raises ("readWindowBboxAtResolution rejects non-positive targetRes",
        isErr E.InvalidGeometry, fn () =>
          let
            val r2 = GT.openReaderFromSource GR.defaultLimits (ByteSource.fromBytes cogBytes)
          in
            (GT.readWindowBboxAtResolution (r2, {minX = 100.0, minY = 136.0, maxX = 164.0, maxY = 200.0},
               SOME {targetPixelWidth = ~1.0, targetPixelHeight = 2.0})
             before GT.closeReader r2)
            handle e => (GT.closeReader r2; raise e)
          end)
    end

  val tests =
    Test.describe "gis/raster/geotiff_cog"
      [Test.it "geokeys-and-crs-mapping" testGeoKeysAndCrsMapping,
       Test.it "tags-pixelispoint-rpc-and-n-bands" testTagsPixelIsPointRpcAndNBands,
       Test.it "cog-validator-and-o1-bbox-window" testCogValidatorAndO1BboxWindow,
       Test.it "shift-grid-loader-and-proj" testShiftGridLoaderAndProj,
       Test.it "bomb-guards" testBombGuards,
       Test.it "hardening-and-edge-cases" testHardeningAndEdgeCases]
end

structure GisRasterGeoTiffCogTestsMain =
  Main (struct val name = "gis/raster/geotiff_cog" val tests = GisRasterGeoTiffCogTests.tests end)
val () = GisRasterGeoTiffCogTestsMain.main ()
