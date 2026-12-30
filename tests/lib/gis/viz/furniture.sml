(* libraries: test/unit color geom2d math/float font draw viz gis gis/viz *)
(* Unit tests for map furniture exercised through GeoMap: projected graticules
   with degree labels, Tissot's indicatrices, Karney-geodesic scale bars, and
   meridian-convergence-aware north arrows (docs/plans/lib/gis.md, M17-M18). *)
structure GisVizFurnitureTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure C = Crs
  structure GM = GeoMap

  fun findTagged (targetRole : string) (n : Draw.node) : Draw.node option =
    case n of
      Draw.Tagged {role, child, ...} =>
        if role = targetRole then SOME child else findTagged targetRole child
    | Draw.Group ns =>
        let
          fun lp [] = NONE
            | lp (x :: xs) =
                (case findTagged targetRole x of
                   SOME hit => SOME hit
                 | NONE => lp xs)
        in
          lp ns
        end
    | Draw.Transform (_, c) => findTagged targetRole c
    | Draw.Clip {child, ...} => findTagged targetRole child
    | Draw.Mask {child, ...} => findTagged targetRole child
    | Draw.Opacity (_, c) => findTagged targetRole c
    | Draw.Blend (_, c) => findTagged targetRole c
    | Draw.DropShadow {child, ...} => findTagged targetRole child
    | _ => NONE

  fun collectTexts (n : Draw.node) : string list =
    let
      val acc = ref ([] : string list)
      fun lineText (ln : FontLayout.line) : string =
        String.implode (List.mapPartial (fn g =>
          case #codepoint g of
            SOME cp => if cp >= 32 andalso cp < 127 then SOME (Char.chr cp) else NONE
          | NONE => NONE) (#glyphs ln))
      fun walk (Draw.Paragraph {paragraph, ...}) =
            List.app (fn ln => acc := lineText ln :: !acc) (#lines paragraph)
        | walk (Draw.Group ns) = List.app walk ns
        | walk (Draw.Transform (_, c)) = walk c
        | walk (Draw.Clip {child, ...}) = walk child
        | walk (Draw.Tagged {child, ...}) = walk child
        | walk (Draw.Opacity (_, c)) = walk c
        | walk _ = ()
    in
      walk n;
      List.rev (!acc)
    end

  fun countContours (n : Draw.node) : int =
    case n of
      Draw.Fill {contours, ...} => List.length contours
    | Draw.Stroke {contours, ...} => List.length contours
    | Draw.FillAndStroke {contours, ...} => List.length contours
    | Draw.Group ns => List.foldl (fn (x, s) => s + countContours x) 0 ns
    | Draw.Transform (_, c) => countContours c
    | Draw.Clip {child, ...} => countContours child
    | Draw.Tagged {child, ...} => countContours child
    | _ => 0

  fun findFirstTransformAngle (n : Draw.node) : real option =
    case n of
      Draw.Transform (m, _) =>
        SOME (Math.atan2 (#b m, #a m))
    | Draw.Group ns =>
        let
          fun lp [] = NONE
            | lp (x :: xs) =
                (case findFirstTransformAngle x of
                   SOME a => SOME a
                 | NONE => lp xs)
        in
          lp ns
        end
    | Draw.Tagged {child, ...} => findFirstTransformAngle child
    | Draw.Clip {child, ...} => findFirstTransformAngle child
    | _ => NONE

  fun takeWhile _ [] = []
    | takeWhile p (x :: xs) = if p x then x :: takeWhile p xs else []

  fun parseNumberPrefix (s : string) : real option =
    let
      val chars = takeWhile (fn c =>
        (c >= #"0" andalso c <= #"9") orelse c = #".") (String.explode s)
    in
      if List.null chars then NONE
      else Real.fromString (String.implode chars)
    end

  fun testGraticulesAndBoundary () =
    let
      val eq = C.fromProjString "+proj=eqearth +datum=WGS84 +units=m +no_defs"
      val ortho = C.fromProjString "+proj=ortho +lat_0=30 +lon_0=-20 +datum=WGS84 +units=m +no_defs"
      val gratOpts : GM.graticule_options = {
        lonStepDeg = 60.0,
        latStepDeg = 30.0,
        lonRangeDeg = (~180.0, 180.0),
        latRangeDeg = (~60.0, 60.0),
        minorDivisions = 2,
        majorWidthPt = 0.6,
        majorColor = Color.fromRgb8 (180, 190, 200),
        minorColor = NONE,
        showLabels = true,
        labelSizePt = 7.0,
        drawBorder = true,
        borderColor = SOME Color.black
      }
      val mEq = GM.withGraticule gratOpts (GM.withSize (360.0, 180.0) (GM.withCrs eq GM.empty))
      val mOr = GM.withGraticule gratOpts (GM.withSize (200.0, 200.0) (GM.withCrs ortho GM.empty))
      val scEq = GM.toDraw mEq
      val scOr = GM.toDraw mOr
      val gratEq = valOf (findTagged "graticule" (#root scEq))
      val borderEq = valOf (findTagged "sphere_border" (#root scEq))
      val gratOr = valOf (findTagged "graticule" (#root scOr))
      val borderOr = valOf (findTagged "sphere_border" (#root scOr))
      val textsEq = collectTexts gratEq
      val hasDegLabels =
        List.exists (fn s => String.isSubstring "0 deg" s) textsEq
        andalso List.exists (fn s => String.isSubstring "30 deg N" s) textsEq
        andalso List.exists (fn s => String.isSubstring "60 deg W" s) textsEq
    in
      check ("EqualEarth graticule emits meridians, parallels, minor gridlines, and ASCII degree labels",
        countContours gratEq >= 20 andalso hasDegLabels);
      check ("EqualEarth sphere_border emits closed border contour",
        countContours borderEq >= 1);
      check ("Orthographic graticule and sphere_border have valid Draw.bounds",
        (case (Draw.bounds gratOr, Draw.bounds borderOr) of
           (G2.Box b1, G2.Box b2) =>
             #maxX b1 <= 200.0 andalso #maxY b1 <= 200.0
             andalso #maxX b2 <= 200.0 andalso #maxY b2 <= 200.0
         | _ => false))
    end

  fun testTissotIndicatrices () =
    let
      val eq = C.fromProjString "+proj=eqearth +datum=WGS84 +units=m +no_defs"
      val specGeo : GM.tissot_options = {
        lonStepDeg = 60.0, latStepDeg = 30.0,
        lonRangeDeg = (~120.0, 120.0), latRangeDeg = (~60.0, 60.0),
        radiusMeters = 500000.0,
        fillColor = Color.withAlpha 0.25 (Color.fromRgb8 (200, 60, 40)),
        strokeColor = Color.fromRgb8 (200, 60, 40),
        strokeWidthPt = 0.8,
        useAnalytical = false
      }
      val specAna : GM.tissot_options = {
        lonStepDeg = 60.0, latStepDeg = 30.0,
        lonRangeDeg = (~120.0, 120.0), latRangeDeg = (~60.0, 60.0),
        radiusMeters = 500000.0,
        fillColor = Color.withAlpha 0.25 (Color.fromRgb8 (40, 100, 200)),
        strokeColor = Color.fromRgb8 (40, 100, 200),
        strokeWidthPt = 0.8,
        useAnalytical = true
      }
      val mGeo = GM.withTissot specGeo (GM.withSize (360.0, 180.0) (GM.withCrs eq GM.empty))
      val mAna = GM.withTissot specAna (GM.withSize (360.0, 180.0) (GM.withCrs eq GM.empty))
      val tGeo = valOf (findTagged "tissot" (#root (GM.toDraw mGeo)))
      val tAna = valOf (findTagged "tissot" (#root (GM.toDraw mAna)))
    in
      check ("Geodesic and analytical Tissot indicatrices generate 25 ellipses via GeoMap",
        countContours tGeo = 25 andalso countContours tAna = 25);
      check ("Tissot node produces valid Draw.bounds",
        case Draw.bounds tAna of G2.Box _ => true | G2.EmptyBox => false)
    end

  fun testScaleBarAndNorthArrow () =
    let
      val wm = C.webMercator
      val sbMetric : GM.scale_bar_options = {
        units = GM.Metric,
        position = GM.LegendBottomLeft,
        maxWidthPt = 100.0,
        barHeightPt = 5.0,
        segments = 4,
        fontSizePt = 8.0
      }
      val sbImp : GM.scale_bar_options = {
        units = GM.Imperial,
        position = GM.LegendBottomLeft,
        maxWidthPt = 100.0,
        barHeightPt = 5.0,
        segments = 4,
        fontSizePt = 8.0
      }
      val mEq = GM.withScaleBar sbMetric
        (GM.withExtent {minX = ~5.0, minY = ~5.0, maxX = 5.0, maxY = 5.0}
          (GM.withSize (300.0, 300.0) (GM.withCrs wm GM.empty)))
      val m60 = GM.withScaleBar sbMetric
        (GM.withExtent {minX = ~5.0, minY = 69.0, maxX = 5.0, maxY = 71.0}
          (GM.withSize (300.0, 300.0) (GM.withCrs wm GM.empty)))
      val mImp = GM.withScaleBar sbImp
        (GM.withExtent {minX = ~5.0, minY = ~5.0, maxX = 5.0, maxY = 5.0}
          (GM.withSize (300.0, 300.0) (GM.withCrs wm GM.empty)))

      val sbEqNd = valOf (findTagged "scale_bar" (#root (GM.toDraw mEq)))
      val sb60Nd = valOf (findTagged "scale_bar" (#root (GM.toDraw m60)))
      val sbImpNd = valOf (findTagged "scale_bar" (#root (GM.toDraw mImp)))
      val txtsEq = collectTexts sbEqNd
      val txts60 = collectTexts sb60Nd
      val txtsImp = collectTexts sbImpNd
      val valEq = Option.getOpt (List.foldl (fn (s, a) => if String.isSubstring "km" s then parseNumberPrefix s else a) NONE txtsEq, 0.0)
      val val60 = Option.getOpt (List.foldl (fn (s, a) => if String.isSubstring "km" s then parseNumberPrefix s else a) NONE txts60, 0.0)

      val polar = C.fromEpsg 3413 (* Polar Stereographic North, lon0 = -45 *)
      fun makePolarNorth (st, lon0) =
        GM.withNorthArrow {
          style = st,
          position = GM.LegendTopRight,
          sizePt = 14.0,
          anchorLonLat = SOME (lon0, 75.0),
          fontSizePt = 8.0
        } (GM.withSize (240.0, 240.0) (GM.withCrs polar GM.empty))
      val naCenter = valOf (findTagged "north_arrow" (#root (GM.toDraw (makePolarNorth (GM.SimpleArrow, ~45.0)))))
      val naEast = valOf (findTagged "north_arrow" (#root (GM.toDraw (makePolarNorth (GM.CompassRose, 45.0)))))
      val naSplit = valOf (findTagged "north_arrow" (#root (GM.toDraw (makePolarNorth (GM.ClassicSplit, 0.0)))))
      val angCenter = Option.getOpt (findFirstTransformAngle naCenter, 99.0)
      val angEast = Option.getOpt (findFirstTransformAngle naEast, 99.0)
    in
      check ("Metric scaleBar computes nice km labels and shrinks ground span at 60N vs equator",
        List.exists (fn s => String.isSubstring "km" s) txtsEq
        andalso valEq > 0.0 andalso val60 > 0.0 andalso val60 < valEq);
      check ("Imperial scaleBar emits mi labels",
        List.exists (fn s => String.isSubstring "mi" s) txtsImp);
      check ("scaleBar has 4 alternating segments and valid Draw.bounds",
        countContours sbEqNd = 4
        andalso (case Draw.bounds sbEqNd of G2.Box _ => true | G2.EmptyBox => false));
      check ("North arrow convergence rotates ~90 deg at 90 deg from central meridian on PolarStereographic",
        Real.abs angCenter < 0.05 andalso Real.abs (Real.abs angEast - 0.5 * Math.pi) < 0.1);
      check ("All three north arrow styles render valid bounds",
        (case (Draw.bounds naCenter, Draw.bounds naSplit, Draw.bounds naEast) of
           (G2.Box _, G2.Box _, G2.Box _) => true
         | _ => false))
    end

  fun testHardeningRegressions () =
    let
      val nan = 0.0 / 0.0
      val eq = C.fromProjString "+proj=eqearth +datum=WGS84 +units=m +no_defs"
      (* Tiny graticule step and huge minorDivisions must not overflow Real.floor or blow up *)
      val mTinyGrat = GM.withGraticule {
        lonStepDeg = 1.0e~20,
        latStepDeg = 1.0e~20,
        lonRangeDeg = (~180.0, 180.0),
        latRangeDeg = (~60.0, 60.0),
        minorDivisions = 100000,
        majorWidthPt = 0.5,
        majorColor = Color.black,
        minorColor = NONE,
        showLabels = true,
        labelSizePt = nan,
        drawBorder = true,
        borderColor = NONE
      } (GM.withSize (240.0, 140.0) (GM.withCrs eq GM.empty))
      (* Inverted/NaN graticule range produces empty graticule cleanly *)
      val mBadGrat = GM.withGraticule {
        lonStepDeg = 30.0,
        latStepDeg = 30.0,
        lonRangeDeg = (nan, 180.0),
        latRangeDeg = (60.0, ~60.0),
        minorDivisions = 2,
        majorWidthPt = nan,
        majorColor = Color.black,
        minorColor = NONE,
        showLabels = true,
        labelSizePt = 7.0,
        drawBorder = false,
        borderColor = NONE
      } (GM.withSize (240.0, 140.0) (GM.withCrs eq GM.empty))
      (* Non-finite Tissot, scale bar, and north arrow parameters degrade safely *)
      val mBadFurn =
        GM.withNorthArrow {
          style = GM.CompassRose,
          position = GM.LegendTopRight,
          sizePt = nan,
          anchorLonLat = SOME (nan, 45.0),
          fontSizePt = Real.posInf
        } (GM.withScaleBar {
          units = GM.Metric,
          position = GM.LegendBottomLeft,
          maxWidthPt = Real.posInf,
          barHeightPt = nan,
          segments = 4,
          fontSizePt = nan
        } (GM.withTissot {
          lonStepDeg = 60.0, latStepDeg = 30.0,
          lonRangeDeg = (~120.0, 120.0), latRangeDeg = (~60.0, 60.0),
          radiusMeters = nan,
          fillColor = Color.black,
          strokeColor = Color.black,
          strokeWidthPt = nan,
          useAnalytical = true
        } (GM.withSize (240.0, 140.0) (GM.withCrs eq GM.empty))))
      val scTiny = GM.toDraw mTinyGrat
      val scBadG = GM.toDraw mBadGrat
      val scBadF = GM.toDraw mBadFurn
      val gratBad = valOf (findTagged "graticule" (#root scBadG))
    in
      check ("Tiny graticule step and huge minorDivisions compile without Overflow",
        Real.== (#widthPt scTiny, 240.0));
      check ("NaN/inverted graticule ranges produce 0 contours safely",
        countContours gratBad = 0);
      check ("Non-finite Tissot, scale bar, and north arrow options produce finite bounds",
        case Draw.bounds (#root scBadF) of
          G2.Box b =>
            Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
            andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
        | G2.EmptyBox => true)
    end

  val tests =
    Test.describe "gis/viz/furniture"
      [Test.it "graticules-and-boundary" testGraticulesAndBoundary,
       Test.it "tissot-indicatrices" testTissotIndicatrices,
       Test.it "scalebar-and-north-arrow" testScaleBarAndNorthArrow,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure GisVizFurnitureMain = Main (struct val name = "gis/viz/furniture" val tests = GisVizFurnitureTests.tests end)
val () = GisVizFurnitureMain.main ()
