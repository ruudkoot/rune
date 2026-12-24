(* libraries: test/unit collections color geom2d font image draw viz plot svg svg/draw tensor sparse sparse/plot *)
(* Black-box acceptance tests for lib/sparse/plot:
   SparsePlotTheme (publication, dark, withPlotTheme, withSizePt) and all 6
   SparsePlot builders (spyPlot <= 2000 & > 2000 binned, orderingComparePlot,
   eliminationTreePlot, krylovConvergencePlot, spectrumPlot, amgHierarchyPlot),
   verifying Plot.toDraw scene geometry and SvgDraw SVG rendering. *)
structure SparsePlotTests =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure SM = SparseMat
  structure SO = SparseOrder
  structure SP = SparsePrecond
  structure SPT = SparsePlotTheme
  structure SPL = SparsePlot

  val check = Expect.that

  fun verifyFigure (book : FontBook.t, name : string, fig : Plot.figure) : bool =
    let
      val sc = Plot.toDraw book fig
      val svgDoc = SvgDraw.fromDraw sc
      val svgStr = Svg.toString svgDoc
    in
      #widthPt sc > 0.0
      andalso #heightPt sc > 0.0
      andalso String.isSubstring "<svg" svgStr
      andalso String.size svgStr > 100
    end

  fun makeGrid (g : int) : SM.f64 =
    let
      val n = g * g
      fun idx (r, c) = r * g + c
      val entries = ref ([] : (int * int * real) list)
      fun add (i, j, v) = entries := (i, j, v) :: !entries
      fun lpR r =
        if r >= g then ()
        else
          let
            fun lpC c =
              if c >= g then ()
              else
                let
                  val u = idx (r, c)
                  val () = add (u, u, 4.0)
                  val () = if r + 1 < g then (add (u, idx (r + 1, c), ~1.0); add (idx (r + 1, c), u, ~1.0)) else ()
                  val () = if c + 1 < g then (add (u, idx (r, c + 1), ~1.0); add (idx (r, c + 1), u, ~1.0)) else ()
                in
                  lpC (c + 1)
                end
          in
            lpC 0; lpR (r + 1)
          end
    in
      lpR 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  fun testThemes () =
    let
      val pub = SPT.publication
      val drk = SPT.dark
      val resized = SPT.withSizePt (360.0, 240.0) pub
      val classic = SPT.withPlotTheme PlotTheme.classic pub
    in
      check ("publication theme & palette",
        Vector.length (#palette pub) >= 4
        andalso List.length (#densityCmap pub) >= 2
        andalso Real.== (#widthPt (#plotTheme resized), 360.0)
        andalso Real.== (#heightPt (#plotTheme resized), 240.0)
        andalso #showTopRightSpines (#plotTheme classic));
      check ("dark theme has dark background",
        Color.luminance (#background (#base (#plotTheme drk))) < 0.2)
    end

  fun testAllSixPlotBuilders () =
    let
      val book = FontBook.default ()
      val opts = SPL.defaultOpts
      val darkOpts : SPL.plot_opts = {
        title = SOME "Dark Sparse Plot",
        xLabel = SOME "col",
        yLabel = SOME "row",
        widthPt = 360.0,
        heightPt = 240.0,
        theme = SPT.dark
      }
      val smallGrid = makeGrid 6 (* 36 x 36, <= 2000 *)
      val bigDiag = SM.eye D.f64 2500 (* > 2000 triggers binned heatmap *)

      val figSpySmall = SPL.spyPlot opts {bins = NONE} smallGrid
      val figSpyBinned = SPL.spyPlot darkOpts {bins = NONE} bigDiag
      val figSpyExplicitBins = SPL.spyPlot opts {bins = SOME 16} smallGrid

      val figOrder = SPL.orderingComparePlot opts {
        orderings = [("Natural", SO.Natural), ("RCM", SO.Rcm), ("AMD", SO.Amd)],
        showCholFill = true
      } smallGrid

      val parent = SO.etree {ata = false} smallGrid
      val post = SO.postorder parent
      val cc = SO.colCounts {ata = false} (smallGrid, parent, post)
      val figEtree = SPL.eliminationTreePlot opts {parent = parent, colCounts = SOME cc}

      val figKrylov = SPL.krylovConvergencePlot opts {
        curves = [
          {label = "CG", history = Vector.fromList [1.0, 0.3, 0.08, 0.01, 1.0e~4, 1.0e~7]},
          {label = "AMG-CG", history = Vector.fromList [1.0, 0.05, 1.0e~4, 1.0e~8]}
        ]
      }

      val eigs = T.fromList D.c128 ([4], [
        {re = 1.0, im = 0.0}, {re = 2.0, im = 1.5},
        {re = 2.0, im = ~1.5}, {re = 5.0, im = 0.0}
      ])
      val svals = T.fromList D.f64 ([4], [10.0, 4.0, 1.5, 0.25])
      val figSpec = SPL.spectrumPlot opts {eigenvalues = SOME eigs, singularValues = SOME svals}

      val amgH = SP.setupAmg SP.defaultAmgOptions (makeGrid 8)
      val figAmg = SPL.amgHierarchyPlot darkOpts amgH
    in
      check ("spyPlot <= 2000 scatter", verifyFigure (book, "spy-small", figSpySmall));
      check ("spyPlot > 2000 binned heatmap", verifyFigure (book, "spy-big", figSpyBinned));
      check ("spyPlot explicit bins", verifyFigure (book, "spy-bins", figSpyExplicitBins));
      check ("orderingComparePlot", verifyFigure (book, "order-cmp", figOrder));
      check ("eliminationTreePlot", verifyFigure (book, "etree", figEtree));
      check ("krylovConvergencePlot", verifyFigure (book, "krylov", figKrylov));
      check ("spectrumPlot", verifyFigure (book, "spectrum", figSpec));
      check ("amgHierarchyPlot", verifyFigure (book, "amg", figAmg))
    end

  val tests =
    Test.describe "sparse/plot"
      [Test.it "themes" testThemes,
       Test.it "all-six-plot-builders" testAllSixPlotBuilders]
end

structure SparsePlotTestsMain =
  Main (struct val name = "sparse/plot" val tests = SparsePlotTests.tests end)
val () = SparsePlotTestsMain.main ()
