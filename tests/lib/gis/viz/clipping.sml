(* libraries: test/unit color geom2d draw gis gis/viz *)
(* Unit tests for GeoWorld fixtures, D3-geo adaptive midpoint resampling, and
   spherical S^2 antimeridian & small-circle horizon clipping exercised through
   GeoMap (docs/plans/lib/gis.md, M17-M18). *)
structure GisVizClippingTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GV = GeoValid
  structure C = Crs
  structure G2 = Geom2d
  structure W = GeoWorld
  structure GM = GeoMap

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun segStart (G2.SegLine (p, _)) = p
    | segStart (G2.SegQuad (p, _, _)) = p
    | segStart (G2.SegCubic (p, _, _, _)) = p
    | segStart (G2.SegArc a) = #from a

  fun segEnd (G2.SegLine (_, p)) = p
    | segEnd (G2.SegQuad (_, _, p)) = p
    | segEnd (G2.SegCubic (_, _, _, p)) = p
    | segEnd (G2.SegArc a) = #to a

  fun contourMaxSegLen (segs : G2.segment list) : real =
    List.foldl (fn (s, mx) => Real.max (mx, G2.dist (segStart s, segEnd s))) 0.0 segs

  fun collectSceneContours (n : Draw.node) : {fills : G2.segment list list, strokes : G2.segment list list} =
    let
      val fills = ref ([] : G2.segment list list)
      val strokes = ref ([] : G2.segment list list)
      fun walk (Draw.Empty) = ()
        | walk (Draw.Fill {contours, ...}) = fills := contours @ !fills
        | walk (Draw.Stroke {contours, ...}) = strokes := contours @ !strokes
        | walk (Draw.FillAndStroke {contours, ...}) =
            (fills := contours @ !fills; strokes := contours @ !strokes)
        | walk (Draw.Group ns) = List.app walk ns
        | walk (Draw.Transform (_, c)) = walk c
        | walk (Draw.Clip {child, ...}) = walk child
        | walk (Draw.Mask {child, ...}) = walk child
        | walk (Draw.Opacity (_, c)) = walk c
        | walk (Draw.Blend (_, c)) = walk c
        | walk (Draw.DropShadow {child, ...}) = walk child
        | walk (Draw.Tagged {id, child, ...}) =
            if id > 0 then walk child else ()
        | walk _ = ()
    in
      walk n;
      {fills = !fills, strokes = !strokes}
    end

  fun testGeoWorldValidity () =
    let
      val allContValid = List.all (fn c =>
        let val d = GV.isValidDetail (#geometry c)
        in #valid d end) W.worldContinents
      val allCtryValid = List.all (fn c =>
        let val d = GV.isValidDetail (#geometry c)
        in #valid d end) W.worldCountries
      val outlineValid = GV.isValid W.worldOutline
      val dem = W.makeSyntheticDem {
        cols = 20, rows = 15,
        bounds = {minX = ~5.0, minY = 40.0, maxX = 15.0, maxY = 50.0}
      }
    in
      check ("All 7 continent geometries are OGC valid",
        List.length W.worldContinents = 7 andalso allContValid);
      check ("All country geometries are OGC valid",
        List.length W.worldCountries >= 35 andalso allCtryValid);
      check ("worldOutline is OGC valid MultiPolygon",
        outlineValid andalso G.geomTypeName W.worldOutline = "MultiPolygon");
      check ("countryByIso is case-insensitive",
        (case W.countryByIso "deu" of SOME c => #name c = "Germany" | NONE => false)
        andalso (case W.countryByIso "ZZZ" of NONE => true | SOME _ => false));
      check ("syntheticDem and syntheticChoroplethData are well-formed",
        Vector.length (#elevationsMeters W.syntheticDem) = 60 * 40
        andalso Vector.length (#elevationsMeters dem) = 300
        andalso List.length W.syntheticChoroplethData = List.length W.worldCountries
        andalso List.length W.majorCities >= 20)
    end

  fun testAdaptiveResampling () =
    let
      val win = C.fromProjString "+proj=wintri +lon_0=0 +lat_1=50.467 +datum=WGS84 +units=m +no_defs"
      val par60 = G.lineString (Vector.fromList [G.xy (~160.0, 60.0), G.xy (0.0, 60.0), G.xy (160.0, 60.0)])
      val ring = G.polygon {
        exterior = Vector.fromList [
          G.xy (~60.0, 20.0), G.xy (60.0, 20.0),
          G.xy (60.0, 60.0), G.xy (~60.0, 60.0), G.xy (~60.0, 20.0)
        ],
        holes = Vector.fromList []
      }
      val mLine = GM.addLines {
        id = "par",
        features = [{id = "p60", geometry = par60, style = NONE}],
        defaultStyle = {
          color = Color.black, widthPt = 1.0, dash = [],
          cap = DrawPath.CapRound, join = DrawPath.JoinRound
        }
      } (GM.withSize (360.0, 180.0) (GM.withCrs win GM.empty))
      val mPoly = GM.addPolygons {
        id = "box",
        features = [{id = "b1", geometry = ring, style = NONE}],
        defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}
      } (GM.withSize (360.0, 180.0) (GM.withCrs win GM.empty))
      val scLine = GM.toDraw mLine
      val scPoly = GM.toDraw mPoly
      val {strokes, ...} = collectSceneContours (#root scLine)
      val {fills, ...} = collectSceneContours (#root scPoly)
      val ringSegs = case fills of c :: _ => c | [] => []
      val closedRing =
        not (List.null ringSegs)
        andalso G2.dist (segStart (List.hd ringSegs), segEnd (List.last ringSegs)) < 1.0e~9
      val nSegs = case strokes of c :: _ => List.length c | [] => 0
    in
      check ("Curved parallel at 60N is adaptively subdivided through GeoMap (contours="
             ^ Int.toString (List.length strokes) ^ ", segs=" ^ Int.toString nSegs ^ ")",
        List.length strokes = 1 andalso nSegs >= 6);
      check ("Resampled polygon ring closes back to its start vertex",
        List.length ringSegs >= 8 andalso closedRing)
    end

  fun testAntimeridianClippingZeroStreaks () =
    let
      val eq0 = C.fromProjString "+proj=eqearth +lon_0=0 +datum=WGS84 +units=m +no_defs"
      val eq100 = C.fromProjString "+proj=eqearth +lon_0=100 +datum=WGS84 +units=m +no_defs"
      val rob0 = C.fromProjString "+proj=robin +lon_0=0 +datum=WGS84 +units=m +no_defs"
      val win0 = C.fromProjString "+proj=wintri +lon_0=0 +lat_1=50.467 +datum=WGS84 +units=m +no_defs"

      val crossingLine = G.lineString (Vector.fromList [G.xy (170.0, 15.0), G.xy (~170.0, 15.0)])
      val crossingPoly = G.polygon {
        exterior = Vector.fromList [
          G.xy (175.0, ~10.0), G.xy (~175.0, ~10.0),
          G.xy (~175.0, 10.0), G.xy (175.0, 10.0), G.xy (175.0, ~10.0)
        ],
        holes = Vector.fromList []
      }
      val mLine = GM.addLines {
        id = "cross",
        features = [{id = "l", geometry = crossingLine, style = NONE}],
        defaultStyle = {
          color = Color.black, widthPt = 1.0, dash = [],
          cap = DrawPath.CapButt, join = DrawPath.JoinRound
        }
      } (GM.withSize (400.0, 200.0) (GM.withCrs eq0 GM.empty))
      val mPoly = GM.addPolygons {
        id = "crossP",
        features = [{id = "p", geometry = crossingPoly, style = NONE}],
        defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}
      } (GM.withSize (400.0, 200.0) (GM.withCrs eq0 GM.empty))
      val lineContours = #strokes (collectSceneContours (#root (GM.toDraw mLine)))
      val polyContours = #fills (collectSceneContours (#root (GM.toDraw mPoly)))

      fun checkNoStreaks (name, crs) =
        let
          val m = GM.addSpherePolygons {
            id = "world",
            features = [{id = "land", polygon = W.worldSphere, style = NONE}],
            defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}
          } (GM.withSize (400.0, 200.0) (GM.withCrs crs GM.empty))
          val {fills, ...} = collectSceneContours (#root (GM.toDraw m))
          val maxEdge = List.foldl (fn (c, mx) => Real.max (mx, contourMaxSegLen c)) 0.0 fills
        in
          check (name ^ " renders worldSphere with zero antimeridian streaks (maxEdge=" ^ Real.toString maxEdge ^ ")",
            not (List.null fills) andalso maxEdge < 95.0)
        end
    in
      check ("Antimeridian line splits into 2 contours",
        List.length lineContours = 2);
      check ("Antimeridian polygon splits into 2 parts",
        List.length polyContours = 2);
      checkNoStreaks ("EqualEarth lon0=0", eq0);
      checkNoStreaks ("EqualEarth lon0=100 (Pacific/Asia centered)", eq100);
      checkNoStreaks ("Robinson lon0=0", rob0);
      checkNoStreaks ("WinkelTripel lon0=0", win0);

      (* Regression test: GeoMap.addPolygons on planar worldContinents, worldCountries, and
         worldOutline (incl. planar Antarctica) under EqualEarth lon_0=0 and lon_0=150 *)
      let
        val eq150 = C.fromProjString "+proj=eqearth +lon_0=150 +datum=WGS84 +units=m +no_defs"
        val contFeats = List.map (fn (c : W.continent) =>
          {id = #name c, geometry = #geometry c, style = NONE}) W.worldContinents
        val ctryFeats = List.map (fn (c : W.country) =>
          {id = #iso3 c, geometry = #geometry c, style = NONE}) W.worldCountries
        val outFeats = [{id = "world", geometry = W.worldOutline, style = NONE}]
        val st = {fill = SOME Color.black, stroke = SOME Color.white, strokeWidthPt = 0.5, dash = []}
        fun checkPlanar (tag, crs, fs) =
          let
            val m = GM.addPolygons {id = tag, features = fs, defaultStyle = st}
              (GM.withSize (460.0, 240.0) (GM.withCrs crs GM.empty))
            val {fills, ...} = collectSceneContours (#root (GM.toDraw m))
            val maxEdge = List.foldl (fn (c, mx) => Real.max (mx, contourMaxSegLen c)) 0.0 fills
          in
            check (tag ^ " has zero antimeridian/polar streaks (maxEdge=" ^ Real.toString maxEdge ^ ")",
              not (List.null fills) andalso maxEdge < 45.0)
          end
      in
        checkPlanar ("EqualEarth lon0=0 addPolygons worldContinents", eq0, contFeats);
        checkPlanar ("EqualEarth lon0=0 addPolygons worldCountries", eq0, ctryFeats);
        checkPlanar ("EqualEarth lon0=0 addPolygons worldOutline", eq0, outFeats);
        checkPlanar ("EqualEarth lon0=150 addPolygons worldContinents", eq150, contFeats);
        checkPlanar ("EqualEarth lon0=150 addPolygons worldCountries", eq150, ctryFeats);
        checkPlanar ("EqualEarth lon0=150 addPolygons worldOutline", eq150, outFeats)
      end
    end

  fun testHorizonClippingGlobes () =
    let
      val orthoEu = C.fromProjString "+proj=ortho +lat_0=35 +lon_0=15 +datum=WGS84 +units=m +no_defs"
      val orthoSp = C.fromProjString "+proj=ortho +lat_0=-90 +lon_0=0 +datum=WGS84 +units=m +no_defs"
      val orthoAm = C.fromProjString "+proj=ortho +lat_0=0 +lon_0=180 +datum=WGS84 +units=m +no_defs"
      val gnom = C.fromProjString "+proj=gnom +lat_0=45 +lon_0=10 +datum=WGS84 +units=m +no_defs"
      val polar = C.fromEpsg 3413

      fun checkGlobe (name, crs, maxEdgeLim) =
        let
          val m = GM.addSpherePolygons {
            id = "world",
            features = [{id = "land", polygon = W.worldSphere, style = NONE}],
            defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}
          } (GM.withSize (220.0, 220.0) (GM.withCrs crs GM.empty))
          val {fills, ...} = collectSceneContours (#root (GM.toDraw m))
          val maxEdge = List.foldl (fn (c, mx) => Real.max (mx, contourMaxSegLen c)) 0.0 fills
        in
          check (name ^ " renders clipped sphere without horizon streaks (maxEdge=" ^ Real.toString maxEdge ^ ")",
            not (List.null fills) andalso maxEdge < maxEdgeLim)
        end

      val northClipped = W.worldSphereClipped {lon0Deg = 0.0, lat0Deg = 90.0, radiusDeg = 89.5}
    in
      checkGlobe ("Orthographic Europe/Africa", orthoEu, 65.0);
      checkGlobe ("Orthographic South Pole (Antarctica)", orthoSp, 65.0);
      checkGlobe ("Orthographic Antimeridian (Pacific)", orthoAm, 65.0);
      checkGlobe ("Gnomonic < 90 deg cone", gnom, 110.0);
      checkGlobe ("Polar Stereographic North (EPSG:3413)", polar, 120.0);
      check ("worldSphereClipped North Pole non-empty",
        not (G.isEmpty northClipped));
      raises ("worldSphereClipped rejects invalid latitude", isErr E.InvalidGeometry, fn () =>
        W.worldSphereClipped {lon0Deg = 0.0, lat0Deg = 95.0, radiusDeg = 80.0})
    end

  fun testHardeningRegressions () =
    let
      val nan = 0.0 / 0.0
      val eq = C.fromProjString "+proj=eqearth +lon_0=0 +datum=WGS84 +units=m +no_defs"
      val ortho = C.fromProjString "+proj=ortho +lat_0=20 +lon_0=10 +datum=WGS84 +units=m +no_defs"
      val badLine = G.lineString (Vector.fromList [
        G.xy (~20.0, 10.0), G.xy (0.0, 15.0), G.xy (nan, 20.0), G.xy (15.0, 25.0), G.xy (30.0, 30.0)
      ])
      val badPoly = G.polygon {
        exterior = Vector.fromList [
          G.xy (~10.0, ~10.0), G.xy (nan, ~10.0), G.xy (10.0, 10.0), G.xy (~10.0, 10.0), G.xy (~10.0, ~10.0)
        ],
        holes = Vector.fromList []
      }
      val basePoly = G.polygon {
        exterior = Vector.fromList [
          G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)
        ],
        holes = Vector.fromList []
      }
      fun nestGc (0, g) = g
        | nestGc (k, g) = nestGc (k - 1, G.geometryCollection (Vector.fromList [g]))
      val deepGc = nestGc (80, basePoly)
      val lineSty = {
        color = Color.black, widthPt = 1.0, dash = [],
        cap = DrawPath.CapRound, join = DrawPath.JoinRound
      }
      val polySty = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}
      fun checkFiniteContours (n : Draw.node) : bool =
        let
          val {fills, strokes} = collectSceneContours n
          fun segOk s = G2.isFinitePoint (segStart s) andalso G2.isFinitePoint (segEnd s)
        in
          List.all (List.all segOk) fills andalso List.all (List.all segOk) strokes
        end
      val mEq =
        GM.addPolygons {id = "deep", features = [{id = "gc", geometry = deepGc, style = NONE}], defaultStyle = polySty}
          (GM.addPolygons {id = "bp", features = [{id = "p", geometry = badPoly, style = NONE}], defaultStyle = polySty}
            (GM.addLines {id = "bl", features = [{id = "l", geometry = badLine, style = NONE}], defaultStyle = lineSty}
              (GM.withSize (240.0, 140.0) (GM.withCrs eq GM.empty))))
      val mOr =
        GM.addPolygons {id = "bp", features = [{id = "p", geometry = badPoly, style = NONE}], defaultStyle = polySty}
          (GM.addLines {id = "bl", features = [{id = "l", geometry = badLine, style = NONE}], defaultStyle = lineSty}
            (GM.withSize (200.0, 200.0) (GM.withCrs ortho GM.empty)))
      val scEq = GM.toDraw mEq
      val scOr = GM.toDraw mOr
    in
      raises ("makeSyntheticDem rejects excessive grid size via IntInf cap", isErr E.InvalidGeometry, fn () =>
        W.makeSyntheticDem {
          cols = 100000, rows = 100000,
          bounds = {minX = ~10.0, minY = ~10.0, maxX = 10.0, maxY = 10.0}
        });
      check ("Non-finite line/poly and deep GeometryCollection clip safely under EqualEarth",
        checkFiniteContours (#root scEq));
      check ("Non-finite line/poly clip safely under Orthographic small-circle",
        checkFiniteContours (#root scOr))
    end

  val tests =
    Test.describe "gis/viz/clipping"
      [Test.it "geoworld-validity" testGeoWorldValidity,
       Test.it "adaptive-resampling" testAdaptiveResampling,
       Test.it "antimeridian-zero-streaks" testAntimeridianClippingZeroStreaks,
       Test.it "horizon-globes" testHorizonClippingGlobes,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure GisVizClippingMain = Main (struct val name = "gis/viz/clipping" val tests = GisVizClippingTests.tests end)
val () = GisVizClippingMain.main ()
