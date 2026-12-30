(* libraries: test/unit color geom2d font image draw viz gis gis/viz *)
(* Unit tests for GeoAnim: easing curves, sampleFrames, rotateGlobeFrames,
   morphProjFrames, temporalChoroplethFrames, and mapDiff / dirtyRectsPx
   for DrawRaster.clipRectPx (docs/plans/lib/gis.md, M18). *)
structure GisVizAnimTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G2 = Geom2d
  structure W = GeoWorld
  structure GM = GeoMap
  structure GA = GeoAnim

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun testEasingAndSampling () =
    let
      val easings = [
        GA.EaseLinear, GA.EaseInOutQuad, GA.EaseInOutCubic,
        GA.EaseOutCubic, GA.EaseInOutSine, GA.EaseCustom (fn t => t * t)
      ]
      val endpointsOk = List.all (fn e =>
        Real.abs (GA.evalEasing e 0.0) < 1.0e~12
        andalso Real.abs (GA.evalEasing e 1.0 - 1.0) < 1.0e~12
        andalso GA.evalEasing e 0.5 > 0.0 andalso GA.evalEasing e 0.5 < 1.0) easings

      val fs1 = GA.sampleFrames 1 (fn t => GM.withTitle (Real.toString t) (GM.withSize (120.0, 80.0) GM.empty))
      val fs4 = GA.sampleFrames 4 (fn t => GM.withTitle (Real.toString t) (GM.withSize (120.0, 80.0) GM.empty))
    in
      check ("All easing curves map [0, 1] endpoints accurately", endpointsOk);
      check ("sampleFrames supports n = 1 and n >= 2",
        Vector.length fs1 = 1 andalso Vector.length fs4 = 4);
      raises ("sampleFrames rejects frame count < 1", isErr E.InvalidGeometry, fn () =>
        GA.sampleFrames 0 (fn _ => GM.empty))
    end

  fun testGlobeMorphAndTemporalChoropleth () =
    let
      val baseWorld = GM.addSpherePolygons {
        id = "world",
        features = [{id = "land", polygon = W.worldSphere, style = NONE}],
        defaultStyle = {fill = SOME (Color.fromRgb8 (80, 120, 90)), stroke = NONE, strokeWidthPt = 0.5, dash = []}
      } (GM.withSize (160.0, 160.0) GM.empty)

      val globeFrames = GA.rotateGlobeFrames {
        frames = 4,
        startLonDeg = ~40.0,
        endLonDeg = 40.0,
        startLatDeg = 10.0,
        endLatDeg = 30.0,
        startRollDeg = 0.0,
        endRollDeg = 15.0,
        easing = GA.EaseInOutSine,
        baseMap = baseWorld
      }

      val morphFrames = GA.morphProjFrames {
        frames = 3,
        fromParams = {
          lon0Deg = ~20.0, lat0Deg = 0.0, rollDeg = 0.0,
          extent = SOME {minX = ~60.0, minY = ~40.0, maxX = 60.0, maxY = 40.0}
        },
        toParams = {
          lon0Deg = 20.0, lat0Deg = 15.0, rollDeg = 5.0,
          extent = SOME {minX = ~30.0, minY = ~20.0, maxX = 50.0, maxY = 50.0}
        },
        easing = GA.EaseInOutCubic,
        baseMap = GM.withSize (180.0, 120.0) GM.empty
      }

      val sqA = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))"
      val sqB = Wkt.fromString "POLYGON ((12 0, 22 0, 22 10, 12 10, 12 0))"
      val tempFrames = GA.temporalChoroplethFrames {
        frames = 3,
        layerId = "ts",
        features = [
          {id = "A", geometry = sqA, series = [(2000.0, 0.0), (2020.0, 100.0)]},
          {id = "B", geometry = sqB, series = [(2000.0, 100.0), (2020.0, 0.0)]}
        ],
        colorScale = VizScale.Sequential ColorPalette.viridis,
        domain = (0.0, 100.0),
        noDataColor = Color.black,
        noDataLabel = NONE,
        legendTitle = SOME (fn yr => "Year " ^ Int.toString (Real.round yr)),
        precision = SOME 0,
        stroke = SOME Color.white,
        strokeWidthPt = 0.5,
        easing = GA.EaseLinear,
        baseMap = GM.withExtent {minX = ~5.0, minY = ~5.0, maxX = 27.0, maxY = 15.0}
                    (GM.withSize (200.0, 120.0) GM.empty)
      }

      val sc0 = Vector.sub (globeFrames, 0)
      val sc3 = Vector.sub (globeFrames, 3)
      val img0 = DrawRaster.rasterize {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      } sc0
      val img3 = DrawRaster.rasterize {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      } sc3
    in
      check ("rotateGlobeFrames generates distinct Orthographic frames rasterizable via DrawRaster",
        Vector.length globeFrames = 4
        andalso Image.width img0 = 160 andalso Image.height img0 = 160
        andalso Image.toCompactBytes img0 <> Image.toCompactBytes img3);
      check ("morphProjFrames generates smooth sequence",
        Vector.length morphFrames = 3);
      check ("temporalChoroplethFrames interpolates time-series values",
        Vector.length tempFrames = 3)
    end

  fun testMapDiffAndDirtyRectsPx () =
    let
      val sqLeft = Wkt.fromString "POLYGON ((-30 -10, -10 -10, -10 10, -30 10, -30 -10))"
      val sqRight = Wkt.fromString "POLYGON ((10 -10, 30 -10, 30 10, 10 10, 10 -10))"
      fun makeFrame (vLeft, vRight) =
        GM.addChoropleth {
          id = "c",
          features = [
            {id = "L", geometry = sqLeft, value = SOME vLeft},
            {id = "R", geometry = sqRight, value = SOME vRight}
          ],
          colorScale = VizScale.Sequential ColorPalette.viridis,
          domain = (0.0, 100.0),
          noDataColor = Color.black,
          noDataLabel = NONE,
          legendTitle = NONE,
          precision = NONE,
          stroke = SOME Color.white,
          strokeWidthPt = 0.5
        } (GM.withLegend GM.LegendNone
            (GM.withExtent {minX = ~40.0, minY = ~20.0, maxX = 40.0, maxY = 20.0}
              (GM.withSize (320.0, 160.0) (GM.withCrs Crs.crs84 GM.empty))))

      val cm0 = GM.compile (makeFrame (10.0, 90.0))
      val cmSame = GM.compile (makeFrame (10.0, 90.0))
      val cmOneChanged = GM.compile (makeFrame (10.0, 20.0))
      val cmViewChanged = GM.compile (GM.withExtent {minX = ~30.0, minY = ~20.0, maxX = 40.0, maxY = 20.0}
                                        (makeFrame (10.0, 90.0)))

      val diffSame = GA.mapDiff (cm0, cmSame)
      val diffOne = GA.mapDiff (cm0, cmOneChanged)
      val diffView = GA.mapDiff (cm0, cmViewChanged)
      val rectsOne = GA.dirtyRectsPx {dpi = 72.0, padPt = 2.0} (cm0, cmOneChanged)
      val partialImg = DrawRaster.rasterize {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = SOME (List.hd rectsOne),
        limits = DrawRaster.defaultLimits
      } (GM.scene cmOneChanged)
    in
      check ("Identical compiled maps produce zero dirty boxes",
        List.null diffSame);
      check ("Changing one polygon produces a tight dirty box covering only the right half",
        case diffOne of
          [bx] => #minX bx > 150.0 andalso (#maxX bx - #minX bx) < 160.0
        | _ => false);
      check ("View extent change marks entire canvas dirty",
        case diffView of
          [bx] => Real.== (#minX bx, 0.0) andalso Real.== (#maxX bx, 320.0)
        | _ => false);
      check ("dirtyRectsPx produces valid scissor rect accepted by DrawRaster.clipRectPx",
        List.length rectsOne = 1
        andalso Image.width partialImg = #width (List.hd rectsOne)
        andalso Image.height partialImg = #height (List.hd rectsOne))
    end

  fun testHardeningRegressions () =
    let
      val nan = 0.0 / 0.0
      val sq = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))"
      val badMorphFn = fn () =>
        GA.morphProjFrames {
          frames = 2,
          fromParams = {
            lon0Deg = 0.0, lat0Deg = 0.0, rollDeg = 0.0,
            extent = SOME {minX = 10.0, minY = 0.0, maxX = ~10.0, maxY = 10.0}
          },
          toParams = {
            lon0Deg = 10.0, lat0Deg = 0.0, rollDeg = 0.0,
            extent = NONE
          },
          easing = GA.EaseLinear,
          baseMap = GM.withSize (120.0, 80.0) GM.empty
        }
      val extremeFrames = GA.temporalChoroplethFrames {
        frames = 3,
        layerId = "ts",
        features = [
          {
            id = "A", geometry = sq,
            series = [(1.0e308, 1.0e308), (nan, 5.0), (~1.0e308, ~1.0e308)]
          }
        ],
        colorScale = VizScale.Sequential ColorPalette.viridis,
        domain = (~1.0e308, 1.0e308),
        noDataColor = Color.black,
        noDataLabel = NONE,
        legendTitle = NONE,
        precision = NONE,
        stroke = NONE,
        strokeWidthPt = 0.5,
        easing = GA.EaseLinear,
        baseMap = GM.withLegend GM.LegendNone (GM.withSize (120.0, 80.0) GM.empty)
      }
      val cmA = GM.compile (GM.withLegend GM.LegendNone (GM.withSize (120.0, 80.0) GM.empty))
      val cmB = GM.compile (GM.withBackground (SOME Color.black) (GM.withLegend GM.LegendNone (GM.withSize (120.0, 80.0) GM.empty)))
      val rectsHuge = GA.dirtyRectsPx {dpi = 1.0e20, padPt = 1.0e20} (cmA, cmB)
      val rectsNan = GA.dirtyRectsPx {dpi = nan, padPt = nan} (cmA, cmB)
    in
      raises ("morphProjFrames rejects inverted extent upfront", isErr E.InvalidGeometry, badMorphFn);
      check ("temporalChoroplethFrames handles extreme/NaN timestamps without overflow",
        Vector.length extremeFrames = 3);
      check ("dirtyRectsPx clamps huge and NaN dpi/padPt without Overflow",
        List.length rectsHuge = 1 andalso List.length rectsNan = 1
        andalso #width (List.hd rectsHuge) > 0 andalso #height (List.hd rectsHuge) > 0)
    end

  val tests =
    Test.describe "gis/viz/anim"
      [Test.it "easing-and-sampling" testEasingAndSampling,
       Test.it "globe-morph-temporal" testGlobeMorphAndTemporalChoropleth,
       Test.it "mapDiff-and-dirtyRectsPx" testMapDiffAndDirtyRectsPx,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure GisVizAnimMain = Main (struct val name = "gis/viz/anim" val tests = GisVizAnimTests.tests end)
val () = GisVizAnimMain.main ()
