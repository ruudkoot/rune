(* libraries: test/unit color geom2d font image draw viz gis gis/viz *)
(* Unit tests for all GeoMap layers and styling: bubbles, dot-density, H3 cells,
   S2 cells, isolines, geodesic arcs with DrawArrow, cross-projection raster
   overlays, polygon/path/point labels, and inset locators (docs/plans/lib/gis.md, M18). *)
structure GisVizLayersTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure G2 = Geom2d
  structure C = Crs
  structure W = GeoWorld
  structure GM = GeoMap

  fun testBubblesDotDensityH3S2 () =
    let
      val sq = Wkt.fromString "POLYGON ((-10 35, 20 35, 20 55, -10 55, -10 35))"
      val h3Center = H3.latLngToCell ({latDeg = 48.85, lonDeg = 2.35}, 2)
      val h3Disk = H3.gridDisk (h3Center, 1)
      val h3List = Vector.foldri (fn (i, c, acc) => {cell = c, value = Real.fromInt (i + 1)} :: acc) [] h3Disk

      val s2Base = S2Cell.parentAt (3, S2Cell.fromLonLatDeg (5.0, 45.0))
      val s2Nbrs = S2Cell.edgeNeighbors s2Base
      val s2List = Vector.foldri (fn (i, c, acc) => {cell = c, value = Real.fromInt (i + 1)} :: acc)
                     [{cell = s2Base, value = 5.0}] s2Nbrs

      val base = GM.withExtent {minX = ~15.0, minY = 30.0, maxX = 25.0, maxY = 60.0}
                   (GM.withSize (400.0, 260.0) GM.empty)

      val mDotsA = GM.addDotDensity {
        id = "dots",
        features = [{id = "eu", geometry = sq, count = 40}],
        dotRadiusPt = 1.4,
        color = Color.fromRgb8 (190, 50, 40),
        seed = 0w101
      } base
      val mDotsB = GM.addDotDensity {
        id = "dots",
        features = [{id = "eu", geometry = sq, count = 40}],
        dotRadiusPt = 1.4,
        color = Color.fromRgb8 (190, 50, 40),
        seed = 0w101
      } base
      val mDotsC = GM.addDotDensity {
        id = "dots",
        features = [{id = "eu", geometry = sq, count = 40}],
        dotRadiusPt = 1.4,
        color = Color.fromRgb8 (190, 50, 40),
        seed = 0w202
      } base

      val cmA = GM.compile mDotsA
      val cmB = GM.compile mDotsB
      val cmC = GM.compile mDotsC
      val snapsA = GM.featureSnapshots cmA
      val snapsB = GM.featureSnapshots cmB
      val snapsC = GM.featureSnapshots cmC

      val mCombined =
        GM.addH3Cells {
          id = "h3",
          cells = h3List,
          colorScale = VizScale.Sequential ColorPalette.viridis,
          domain = (1.0, 7.0),
          stroke = SOME Color.white,
          strokeWidthPt = 0.5,
          legendTitle = SOME "H3"
        } (GM.addS2Cells {
          id = "s2",
          cells = s2List,
          colorScale = VizScale.Sequential ColorPalette.plasma,
          domain = (1.0, 5.0),
          stroke = SOME Color.white,
          strokeWidthPt = 0.5,
          legendTitle = NONE
        } (GM.addBubbles {
          id = "bubbles",
          features = List.map (fn c => {id = #name c, lonLat = (#lonDeg c, #latDeg c), value = #populationM c}) W.majorCities,
          sizeScale = VizScale.AreaLinear,
          domain = (1.0, 40.0),
          radiusRangePt = (2.0, 10.0),
          fill = Color.withAlpha 0.45 (Color.fromRgb8 (30, 100, 180)),
          stroke = Color.fromRgb8 (20, 60, 120),
          strokeWidthPt = 0.8,
          legendTitle = SOME "City Pop",
          legendValues = [5.0, 20.0, 40.0]
        } base))
      val img = GM.toImage {widthPx = 200, heightPx = 130} mCombined
    in
      check ("Dot density is deterministic for identical seed and varies with seed",
        List.length snapsA = 1
        andalso #hash (List.hd snapsA) = #hash (List.hd snapsB)
        andalso #hash (List.hd snapsA) <> #hash (List.hd snapsC));
      check ("H3, S2, and Bubbles layers compile and rasterize cleanly",
        Image.width img = 200 andalso Image.height img = 130
        andalso List.length (GM.featureSnapshots (GM.compile mCombined)) >= 12)
    end

  fun testIsolinesArcsRasterLabelsInset () =
    let
      val dem = W.syntheticDem
      val w = #width dem
      val h = #height dem
      val elevImg = Image.tabulate {
        width = w, height = h,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated
      } (fn (px, py) =>
        let
          val row = h - 1 - py
          val z = Vector.sub (#elevationsMeters dem, row * w + px)
          val t = Real.min (1.0, Real.max (0.0, z / 3200.0))
          val col = ColorPalette.ramp ColorPalette.InterpOklab ColorPalette.viridis t
          val s = Color.toSrgb col
        in
          (#r s, #g s, #b s, 1.0)
        end)
      val demBounds : G.bbox = {
        minX = #lonMinDeg dem,
        minY = #latMinDeg dem,
        maxX = #lonMinDeg dem + Real.fromInt (w - 1) * #dLonDeg dem,
        maxY = #latMinDeg dem + Real.fromInt (h - 1) * #dLatDeg dem
      }

      val isoLine = G.lineString (Vector.fromList [G.xy (~5.0, 42.0), G.xy (5.0, 46.0), G.xy (15.0, 43.0)])
      val river = G.lineString (Vector.fromList [G.xy (8.0, 46.0), G.xy (7.5, 49.0), G.xy (5.0, 52.0)])
      val lcc = C.fromProjString "+proj=lcc +lat_1=40 +lat_2=50 +lat_0=45 +lon_0=5 +datum=WGS84 +units=m +no_defs"

      val insetGlobe = GM.addSpherePolygons {
        id = "globe",
        features = [{id = "w", polygon = W.worldSphere, style = NONE}],
        defaultStyle = {fill = SOME (Color.fromRgb8 (180, 195, 180)), stroke = NONE, strokeWidthPt = 0.4, dash = []}
      } (GM.withCrs (C.fromProjString "+proj=ortho +lat_0=45 +lon_0=5 +datum=WGS84 +units=m +no_defs") GM.empty)

      val m =
        GM.withInsetLocator {
          overlay = insetGlobe,
          rectFrac = {minX = 0.72, minY = 0.05, maxX = 0.96, maxY = 0.35},
          borderColor = SOME Color.black,
          borderWidthPt = 0.8
        } (GM.addPathLabels {
          id = "rivers",
          features = [{id = "rhine", text = "Rhine", geometry = river, style = NONE}],
          defaultStyle = NONE,
          align = FontLayout.AlignCenter,
          normalOffsetPt = 2.0,
          upright = true
        } (GM.addPolygonLabels {
          id = "ctryLbls",
          features = List.mapPartial (fn iso =>
            Option.map (fn c => {
              id = iso, text = #name c, geometry = #geometry c, priority = 2.0, style = NONE
            }) (W.countryByIso iso)) ["FRA", "DEU", "ITA"],
          tolerancePt = 1.0,
          defaultStyle = NONE,
          annealIterations = 60,
          seed = 0w11
        } (GM.addLabels {
          id = "cityLbls",
          features = [
            {id = "PAR", text = "Paris", lonLat = (2.35, 48.86), priority = 10.0, offsetPt = 3.0, style = NONE},
            {id = "LON", text = "London", lonLat = (~0.13, 51.51), priority = 9.0, offsetPt = 3.0, style = NONE}
          ],
          defaultStyle = NONE,
          annealIterations = 60,
          seed = 0w13
        } (GM.addGeodesicArcs {
          id = "arcs",
          arcs = [
            {id = "lon-par", fromLonLat = (~0.13, 51.51), toLonLat = (2.35, 48.86), value = SOME 5.0},
            {id = "tyo-nyc", fromLonLat = (139.69, 35.69), toLonLat = (~74.01, 40.71), value = SOME 9.0}
          ],
          colorScale = SOME (VizScale.Sequential ColorPalette.magma),
          domain = (0.0, 10.0),
          defaultColor = Color.black,
          widthPt = 1.3,
          arrow = SOME (DrawArrow.parseGraphvizSpec "normal"),
          arrowSizePt = 6.0,
          segments = 24
        } (GM.addIsolines {
          id = "iso",
          lines = [{id = "1000m", geometry = isoLine, value = 1000.0, label = SOME "1000 m"}],
          colorScale = VizScale.Sequential ColorPalette.viridis,
          domain = (0.0, 3000.0),
          widthPt = 1.0,
          showLabels = true
        } (GM.addRasterOverlay {
          id = "dem",
          image = elevImg,
          bounds = demBounds,
          crs = SOME C.crs84,
          opacity = 0.85
        } (GM.withTitle "Alpine Terrain & Network"
          (GM.withSubtitle "LCC Reprojected DEM"
            (GM.withPadding {top = 14.0, right = 14.0, bottom = 14.0, left = 14.0}
              (GM.withExtent demBounds
                (GM.withSize (400.0, 280.0) (GM.withCrs lcc GM.empty))))))))))))

      val cm = GM.compile m
      val sc = GM.scene cm
      val img = GM.toImage {widthPx = 200, heightPx = 140} m
    in
      check ("Reprojected DEM + isolines + geodesic arcs + labels + inset compile without errors",
        Real.== (#widthPt sc, 400.0)
        andalso Real.== (#heightPt sc, 280.0)
        andalso List.length (GM.featureSnapshots cm) >= 6);
      check ("Composite raster + vector map rasterizes via DrawRaster",
        Image.width img = 200 andalso Image.height img = 140)
    end

  fun testHardeningRegressions () =
    let
      val nan = 0.0 / 0.0
      fun isErr code (E.GisError {code = c, ...}) = c = code
        | isErr _ _ = false
      val tinyImg = Image.tabulate {
        width = 4, height = 4,
        layout = Image.Rgba8,
        colorSpace = Image.SRgb,
        alpha = Image.Unassociated
      } (fn _ => (0.2, 0.4, 0.8, 1.0))
      val sq = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))"
      val lcc = C.fromProjString "+proj=lcc +lat_1=40 +lat_2=50 +lat_0=45 +lon_0=5 +datum=WGS84 +units=m +no_defs"
      val mDegRaster =
        GM.addRasterOverlay {
          id = "zeroW", image = tinyImg,
          bounds = {minX = 5.0, minY = 40.0, maxX = 5.0, maxY = 50.0},
          crs = SOME C.crs84, opacity = 0.8
        } (GM.addRasterOverlay {
          id = "nanB", image = tinyImg,
          bounds = {minX = nan, minY = 40.0, maxX = 10.0, maxY = 50.0},
          crs = SOME C.crs84, opacity = nan
        } (GM.addPolygonLabels {
          id = "pl",
          features = [{id = "s", text = "Sq", geometry = sq, priority = 1.0, style = NONE}],
          tolerancePt = nan,
          defaultStyle = NONE,
          annealIterations = 10,
          seed = 0w1
        } (GM.addGeodesicArcs {
          id = "badArcs",
          arcs = [
            {id = "nanArc", fromLonLat = (nan, 10.0), toLonLat = (2.0, 48.0), value = SOME nan},
            {id = "okArc", fromLonLat = (0.0, 45.0), toLonLat = (10.0, 46.0), value = SOME nan}
          ],
          colorScale = SOME (VizScale.Sequential ColorPalette.viridis),
          domain = (0.0, 10.0),
          defaultColor = Color.black,
          widthPt = nan,
          arrow = SOME (DrawArrow.parseGraphvizSpec "normal"),
          arrowSizePt = nan,
          segments = 8
        } (GM.addBubbles {
          id = "badBub",
          features = [
            {id = "n1", lonLat = (5.0, 45.0), value = nan},
            {id = "n2", lonLat = (nan, 45.0), value = 5.0},
            {id = "ok", lonLat = (5.0, 46.0), value = 5.0}
          ],
          sizeScale = VizScale.AreaLinear,
          domain = (nan, nan),
          radiusRangePt = (2.0, 8.0),
          fill = Color.black,
          stroke = Color.white,
          strokeWidthPt = nan,
          legendTitle = SOME "Bub",
          legendValues = [nan, 5.0]
        } (GM.withSize (200.0, 140.0) (GM.withCrs lcc GM.empty))))))

      fun nestInset (0, m) = m
        | nestInset (k, m) =
            nestInset (k - 1, GM.withInsetLocator {
              overlay = m,
              rectFrac = {minX = 0.9, minY = nan, maxX = 0.2, maxY = 0.4},
              borderColor = SOME Color.black,
              borderWidthPt = nan
            } (GM.withSize (120.0, 80.0) GM.empty))
      val deepInset = nestInset (12, GM.withSize (120.0, 80.0) GM.empty)
      val scDeg = GM.toDraw mDegRaster
      val scInset = GM.toDraw deepInset
    in
      check ("Degenerate raster bounds and NaN layer fields compile cleanly",
        Real.== (#widthPt scDeg, 200.0));
      check ("Deeply nested inset locator (> 8) with inverted/NaN rectFrac terminates safely",
        Real.== (#widthPt scInset, 120.0));
      raises ("GeoMap.toImage rejects oversized pixel dimensions via IntInf cap",
        isErr E.InvalidGeometry, fn () =>
          GM.toImage {widthPx = 100000, heightPx = 100000} GM.empty)
    end

  val tests =
    Test.describe "gis/viz/layers"
      [Test.it "bubbles-dotdensity-h3-s2" testBubblesDotDensityH3S2,
       Test.it "isolines-arcs-raster-labels-inset" testIsolinesArcsRasterLabelsInset,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure GisVizLayersMain = Main (struct val name = "gis/viz/layers" val tests = GisVizLayersTests.tests end)
val () = GisVizLayersMain.main ()
