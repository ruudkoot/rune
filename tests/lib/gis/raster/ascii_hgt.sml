(* libraries: test/unit binary collections math/float geom2d image tiff io gis gis/raster *)
(* Unit tests for AsciiGrid: ESRI ASCII Grid (.asc), ESRI World files
   (.tfw/.pgw/.jgw/.wld), and NASA SRTM .hgt tiles (docs/plans/lib/gis.md, M13). *)
structure GisRasterAsciiHgtTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure GR = GeoRaster
  structure AG = AsciiGrid

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun testAsciiGrid () =
    let
      val ascCenterDxDy =
        "ncols 3\n" ^
        "nrows 2\n" ^
        "xllcenter 102.5\n" ^
        "yllcenter 201.5\n" ^
        "dx 5.0\n" ^
        "dy 3.0\n" ^
        "nodata_value -9999\n" ^
        "10.5 20.5 -9999\n" ^
        "30.5 40.5 50.5\n"
      val r = AG.readAsc ascCenterDxDy
      val gt = GR.geotransform r
      val (llx, lly) = GR.pixelCenterToWorld gt (0, 1)
      val outText = AG.writeAsc r
      val r2 = AG.readAsc outText
      val tmpPath = OS.FileSys.tmpName () ^ ".asc"
      val () = AG.writeAscFile (tmpPath, r)
      val rFile = AG.readAscFile tmpPath
      val () = OS.FileSys.remove tmpPath handle _ => ()
      val bombAsc = "NCOLS 10000\nNROWS 10000\nXLLCORNER 0\nYLLCORNER 0\nCELLSIZE 1\n1\n"
    in
      check ("ASCII Grid DX/DY dimensions and NoData",
        GR.width r = 3 andalso GR.height r = 2
        andalso approx (GR.getSample (r, 0, 0, 0), 10.5, 1.0e~12)
        andalso GR.isNoData (r, 0, 2, 0)
        andalso approx (GR.getSample (r, 0, 2, 1), 50.5, 1.0e~12));
      check ("XLLCENTER/YLLCENTER lower-left pixel center matches exactly",
        approx (llx, 102.5, 1.0e~12) andalso approx (lly, 201.5, 1.0e~12));
      check ("ASCII Grid writeAsc -> readAsc roundtrip",
        approx (GR.getSample (r2, 0, 1, 1), 40.5, 1.0e~12)
        andalso GR.isNoData (r2, 0, 2, 0)
        andalso approx (#pixelHeight (GR.geotransform r2), ~3.0, 1.0e~12));
      check ("ASCII Grid file write/read roundtrip",
        approx (GR.getSample (rFile, 0, 1, 0), 20.5, 1.0e~12));
      raises ("oversized ASCII Grid header rejected before allocation",
        isErr E.LimitExceeded, fn () => AG.readAscWithLimits GR.strictLimits bombAsc);
      raises ("malformed ASCII Grid missing header",
        isErr E.FormatError, fn () => AG.readAsc "NROWS 2\n1 2\n")
    end

  fun testWorldFiles () =
    let
      (* North-up: pixelWidth=10, pixelHeight=-10, pixel (0,0) center at (105, 195) => corner (100, 200) *)
      val wfText = "10.0\n0.0\n0.0\n-10.0\n105.0\n195.0\n"
      val gt = AG.parseWorldFile wfText
      val (cx, cy) = GR.pixelCenterToWorld gt (0, 0)

      (* Rotated affine world file *)
      val rotGt : GR.geotransform = {
        originX = 500.0, pixelWidth = 2.0, rotX = 0.4,
        originY = 1000.0, rotY = ~0.2, pixelHeight = ~3.0
      }
      val rotWf = AG.formatWorldFile rotGt
      val rotGt2 = AG.parseWorldFile rotWf
      val (rcx, rcy) = GR.pixelCenterToWorld rotGt2 (0, 0)
      val tmpWld = OS.FileSys.tmpName () ^ ".tfw"
      val () = AG.writeWorldFile (tmpWld, rotGt)
      val rotFile = AG.readWorldFile tmpWld
      val () = OS.FileSys.remove tmpWld handle _ => ()
    in
      check ("World file half-pixel center -> corner conversion",
        approx (#originX gt, 100.0, 1.0e~12)
        andalso approx (#originY gt, 200.0, 1.0e~12)
        andalso approx (cx, 105.0, 1.0e~12)
        andalso approx (cy, 195.0, 1.0e~12));
      check ("Rotated World file format/parse exact roundtrip",
        approx (#originX rotGt2, 500.0, 1.0e~12)
        andalso approx (#originY rotGt2, 1000.0, 1.0e~12)
        andalso approx (#rotX rotGt2, 0.4, 1.0e~12)
        andalso approx (#rotY rotGt2, ~0.2, 1.0e~12)
        andalso approx (rcx, 500.0 + 1.0 + 0.2, 1.0e~12)
        andalso approx (rcy, 1000.0 - 0.1 - 1.5, 1.0e~12));
      check ("World file disk roundtrip",
        approx (#pixelHeight rotFile, ~3.0, 1.0e~12));
      check ("worldFileExtension & companionWorldFile",
        AG.worldFileExtension "a.tif" = ".tfw"
        andalso AG.worldFileExtension "b.png" = ".pgw"
        andalso AG.worldFileExtension "c.jpeg" = ".jgw"
        andalso AG.worldFileExtension "d.img" = ".wld"
        andalso AG.companionWorldFile "/tmp/tile.tif" = "/tmp/tile.tfw");
      raises ("World file rejects wrong line count",
        isErr E.FormatError, fn () => AG.parseWorldFile "1.0\n0.0\n0.0\n")
    end

  fun testSrtmHgt () =
    let
      (* 1. Filename parser *)
      val p1 = AG.parseHgtTileName "/data/srtm/N37W122.hgt"
      val p2 = AG.parseHgtTileName "s12e045.HGT"
      val pBad = AG.parseHgtTileName "invalid.hgt"

      (* 2. Synthetic 5x5 SRTM tile roundtrip *)
      val n = 5
      val d = 1.0 / Real.fromInt (n - 1)
      val gt = GR.northUpGeotransform {
        originX = ~122.0 - 0.5 * d,
        originY = 38.0 + 0.5 * d,
        pixelWidth = d,
        pixelHeightAbs = d
      }
      val synth = GR.tabulate {
        width = n, height = n, bandCount = 1, bandType = GR.S16,
        geotransform = gt, crs = SOME Crs.wgs84, noData = SOME AG.srtmVoidValue
      } (fn (_, c, r) =>
        if c = 2 andalso r = 2 then AG.srtmVoidValue
        else Real.fromInt (100 + r * 50 - c * 10))
      val hgtBytes = AG.writeHgt synth
      val dec = AG.readHgtWith {
        limits = GR.defaultLimits, swLatDeg = 37.0, swLonDeg = ~122.0, size = SOME n
      } hgtBytes
      val decGt = GR.geotransform dec
      val (swLon, swLat) = GR.pixelCenterToWorld decGt (0, n - 1)
      val (neLon, neLat) = GR.pixelCenterToWorld decGt (n - 1, 0)

      (* 3. Standard SRTM-3 1201x1201 tile roundtrip via filename inference *)
      val srtm3 = AG.srtm3Size
      val arr3 = Word8Array.array (2 * srtm3 * srtm3, 0w0)
      val () = Binary.setI16BE (arr3, 0, 1234)
      val () = Binary.setI16BE (arr3, 2 * (srtm3 * (srtm3 - 1) + (srtm3 - 1)), ~32768)
      val bytes3 = Word8Array.vector arr3
      val tmpBase = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove tmpBase handle _ => ()
      val tmpDir = tmpBase ^ ".hgt_dir"
      val () = FileIo.mkdirs tmpDir
      val hgtPath = OS.Path.joinDirFile {dir = tmpDir, file = "N37W122.hgt"}
      val () = FileIo.writeBytes (hgtPath, bytes3)
      val dec3 = AG.readHgtFile hgtPath
      val () = FileIo.removeTree tmpDir
    in
      check ("parseHgtTileName",
        p1 = SOME {latDeg = 37, lonDeg = ~122}
        andalso p2 = SOME {latDeg = ~12, lonDeg = 45}
        andalso pBad = NONE);
      check ("synthetic SRTM .hgt roundtrip values and void -32768",
        GR.width dec = 5 andalso GR.height dec = 5
        andalso approx (GR.getSample (dec, 0, 1, 3), 240.0, 1.0e~12)
        andalso GR.isNoData (dec, 0, 2, 2));
      check ("synthetic SRTM .hgt SW & NE pixel-center georeferencing",
        approx (swLon, ~122.0, 1.0e~12) andalso approx (swLat, 37.0, 1.0e~12)
        andalso approx (neLon, ~121.0, 1.0e~12) andalso approx (neLat, 38.0, 1.0e~12));
      check ("SRTM-3 1201x1201 readHgtFile & filename coordinate inference",
        GR.width dec3 = 1201 andalso GR.height dec3 = 1201
        andalso approx (GR.getSample (dec3, 0, 0, 0), 1234.0, 1.0e~12)
        andalso GR.isNoData (dec3, 0, 1200, 1200)
        andalso approx (#originX (GR.geotransform dec3), ~122.0 - 0.5 / 1200.0, 1.0e~12));
      raises ("non-standard .hgt byte length rejected by readHgt",
        isErr E.FormatError, fn () =>
          AG.readHgt {bytes = hgtBytes, swLatDeg = 37.0, swLonDeg = ~122.0});
      raises ("SRTM-3 rejected under strictLimits",
        isErr E.LimitExceeded, fn () =>
          AG.readHgtWith {
            limits = GR.strictLimits, swLatDeg = 37.0, swLonDeg = ~122.0, size = NONE
          } bytes3)
    end

  fun testHardeningAndStrictParsing () =
    let
      val overflowAsc =
        "NCOLS 999999999999999999999999999999\nNROWS 2\nXLLCORNER 0\nYLLCORNER 0\nCELLSIZE 1\n1 2\n"
      val tildeAsc =
        "NCOLS 2\nNROWS 1\nXLLCORNER 0\nYLLCORNER 0\nCELLSIZE 1\n~5 10\n"
      val dotExpAsc =
        "NCOLS 2\nNROWS 1\nXLLCORNER 0\nYLLCORNER 0\nCELLSIZE 1\n1.e5 10\n"
      val rNanNd = GR.tabulate {
        width = 2, height = 2, bandCount = 1, bandType = GR.F64,
        geotransform = GR.northUpGeotransform {
          originX = 0.0, originY = 2.0, pixelWidth = 1.0, pixelHeightAbs = 1.0
        },
        crs = NONE, noData = SOME (0.0 / 0.0)
      } (fn (_, x, y) =>
        if x = 0 andalso y = 0 then 0.0 / 0.0
        else if x = 1 andalso y = 0 then Real.posInf
        else if x = 0 andalso y = 1 then 1.0e~18
        else 42.0)
      val ascOut = AG.writeAsc rNanNd
      val rBack = AG.readAsc ascOut

      (* Extreme float values in writeHgt must clamp without raising Overflow *)
      val rExtreme = GR.tabulate {
        width = 2, height = 2, bandCount = 1, bandType = GR.F64,
        geotransform = GR.identityGeotransform, crs = SOME Crs.wgs84, noData = SOME ~9999.0
      } (fn (_, x, y) =>
        if x = 0 andalso y = 0 then 1.0e20
        else if x = 1 andalso y = 0 then ~1.0e20
        else if x = 0 andalso y = 1 then Real.posInf
        else 500.0)
      val hgtExtreme = AG.writeHgt rExtreme
      val decExtreme = AG.readHgtWith {
        limits = GR.defaultLimits, swLatDeg = 0.0, swLonDeg = 0.0, size = SOME 2
      } hgtExtreme
    in
      raises ("ASCII Grid huge NCOLS raises LimitExceeded without Overflow",
        isErr E.LimitExceeded, fn () => AG.readAsc overflowAsc);
      raises ("ASCII Grid rejects SML tilde minus sign",
        isErr E.FormatError, fn () => AG.readAsc tildeAsc);
      raises ("ASCII Grid rejects non-strict '1.e5' token",
        isErr E.FormatError, fn () => AG.readAsc dotExpAsc);
      raises ("World file rejects non-strict '1.e5'",
        isErr E.FormatError, fn () => AG.parseWorldFile "1.e5\n0\n0\n-1\n0\n0\n");
      raises ("World file rejects SML tilde '~1.0'",
        isErr E.FormatError, fn () => AG.parseWorldFile "1\n0\n0\n~1.0\n0\n0\n");
      check ("writeAsc handles NaN NoData, Inf cell, and preserves 1e-18",
        GR.isNoData (rBack, 0, 0, 0)
        andalso GR.isNoData (rBack, 0, 1, 0)
        andalso Real.abs (GR.getSample (rBack, 0, 0, 1) - 1.0e~18) < 1.0e~30
        andalso approx (GR.getSample (rBack, 0, 1, 1), 42.0, 1.0e~12));
      check ("writeHgt clamps 1e20/-1e20 to +/-32767 and maps Inf to void -32768",
        Real.== (GR.getSample (decExtreme, 0, 0, 0), 32767.0)
        andalso Real.== (GR.getSample (decExtreme, 0, 1, 0), ~32767.0)
        andalso GR.isNoData (decExtreme, 0, 0, 1)
        andalso Real.== (GR.getSample (decExtreme, 0, 1, 1), 500.0))
    end

  val tests =
    Test.describe "gis/raster/ascii_hgt"
      [Test.it "ascii-grid" testAsciiGrid,
       Test.it "world-files" testWorldFiles,
       Test.it "srtm-hgt" testSrtmHgt,
       Test.it "hardening-and-strict-parsing" testHardeningAndStrictParsing]
end

structure GisRasterAsciiHgtTestsMain =
  Main (struct val name = "gis/raster/ascii_hgt" val tests = GisRasterAsciiHgtTests.tests end)
val () = GisRasterAsciiHgtTestsMain.main ()
