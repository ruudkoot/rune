(* libraries: test/unit color geom2d math/float font draw viz plot gis gis/viz *)
(* Unit tests for GeoMapStat polymorphic combinators (choroplethBy, bubblesBy,
   arcsBy, h3BinBy, facetMaps) and heterogeneous VizFigure composition
   alongside Plot.toPanel (docs/plans/lib/gis.md, M18). *)
structure GisVizStatFacetTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G2 = Geom2d
  structure W = GeoWorld
  structure GM = GeoMap
  structure GS = GeoMapStat

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun testClassifyAndChoroplethBy () =
    let
      val rows = Vector.fromList W.worldCountries
      val vals = Vector.map #gdpPerCapitaK rows
      val methods = [
        GS.ClassEqual,
        GS.ClassQuantile,
        GS.ClassJenks,
        GS.ClassStdDev,
        GS.ClassHeadTail,
        GS.ClassManual (Vector.fromList [0.0, 5.0, 20.0, 90.0]),
        GS.ClassContinuous
      ]
      val scales = List.map (fn meth =>
        GS.classifyScale {
          values = vals,
          method = meth,
          numClasses = 4,
          palette = ColorPalette.okabeIto,
          colormap = ColorPalette.viridis
        }) methods

      val mChoro = GS.choroplethBy {
        layerId = "gdp",
        featureId = #iso3,
        geometry = #geometry,
        value = fn c => SOME (#gdpPerCapitaK c),
        method = GS.ClassJenks,
        numClasses = 5,
        colormap = ColorPalette.viridis,
        noDataColor = NONE,
        noDataLabel = NONE,
        legendTitle = SOME "GDP/cap (kUSD)",
        precision = SOME 1,
        stroke = SOME Color.white,
        strokeWidthPt = 0.4
      } rows (GM.withSize (440.0, 240.0) GM.empty)
      val sc = GM.toDraw mChoro
    in
      check ("All 7 GeoMapStat.class_method variants produce valid scales",
        List.length scales = 7
        andalso (case #colorScale (List.nth (scales, 2)) of
                   VizScale.Binned {breaks, colors} =>
                     Vector.length breaks = 5 andalso Vector.length colors = 4
                 | _ => false)
        andalso (case #colorScale (List.last scales) of
                   VizScale.Sequential _ => true
                 | _ => false));
      check ("choroplethBy builds a full world choropleth scene",
        Real.== (#widthPt sc, 440.0)
        andalso List.length (GM.featureSnapshots (GM.compile mChoro)) >= 30)
    end

  fun testBubblesByArcsByH3BinBy () =
    let
      val cities = Vector.fromList W.majorCities
      val mBub = GS.bubblesBy {
        layerId = "cities",
        lonLat = fn c => (#lonDeg c, #latDeg c),
        value = #populationM,
        sizeScale = VizScale.AreaLinear,
        radiusRangePt = (2.0, 9.0),
        fill = Color.withAlpha 0.5 (Color.fromRgb8 (40, 120, 200)),
        stroke = Color.black,
        strokeWidthPt = 0.6,
        legendTitle = SOME "Population"
      } cities GM.empty

      val flights = Vector.fromList [
        {id = "f1", a = (~74.0, 40.7), b = (~0.1, 51.5), pax = 8.0},
        {id = "f2", a = (2.35, 48.86), b = (139.69, 35.69), pax = 5.0},
        {id = "f3", a = (~118.2, 34.05), b = (151.2, ~33.87), pax = 3.0}
      ]
      val mArc = GS.arcsBy {
        layerId = "flights",
        arcId = #id,
        fromLonLat = #a,
        toLonLat = #b,
        value = fn r => SOME (#pax r),
        colormap = SOME ColorPalette.plasma,
        defaultColor = Color.black,
        widthPt = 1.2,
        arrow = SOME (DrawArrow.parseGraphvizSpec "normal"),
        arrowSizePt = 5.5,
        segments = 20
      } flights mBub

      val aggs = [GS.AggCount, GS.AggSum, GS.AggMean, GS.AggMin, GS.AggMax]
      val h3Maps = List.map (fn ag =>
        GS.h3BinBy {
          layerId = "h3",
          lonLat = fn c => (#lonDeg c, #latDeg c),
          weight = SOME #populationM,
          resolution = 1,
          agg = ag,
          method = GS.ClassQuantile,
          numClasses = 3,
          colormap = ColorPalette.magma,
          stroke = SOME Color.white,
          strokeWidthPt = 0.4,
          legendTitle = SOME "H3"
        } cities GM.empty) aggs

      val cmH3 = GM.compile (List.hd h3Maps)
    in
      check ("bubblesBy + arcsBy compose cleanly into one map",
        List.length (GM.featureSnapshots (GM.compile mArc)) >= List.length W.majorCities + 3);
      check ("h3BinBy aggregates cities across all 5 bin_agg modes",
        List.length h3Maps = 5 andalso List.length (GM.featureSnapshots cmH3) >= 10);
      raises ("h3BinBy rejects invalid resolution", isErr E.InvalidGridCell, fn () =>
        GS.h3BinBy {
          layerId = "bad",
          lonLat = fn c => (#lonDeg c, #latDeg c),
          weight = NONE,
          resolution = 16,
          agg = GS.AggCount,
          method = GS.ClassEqual,
          numClasses = 3,
          colormap = ColorPalette.viridis,
          stroke = NONE,
          strokeWidthPt = 0.4,
          legendTitle = NONE
        } cities GM.empty)
    end

  fun testFacetMapsAndHeterogeneousVizFigure () =
    let
      val subset = Vector.fromList (List.filter (fn c =>
        #continent c = "Europe" orelse #continent c = "South America") W.worldCountries)
      val fig = GS.facetMaps {
        facetBy = #continent,
        cols = 2,
        gapPt = 10.0,
        title = SOME "Regional GDP Choropleths",
        theme = SOME VizTheme.publication,
        panelSize = SOME (200.0, 150.0),
        sharedExtent = false,
        buildMap = fn (_, rs, baseM) =>
          GS.choroplethBy {
            layerId = "gdp",
            featureId = #iso3,
            geometry = #geometry,
            value = fn c => SOME (#gdpPerCapitaK c),
            method = GS.ClassQuantile,
            numClasses = 3,
            colormap = ColorPalette.viridis,
            noDataColor = NONE,
            noDataLabel = NONE,
            legendTitle = NONE,
            precision = SOME 0,
            stroke = SOME Color.white,
            strokeWidthPt = 0.4
          } rs baseM
      } subset GM.empty

      val book = FontBook.default ()
      val compFacets = VizFigure.compile book fig

      (* Compose GeoMap.toPanel alongside Plot.toPanel in VizFigure.row *)
      val mPanel = GM.toPanel (
        GM.withSize (220.0, 150.0) (
          GM.withTitle "World" (
            GM.addSpherePolygons {
              id = "w",
              features = [{id = "land", polygon = W.worldSphere, style = NONE}],
              defaultStyle = {fill = SOME (Color.fromRgb8 (190, 205, 190)), stroke = NONE, strokeWidthPt = 0.4, dash = []}
            } GM.empty)))
      val pPanel = Plot.toPanel (
        Plot.withSizePt (200.0, 150.0) (
          Plot.withTitle "Profile" (
            Plot.plot2d [Plot.fun2dRange ((0.0, 6.28318), Math.sin)])))
      val dashFig = VizFigure.withTitle "Map + Plot Dashboard"
        (VizFigure.row 10.0 [VizFigure.single mPanel, VizFigure.single pPanel])
      val compDash = VizFigure.compile book dashFig
      val extracted = GM.extractPanels compDash
    in
      check ("facetMaps creates one panel per continent in VizFigure.grid",
        Vector.length (#panels compFacets) = 2);
      check ("GeoMap.toPanel composes beside Plot.toPanel in VizFigure",
        Vector.length (#panels compDash) = 2
        andalso List.length extracted = 1
        andalso #widthPt (#scene compDash) >= 420.0)
    end

  fun testHardeningRegressions () =
    let
      val nan = 0.0 / 0.0
      val emptyV = Vector.fromList ([] : real list)
      val nanV = Vector.fromList [nan, Real.posInf, Real.negInf]
      val constV = Vector.fromList [7.0, 7.0, 7.0, 7.0]
      val methods = [
        GS.ClassEqual, GS.ClassQuantile, GS.ClassJenks,
        GS.ClassStdDev, GS.ClassHeadTail,
        GS.ClassManual (Vector.fromList [10.0, nan, 2.0]),
        GS.ClassManual emptyV,
        GS.ClassContinuous
      ]
      val edgeScalesOk = List.all (fn xs =>
        List.all (fn meth =>
          let
            val sc = GS.classifyScale {
              values = xs, method = meth, numClasses = 0,
              palette = Vector.fromList [], colormap = []
            }
            val (lo, hi) = #domain sc
          in
            Real.isFinite lo andalso Real.isFinite hi
          end) methods) [emptyV, nanV, constV]

      val emptyArcs = GS.arcsBy {
        layerId = "emptyCmap",
        arcId = fn _ => "a",
        fromLonLat = fn _ => (0.0, 0.0),
        toLonLat = fn _ => (10.0, 10.0),
        value = fn _ => SOME 1.0,
        colormap = SOME [],
        defaultColor = Color.black,
        widthPt = 1.0,
        arrow = NONE,
        arrowSizePt = 4.0,
        segments = 8
      } (Vector.fromList [()]) (GM.withSize (160.0, 100.0) GM.empty)

      val hugePts = Vector.fromList [
        {lon = 2.35, lat = 48.85, w = 1.0e308},
        {lon = 2.35, lat = 48.85, w = 1.0e308}
      ]
      val mOverflowH3 = GS.h3BinBy {
        layerId = "h3ovf",
        lonLat = fn r => (#lon r, #lat r),
        weight = SOME #w,
        resolution = 2,
        agg = GS.AggSum,
        method = GS.ClassEqual,
        numClasses = 3,
        colormap = [],
        stroke = NONE,
        strokeWidthPt = 0.4,
        legendTitle = NONE
      } hugePts (GM.withSize (160.0, 100.0) GM.empty)

      val maxCols = Option.getOpt (Int.maxInt, 1000000)
      val subset = Vector.fromList (List.take (W.worldCountries, 2))
      val figEdge = GS.facetMaps {
        facetBy = #iso3,
        cols = maxCols,
        gapPt = nan,
        title = NONE,
        theme = NONE,
        panelSize = SOME (120.0, 80.0),
        sharedExtent = true,
        buildMap = fn (_, _, baseM) => baseM
      } subset GM.empty
      val compEdge = VizFigure.compile (FontBook.default ()) figEdge
      val scArc = GM.toDraw emptyArcs
      val scH3 = GM.toDraw mOverflowH3
    in
      check ("classifyScale handles empty, all-NaN, constant, and manual degenerate inputs",
        edgeScalesOk);
      check ("arcsBy with SOME [] colormap falls back to viridis and compiles",
        Real.== (#widthPt scArc, 160.0));
      check ("h3BinBy filters out overflowing AggSum buckets safely",
        Real.== (#widthPt scH3, 160.0));
      check ("facetMaps handles cols=Int.maxInt and NaN gapPt without Overflow",
        Vector.length (#panels compEdge) = 2)
    end

  val tests =
    Test.describe "gis/viz/stat_facet"
      [Test.it "classify-and-choroplethBy" testClassifyAndChoroplethBy,
       Test.it "bubbles-arcs-h3BinBy" testBubblesByArcsByH3BinBy,
       Test.it "facetMaps-and-vizfigure" testFacetMapsAndHeterogeneousVizFigure,
       Test.it "hardening-regressions" testHardeningRegressions]
end

structure GisVizStatFacetMain = Main (struct val name = "gis/viz/stat_facet" val tests = GisVizStatFacetTests.tests end)
val () = GisVizStatFacetMain.main ()
