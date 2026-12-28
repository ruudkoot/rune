(* libraries: test/unit color geom2d font draw viz gis gis/viz *)
(* Unit tests for GeoMap.compile -> compiled_map: screenToLonLat / lonLatToScreen
   inversion accuracy (< 1e-9 deg) across projections & globe rotations,
   R-tree regionQuery, hitTestMap, and VizFigure panel extraction
   (docs/plans/lib/gis.md, M18). *)
structure GisVizCompilePickingTests =
struct
  val check = Expect.that
  structure G = GeoGeom
  structure G2 = Geom2d
  structure C = Crs
  structure W = GeoWorld
  structure GM = GeoMap

  fun testCoordinateInversion () =
    let
      val projs = [
        ("CRS84", C.crs84, [(0.0, 0.0), (~74.0, 40.7), (139.7, 35.7)]),
        ("EqualEarth", C.fromProjString "+proj=eqearth +datum=WGS84 +units=m +no_defs", [(~60.0, ~20.0), (12.5, 41.9), (105.0, 35.0)]),
        ("WebMercator", C.webMercator, [(~122.4, 37.8), (2.35, 48.86), (151.2, ~33.9)]),
        ("LCC", C.fromProjString "+proj=lcc +lat_1=33 +lat_2=45 +lat_0=39 +lon_0=-96 +datum=WGS84 +units=m +no_defs", [(~96.0, 39.0), (~80.0, 35.0)]),
        ("Albers", C.fromProjString "+proj=aea +lat_1=29.5 +lat_2=45.5 +lat_0=37.5 +lon_0=-96 +datum=WGS84 +units=m +no_defs", [(~105.0, 40.0), (~77.0, 38.9)]),
        ("Polar3413", C.fromEpsg 3413, [(~45.0, 80.0), (30.0, 72.0)])
      ]
      val ortho = C.fromProjString "+proj=ortho +lat_0=0 +lon_0=0 +datum=WGS84 +units=m +no_defs"
      val mRot = GM.withGlobeRotation {lon0Deg = 20.0, lat0Deg = 35.0, rollDeg = 18.0}
                   (GM.withSize (240.0, 240.0) (GM.withCrs ortho GM.empty))
      val cmRot = GM.compile mRot

      fun checkPair (cm, (lon, lat)) =
        case GM.lonLatToScreen cm (lon, lat) of
          NONE => false
        | SOME sp =>
            (case GM.screenToLonLat cm sp of
               NONE => false
             | SOME (lo', la') =>
                 Real.abs (lo' - lon) < 1.0e~9 andalso Real.abs (la' - lat) < 1.0e~9)
    in
      List.app (fn (name, crs, pts) =>
        let
          val cm = GM.compile (GM.withSize (360.0, 220.0) (GM.withCrs crs GM.empty))
          val ok = List.all (fn pt => checkPair (cm, pt)) pts
        in
          check (name ^ " inverts lonLatToScreen <-> screenToLonLat to < 1e-9 deg", ok)
        end) projs;
      check ("Rotated Orthographic globe inverts visible points to < 1e-9 deg",
        checkPair (cmRot, (20.0, 35.0)) andalso checkPair (cmRot, (10.0, 48.0)));
      check ("Rotated Orthographic returns NONE on back hemisphere and outside globe disk",
        not (isSome (GM.lonLatToScreen cmRot (~160.0, ~35.0)))
        andalso not (isSome (GM.screenToLonLat cmRot (G2.pt (2.0, 2.0)))))
    end

  fun testHitTestingAndRegionQuery () =
    let
      val polyA = Wkt.fromString "POLYGON ((-10 -10, 10 -10, 10 10, -10 10, -10 -10))"
      val polyB = Wkt.fromString "POLYGON ((0 0, 15 0, 15 15, 0 15, 0 0))"
      val lineC = Wkt.fromString "LINESTRING (-30 -10, -20 10)"
      val m =
        GM.addPoints {
          id = "cities",
          features = [{id = "pt0", lonLat = (25.0, ~5.0), style = NONE}],
          defaultStyle = {
            marker = VizLegend.MarkerCircle,
            radiusPt = 4.0,
            fill = Color.black,
            stroke = SOME Color.white,
            strokeWidthPt = 0.8
          }
        } (GM.addLines {
          id = "roads",
          features = [{id = "line0", geometry = lineC, style = NONE}],
          defaultStyle = {
            color = Color.black, widthPt = 2.0, dash = [],
            cap = DrawPath.CapRound, join = DrawPath.JoinRound
          }
        } (GM.addPolygons {
          id = "zones",
          features = [
            {id = "A", geometry = polyA, style = NONE},
            {id = "B", geometry = polyB, style = NONE}
          ],
          defaultStyle = {fill = SOME (Color.fromRgb8 (100, 150, 200)), stroke = SOME Color.black, strokeWidthPt = 0.8, dash = []}
        } (GM.withExtent {minX = ~40.0, minY = ~25.0, maxX = 40.0, maxY = 25.0}
          (GM.withSize (400.0, 250.0) (GM.withCrs C.crs84 GM.empty)))))

      val cm = GM.compile m
      val pOverlap = valOf (GM.lonLatToScreen cm (5.0, 5.0))
      val pOnlyA = valOf (GM.lonLatToScreen cm (~5.0, ~5.0))
      val pPt = valOf (GM.lonLatToScreen cm (25.0, ~5.0))
      val pEmpty = valOf (GM.lonLatToScreen cm (~35.0, 20.0))

      val hitsOverlap = GM.hitTestMap cm pOverlap
      val hitsOnlyA = GM.hitTestMap cm pOnlyA
      val hitsPt = GM.hitTestMap cm (G2.pt (#x pPt + 1.5, #y pPt))
      val hitsEmpty = GM.hitTestMap cm pEmpty

      val qBox : G2.box = {
        minX = #x pOnlyA - 2.0,
        minY = #y pOverlap - 2.0,
        maxX = #x pOverlap + 2.0,
        maxY = #y pOnlyA + 2.0
      }
      val regHits = GM.regionQuery cm qBox
      val allHits = GM.regionQuery cm (GM.viewport cm)
    in
      check ("Overlapping polygons return topmost B before A with distancePt = 0.0",
        case hitsOverlap of
          h1 :: h2 :: _ =>
            #layerId h1 = "zones" andalso #featureId h1 = "B" andalso Real.== (#distancePt h1, 0.0)
            andalso #featureId h2 = "A" andalso Real.== (#distancePt h2, 0.0)
        | _ => false);
      check ("Non-overlapping point hits A only",
        case hitsOnlyA of
          [{layerId = "zones", featureId = "A", distancePt}] => Real.== (distancePt, 0.0)
        | _ => false);
      check ("Point hit within stroke tolerance reports accurate Euclidean distancePt",
        case hitsPt of
          [{layerId = "cities", featureId = "pt0", distancePt}] =>
            Real.abs (distancePt - 1.5) < 1.0e~6
        | _ => false);
      check ("Empty ocean returns no hits",
        List.null hitsEmpty);
      check ("regionQuery returns intersecting polygons via R-tree",
        List.exists (fn r => #featureId r = "A") regHits
        andalso List.exists (fn r => #featureId r = "B") regHits
        andalso not (List.exists (fn r => #featureId r = "pt0") regHits)
        andalso List.length allHits = 4)
    end

  fun testVizFigurePanelExtraction () =
    let
      val sq = Wkt.fromString "POLYGON ((-5 -5, 5 -5, 5 5, -5 5, -5 -5))"
      val m = GM.addPolygons {
        id = "p",
        features = [{id = "center", geometry = sq, style = NONE}],
        defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}
      } (GM.withExtent {minX = ~20.0, minY = ~10.0, maxX = 20.0, maxY = 10.0}
        (GM.withSize (160.0, 100.0) (GM.withCrs C.crs84 GM.empty)))
      val spacer = VizFigure.fromScene {widthPt = 100.0, heightPt = 100.0, background = SOME Color.white, root = Draw.Empty}
      val fig = VizFigure.row 12.0 [VizFigure.single spacer, VizFigure.single (GM.toPanel m)]
      val comp = VizFigure.compile (FontBook.default ()) fig
      val extracted = GM.extractPanels comp
    in
      case extracted of
        [cm] =>
          let
            val p0 = valOf (GM.lonLatToScreen cm (0.0, 0.0))
            val (lo, la) = valOf (GM.screenToLonLat cm p0)
            val hits = GM.hitTestMap cm p0
          in
            check ("Extracted VizFigure panel shifts screen coordinates past spacer",
              #x p0 > 112.0
              andalso Real.abs lo < 1.0e~9 andalso Real.abs la < 1.0e~9);
            check ("Extracted VizFigure panel preserves hitTestMap and regionQuery",
              (case hits of [{layerId = "p", featureId = "center", ...}] => true | _ => false)
              andalso List.length (GM.regionQuery cm (GM.viewport cm)) = 1)
          end
      | _ => check ("Expected 1 extracted GeoMap panel", false)
    end

  fun testHardeningRegressions () =
    let
      (* 1. Polygon with hole: point inside hole near inner boundary must report distancePt > 0.0 *)
      val donut = Wkt.fromString
        "POLYGON ((-10 -10, 10 -10, 10 10, -10 10, -10 -10), (-4 -4, 4 -4, 4 4, -4 4, -4 -4))"
      val mDonut = GM.addPolygons {
        id = "donut",
        features = [{id = "ring", geometry = donut, style = NONE}],
        defaultStyle = {
          fill = SOME (Color.fromRgb8 (80, 130, 190)),
          stroke = SOME Color.black,
          strokeWidthPt = 1.0,
          dash = []
        }
      } (GM.withExtent {minX = ~20.0, minY = ~20.0, maxX = 20.0, maxY = 20.0}
        (GM.withSize (240.0, 240.0) (GM.withCrs C.crs84 GM.empty)))
      val cmDonut = GM.compile mDonut
      val pHoleEdge = valOf (GM.lonLatToScreen cmDonut (3.8, 0.0))
      val pHoleCenter = valOf (GM.lonLatToScreen cmDonut (0.0, 0.0))
      val pSolid = valOf (GM.lonLatToScreen cmDonut (7.0, 0.0))
      val hitsHoleEdge = GM.hitTestMap cmDonut pHoleEdge
      val hitsHoleCenter = GM.hitTestMap cmDonut pHoleCenter
      val hitsSolid = GM.hitTestMap cmDonut pSolid

      (* 2. Zero-offset VizFigure panel with shifted tagOff > 0 must keep regionQuery working *)
      val sq = Wkt.fromString "POLYGON ((-5 -5, 5 -5, 5 5, -5 5, -5 -5))"
      val mBox = GM.addPolygons {
        id = "p",
        features = [{id = "center", geometry = sq, style = NONE}],
        defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}
      } (GM.withExtent {minX = ~20.0, minY = ~10.0, maxX = 20.0, maxY = 10.0}
        (GM.withSize (160.0, 100.0) (GM.withCrs C.crs84 GM.empty)))
      val taggedSpacer = VizFigure.makePanel {
        sizePt = (160.0, 100.0),
        render = fn _ => fn {nextTag, ...} => {
          scene = {
            widthPt = 160.0, heightPt = 100.0, background = NONE,
            root = Draw.Tagged {id = nextTag, role = "spacer", child = Draw.Empty}
          },
          nextTag = nextTag + 10,
          payload = NONE
        }
      }
      val stacked = VizFigure.inset {
        parent = VizFigure.single taggedSpacer,
        overlay = GM.toPanel mBox,
        rectFrac = {minX = 0.0, minY = 0.0, maxX = 1.0, maxY = 1.0}
      }
      val compStacked = VizFigure.compile (FontBook.default ()) stacked
      val extractedStacked = GM.extractPanels compStacked
    in
      check ("Solid part of donut hits with distancePt = 0.0",
        case hitsSolid of
          [{layerId = "donut", featureId = "ring", distancePt}] => Real.== (distancePt, 0.0)
        | _ => false);
      check ("Center of donut hole does not hit",
        List.null hitsHoleCenter);
      check ("Point inside donut hole near inner edge reports positive distancePt > 0.0",
        case hitsHoleEdge of
          [{layerId = "donut", featureId = "ring", distancePt}] => distancePt > 0.1
        | [] => true
        | _ => false);
      check ("Stacked zero-offset GeoMap panel with shifted tagOff preserves regionQuery",
        case extractedStacked of
          [cmS] => List.length (GM.regionQuery cmS (GM.viewport cmS)) = 1
        | _ => false)
    end

  val tests =
    Test.describe "gis/viz/compile_picking"
      [Test.it "coordinate-inversion" testCoordinateInversion,
       Test.it "hit-testing-and-rtree" testHitTestingAndRegionQuery,
       Test.it "vizfigure-panel-extraction" testVizFigurePanelExtraction,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure GisVizCompilePickingMain = Main (struct val name = "gis/viz/compile_picking" val tests = GisVizCompilePickingTests.tests end)
val () = GisVizCompilePickingMain.main ()
