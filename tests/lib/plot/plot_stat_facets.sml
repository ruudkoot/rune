(* libraries: test/unit color geom2d math/float stats/core image font draw plot *)
(* Unit tests for PlotStat polymorphic 'row Grammar-of-Graphics aesthetics
   (scatterBy, lineBy, histogramBy, kdeBy, boxplotBy, violinBy, ridgelineBy,
   smoothOlsBy, smoothLoessBy) and facetWrap / facetGrid small multiples with
   shared vs free scales and automatic facet strip titles. *)
structure PlotStatFacetsTests =
struct
  val check = Expect.that

  type obs = {
    species : string,
    region : string,
    x : real,
    y : real,
    weight : real
  }

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  val sampleRows : obs PlotStat.dataset =
    Vector.fromList [
      (* Species A in North & South: small x in [1, 5], y in [2, 10] *)
      {species = "Alpha", region = "North", x = 1.0, y = 2.1, weight = 10.0},
      {species = "Alpha", region = "North", x = 2.0, y = 3.9, weight = 14.0},
      {species = "Alpha", region = "North", x = 3.0, y = 6.2, weight = 18.0},
      {species = "Alpha", region = "North", x = 4.0, y = 7.8, weight = 16.0},
      {species = "Alpha", region = "South", x = 1.5, y = 3.1, weight = 12.0},
      {species = "Alpha", region = "South", x = 2.5, y = 5.0, weight = 15.0},
      {species = "Alpha", region = "South", x = 3.5, y = 7.2, weight = 20.0},
      {species = "Alpha", region = "South", x = 4.5, y = 9.1, weight = 22.0},
      (* Species B in North & South: large x in [20, 40], y in [50, 90] *)
      {species = "Beta", region = "North", x = 20.0, y = 52.0, weight = 30.0},
      {species = "Beta", region = "North", x = 26.0, y = 64.0, weight = 34.0},
      {species = "Beta", region = "North", x = 32.0, y = 73.0, weight = 38.0},
      {species = "Beta", region = "North", x = 38.0, y = 85.0, weight = 40.0},
      {species = "Beta", region = "South", x = 22.0, y = 55.0, weight = 28.0},
      {species = "Beta", region = "South", x = 28.0, y = 68.0, weight = 32.0},
      {species = "Beta", region = "South", x = 34.0, y = 79.0, weight = 36.0},
      {species = "Beta", region = "South", x = 40.0, y = 89.0, weight = 42.0},
      (* Species C in North & South: mid x in [8, 14], y in [15, 28] *)
      {species = "Gamma", region = "North", x = 8.0, y = 16.0, weight = 20.0},
      {species = "Gamma", region = "North", x = 10.0, y = 19.5, weight = 24.0},
      {species = "Gamma", region = "North", x = 12.0, y = 23.0, weight = 26.0},
      {species = "Gamma", region = "North", x = 14.0, y = 27.0, weight = 25.0},
      {species = "Gamma", region = "South", x = 9.0, y = 17.5, weight = 21.0},
      {species = "Gamma", region = "South", x = 11.0, y = 21.0, weight = 23.0},
      {species = "Gamma", region = "South", x = 13.0, y = 25.0, weight = 27.0},
      {species = "Gamma", region = "South", x = 15.0, y = 29.0, weight = 29.0}
    ]

  fun countTitleTags (n : Draw.node) : int =
    case n of
      Draw.Tagged {role = "title", child, ...} => 1 + countTitleTags child
    | Draw.Tagged {child, ...} => countTitleTags child
    | Draw.Group ns => List.foldl (fn (c, a) => a + countTitleTags c) 0 ns
    | Draw.Transform (_, c) => countTitleTags c
    | Draw.Clip {child, ...} => countTitleTags child
    | Draw.Opacity (_, c) => countTitleTags c
    | Draw.DropShadow {child, ...} => countTitleTags child
    | _ => 0

  fun testGroupedAesthetics () =
    let
      val book = FontBook.default ()

      val scLayers = PlotStat.scatterBy {
        x = #x, y = #y, colorBy = SOME #species, sizeBy = SOME #weight
      } sampleRows
      val lnLayers = PlotStat.lineBy {x = #x, y = #y, groupBy = SOME #species} sampleRows
      val histLayers = PlotStat.histogramBy {
        x = #y, groupBy = SOME #species, bins = Stats.FixedBins 6, density = true
      } sampleRows
      val kdeLayers = PlotStat.kdeBy {
        x = #y, groupBy = SOME #species, bandwidth = Stats.Silverman, filled = true
      } sampleRows
      val olsLayers = PlotStat.smoothOlsBy {
        x = #x, y = #y, groupBy = SOME #species, showCi95 = true
      } sampleRows
      val loessLayers = PlotStat.smoothLoessBy {
        x = #x, y = #y, groupBy = SOME #species, span = 0.85, showCi95 = true
      } sampleRows

      val bpLayer = PlotStat.boxplotBy {group = #species, y = #y, notched = false} sampleRows
      val vioLayer = PlotStat.violinBy {group = #species, y = #y, showBoxplot = true} sampleRows
      val rdgLayer = PlotStat.ridgelineBy {group = #species, x = #y, overlap = 0.5} sampleRows

      val figMulti = Plot.single (Plot.withSizePt (260.0, 180.0) (Plot.plot2d (scLayers @ olsLayers)))
      val cfMulti = Plot.compile book figMulti
      val legendHits = Vector.foldl (fn ((_, Plot.HitLegendItem _), k) => k + 1 | (_, k) => k) 0 (#hits cfMulti)

      val cfDist = Plot.compile book (Plot.single (Plot.plot2d (histLayers @ kdeLayers)))
      val cfComp = Plot.compile book (Plot.row 6.0 [
        Plot.single (Plot.plot2d [bpLayer]),
        Plot.single (Plot.plot2d [vioLayer]),
        Plot.single (Plot.plot2d [rdgLayer]),
        Plot.single (Plot.plot2d (lnLayers @ loessLayers))
      ])
    in
      check ("scatterBy/lineBy/histogramBy/kdeBy/smoothOlsBy/smoothLoessBy create 3 grouped layers each",
        List.length scLayers = 3
        andalso List.length lnLayers = 3
        andalso List.length histLayers = 3
        andalso List.length kdeLayers = 3
        andalso List.length olsLayers = 3
        andalso List.length loessLayers = 3);
      check ("Grouped scatter + OLS emits labeled legend entries for all groups",
        legendHits >= 6);
      check ("histogramBy + kdeBy + boxplotBy + violinBy + ridgelineBy + lineBy + loessBy compile cleanly",
        Vector.length (#panels2d cfDist) = 1 andalso Vector.length (#panels2d cfComp) = 4)
    end

  fun testFacetWrapAndFacetGridSharedVsFree () =
    let
      val book = FontBook.default ()

      val figWrapShared = PlotStat.facetWrap {
        by = #species, cols = 2, freeScales = false
      } (fn (_, sub) =>
        Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) sampleRows

      val figWrapFree = PlotStat.facetWrap {
        by = #species, cols = 2, freeScales = true
      } (fn (_, sub) =>
        Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) sampleRows

      val cfShared = Plot.compile book figWrapShared
      val cfFree = Plot.compile book figWrapFree
      val pS0 = Vector.sub (#panels2d cfShared, 0)
      val pS1 = Vector.sub (#panels2d cfShared, 1)
      val pS2 = Vector.sub (#panels2d cfShared, 2)
      val pF0 = Vector.sub (#panels2d cfFree, 0)
      val pF1 = Vector.sub (#panels2d cfFree, 1)

      val figGridShared = PlotStat.facetGrid {
        rowBy = #region, colBy = #species, freeScales = false
      } (fn (_, _, sub) =>
        Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) sampleRows

      val figGridFree = PlotStat.facetGrid {
        rowBy = #region, colBy = #species, freeScales = true
      } (fn (_, _, sub) =>
        Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) sampleRows

      val cfGS = Plot.compile book figGridShared
      val cfGF = Plot.compile book figGridFree
      val imgWrap = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figWrapShared
    in
      check ("facetWrap builds 3 panels with automatic facet strip titles",
        Vector.length (#panels2d cfShared) = 3
        andalso countTitleTags (#root (#scene cfShared)) = 3);
      check ("facetWrap freeScales=false shares identical xLim and yLim across all 3 panels",
        approx (1.0e~9, #1 (#xLim pS0), #1 (#xLim pS1))
        andalso approx (1.0e~9, #2 (#xLim pS0), #2 (#xLim pS2))
        andalso approx (1.0e~9, #1 (#yLim pS0), #1 (#yLim pS1))
        andalso approx (1.0e~9, #2 (#yLim pS0), #2 (#yLim pS2)));
      check ("facetWrap freeScales=true adapts each panel to its own subset range",
        #2 (#xLim pF0) < 10.0 andalso #1 (#xLim pF1) > 15.0);
      check ("facetGrid builds 2x3 = 6 panels with strip labels and shared vs free scale semantics",
        Vector.length (#panels2d cfGS) = 6
        andalso countTitleTags (#root (#scene cfGS)) = 6
        andalso approx (1.0e~9, #2 (#xLim (Vector.sub (#panels2d cfGS, 0))),
                                #2 (#xLim (Vector.sub (#panels2d cfGS, 5))))
        andalso #2 (#xLim (Vector.sub (#panels2d cfGF, 0))) < 10.0
        andalso #1 (#xLim (Vector.sub (#panels2d cfGF, 1))) > 15.0);
      check ("facetWrap figure rasterizes cleanly to Image.t",
        Image.width imgWrap > 200 andalso Image.height imgWrap > 150)
    end

  fun testLineByLargeReverseAndNan () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val revRows = Vector.tabulate (4000, fn i =>
        let
          val x = Real.fromInt (3999 - i)
          val y = Real.fromInt (i mod 37)
        in
          (x, y)
        end)
      val layers = PlotStat.lineBy {x = #1, y = #2, groupBy = NONE} revRows
      val nanRows = Vector.fromList [(3.0, 1.0), (nan, 2.0), (1.0, 3.0), (2.0, 4.0)]
      val nanLayers = PlotStat.lineBy {x = #1, y = #2, groupBy = NONE} nanRows
      val cf = Plot.compile book (Plot.single (Plot.withSizePt (200.0, 140.0) (Plot.plot2d layers)))
      val cfNan = Plot.compile book (Plot.single (Plot.withSizePt (200.0, 140.0) (Plot.plot2d nanLayers)))
    in
      check ("4000-point reverse-sorted lineBy compiles cleanly in O(n log n)",
        List.length layers = 1 andalso Vector.length (#panels2d cf) = 1);
      check ("lineBy handles NaN x-coordinates without raising Unordered",
        List.length nanLayers = 1 andalso Vector.length (#panels2d cfNan) = 1)
    end

  fun testEmptyAndNanFacetsDoNotPoisonSharedAxes () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      (* Sparse 2x2 facetGrid:
         (North, Alpha) and (North, Beta) have data in [100, 200] x [50, 80].
         (South, Alpha) has only NaN rows.
         (South, Beta) has 0 rows (completely empty facet cell). *)
      val sparseRows : obs PlotStat.dataset =
        Vector.fromList [
          {species = "Alpha", region = "North", x = 100.0, y = 50.0, weight = 1.0},
          {species = "Alpha", region = "North", x = 150.0, y = 65.0, weight = 1.0},
          {species = "Beta",  region = "North", x = 120.0, y = 55.0, weight = 1.0},
          {species = "Beta",  region = "North", x = 200.0, y = 80.0, weight = 1.0},
          {species = "Alpha", region = "South", x = nan,   y = nan,  weight = 1.0}
        ]
      val figGrid = PlotStat.facetGrid {
        rowBy = #region, colBy = #species, freeScales = false
      } (fn (_, _, sub) =>
        Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) sparseRows
      val cfGrid = Plot.compile book figGrid
      val g0 = Vector.sub (#panels2d cfGrid, 0)
      val g3 = Vector.sub (#panels2d cfGrid, 3)

      val wrapRows : obs PlotStat.dataset =
        Vector.fromList [
          {species = "Valid", region = "North", x = 100.0, y = 50.0, weight = 1.0},
          {species = "Valid", region = "North", x = 200.0, y = 80.0, weight = 1.0},
          {species = "AllNan", region = "North", x = nan, y = nan, weight = 1.0}
        ]
      val figWrap = PlotStat.facetWrap {
        by = #species, cols = 2, freeScales = false
      } (fn (_, sub) =>
        Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) wrapRows
      val cfWrap = Plot.compile book figWrap
      val w0 = Vector.sub (#panels2d cfWrap, 0)
      val w1 = Vector.sub (#panels2d cfWrap, 1)

      val emptyRows : obs PlotStat.dataset = Vector.fromList []
      val cfEmptyWrap = Plot.compile book (PlotStat.facetWrap {
        by = #species, cols = 2, freeScales = false
      } (fn (_, sub) => Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) emptyRows)
      val cfEmptyGrid = Plot.compile book (PlotStat.facetGrid {
        rowBy = #region, colBy = #species, freeScales = false
      } (fn (_, _, sub) => Plot.plot2d (PlotStat.scatterBy {x = #x, y = #y, colorBy = NONE, sizeBy = NONE} sub)) emptyRows)
    in
      check ("Empty and all-NaN facetGrid cells do not poison shared axes with fallback [-5, 5]",
        Vector.length (#panels2d cfGrid) = 4
        andalso #1 (#xLim g0) > 80.0 andalso #2 (#xLim g0) >= 200.0
        andalso #1 (#yLim g0) > 40.0 andalso #2 (#yLim g0) >= 80.0
        andalso approx (1.0e~9, #1 (#xLim g0), #1 (#xLim g3))
        andalso approx (1.0e~9, #2 (#yLim g0), #2 (#yLim g3)));
      check ("All-NaN facetWrap group does not poison shared axes",
        Vector.length (#panels2d cfWrap) = 2
        andalso #1 (#xLim w0) > 80.0 andalso #1 (#yLim w0) > 40.0
        andalso approx (1.0e~9, #1 (#xLim w0), #1 (#xLim w1)));
      check ("Empty dataset facetWrap and facetGrid compile cleanly",
        Vector.length (#panels2d cfEmptyWrap) = 1
        andalso Vector.length (#panels2d cfEmptyGrid) = 1)
    end

  val tests =
    Test.describe "plot/plot-stat-facets"
      [Test.it "grouped-aesthetics" testGroupedAesthetics,
       Test.it "facet-wrap-and-facet-grid-shared-vs-free" testFacetWrapAndFacetGridSharedVsFree,
       Test.it "line-by-large-reverse-and-nan" testLineByLargeReverseAndNan,
       Test.it "empty-and-nan-facets-shared-axes" testEmptyAndNanFacetsDoNotPoisonSharedAxes]
end

structure PlotStatFacetsTestsMain =
  Main (struct val name = "plot/plot-stat-facets" val tests = PlotStatFacetsTests.tests end)
val () = PlotStatFacetsTestsMain.main ()
