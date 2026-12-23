(* Pure geospatial animation helpers: Orthographic globe rotation frames,
   projection parameter morphing, interpolated temporal choropleths,
   frame samplers for APNG export, and dirty bounding boxes for partial
   rasterization.

   Area: Geospatial and GIS

   See also: `GEO_MAP`, `DRAW_RASTER`, `GEO_WORLD` *)
signature GEO_ANIM =
sig
  (* ---- Types ---- *)

  (* Easing curve mapping normalized progress `t in [0, 1]` to `[0, 1]`. *)
  datatype easing =
      EaseLinear               (* Constant-speed linear progression `t`. *)
    | EaseInOutQuad            (* Symmetric quadratic ease-in and ease-out. *)
    | EaseInOutCubic           (* Symmetric cubic ease-in and ease-out. *)
    | EaseOutCubic             (* Decelerating cubic ease-out. *)
    | EaseInOutSine            (* Smooth sinusoidal ease-in and ease-out. *)
    | EaseCustom of real -> real (* User-supplied easing function over `[0, 1]`. *)

  (* ---- Easing and frame sampling ---- *)

  (* `evalEasing e t` evaluates easing curve `e` on clamped progress `t in [0.0, 1.0]`.

     Example: `Real.== (GeoAnim.evalEasing GeoAnim.EaseInOutCubic 0.0, 0.0) andalso Real.== (GeoAnim.evalEasing GeoAnim.EaseInOutCubic 1.0, 1.0)` *)
  val evalEasing : easing -> real -> real

  (* `sampleFrames n mkMap` samples `n` `Draw.scene` frames across `t in [0.0, 1.0]` ready for `DrawRaster` and APNG encoding.

     Raises: `GisError.GisError` with `InvalidGeometry` if `n < 1`.

     Example: `let val frames = GeoAnim.sampleFrames 3 (fn t => GeoMap.withTitle (Real.toString t) GeoMap.empty) in Vector.length frames = 3 end` *)
  val sampleFrames : int -> (real -> GeoMap.t) -> Draw.scene vector

  (* ---- Globe rotation, projection morphing, and temporal choropleths ---- *)

  (* `rotateGlobeFrames cfg` renders `frames` Orthographic globe frames rotating smoothly across `t in [0.0, 1.0]`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `frames < 1` or angles are invalid.

     Figure: Keyframe strip (`t = 0.0, 0.33, 0.67, 1.0`) of an Orthographic globe rotating from the Americas to East Asia.

         let
           val book = FontBook.default ()
           val grat : GeoMap.graticule_options = {
             lonStepDeg = 45.0, latStepDeg = 30.0,
             lonRangeDeg = (~180.0, 180.0), latRangeDeg = (~60.0, 60.0),
             minorDivisions = 1, majorWidthPt = 0.35,
             majorColor = Color.fromRgb8 (195, 205, 215), minorColor = NONE,
             showLabels = false, labelSizePt = 6.0,
             drawBorder = true, borderColor = SOME (Color.fromRgb8 (80, 95, 110))
           }
           val base = GeoMap.withFontBook book
             (GeoMap.withSize (115.0, 115.0)
               (GeoMap.withPadding {top = 6.0, right = 6.0, bottom = 6.0, left = 6.0}
                 (GeoMap.withGraticule grat
                   (GeoMap.addSpherePolygons {
                     id = "w",
                     features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}],
                     defaultStyle = {fill = SOME (Color.fromRgb8 (165, 195, 168)), stroke = SOME (Color.fromRgb8 (60, 80, 65)), strokeWidthPt = 0.4, dash = []}
                   } GeoMap.empty))))
           val frames = rotateGlobeFrames {
             frames = 4,
             startLonDeg = ~75.0,
             endLonDeg = 105.0,
             startLatDeg = 20.0,
             endLatDeg = 20.0,
             startRollDeg = 0.0,
             endRollDeg = 0.0,
             easing = EaseInOutSine,
             baseMap = base
           }
           val panels = Vector.foldr (fn (sc, acc) => VizFigure.single (VizFigure.fromScene sc) :: acc) [] frames
         in
           VizFigure.toDraw book (VizFigure.withTitle "Rotating Orthographic Globe Keyframes" (VizFigure.row 6.0 panels))
         end

     Example: `let val base = GeoMap.addSpherePolygons {id = "w", features = [{id = "w", polygon = GeoWorld.worldSphere, style = NONE}], defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.5, dash = []}} (GeoMap.withSize (120.0, 120.0) GeoMap.empty) val fs = GeoAnim.rotateGlobeFrames {frames = 3, startLonDeg = ~30.0, endLonDeg = 30.0, startLatDeg = 20.0, endLatDeg = 20.0, startRollDeg = 0.0, endRollDeg = 0.0, easing = GeoAnim.EaseInOutSine, baseMap = base} in Vector.length fs = 3 end` *)
  val rotateGlobeFrames : {
    frames : int,
    startLonDeg : real,
    endLonDeg : real,
    startLatDeg : real,
    endLatDeg : real,
    startRollDeg : real,
    endRollDeg : real,
    easing : easing,
    baseMap : GeoMap.t
  } -> Draw.scene vector

  (* `morphProjFrames cfg` smoothly interpolates projection center, roll, and optional extent across `t in [0.0, 1.0]`.

     Raises: `GisError.GisError` with `InvalidGeometry` if `frames < 1` or parameters are invalid.

     Figure: Keyframe strip interpolating projection center and geographic extent across three frames via `morphProjFrames`.

         let
           val book = FontBook.default ()
           val base = GeoMap.withFontBook book
             (GeoMap.withSize (148.0, 108.0)
               (GeoMap.withPadding {top = 6.0, right = 6.0, bottom = 6.0, left = 6.0}
                 (GeoMap.withCrs (Crs.fromProjString "+proj=laea +datum=WGS84 +units=m +no_defs")
                   (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                     (GeoMap.addPolygons {
                       id = "land",
                       features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
                       defaultStyle = {fill = SOME (Color.fromRgb8 (205, 220, 208)), stroke = SOME (Color.fromRgb8 (70, 90, 75)), strokeWidthPt = 0.45, dash = []}
                     } GeoMap.empty)))))
           val frames = morphProjFrames {
             frames = 3,
             fromParams = {
               lon0Deg = ~80.0, lat0Deg = 35.0, rollDeg = 0.0,
               extent = SOME {minX = ~130.0, minY = 5.0, maxX = ~40.0, maxY = 60.0}
             },
             toParams = {
               lon0Deg = 15.0, lat0Deg = 48.0, rollDeg = 0.0,
               extent = SOME {minX = ~15.0, minY = 30.0, maxX = 45.0, maxY = 65.0}
             },
             easing = EaseInOutCubic,
             baseMap = base
           }
           val panels = Vector.foldr (fn (sc, acc) => VizFigure.single (VizFigure.fromScene sc) :: acc) [] frames
         in
           VizFigure.toDraw book (VizFigure.withTitle "Projection & Extent Morph Keyframes" (VizFigure.row 8.0 panels))
         end

     Example: `let val fs = GeoAnim.morphProjFrames {frames = 3, fromParams = {lon0Deg = 0.0, lat0Deg = 0.0, rollDeg = 0.0, extent = NONE}, toParams = {lon0Deg = 60.0, lat0Deg = 10.0, rollDeg = 0.0, extent = NONE}, easing = GeoAnim.EaseInOutCubic, baseMap = GeoMap.withSize (160.0, 100.0) GeoMap.empty} in Vector.length fs = 3 end` *)
  val morphProjFrames : {
    frames : int,
    fromParams : {
      lon0Deg : real,
      lat0Deg : real,
      rollDeg : real,
      extent : GeoGeom.bbox option
    },
    toParams : {
      lon0Deg : real,
      lat0Deg : real,
      rollDeg : real,
      extent : GeoGeom.bbox option
    },
    easing : easing,
    baseMap : GeoMap.t
  } -> Draw.scene vector

  (* `temporalChoroplethFrames cfg` renders `frames` scenes linearly interpolating time-series feature values.

     Raises: `GisError.GisError` with `InvalidGeometry` if `frames < 1`.

     Figure: Temporal choropleth keyframe strip interpolating regional values from 2000 to 2020.

         let
           val book = FontBook.default ()
           val eu = List.filter (fn c => #continent c = "Europe") GeoWorld.worldCountries
           val feats = List.map (fn c =>
             let val v0 = #gdpPerCapitaK c * 0.65
                 val v1 = #gdpPerCapitaK c * 1.15
             in {id = #iso3 c, geometry = #geometry c, series = [(2000.0, v0), (2020.0, v1)]} end) eu
           val base = GeoMap.withFontBook book
             (GeoMap.withLegend GeoMap.LegendNone
               (GeoMap.withExtent {minX = ~12.0, minY = 35.0, maxX = 32.0, maxY = 62.0}
                 (GeoMap.withSize (148.0, 118.0) (GeoMap.withCrs (Crs.fromEpsg 8857) GeoMap.empty))))
           val frames = temporalChoroplethFrames {
             frames = 3,
             layerId = "gdp_ts",
             features = feats,
             colorScale = VizScale.Sequential ColorPalette.viridis,
             domain = (10.0, 85.0),
             noDataColor = Color.fromRgb8 (215, 220, 225),
             noDataLabel = NONE,
             legendTitle = SOME (fn yr => "Year " ^ Int.toString (Real.round yr)),
             precision = SOME 0,
             stroke = SOME Color.white,
             strokeWidthPt = 0.4,
             easing = EaseLinear,
             baseMap = base
           }
           val panels = Vector.foldr (fn (sc, acc) => VizFigure.single (VizFigure.fromScene sc) :: acc) [] frames
         in
           VizFigure.toDraw book (VizFigure.withTitle "Temporal Choropleth Keyframes (2000 -> 2020)" (VizFigure.row 8.0 panels))
         end

     Example: `let val sq = Wkt.fromString "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))" val fs = GeoAnim.temporalChoroplethFrames {frames = 3, layerId = "ts", features = [{id = "a", geometry = sq, series = [(0.0, 0.0), (1.0, 10.0)]}], colorScale = VizScale.Sequential ColorPalette.viridis, domain = (0.0, 10.0), noDataColor = Color.black, noDataLabel = NONE, legendTitle = NONE, precision = SOME 1, stroke = SOME Color.white, strokeWidthPt = 0.5, easing = GeoAnim.EaseLinear, baseMap = GeoMap.withSize (160.0, 120.0) GeoMap.empty} in Vector.length fs = 3 end` *)
  val temporalChoroplethFrames : {
    frames : int,
    layerId : string,
    features : {
      id : string,
      geometry : GeoGeom.t,
      series : (real * real) list
    } list,
    colorScale : VizScale.color_scale,
    domain : real * real,
    noDataColor : Color.t,
    noDataLabel : string option,
    legendTitle : (real -> string) option,
    precision : int option,
    stroke : Color.t option,
    strokeWidthPt : real,
    easing : easing,
    baseMap : GeoMap.t
  } -> Draw.scene vector

  (* ---- Dirty region diffing for DrawRaster.clipRectPx ---- *)

  (* `mapDiff (cm0, cm1)` computes merged screen-space dirty bounding boxes between compiled maps `cm0` and `cm1`.

     Figure: Dirty bounding box computed by `mapDiff` highlighting only the modified feature region between two compiled frames.

         let
           val book = FontBook.default ()
           val sqL = Wkt.fromString "POLYGON ((-30 -10, -10 -10, -10 10, -30 10, -30 -10))"
           val sqR = Wkt.fromString "POLYGON ((10 -10, 30 -10, 30 10, 10 10, 10 -10))"
           fun mk (title, vL, vR) =
             GeoMap.withFontBook book
               (GeoMap.withTitle title
                 (GeoMap.withLegend GeoMap.LegendNone
                   (GeoMap.withExtent {minX = ~40.0, minY = ~18.0, maxX = 40.0, maxY = 18.0}
                     (GeoMap.withSize (210.0, 125.0)
                       (GeoMap.withCrs Crs.crs84
                         (GeoMap.addChoropleth {
                           id = "c",
                           features = [{id = "L", geometry = sqL, value = SOME vL}, {id = "R", geometry = sqR, value = SOME vR}],
                           colorScale = VizScale.Sequential ColorPalette.viridis,
                           domain = (0.0, 100.0),
                           noDataColor = Color.black, noDataLabel = NONE, legendTitle = NONE,
                           precision = NONE, stroke = SOME Color.white, strokeWidthPt = 0.6
                         } GeoMap.empty))))))
           val cm0 = GeoMap.compile (mk ("Frame t0", 20.0, 85.0))
           val cm1 = GeoMap.compile (mk ("Frame t1 + Dirty Rect", 20.0, 15.0))
           val dirty = mapDiff (cm0, cm1)
           val dirtyOverlay = List.map (fn bx =>
             Draw.FillAndStroke {
               contours = DrawPath.rect bx,
               rule = Draw.NonZero,
               fill = Draw.Solid (Color.withAlpha 0.14 (Vector.sub (ColorPalette.okabeIto, 5))),
               style = {widthPt = 1.6, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [4.0, 2.5], dashOffset = 0.0},
               stroke = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 5))
             }) dirty
           val sc1 = GeoMap.scene cm1
           val sc1Annotated = {
             widthPt = #widthPt sc1,
             heightPt = #heightPt sc1,
             background = #background sc1,
             root = Draw.Group (#root sc1 :: dirtyOverlay)
           }
         in
           VizFigure.toDraw book (VizFigure.withTitle "Incremental Frame Diff (mapDiff)"
             (VizFigure.row 8.0 [VizFigure.single (VizFigure.fromScene (GeoMap.scene cm0)),
                                 VizFigure.single (VizFigure.fromScene sc1Annotated)]))
         end

     Example: `let val cm = GeoMap.compile GeoMap.empty in List.null (GeoAnim.mapDiff (cm, cm)) end` *)
  val mapDiff : GeoMap.compiled_map * GeoMap.compiled_map -> Geom2d.box list

  (* `dirtyRectsPx cfg (cm0, cm1)` converts `mapDiff (cm0, cm1)` padded by `padPt` into `DrawRaster.rect_px` boxes.

     Example: `let val cm = GeoMap.compile GeoMap.empty in List.null (GeoAnim.dirtyRectsPx {dpi = 72.0, padPt = 2.0} (cm, cm)) end` *)
  val dirtyRectsPx : {
    dpi : real,
    padPt : real
  } -> GeoMap.compiled_map * GeoMap.compiled_map -> DrawRaster.rect_px list
end
