(* Standalone Rune-only example: Cloud-Optimized GeoTIFF (COG) creation and
   validation, O(1) windowed reading, CRS warping, ASCII Grid / World file
   round-trips, DEM hillshade, Marching Squares contours, viewshed, D8
   watersheds, and zonal statistics.
   Supports optional --out DIR and -h/--help. *)
structure CogDemTerrainAndHydrologyExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("cog_dem_terrain_and_hydrology failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Synthetic 48x48 alpine valley DEM in UTM 32N (EPSG:32632, 30 m pixels) *)
        val utm32 = Crs.utmWgs84 (32, true)
        val gtUtm = GeoRaster.northUpGeotransform {
          originX = 500000.0,
          originY = 5101440.0,
          pixelWidth = 30.0,
          pixelHeightAbs = 30.0
        }
        val dem = GeoRaster.tabulate {
          width = 48,
          height = 48,
          bandCount = 1,
          bandType = GeoRaster.F32,
          geotransform = gtUtm,
          crs = SOME utm32,
          noData = SOME ~9999.0
        } (fn (_, col, row) =>
          let
            val x = Real.fromInt col
            val y = Real.fromInt row
            (* Twin peaks + central valley draining south (increasing row) + small pit at (24, 14) *)
            val peakW = 650.0 * Math.exp (~((x - 14.0) * (x - 14.0) + (y - 16.0) * (y - 16.0)) / 90.0)
            val peakE = 520.0 * Math.exp (~((x - 34.0) * (x - 34.0) + (y - 18.0) * (y - 18.0)) / 100.0)
            val valley = 180.0 + 4.5 * Real.abs (x - 24.0) + 3.0 * (47.0 - y)
            val baseElev = valley + peakW + peakE
          in
            if col = 24 andalso row = 14 then baseElev - 120.0 else baseElev
          end)

        (* 2. Write 16x16-tiled Cloud-Optimized GeoTIFF (COG) & validate layout *)
        val cogPath = OS.Path.concat (dir, "alpine_dem_cog.tif")
        val cogOpts : GeoTiff.write_options = {
          byteOrder = Tiff.LittleEndian,
          bigTiff = false,
          compression = Tiff.Deflate,
          predictor = Tiff.PredFloatingPoint,
          tileWidth = 16,
          tileHeight = 16,
          rasterType = GeoTiff.PixelIsArea,
          overviewFactors = [2, 4],
          gdalMetadata = SOME "<GDALMetadata><Item name=\"UNIT\">m</Item></GDALMetadata>",
          rpc = NONE
        }
        val cogBytes = GeoTiff.writeCogWith cogOpts dem
        val () = writeBytes (cogPath, cogBytes)
        val report = GeoTiff.validateCogFile cogPath
        val () = need (#isValid report andalso #isTiled report andalso
                       #hasOverviews report andalso #ifdsBeforeData report,
                       "COG validation failed")

        (* 3. O(1) windowed reading via GeoTiff.openReader *)
        val reader = GeoTiff.openReader cogPath
        val meta = GeoTiff.readerMetadata reader
        val () = need (#width meta = 48 andalso #height meta = 48 andalso #overviewCount meta = 2,
                       "COG metadata mismatch")
        val winRect : Image.rect = {x = 16, y = 16, width = 16, height = 16}
        val winPix = GeoTiff.readWindowPixels (reader, 0, winRect)
        val () = need (GeoRaster.width winPix = 16 andalso GeoRaster.height winPix = 16 andalso
                       Real.abs (GeoRaster.getSample (winPix, 0, 2, 3) -
                                 GeoRaster.getSample (dem, 0, 18, 19)) < 1.0e~4,
                       "COG pixel window read mismatch")
        val winBbox : GeoGeom.bbox = {
          minX = 500480.0, minY = 5100480.0,
          maxX = 500960.0, maxY = 5100960.0
        }
        val winWorld = GeoTiff.readWindowBbox (reader, winBbox)
        val winOverview = GeoTiff.readWindowBboxAtResolution (reader, winBbox,
          SOME {targetPixelWidth = 60.0, targetPixelHeight = 60.0})
        val () = GeoTiff.closeReader reader
        val () = need (GeoRaster.width winWorld > 0 andalso GeoRaster.width winOverview < GeoRaster.width winWorld,
                       "COG overview resolution selection mismatch")

        (* 4. ASCII Grid & ESRI World file round-trip *)
        val ascText = AsciiGrid.writeAsc dem
        val ascBack = AsciiGrid.readAsc ascText
        val () = need (GeoRaster.width ascBack = 48 andalso GeoRaster.height ascBack = 48,
                       "ASCII Grid round-trip mismatch")
        val wldText = AsciiGrid.formatWorldFile gtUtm
        val gtBack = AsciiGrid.parseWorldFile wldText
        val () = need (Real.abs (#originX gtBack - #originX gtUtm) < 1.0e~9,
                       "World file round-trip mismatch")

        (* 5. CRS warping (UTM 32N -> Web Mercator EPSG:3857) *)
        val warped = RasterWarp.warpToCrs {
          src = dem,
          dstCrs = Crs.webMercator,
          targetRes = NONE,
          resample = RasterWarp.Bilinear,
          dstBandType = NONE,
          gridProvider = NONE
        }
        val () = need (GeoRaster.width warped > 0 andalso GeoRaster.height warped > 0,
                       "RasterWarp.warpToCrs produced empty raster")

        (* 6. Terrain morphometry: slope, hillshade, contours, viewshed *)
        val slopeR = RasterDem.slope {
          dem = dem, band = 0, method = RasterDem.Horn, unit = RasterDem.Degrees, zFactor = 1.0
        }
        val hillR = RasterDem.hillshade {
          dem = dem, band = 0, azimuthDeg = 315.0, altitudeDeg = 45.0, zFactor = 1.0, scale = 1.0
        }
        val contourLines = RasterDem.contours {
          dem = dem, band = 0, interval = 100.0, base = 200.0
        }
        val () = need (List.length contourLines >= 3, "expected >= 3 elevation contour levels")

        val (obsX, obsY) = GeoRaster.pixelCenterToWorld gtUtm (14, 16)
        val viewR = RasterDem.viewshed {
          dem = dem,
          band = 0,
          observerX = obsX,
          observerY = obsY,
          observerHeight = 15.0,
          targetHeight = 2.0,
          maxRadius = NONE,
          earthCurvature = true,
          refractionCoeff = 0.13
        }
        val () = need (Real.== (GeoRaster.getSample (viewR, 0, 14, 16), 1.0),
                       "observer cell must be visible in viewshed")

        (* 7. D8 Hydrology: Priority-Flood fillSinks -> flowDirection -> flowAccumulation -> watersheds *)
        val filled = RasterDem.fillSinks {dem = dem, band = 0}
        val () = need (GeoRaster.getSample (filled, 0, 24, 14) > GeoRaster.getSample (dem, 0, 24, 14),
                       "fillSinks did not raise interior pit")
        val fdir = RasterDem.flowDirection {dem = filled, band = 0}
        val facc = RasterDem.flowAccumulation {flowDir = fdir}
        val streams = RasterDem.extractStreams {
          flowAccum = facc, flowDir = fdir, threshold = 25.0
        }
        val () = need (not (GeoGeom.isEmpty streams), "expected extracted D8 stream reaches")

        val (pwx, pwy) = GeoRaster.pixelCenterToWorld gtUtm (20, 46)
        val (pex, pey) = GeoRaster.pixelCenterToWorld gtUtm (28, 46)
        val wshed = RasterDem.watersheds {
          flowDir = fdir,
          pourPoints = [(1, GeoGeom.xy (pwx, pwy)), (2, GeoGeom.xy (pex, pey))]
        }
        val wshedPolys = RasterOps.polygonize {
          raster = wshed, band = 0, eightConnected = false, maskNoData = true
        }
        val zones = List.map (fn (idReal, g) => (Real.round idReal, g)) wshedPolys
        val zStats = RasterOps.zonalStats {
          raster = slopeR, band = 0, zones = zones
        }
        val () = need (not (List.null zStats), "expected non-empty watershed zonalStats")

        val (x0, y0) = GeoRaster.pixelCenterToWorld gtUtm (4, 16)
        val (x1, y1) = GeoRaster.pixelCenterToWorld gtUtm (44, 18)
        val transect = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (x0, y0), GeoGeom.xy (x1, y1)])
        val profile = RasterOps.sampleProfile {
          raster = dem, band = 0, line = transect, stepDist = 60.0, bilinear = true
        }
        val () = need (Vector.length profile >= 10, "expected >= 10 elevation profile samples")
      in
        print "COG, DEM Terrain & D8 Hydrology Example\n";
        print ("  COG: bytes=" ^ Int.toString (Word8Vector.length cogBytes) ^
               " pages=" ^ Int.toString (#pageCount report) ^
               " winFull=" ^ Int.toString (GeoRaster.width winWorld) ^ "x" ^ Int.toString (GeoRaster.height winWorld) ^
               " winOv=" ^ Int.toString (GeoRaster.width winOverview) ^ "x" ^ Int.toString (GeoRaster.height winOverview) ^ "\n");
        print ("  Warp: epsg3857=" ^ Int.toString (GeoRaster.width warped) ^ "x" ^ Int.toString (GeoRaster.height warped) ^
               " hillshadeCenter=" ^ fmt2 (GeoRaster.getSample (hillR, 0, 24, 24)) ^ "\n");
        print ("  Terrain: contours=" ^ Int.toString (List.length contourLines) ^
               " streams=" ^ Int.toString (GeoGeom.partCount streams) ^
               " profileSamples=" ^ Int.toString (Vector.length profile) ^ "\n");
        print ("  Hydrology: basins=" ^ Int.toString (List.length zStats) ^
               " basin1MeanSlope=" ^ fmt2 (#mean (#2 (hd zStats))) ^ "deg\n");
        case outOpt of
          NONE => ()
        | SOME d => print ("  saved: " ^ d ^ " (alpine_dem_cog.tif)\n")
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: cog_dem_terrain_and_hydrology [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CogDemTerrainAndHydrologyExample.main ()
