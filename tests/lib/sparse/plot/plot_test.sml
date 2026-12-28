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

  fun testEdgeCasesAndRobustness () =
    let
      val book = FontBook.default ()
      val opts = SPL.defaultOpts
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0

      (* 1. Empty 0x0 and nnz=0 matrices *)
      val m0x0 = SM.empty D.f64 (0, 0)
      val mZero = SM.empty D.f64 (50, 50)
      val mZeroBinned = SM.empty D.f64 (3000, 3000)

      (* 2. Huge 10^9 x 10^9 sparse COO matrix (must bin in O(nnz), zero dense allocation, no Int overflow!) *)
      val bigN = 1000000000
      val hugeCoo = SM.fromCooWithLimits SparseLimits.unlimited D.f64 {
        rows = bigN,
        cols = bigN,
        rowIdx = Vector.fromList [0, 250000000, 750000000, bigN - 1],
        colIdx = Vector.fromList [0, 500000000, 250000000, bigN - 1],
        values = Vector.fromList [1.0, 2.0, 3.0, 4.0]
      }
      val figHugeSpy = SPL.spyPlot opts {bins = SOME 32} hugeCoo
      val figHugeSpyExtremeBins = SPL.spyPlot opts {bins = SOME 99999999} hugeCoo

      (* 3. orderingComparePlot on empty 0x0 matrix and empty orderings list *)
      val figOrdEmpty = SPL.orderingComparePlot opts {
        orderings = [("Natural", SO.Natural)], showCholFill = true
      } m0x0
      val figOrdNone = SPL.orderingComparePlot opts {
        orderings = [], showCholFill = true
      } mZero

      (* 4. Deep linear elimination tree (4000 nodes: iterative stack-safe!) + cyclic parent + empty *)
      val deepN = 4000
      val deepParent = Vector.tabulate (deepN, fn i => if i = deepN - 1 then ~1 else i + 1)
      val figEtreeDeep = SPL.eliminationTreePlot opts {parent = deepParent, colCounts = NONE}
      val cycParent = Vector.fromList [1, 2, 0, ~1]
      val figEtreeCyc = SPL.eliminationTreePlot opts {parent = cycParent, colCounts = NONE}
      val figEtreeEmpty = SPL.eliminationTreePlot opts {parent = Vector.fromList [], colCounts = NONE}

      (* 5. krylovConvergencePlot with 0.0 residuals, tiny scale 1e-25, NaN/Inf, and empty curves *)
      val figKrylovEdge = SPL.krylovConvergencePlot opts {
        curves = [
          {label = "ExactZero", history = Vector.fromList [1.0, 1.0e~6, 0.0, 0.0]},
          {label = "TinyScale", history = Vector.fromList [1.0e~20, 1.0e~24, 0.0]},
          {label = "NonFinite", history = Vector.fromList [1.0, nan, posInf, 1.0e~3]}
        ]
      }
      val figKrylovEmpty = SPL.krylovConvergencePlot opts {curves = []}

      (* 6. spectrumPlot with NaN/Inf eigenvalues, zero singular values, and non-finite opts sizes *)
      val badSizeOpts : SPL.plot_opts = {
        title = SOME "Non-finite size test",
        xLabel = NONE,
        yLabel = NONE,
        widthPt = posInf,
        heightPt = nan,
        theme = SPT.withSizePt (nan, posInf) SPT.publication
      }
      val eigsMixed = T.fromList D.c128 ([4], [
        {re = 1.0, im = 0.0}, {re = nan, im = 1.0},
        {re = 2.0, im = posInf}, {re = ~1.5, im = 0.5}
      ])
      val svalsEdge = T.fromList D.f64 ([5], [10.0, 1.0e~20, 0.0, nan, posInf])
      val figSpecEdge = SPL.spectrumPlot badSizeOpts {
        eigenvalues = SOME eigsMixed,
        singularValues = SOME svalsEdge
      }
      val figSpecNone = SPL.spectrumPlot opts {eigenvalues = NONE, singularValues = NONE}
    in
      check ("spyPlot 0x0", verifyFigure (book, "spy-0x0", SPL.spyPlot opts {bins = NONE} m0x0));
      check ("spyPlot nnz=0 scatter", verifyFigure (book, "spy-zero-sc", SPL.spyPlot opts {bins = NONE} mZero));
      check ("spyPlot nnz=0 binned", verifyFigure (book, "spy-zero-bin", SPL.spyPlot opts {bins = NONE} mZeroBinned));
      check ("spyPlot 10^9 x 10^9 COO binned", verifyFigure (book, "spy-1e9", figHugeSpy));
      check ("spyPlot extreme bins capped cleanly", verifyFigure (book, "spy-cap", figHugeSpyExtremeBins));
      check ("orderingComparePlot 0x0", verifyFigure (book, "ord-0x0", figOrdEmpty));
      check ("orderingComparePlot empty list", verifyFigure (book, "ord-empty", figOrdNone));
      check ("eliminationTreePlot deep 4000-chain stack-safe", verifyFigure (book, "etree-deep", figEtreeDeep));
      check ("eliminationTreePlot cyclic parent safe", verifyFigure (book, "etree-cyc", figEtreeCyc));
      check ("eliminationTreePlot empty", verifyFigure (book, "etree-empty", figEtreeEmpty));
      check ("krylovConvergencePlot zero/tiny/NaN/Inf", verifyFigure (book, "krylov-edge", figKrylovEdge));
      check ("krylovConvergencePlot empty", verifyFigure (book, "krylov-empty", figKrylovEmpty));
      check ("spectrumPlot NaN/Inf & non-finite opts", verifyFigure (book, "spec-edge", figSpecEdge));
      check ("spectrumPlot NONE/NONE", verifyFigure (book, "spec-none", figSpecNone))
    end

  val tests =
    Test.describe "sparse/plot"
      [Test.it "themes" testThemes,
       Test.it "all-six-plot-builders" testAllSixPlotBuilders,
       Test.it "edge-cases-and-robustness" testEdgeCasesAndRobustness]
end

structure SparsePlotTestsMain =
  Main (struct val name = "sparse/plot" val tests = SparsePlotTests.tests end)
val () = SparsePlotTestsMain.main ()
