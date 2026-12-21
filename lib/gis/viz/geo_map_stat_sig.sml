(* Polymorphic statistical cartography combinators: classified choropleths
   (Fisher-Jenks, Quantile, Equal, StdDev, Head-Tail), graduated bubbles,
   geodesic flow arcs, H3 hexagonal spatial binning, and VizFigure faceting.

   Area: Geospatial and GIS

   Figure: Heterogeneous `VizFigure` dashboard composing a `GeoMap.toPanel` choropleth, a metric bar chart, and a drainage DAG panel.

       let
         val book = FontBook.default ()
         val th = VizTheme.publication
         val rows = Vector.fromList GeoWorld.worldCountries
         val m = GeoMap.withFontBook book
           (GeoMap.withSize (250.0, 196.0)
             (GeoMap.withTitle "GDP / Capita (Fisher-Jenks)"
               (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                 (choroplethBy {
                   layerId = "gdp",
                   featureId = #iso3,
                   geometry = #geometry,
                   value = fn c => SOME (#gdpPerCapitaK c),
                   method = ClassJenks,
                   numClasses = 4,
                   colormap = ColorPalette.viridis,
                   noDataColor = NONE,
                   noDataLabel = NONE,
                   legendTitle = SOME "$k",
                   precision = SOME 0,
                   stroke = SOME Color.white,
                   strokeWidthPt = 0.4
                 } rows GeoMap.empty))))
         val chartW = 190.0
         val chartH = 94.0
         val bars = [
           ("North America", 58.0, 4),
           ("Europe", 42.0, 0),
           ("Asia", 24.0, 2),
           ("South America", 12.0, 5)
         ]
         val chartNodes = List.tabulate (List.length bars, fn i =>
           let
             val (lbl, v, ci) = List.nth (bars, i)
             val y = 26.0 + Real.fromInt i * 16.0
             val bw = (v / 65.0) * 92.0
             val col = Vector.sub (ColorPalette.okabeIto, ci)
             val para = FontLayout.layoutParagraph {
               book = book, typeface = #typeface th, sizePt = 7.0,
               maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
               wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
             } lbl
           in
             Draw.Group [
               Draw.Paragraph {origin = Geom2d.pt (10.0, y + 1.0), paragraph = para, paint = Draw.Solid Color.black},
               Draw.Fill {
                 contours = DrawPath.rect {minX = 84.0, minY = y, maxX = 84.0 + bw, maxY = y + 10.0},
                 rule = Draw.NonZero,
                 paint = Draw.Solid col
               }
             ]
           end)
         val cTitle = Draw.Paragraph {
           origin = Geom2d.pt (10.0, 8.0),
           paragraph = FontLayout.layoutParagraph {
             book = book, typeface = #typeface th, sizePt = 8.5,
             maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
             wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
           } "Regional Mean Index",
           paint = Draw.Solid Color.black
         }
         val chartPanel = VizFigure.fromScene {
           widthPt = chartW, heightPt = chartH, background = SOME Color.white,
           root = Draw.Group (cTitle :: chartNodes)
         }
         val dagNodes = [
           Draw.Paragraph {
             origin = Geom2d.pt (10.0, 8.0),
             paragraph = FontLayout.layoutParagraph {
               book = book, typeface = #typeface th, sizePt = 8.5,
               maxWidthPt = NONE, lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
               wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
             } "Drainage Network Topology",
             paint = Draw.Solid Color.black
           },
           Draw.Stroke {
             contours = [
               [Geom2d.SegLine (Geom2d.pt (42.0, 38.0), Geom2d.pt (95.0, 58.0))],
               [Geom2d.SegLine (Geom2d.pt (148.0, 38.0), Geom2d.pt (95.0, 58.0))],
               [Geom2d.SegLine (Geom2d.pt (95.0, 58.0), Geom2d.pt (95.0, 80.0))]
             ],
             style = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
             paint = Draw.Solid (Color.fromRgb8 (70, 120, 175))
           }
         ] @ List.map (fn (cx, cy, col) =>
           Draw.FillAndStroke {
             contours = DrawPath.circle (Geom2d.pt (cx, cy), 6.5),
             rule = Draw.NonZero,
             fill = Draw.Solid col,
             style = {widthPt = 0.8, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
             stroke = Draw.Solid Color.white
           }) [
             (42.0, 38.0, Vector.sub (ColorPalette.okabeIto, 4)),
             (148.0, 38.0, Vector.sub (ColorPalette.okabeIto, 4)),
             (95.0, 58.0, Vector.sub (ColorPalette.okabeIto, 2)),
             (95.0, 80.0, Vector.sub (ColorPalette.okabeIto, 5))
           ]
         val dagPanel = VizFigure.fromScene {
           widthPt = chartW, heightPt = chartH, background = SOME Color.white,
           root = Draw.Group dagNodes
         }
         val rightCol = VizFigure.col 8.0 [VizFigure.single chartPanel, VizFigure.single dagPanel]
       in
         VizFigure.toDraw book (VizFigure.withTitle "Geospatial VizFigure Dashboard"
           (VizFigure.row 8.0 [VizFigure.single (GeoMap.toPanel m), rightCol]))
       end

   See also: `GEO_MAP`, `VIZ_SCALE`, `VIZ_LEGEND`, `VIZ_FIGURE`, `H3` *)
signature GEO_MAP_STAT =
sig
  (* ---- Types ---- *)

  (* Classification method for thematic choropleth and H3 hex-bin maps. *)
  datatype class_method =
      ClassEqual                  (* Equal-width intervals spanning `[min, max]`. *)
    | ClassQuantile               (* Equal-count quantile intervals. *)
    | ClassJenks                  (* Exact Fisher-Jenks natural breaks minimizing within-class SSD. *)
    | ClassStdDev                 (* Standard-deviation intervals centered at the sample mean. *)
    | ClassHeadTail               (* Jiang (2013) recursive head/tail breaks for heavy-tailed distributions. *)
    | ClassManual of real vector  (* Caller-supplied sorted ascending break edges `#[b_0, ..., b_k]`. *)
    | ClassContinuous             (* Continuous perceptual Oklab gradient over `[min, max]`. *)

  (* Aggregation reducer applied to row values inside each H3 hexagonal bin. *)
  datatype bin_agg =
      AggCount (* Count of rows falling in each H3 cell. *)
    | AggSum   (* Sum of row weights falling in each H3 cell. *)
    | AggMean  (* Arithmetic mean of row weights in each H3 cell. *)
    | AggMin   (* Minimum row weight in each H3 cell. *)
    | AggMax   (* Maximum row weight in each H3 cell. *)

  (* ---- Classification helper ---- *)

  (* `classifyScale cfg` computes a `VizScale.color_scale`, data domain, and break edges for `values`.

     Uses `VizScale.Binned` for classified methods and `VizScale.Sequential` for `ClassContinuous`.

     Figure: Comparison of `ClassJenks`, `ClassQuantile`, `ClassEqual`, and `ClassHeadTail` choropleth classifications.

         let
           val book = FontBook.default ()
           val rows = Vector.fromList GeoWorld.worldCountries
           val methods = [
             ("Fisher-Jenks", ClassJenks),
             ("Quantile", ClassQuantile),
             ("Equal Interval", ClassEqual),
             ("Head-Tail", ClassHeadTail)
           ]
           val panels = List.map (fn (lbl, meth) =>
             VizFigure.single (GeoMap.toPanel (
               GeoMap.withFontBook book
                 (GeoMap.withSize (210.0, 128.0)
                   (GeoMap.withLegend GeoMap.LegendNone
                     (GeoMap.withTitle lbl
                       (choroplethBy {
                         layerId = "gdp",
                         featureId = #iso3,
                         geometry = #geometry,
                         value = fn c => SOME (#gdpPerCapitaK c),
                         method = meth,
                         numClasses = 4,
                         colormap = ColorPalette.viridis,
                         noDataColor = NONE,
                         noDataLabel = NONE,
                         legendTitle = NONE,
                         precision = SOME 0,
                         stroke = SOME Color.white,
                         strokeWidthPt = 0.35
                       } rows GeoMap.empty))))))) methods
         in
           VizFigure.toDraw book (VizFigure.withTitle "Choropleth Classification Comparison"
             (VizFigure.grid {rows = 2, cols = 2, gapPt = 8.0} panels))
         end

     Example: `let val r = GeoMapStat.classifyScale {values = Vector.fromList [1.0, 2.0, 10.0, 11.0], method = GeoMapStat.ClassJenks, numClasses = 2, palette = ColorPalette.okabeIto, colormap = ColorPalette.viridis} in case #colorScale r of VizScale.Binned {breaks, colors} => Vector.length breaks = 3 andalso Vector.length colors = 2 | _ => false end` *)
  val classifyScale : {
    values : real vector,
    method : class_method,
    numClasses : int,
    palette : Color.t vector,
    colormap : (real * Color.t) list
  } -> {
    colorScale : VizScale.color_scale,
    domain : real * real,
    breaks : real vector option
  }

  (* ---- Polymorphic thematic mapping combinators ---- *)

  (* `choroplethBy cfg rows m` classifies `#value` across `rows` and adds a choropleth layer with legend to `m`.

     Figure: World choropleth produced by `choroplethBy` using `ClassJenks` (`k = 5`) and `ColorPalette.plasma`.

         let
           val book = FontBook.default ()
           val rows = Vector.fromList GeoWorld.worldCountries
           val m = GeoMap.withFontBook book
             (GeoMap.withTitle "Global GDP per Capita (choroplethBy)"
               (GeoMap.withSize (460.0, 240.0)
                 (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                   (choroplethBy {
                     layerId = "gdp",
                     featureId = #iso3,
                     geometry = #geometry,
                     value = fn c => SOME (#gdpPerCapitaK c),
                     method = ClassJenks,
                     numClasses = 5,
                     colormap = ColorPalette.plasma,
                     noDataColor = NONE,
                     noDataLabel = NONE,
                     legendTitle = SOME "GDP/cap ($k)",
                     precision = SOME 0,
                     stroke = SOME Color.white,
                     strokeWidthPt = 0.4
                   } rows GeoMap.empty))))
         in
           GeoMap.toDraw m
         end

     Example: `let val rows = Vector.fromList GeoWorld.worldCountries val m = GeoMapStat.choroplethBy {layerId = "gdp", featureId = #iso3, geometry = #geometry, value = fn c => SOME (#gdpPerCapitaK c), method = GeoMapStat.ClassJenks, numClasses = 4, colormap = ColorPalette.viridis, noDataColor = NONE, noDataLabel = NONE, legendTitle = SOME "GDP/cap", precision = SOME 1, stroke = SOME Color.white, strokeWidthPt = 0.4} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end` *)
  val choroplethBy : {
    layerId : string,
    featureId : 'row -> string,
    geometry : 'row -> GeoGeom.t,
    value : 'row -> real option,
    method : class_method,
    numClasses : int,
    colormap : (real * Color.t) list,
    noDataColor : Color.t option,
    noDataLabel : string option,
    legendTitle : string option,
    precision : int option,
    stroke : Color.t option,
    strokeWidthPt : real
  } -> 'row vector -> GeoMap.t -> GeoMap.t

  (* `bubblesBy cfg rows m` adds a graduated-symbol bubble layer with automatic size legend to `m`.

     Figure: Proportional city population symbols generated via `bubblesBy` with `VizScale.AreaLinear`.

         let
           val book = FontBook.default ()
           val rows = Vector.fromList GeoWorld.majorCities
           val base = GeoMap.withFontBook book
             (GeoMap.withTitle "Major World Cities (bubblesBy)"
               (GeoMap.withSize (460.0, 240.0)
                 (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                   (GeoMap.addPolygons {
                     id = "land",
                     features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
                     defaultStyle = {fill = SOME (Color.fromRgb8 (232, 236, 230)), stroke = SOME (Color.fromRgb8 (145, 155, 150)), strokeWidthPt = 0.45, dash = []}
                   } GeoMap.empty))))
           val m = bubblesBy {
             layerId = "cities",
             lonLat = fn c => (#lonDeg c, #latDeg c),
             value = #populationM,
             sizeScale = VizScale.AreaLinear,
             radiusRangePt = (2.0, 10.0),
             fill = Color.withAlpha 0.55 (Vector.sub (ColorPalette.okabeIto, 4)),
             stroke = Color.fromRgb8 (20, 45, 80),
             strokeWidthPt = 0.65,
             legendTitle = SOME "Population (M)"
           } rows base
         in
           GeoMap.toDraw m
         end

     Example: `let val rows = Vector.fromList GeoWorld.majorCities val m = GeoMapStat.bubblesBy {layerId = "cities", lonLat = fn c => (#lonDeg c, #latDeg c), value = #populationM, sizeScale = VizScale.AreaLinear, radiusRangePt = (2.0, 9.0), fill = Color.withAlpha 0.5 Color.black, stroke = Color.black, strokeWidthPt = 0.7, legendTitle = SOME "Pop (M)"} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end` *)
  val bubblesBy : {
    layerId : string,
    lonLat : 'row -> real * real,
    value : 'row -> real,
    sizeScale : VizScale.size_scale,
    radiusRangePt : real * real,
    fill : Color.t,
    stroke : Color.t,
    strokeWidthPt : real,
    legendTitle : string option
  } -> 'row vector -> GeoMap.t -> GeoMap.t

  (* `arcsBy cfg rows m` adds geodesic flow arcs derived from `rows` onto `m`.

     Example: `let val rows = Vector.fromList [{id = "a1", src = (~74.0, 40.7), dst = (~0.1, 51.5), w = 10.0}] val m = GeoMapStat.arcsBy {layerId = "flows", arcId = #id, fromLonLat = #src, toLonLat = #dst, value = fn r => SOME (#w r), colormap = SOME ColorPalette.plasma, defaultColor = Color.black, widthPt = 1.2, arrow = NONE, arrowSizePt = 6.0, segments = 20} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end` *)
  val arcsBy : {
    layerId : string,
    arcId : 'row -> string,
    fromLonLat : 'row -> real * real,
    toLonLat : 'row -> real * real,
    value : 'row -> real option,
    colormap : (real * Color.t) list option,
    defaultColor : Color.t,
    widthPt : real,
    arrow : DrawArrow.spec option,
    arrowSizePt : real,
    segments : int
  } -> 'row vector -> GeoMap.t -> GeoMap.t

  (* `h3BinBy cfg rows m` aggregates `rows` into Uber H3 hexagons at `resolution` and colors them via `method`.

     Raises: `GisError.GisError` with `InvalidGridCell` if `resolution` is outside `0..15`.

     Figure: Spatial H3 hexagonal binning (`h3BinBy`) aggregating global city populations at resolution 1.

         let
           val book = FontBook.default ()
           val rows = Vector.fromList GeoWorld.majorCities
           val base = GeoMap.withFontBook book
             (GeoMap.withTitle "H3 Spatial Aggregation of Global Cities (Res 1)"
               (GeoMap.withSize (460.0, 240.0)
                 (GeoMap.withGraticule GeoMap.defaultGraticuleOptions
                   (GeoMap.addPolygons {
                     id = "land",
                     features = [{id = "w", geometry = GeoWorld.worldOutline, style = NONE}],
                     defaultStyle = {fill = SOME (Color.fromRgb8 (236, 238, 234)), stroke = SOME (Color.fromRgb8 (155, 160, 155)), strokeWidthPt = 0.45, dash = []}
                   } GeoMap.empty))))
           val m = h3BinBy {
             layerId = "h3pop",
             lonLat = fn c => (#lonDeg c, #latDeg c),
             weight = SOME #populationM,
             resolution = 1,
             agg = AggSum,
             method = ClassQuantile,
             numClasses = 4,
             colormap = ColorPalette.viridis,
             stroke = SOME Color.white,
             strokeWidthPt = 0.5,
             legendTitle = SOME "City Pop Sum (M)"
           } rows base
         in
           GeoMap.toDraw m
         end

     Example: `let val rows = Vector.fromList GeoWorld.majorCities val m = GeoMapStat.h3BinBy {layerId = "h3pop", lonLat = fn c => (#lonDeg c, #latDeg c), weight = SOME #populationM, resolution = 1, agg = GeoMapStat.AggSum, method = GeoMapStat.ClassQuantile, numClasses = 3, colormap = ColorPalette.viridis, stroke = SOME Color.white, strokeWidthPt = 0.5, legendTitle = SOME "Pop Sum"} rows GeoMap.empty in #widthPt (GeoMap.toDraw m) > 0.0 end` *)
  val h3BinBy : {
    layerId : string,
    lonLat : 'row -> real * real,
    weight : ('row -> real) option,
    resolution : int,
    agg : bin_agg,
    method : class_method,
    numClasses : int,
    colormap : (real * Color.t) list,
    stroke : Color.t option,
    strokeWidthPt : real,
    legendTitle : string option
  } -> 'row vector -> GeoMap.t -> GeoMap.t

  (* `facetMaps cfg rows baseMap` groups `rows` by `facetBy` and arranges per-facet maps in a `VizFigure.grid`.

     Figure: 2 x 2 small-multiples grid (`facetMaps`) comparing continental country GDP choropleths.

         let
           val book = FontBook.default ()
           val subset = Vector.fromList (List.filter (fn c =>
             #continent c = "Europe" orelse #continent c = "South America"
             orelse #continent c = "Africa" orelse #continent c = "Asia") GeoWorld.worldCountries)
           val fig = facetMaps {
             facetBy = #continent,
             cols = 2,
             gapPt = 8.0,
             title = SOME "Continental GDP Choropleths (facetMaps)",
             theme = SOME VizTheme.publication,
             panelSize = SOME (210.0, 140.0),
             sharedExtent = false,
             buildMap = fn (_, rs, baseM) =>
               choroplethBy {
                 layerId = "gdp",
                 featureId = #iso3,
                 geometry = #geometry,
                 value = fn c => SOME (#gdpPerCapitaK c),
                 method = ClassQuantile,
                 numClasses = 4,
                 colormap = ColorPalette.viridis,
                 noDataColor = NONE,
                 noDataLabel = NONE,
                 legendTitle = NONE,
                 precision = SOME 0,
                 stroke = SOME Color.white,
                 strokeWidthPt = 0.4
               } rs (GeoMap.withLegend GeoMap.LegendNone baseM)
           } subset GeoMap.empty
         in
           VizFigure.toDraw book fig
         end

     Example: `let val rows = Vector.fromList (List.take (GeoWorld.worldCountries, 6)) val fig = GeoMapStat.facetMaps {facetBy = #continent, cols = 2, gapPt = 8.0, title = SOME "By Continent", theme = NONE, panelSize = SOME (180.0, 120.0), sharedExtent = false, buildMap = fn (_, rs, m) => GeoMap.addPolygons {id = "c", features = Vector.foldr (fn (c, acc) => {id = #iso3 c, geometry = #geometry c, style = NONE} :: acc) [] rs, defaultStyle = {fill = SOME Color.black, stroke = NONE, strokeWidthPt = 0.4, dash = []}} m} rows GeoMap.empty val comp = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels comp) >= 1 end` *)
  val facetMaps : {
    facetBy : 'row -> string,
    cols : int,
    gapPt : real,
    title : string option,
    theme : VizTheme.t option,
    panelSize : (real * real) option,
    sharedExtent : bool,
    buildMap : string * 'row vector * GeoMap.t -> GeoMap.t
  } -> 'row vector -> GeoMap.t -> VizFigure.t
end
