(* Standalone Rune-only example: Publication VizFigure cartographic dashboard
   (Fisher-Jenks choropleth + DEM hillshade GeoMap paired with a Plot elevation
   profile and a GraphViz watershed DAG) PLUS a rotating Orthographic globe APNG
   rendered via GeoAnim -> DrawRaster -> Png.encodeAnimation.
   Supports optional --out DIR and -h/--help. *)
structure CartographyDashboardAndGlobeExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("cartography_dashboard_and_globe failed: " ^ msg)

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

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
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

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun runExample (outOpt : string option) : unit =
    let
      val book = FontBook.default ()

      (* 1. Convert GeoWorld.syntheticDem into GeoRaster.t and compute hillshade + transect *)
      val demGrid = GeoWorld.syntheticDem
      val gw = #width demGrid
      val gh = #height demGrid
      val dLon = #dLonDeg demGrid
      val dLat = #dLatDeg demGrid
      val lonMin = #lonMinDeg demGrid
      val latMin = #latMinDeg demGrid
      val latMax = latMin + Real.fromInt gh * dLat
      val gtDem = GeoRaster.northUpGeotransform {
        originX = lonMin,
        originY = latMax,
        pixelWidth = dLon,
        pixelHeightAbs = dLat
      }
      val demRaster = GeoRaster.tabulate {
        width = gw,
        height = gh,
        bandCount = 1,
        bandType = GeoRaster.F32,
        geotransform = gtDem,
        crs = SOME Crs.crs84,
        noData = NONE
      } (fn (_, col, row) =>
        let
          val srcRow = (gh - 1) - row
          val idx = srcRow * gw + col
        in
          Vector.sub (#elevationsMeters demGrid, idx)
        end)

      val hillR = RasterDem.hillshade {
        dem = demRaster, band = 0,
        azimuthDeg = 315.0, altitudeDeg = 45.0, zFactor = 1.0, scale = 111320.0
      }
      val hillU8 = GeoRaster.tabulate {
        width = gw, height = gh, bandCount = 1, bandType = GeoRaster.U8,
        geotransform = gtDem, crs = SOME Crs.crs84, noData = NONE
      } (fn (_, col, row) =>
        let val v = GeoRaster.getSample (hillR, 0, col, row)
        in Real.max (0.0, Real.min (255.0, v)) end)
      val hillImg = GeoRaster.toImage hillU8

      (* 2. Map panel: Fisher-Jenks choropleth + hillshade overlay + map furniture *)
      val countryRows = Vector.fromList GeoWorld.worldCountries
      val mapPanel =
        GeoMap.withTheme VizTheme.publication (
          GeoMap.withTitle "Regional Choropleth & Hillshade" (
            GeoMap.withSubtitle "Fisher-Jenks (k=4) + Synthetic Alpine DEM" (
              GeoMap.withSize (340.0, 260.0) (
                GeoMap.withCrs (Crs.fromEpsg 8857) (
                  GeoMap.withExtent {minX = ~14.0, minY = 34.0, maxX = 28.0, maxY = 58.0} (
                    GeoMap.withNorthArrow GeoMap.defaultNorthArrowOptions (
                      GeoMap.withScaleBar GeoMap.defaultScaleBarOptions (
                        GeoMap.withGraticule GeoMap.defaultGraticuleOptions (
                          GeoMap.addRasterOverlay {
                            id = "hillshade",
                            image = hillImg,
                            bounds = GeoRaster.bounds demRaster,
                            crs = SOME Crs.crs84,
                            opacity = 0.35
                          } (
                            GeoMapStat.choroplethBy {
                              layerId = "gdp",
                              featureId = #iso3,
                              geometry = #geometry,
                              value = fn c => SOME (#gdpPerCapitaK c),
                              method = GeoMapStat.ClassJenks,
                              numClasses = 4,
                              colormap = ColorPalette.viridis,
                              noDataColor = NONE,
                              noDataLabel = NONE,
                              legendTitle = SOME "GDP/cap ($k)",
                              precision = SOME 0,
                              stroke = SOME Color.white,
                              strokeWidthPt = 0.5
                            } countryRows GeoMap.empty))))))))))

      (* 3. Plot panel: DEM elevation transect along latitude 45 N *)
      val transect = GeoGeom.lineString (Vector.fromList [
        GeoGeom.xy (lonMin + 0.5, 45.0),
        GeoGeom.xy (lonMin + Real.fromInt gw * dLon - 0.5, 45.0)
      ])
      val profSamples = RasterOps.sampleProfile {
        raster = demRaster, band = 0, line = transect, stepDist = 0.5, bilinear = true
      }
      val profPts = Vector.fromList (
        Vector.foldr (fn (s, acc) =>
          case #value s of
            SOME elev => (#x (#coord s), elev) :: acc
          | NONE => acc) [] profSamples)
      val () = need (Vector.length profPts >= 10, "expected >= 10 elevation profile points")

      val profilePlot =
        Plot.withSizePt (250.0, 125.0) (
          Plot.withTitle "45 N Elevation Profile" (
            Plot.withXLabel "Longitude (deg)" (
              Plot.withYLabel "Elevation (m)" (
                Plot.plot2d [
                  Plot.withColor (Vector.sub (ColorPalette.okabeIto, 4)) (
                    Plot.withLineWidth 1.6 (Plot.line profPts))
                ]))))

      (* 4. GraphViz panel: D8 watershed drainage hierarchy DAG *)
      val wshedGraph = Graph.fromEdges Graph.Directed {
        nodes = ["Ridge W", "Ridge E", "Confluence", "Canyon", "Basin Out"],
        edges = [(0, 2, "0.6 m3/s"), (1, 2, "0.5 m3/s"), (2, 3, "1.1 m3/s"), (3, 4, "1.3 m3/s")]
      }
      val wshedDiag =
        GraphViz.withTheme GraphTheme.publication (
          GraphViz.withTitle "Watershed Drainage DAG" (
            GraphViz.withSizePt (250.0, 125.0) (
              GraphViz.withLayout (GraphViz.LayoutLayered GraphLayered.defaultOptions) (
                GraphViz.withNodeLabel (fn (_, lbl) => SOME lbl) (
                  GraphViz.withEdgeLabel (fn (_, lbl) => SOME lbl) (
                    GraphViz.diagram wshedGraph))))))

      (* 5. Compose heterogeneous VizFigure dashboard (GeoMap + Plot + GraphViz) *)
      val dashFig =
        VizFigure.withTheme VizTheme.publication (
          VizFigure.withTitle "Geospatial Terrain & Watershed Dashboard" (
            VizFigure.row 12.0 [
              VizFigure.single (GeoMap.toPanel mapPanel),
              VizFigure.col 10.0 [
                VizFigure.single (Plot.toPanel profilePlot),
                VizFigure.single (GraphViz.toPanel wshedDiag)
              ]
            ]))
      val compiledDash = VizFigure.compile book dashFig
      val mapPanels = GeoMap.extractPanels compiledDash
      val plotCf = Plot.compile book dashFig
      val gvPanels = GraphViz.extractPanels compiledDash
      val () = need (List.length mapPanels = 1 andalso
                     Vector.length (#panels2d plotCf) = 1 andalso
                     List.length gvPanels = 1,
                     "expected 1 GeoMap, 1 Plot, and 1 GraphViz panel in dashboard")

      val dashScene = #scene compiledDash
      val dashSvgDoc = SvgDraw.fromDraw (uniqueSvgTagIds dashScene)
      val dashSvgDiags = SvgValidate.validate Svg.Svg2 dashSvgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 dashSvgDoc andalso List.null dashSvgDiags,
                     "dashboard SVG 2 validation failed")
      val dashSvgText = Svg.toString dashSvgDoc
      val dashImg = VizFigure.toImage (book, {dpi = 72.0, supersample = 1}) dashFig
      val dashPngBytes = Png.encode dashImg

      (* 6. Rotating Orthographic Globe APNG via GeoAnim -> DrawRaster -> Png.encodeAnimation *)
      val orthoCrs = Crs.fromProjString "+proj=ortho +lat_0=20 +lon_0=0 +datum=WGS84 +units=m +no_defs"
      val globeBase =
        GeoMap.withLegend GeoMap.LegendNone (
          GeoMap.withSize (160.0, 160.0) (
            GeoMap.withCrs orthoCrs (
              GeoMap.withGraticule GeoMap.defaultGraticuleOptions (
                GeoMap.addSpherePolygons {
                  id = "land",
                  features = [{id = "world", polygon = GeoWorld.worldSphere, style = NONE}],
                  defaultStyle = {
                    fill = SOME (Color.fromRgb8 (72, 138, 108)),
                    stroke = SOME (Color.fromRgb8 (35, 65, 52)),
                    strokeWidthPt = 0.5,
                    dash = []
                  }
                } GeoMap.empty))))

      val cm0 = GeoMap.compile (GeoMap.withGlobeRotation {lon0Deg = ~20.0, lat0Deg = 20.0, rollDeg = 0.0} globeBase)
      val cm1 = GeoMap.compile (GeoMap.withGlobeRotation {lon0Deg = 0.0, lat0Deg = 20.0, rollDeg = 0.0} globeBase)
      val dirtyRects = GeoAnim.dirtyRectsPx {dpi = 72.0, padPt = 2.0} (cm0, cm1)
      val () = need (not (List.null dirtyRects), "expected non-empty dirtyRectsPx on rotated globe")

      val globeScenes = GeoAnim.rotateGlobeFrames {
        frames = 6,
        startLonDeg = ~30.0,
        endLonDeg = 70.0,
        startLatDeg = 20.0,
        endLatDeg = 20.0,
        startRollDeg = 0.0,
        endRollDeg = 0.0,
        easing = GeoAnim.EaseInOutSine,
        baseMap = globeBase
      }
      val numFrames = Vector.length globeScenes
      val () = need (numFrames = 6, "expected 6 globe animation frames")

      val glyphCache = FontRaster.createCache {maxEntries = 128, maxBytes = 262144}
      val rasterOpts : DrawRaster.options = {
        dpi = 72.0,
        tolerancePx = 0.15,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val rasterFrames = Vector.map (fn sc =>
        DrawRaster.rasterizeWithCache (glyphCache, rasterOpts) sc) globeScenes
      val apngInput = Vector.map (fn img => {
        delayNum = 1, delayDen = 8, image = img
      }) rasterFrames
      val apngBytes = Png.encodeAnimation Png.defaultEncodeOptions {
        numPlays = 0,
        trimSubRects = true,
        frames = apngInput
      }
      val apngDoc = Png.decodeDocument apngBytes
      val coalesced = Png.coalesceAnimation apngDoc
      val () = need (Vector.length coalesced = numFrames, "APNG coalesced frame count mismatch")
      val () =
        Vector.appi (fn (i, {image = recon, ...}) =>
          let val diff = ImageConvert.maxChannelDiff (Vector.sub (rasterFrames, i), recon)
          in need (diff = 0, "APNG frame reconstruction diff > 0") end) coalesced

      val (svgSz, pngSz, apngSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "gis_dashboard.svg")
            val pPng = OS.Path.concat (dir, "gis_dashboard.png")
            val pApng = OS.Path.concat (dir, "ortho_globe.apng")
            val () = writeText (pSvg, dashSvgText)
            val () = writeBytes (pPng, dashPngBytes)
            val () = writeBytes (pApng, apngBytes)
          in
            (Position.toInt (OS.FileSys.fileSize pSvg),
             Position.toInt (OS.FileSys.fileSize pPng),
             Position.toInt (OS.FileSys.fileSize pApng))
          end)
    in
      print "Cartography Dashboard & Orthographic Globe APNG Example\n";
      print ("  dashboard: scene=" ^ fmt2 (#widthPt dashScene) ^ "x" ^ fmt2 (#heightPt dashScene) ^ "pt" ^
             " panels=(map=1,plot=1,graphviz=1)" ^
             " svg2Bytes=" ^ Int.toString svgSz ^ " pngBytes=" ^ Int.toString pngSz ^ "\n");
      print ("  orthoGlobeApng: frames=" ^ Int.toString numFrames ^
             " dirtyRects=" ^ Int.toString (List.length dirtyRects) ^
             " apngBytes=" ^ Int.toString apngSz ^ " maxChannelDiff=0\n");
      case outOpt of
        NONE => ()
      | SOME d => print ("  saved: " ^ d ^ " (gis_dashboard.{svg,png}, ortho_globe.apng)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: cartography_dashboard_and_globe [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CartographyDashboardAndGlobeExample.main ()
