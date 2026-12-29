(* libraries: test/unit color geom2d geom3d math/float stats/core image font draw viz plot *)
(* Security, adversarial input, and resource-bound tests for lib/plot
   (docs/plans/lib/plot.md D8), verified under 16 MiB --heap-limit:
   NaN/Inf series, zero-range domains, huge grid/bin/degree/facet requests,
   gigapixel canvas / invalid DPI rejection, non-positive Log10 data,
   pathological LaTeX nesting bombs in titles/labels, and blowup ODEs. *)
structure PlotSecurityTests =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure G3 = Geom3d

  val nan : real = 0.0 / 0.0
  val posInf : real = 1.0 / 0.0
  val negInf : real = ~1.0 / 0.0

  fun raisesRasterLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DrawRaster.RasterLimitError _ => true

  fun testNanInfAndZeroRangeData () =
    let
      val book = FontBook.default ()
      val badReals = Vector.fromList [nan, posInf, negInf, nan]
      val mixedReals = Vector.fromList [nan, 5.0, posInf, 5.0, negInf, 5.0]
      val badPairs = Vector.fromList [(nan, 1.0), (2.0, posInf), (negInf, nan)]
      val constPairs = Vector.fromList [(3.0, 7.0), (3.0, 7.0), (3.0, 7.0), (3.0, 7.0)]

      val figs = [
        Plot.single (Plot.withXLim (5.0, 5.0) (Plot.withYLim (7.0, 7.0) (Plot.plot2d [
          Plot.scatter badPairs,
          Plot.line badPairs,
          Plot.step badPairs,
          Plot.scatter constPairs,
          Plot.smoothOls {showCi95 = true} constPairs,
          Plot.smoothLoess {span = 0.5, degree = 1, showCi95 = true} constPairs
        ]))),
        Plot.single (Plot.plot2d [
          Plot.histogram {bins = Stats.FreedmanDiaconis, density = true} badReals,
          Plot.histogram {bins = Stats.FixedBins 5, density = false} mixedReals,
          Plot.kde {bandwidth = Stats.Silverman, filled = true} badReals,
          Plot.boxplot {notched = true} [("Bad", badReals), ("Const", mixedReals)],
          Plot.violin {showBoxplot = true} [("Bad", badReals), ("Const", mixedReals)],
          Plot.ecdf {showConfidence95 = true} badReals,
          Plot.qqNorm {showEnvelope95 = true} badReals,
          Plot.bar [("NaN", nan), ("Inf", posInf), ("Ok", 4.0)]
        ]),
        Plot.single (Plot.withXScale VizScale.Log10 (Plot.withYScale VizScale.Log10 (
          Plot.plot2d [
            Plot.scatter (Vector.fromList [(~10.0, ~5.0), (0.0, 0.0), (~1.0, ~2.0)]),
            Plot.fun2d (fn x => ~x)
          ]))),
        Plot.single (Plot.plot2d [
          Plot.fun2d (fn _ => nan),
          Plot.fun2d (fn x => if x > 0.0 then raise Div else posInf),
          Plot.parametric2d ((0.0, 1.0), fn _ => (nan, posInf))
        ]),
        Plot.single3d (Plot.withSizePt3d (120.0, 100.0) (Plot.plot3d [
          Plot.scatter3d (Vector.fromList [G3.pt3 (nan, 0.0, 0.0), G3.pt3 (posInf, negInf, 1.0)]),
          Plot.curve3d ((0.0, 1.0), fn _ => G3.pt3 (nan, nan, nan))
        ]))
      ]
      val compiled = List.map (Plot.compile book) figs
      val imgs = List.map (Plot.toImage (book, {dpi = 72.0, supersample = 1})) (List.take (figs, 3))
    in
      check ("NaN/Inf/zero-range/Log10-nonpositive/raising-closure plots compile cleanly without crash",
        List.all (fn cf => Real.isFinite (#widthPt (#scene cf)) andalso #widthPt (#scene cf) > 0.0) compiled);
      check ("Adversarial data plots rasterize cleanly to valid Image.t",
        List.all (fn im => Image.width im > 0 andalso Image.height im > 0) imgs)
    end

  fun testCanvasSizeAndResourceCaps () =
    let
      val book = FontBook.default ()

      (* Gigapixel canvas & bad DPI must raise RasterLimitError before allocating *)
      val hugeFig = Plot.single (Plot.withSizePt (100000.0, 100000.0) (Plot.plot2d [Plot.fun2d Math.sin]))
      val tinyFig = Plot.single (Plot.withSizePt (64.0, 48.0) (Plot.plot2d [Plot.fun2d Math.sin]))
      val badSizeFig = Plot.single (Plot.withSizePt (~20.0, nan) (Plot.plot2d []))

      (* Huge grid / bin / degree / facet requests capped cleanly within 16 MiB *)
      val xs = Vector.tabulate (50, fn i => Real.fromInt i)
      val pts = Vector.tabulate (50, fn i => (Real.fromInt i, Real.fromInt i * 0.5))

      val capBinsFig = Plot.single (Plot.withSizePt (140.0, 100.0) (Plot.plot2d [
        Plot.histogram {bins = Stats.FixedBins 500000, density = false} xs,
        Plot.hexbin {bins = 99999} pts,
        Plot.smoothPoly {degree = 200, showCi95 = false} pts
      ]))

      val capGridFig = Plot.single (Plot.withSizePt (140.0, 100.0) (Plot.plot2d [
        Plot.quiver2d ({xRange = (~1.0, 1.0), yRange = (~1.0, 1.0), grid = (5000, 5000)}, fn (x, y) => (y, ~x)),
        Plot.odeDirectionField2d ({xRange = (~1.0, 1.0), yRange = (~1.0, 1.0), grid = (5000, 5000)}, fn (x, y) => x - y),
        Plot.stream2d ({xRange = (~1.0, 1.0), yRange = (~1.0, 1.0), density = 1000.0}, fn (x, y) => (~y, x))
      ]))

      (* Huge grid & facetWrap with 300 distinct keys capped safely *)
      val manyRows = Vector.tabulate (300, fn i => ("G" ^ Int.toString i, Real.fromInt i, Real.fromInt (i mod 7)))
      val facetBomb = PlotStat.facetWrap {by = #1, cols = 50, freeScales = true}
        (fn (_, sub) => Plot.plot2d (PlotStat.scatterBy {x = #2, y = #3, colorBy = NONE, sizeBy = NONE} sub))
        manyRows
      val cfFacet = Plot.compile book facetBomb

      val hugeGrid = Plot.grid {rows = 500, cols = 500, gapPt = 4.0} [tinyFig, tinyFig]
      val cfHugeGrid = Plot.compile book hugeGrid
    in
      check ("100000x100000 pt canvas raises RasterLimitError before allocation",
        raisesRasterLimit (fn () => Plot.toImage (book, {dpi = 72.0, supersample = 1}) hugeFig));
      check ("Zero, negative, NaN, and giant DPI raise RasterLimitError",
        raisesRasterLimit (fn () => Plot.toImage (book, {dpi = 0.0, supersample = 1}) tinyFig)
        andalso raisesRasterLimit (fn () => Plot.toImage (book, {dpi = ~72.0, supersample = 1}) tinyFig)
        andalso raisesRasterLimit (fn () => Plot.toImage (book, {dpi = nan, supersample = 1}) tinyFig)
        andalso raisesRasterLimit (fn () => Plot.toImage (book, {dpi = 1.0e8, supersample = 1}) tinyFig)
        andalso raisesRasterLimit (fn () => Plot.toImage (book, {dpi = 72.0, supersample = 1}) badSizeFig));
      check ("Huge histogram bins, hexbin bins, poly degree, and vector grids cap safely",
        Vector.length (#panels2d (Plot.compile book capBinsFig)) = 1
        andalso Vector.length (#panels2d (Plot.compile book capGridFig)) = 1);
      check ("300-group facetWrap and 500x500 grid cap panel count safely within bounds",
        Vector.length (#panels2d cfFacet) <= 64
        andalso Vector.length (#panels2d cfHugeGrid) = 2)
    end

  fun testPathologicalLatexAndBlowupOdes () =
    let
      val book = FontBook.default ()

      (* 120-level nested \frac LaTeX recursion bomb + unmatched $ + 4000-char title *)
      fun nestFrac 0 = "x"
        | nestFrac k = "\\frac{1}{" ^ nestFrac (k - 1) ^ "}"
      val latexBomb = "$" ^ nestFrac 120 ^ "$"
      val longTitle = String.concat (List.tabulate (200, fn _ => "title$x^2$ "))
      val malformedMath = "$\\sqrt[3]{\\left( + \\frac{1$"

      val figLatex = Plot.single (
        Plot.withSizePt (180.0, 130.0) (
          Plot.withTitle latexBomb (
            Plot.withSubtitle longTitle (
              Plot.withXLabel malformedMath (
                Plot.withYLabel "$" (
                  Plot.plot2d [
                    Plot.textAnnot {x = 0.0, y = 0.0, text = latexBomb},
                    Plot.withLabel malformedMath (Plot.fun2d Math.sin)
                  ]))))))

      (* Finite-time blowup ODE y' = y^2 with huge maxSteps request *)
      val blowupOpts : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~6, atol = 1.0e~9, minStep = 1.0e~12,
        maxStep = NONE, initialStep = NONE, maxSteps = 50000000
      }
      val figBlowup2d = Plot.single (
        Plot.withSizePt (160.0, 120.0) (
          Plot.plot2d [
            Plot.odePhase2d ({
              xRange = (~2.0, 2.0), yRange = (~2.0, 2.0),
              initials = [(1.0, 1.0), (0.5, 0.5)],
              tSpan = (0.0, 5.0),
              odeOptions = blowupOpts
            }, fn (x, y) => (x * x + 1.0, y * y + 1.0))
          ]))

      val figBlowup3d = Plot.single3d (
        Plot.withSizePt3d (140.0, 110.0) (
          Plot.withHsr3d Draw3d.DepthSortPainter (
            Plot.plot3d [
              Plot.odeTrajectory3d ({
                initials = [G3.pt3 (1.0, 1.0, 1.0)],
                tSpan = (0.0, 5.0),
                odeOptions = blowupOpts
              }, fn (_, p) => G3.vec3 (#x p * #x p, #y p * #y p, #z p * #z p))
            ])))

      val imgLatex = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figLatex
      val cfB2 = Plot.compile book figBlowup2d
      val cfB3 = Plot.compile book figBlowup3d
    in
      check ("Pathological LaTeX recursion bomb, malformed math, and 2000-byte title fall back cleanly",
        Image.width imgLatex = 180 andalso Image.height imgLatex = 130);
      check ("Finite-time blowup 2D & 3D ODEs terminate safely within step cap",
        Vector.length (#panels2d cfB2) = 1 andalso Vector.length (#panels3d cfB3) = 1)
    end

  fun testDoSCapsAndHardening () =
    let
      val book = FontBook.default ()

      (* 1. Huge contour2d (filled=true, 40 levels) and inequality2d grids stay well inside 16 MiB *)
      val cfHugeContour = Plot.compile book (Plot.single (Plot.withSizePt (140.0, 110.0) (
        Plot.plot2d [
          Plot.contour2d ({
            xRange = (~2.0, 2.0), yRange = (~2.0, 2.0),
            grid = (5000, 5000), levels = 40, filled = true, showLabels = false
          }, fn (x, y) => x * x + y * y)
        ])))
      val cfHugeIneq = Plot.compile book (Plot.single (Plot.withSizePt (140.0, 110.0) (
        Plot.plot2d [
          Plot.inequality2d ({
            xRange = (~2.0, 2.0), yRange = (~2.0, 2.0),
            grid = (5000, 5000)
          }, fn (x, y) => x * x + y * y <= 1.0)
        ])))

      (* 2. 200 blowup ODE initials share a bounded total step budget *)
      val blowupOpts : Ode.options = {
        method = Ode.DormandPrince45,
        rtol = 1.0e~6, atol = 1.0e~9, minStep = 1.0e~12,
        maxStep = NONE, initialStep = NONE, maxSteps = 50000000
      }
      val manyInits = List.tabulate (200, fn i =>
        let val s = 0.5 + 0.01 * Real.fromInt i in (s, s) end)
      val cfManyOde = Plot.compile book (Plot.single (Plot.withSizePt (140.0, 110.0) (
        Plot.plot2d [
          Plot.odePhase2d ({
            xRange = (~2.0, 2.0), yRange = (~2.0, 2.0),
            initials = manyInits,
            tSpan = (0.0, 5.0),
            odeOptions = blowupOpts
          }, fn (x, y) => (x * x + 1.0, y * y + 1.0))
        ])))

      (* 3. FD outlier bomb + 2000 categories + 150 labeled series capped cleanly *)
      val outlierBomb = Vector.tabulate (100, fn i =>
        if i = 99 then 1.0e10 else if i >= 50 then 1.0e~6 else 0.0)
      val cfFdBomb = Plot.compile book (Plot.single (Plot.plot2d [
        Plot.histogram {bins = Stats.FreedmanDiaconis, density = false} outlierBomb
      ]))
      val manyBars = List.tabulate (2000, fn i => ("cat-" ^ Int.toString i, Real.fromInt (i mod 20 + 1)))
      val cfManyBars = Plot.compile book (Plot.single (Plot.plot2d [Plot.bar manyBars]))
      val manySeries = List.tabulate (150, fn i =>
        Plot.withLabel ("S" ^ Int.toString i) (
          Plot.scatter (Vector.fromList [(Real.fromInt i, Real.fromInt (i mod 10))])))
      val cfManyLeg = Plot.compile book (Plot.single (Plot.plot2d manySeries))
      val legCount = Vector.foldl (fn ((_, Plot.HitLegendItem _), k) => k + 1 | (_, k) => k) 0 (#hits cfManyLeg)

      (* 4. 3D invalid sizePt must raise RasterLimitError; huge BSP limit & bad styles stay safe *)
      val badSize3d = Plot.single3d (Plot.withSizePt3d (~20.0, nan) (Plot.plot3d []))
      val cfBspCap = Plot.compile book (Plot.single3d (
        Plot.withSizePt3d (120.0, 100.0) (
          Plot.withHsr3d (Draw3d.BspExactVector {maxBspFragments = 999999999}) (
            Plot.plot3d [
              Plot.surface3d ({
                xRange = (~1.0, 1.0), yRange = (~1.0, 1.0),
                grid = (4, 4), wireframe = false, floorContours = false
              }, fn (x, y) => x * y)
            ]))))

      val giantTitle = String.concat (List.tabulate (1000, fn _ => "0123456789abcdefghij"))
      val figBadStyle = Plot.single (
        Plot.withSizePt (140.0, 100.0) (
          Plot.withTitle giantTitle (
            Plot.plot2d [
              Plot.withLineWidth posInf (
                Plot.withDash [0.0, nan, ~5.0] (
                  Plot.line (Vector.fromList [(0.0, 0.0), (1.0, 1.0), (2.0, 0.5)])))
            ])))
      val imgBadStyle = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figBadStyle
    in
      check ("5000x5000 filled contour2d (40 levels) and inequality2d compile cleanly within 16 MiB",
        Vector.length (#panels2d cfHugeContour) = 1
        andalso Vector.length (#panels2d cfHugeIneq) = 1);
      check ("200 blowup ODE initials terminate within shared step budget",
        Vector.length (#panels2d cfManyOde) = 1);
      check ("FD outlier bomb, 2000-category bar, and 150-series legend cap cleanly",
        Vector.length (#panels2d cfFdBomb) = 1
        andalso Vector.length (#hits cfManyBars) <= 512
        andalso legCount <= 64);
      check ("Invalid 3D plot size raises RasterLimitError",
        raisesRasterLimit (fn () => Plot.toImage (book, {dpi = 72.0, supersample = 1}) badSize3d));
      check ("Huge BSP fragment limit, bad lineWidth/dash, and 20KB title stay bounded and render",
        Vector.length (#panels3d cfBspCap) = 1
        andalso Image.width imgBadStyle = 140 andalso Image.height imgBadStyle = 100)
    end

  val tests =
    Test.describe "plot/security"
      [Test.it "nan-inf-and-zero-range-data" testNanInfAndZeroRangeData,
       Test.it "canvas-size-and-resource-caps" testCanvasSizeAndResourceCaps,
       Test.it "pathological-latex-and-blowup-odes" testPathologicalLatexAndBlowupOdes,
       Test.it "dos-caps-and-hardening" testDoSCapsAndHardening]
end

structure PlotSecurityTestsMain =
  Main (struct val name = "plot/security" val tests = PlotSecurityTests.tests end)
val () = PlotSecurityTestsMain.main ()
