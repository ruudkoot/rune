(* libraries: test/unit color geom2d math/float stats/core image font draw viz plot *)
(* Unit tests for all R/ggplot2 statistical plot layers, multi-panel Plot.grid /
   row / col / pairs / jointPlot layouts, Plot.compile panel2d_view inverse
   coordinate round-trips, and Plot.hitTestFigure semantic picking. *)
structure PlotStatsPlotsTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  (* Deterministic pseudo-normal sample via Box-Muller on LCG *)
  fun makeNormalSample (seed0 : int, n : int, mu : real, sigma : real) : real vector =
    let
      val st = ref (Word64.fromInt (seed0 + 17))
      fun nextU () =
        let
          val s = Word64.+ (Word64.* (!st, 0wx5851f42d4c957f2d), 0wx14057b7ef767814f)
          val () = st := s
          val hi = Word64.toInt (Word64.>> (s, 0w33))
          val u = (Real.fromInt hi + 1.0) / 2147483649.0
        in u end
    in
      Vector.tabulate (n, fn _ =>
        let
          val u1 = nextU ()
          val u2 = nextU ()
          val z = Math.sqrt (~2.0 * Math.ln u1) * Math.cos (2.0 * Math.pi * u2)
        in mu + sigma * z end)
    end

  fun testAllStatLayersCompileAndRender () =
    let
      val book = FontBook.default ()
      val s1 = makeNormalSample (1, 40, 2.0, 1.0)
      val s2 = makeNormalSample (2, 40, 4.5, 1.4)
      val s3 = makeNormalSample (3, 40, 3.0, 0.8)
      val xy = Vector.tabulate (30, fn i =>
        let
          val x = Real.fromInt i * 0.4
          val y = 1.5 + 0.8 * x + 0.4 * Math.sin (x * 1.1)
        in (x, y) end)
      val bub = Vector.tabulate (12, fn i =>
        let val x = Real.fromInt i; val y = x * 0.6 + 1.0
        in (x, y, Real.fromInt (i + 1) * 5.0) end)
      val rib = Vector.tabulate (15, fn i =>
        let val x = Real.fromInt i * 0.5
        in {x = x, yLo = Math.sin x - 0.3, yHi = Math.sin x + 0.3} end)
      val errs = Vector.tabulate (8, fn i =>
        let val x = Real.fromInt i; val y = 2.0 + 0.5 * x
        in {x = x, y = y, yLo = y - 0.4, yHi = y + 0.4} end)

      val fDist = Plot.single (Plot.withSizePt (220.0, 160.0) (Plot.plot2d [
        Plot.withLabel "Hist" (Plot.histogram {bins = Stats.FreedmanDiaconis, density = true} s1),
        Plot.withLabel "Freq" (Plot.freqPoly {bins = Stats.Scott, density = true} s1),
        Plot.withLabel "KDE" (Plot.kde {bandwidth = Stats.Silverman, filled = true} s1),
        Plot.vline 2.0, Plot.hline 0.2
      ]))

      val f2dStat = Plot.single (Plot.withSizePt (220.0, 160.0) (Plot.plot2d [
        Plot.kde2dContour {grid = (20, 20), levels = 5, filled = true} (s1, s2),
        Plot.hexbin {bins = 8} xy
      ]))

      val fGroups = Plot.single (Plot.withSizePt (240.0, 160.0) (Plot.plot2d [
        Plot.boxplot {notched = true} [("A", s1), ("B", s2), ("C", s3)],
        Plot.stripJitter {seed = 42} [("A", s1), ("B", s2), ("C", s3)]
      ]))

      val fViolin = Plot.single (Plot.withSizePt (220.0, 160.0) (Plot.plot2d [
        Plot.violin {showBoxplot = true} [("G1", s1), ("G2", s2)]
      ]))

      val fRidge = Plot.single (Plot.withSizePt (220.0, 160.0) (Plot.plot2d [
        Plot.ridgeline {overlap = 0.6} [("Low", s1), ("Mid", s3), ("High", s2)]
      ]))

      val fBars = Plot.row 6.0 [
        Plot.single (Plot.withSizePt (160.0, 140.0) (Plot.plot2d [
          Plot.bar [("Q1", 12.0), ("Q2", 18.0), ("Q3", 15.0)]
        ])),
        Plot.single (Plot.withSizePt (180.0, 140.0) (Plot.plot2d [
          Plot.groupedBar [("2025", [("A", 10.0), ("B", 14.0)]), ("2026", [("A", 16.0), ("B", 12.0)])]
        ])),
        Plot.single (Plot.withSizePt (180.0, 140.0) (Plot.plot2d [
          Plot.stackedBar [("2025", [("A", 10.0), ("B", 14.0)]), ("2026", [("A", 16.0), ("B", 12.0)])]
        ]))
      ]

      val fEcdfQq = Plot.col 6.0 [
        Plot.single (Plot.withSizePt (200.0, 140.0) (Plot.plot2d [
          Plot.ecdf {showConfidence95 = true} s1
        ])),
        Plot.single (Plot.withSizePt (200.0, 140.0) (Plot.plot2d [
          Plot.qqNorm {showEnvelope95 = true} s1
        ])),
        Plot.single (Plot.withSizePt (200.0, 140.0) (Plot.plot2d [
          Plot.qqDist (Dist.Exponential {rate = 1.0}) (Vector.map (fn v => Real.abs v + 0.1) s1)
        ]))
      ]

      val fReg = Plot.single (Plot.withSizePt (240.0, 160.0) (Plot.plot2d [
        Plot.ribbon rib,
        Plot.errorBars errs,
        Plot.step xy,
        Plot.line xy,
        Plot.bubble bub,
        Plot.abline {intercept = 1.5, slope = 0.8},
        Plot.withLabel "OLS" (Plot.smoothOls {showCi95 = true} xy),
        Plot.withLabel "Poly2" (Plot.smoothPoly {degree = 2, showCi95 = true} xy),
        Plot.withLabel "LOESS" (Plot.smoothLoess {span = 0.65, degree = 1, showCi95 = true} xy)
      ]))

      val mat = Vector.fromList [
        Vector.fromList [1.0, 2.0, 3.0],
        Vector.fromList [4.0, 5.0, 6.0],
        Vector.fromList [7.0, 8.0, 9.0]
      ]
      val fHeat = Plot.row 6.0 [
        Plot.single (Plot.withSizePt (190.0, 150.0) (Plot.plot2d [
          Plot.heatmap {
            xLabels = Vector.fromList ["c0", "c1", "c2"],
            yLabels = Vector.fromList ["r0", "r1", "r2"],
            annotate = true
          } mat
        ])),
        Plot.single (Plot.withSizePt (190.0, 150.0) (Plot.plot2d [
          Plot.corrMatrix {names = Vector.fromList ["X", "Y", "Z"], annotate = true}
            (Vector.fromList [s1, s2, s3])
        ]))
      ]

      val allFigs = [fDist, f2dStat, fGroups, fViolin, fRidge, fBars, fEcdfQq, fReg, fHeat]
      val allCompiled = List.map (Plot.compile book) allFigs
      val imgReg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) fReg
    in
      check ("All 9 statistical figure groups compile with >= 1 panel2d_view each",
        List.all (fn cf => Vector.length (#panels2d cf) >= 1) allCompiled);
      check ("Composite regression + ribbon + errorBars + bubble figure rasterizes cleanly",
        Image.width imgReg = 240 andalso Image.height imgReg = 160)
    end

  fun boxesDisjoint (a : G2.box, b : G2.box) : bool =
    #maxX a <= #minX b + 0.5 orelse #maxX b <= #minX a + 0.5
    orelse #maxY a <= #minY b + 0.5 orelse #maxY b <= #minY a + 0.5

  fun testGridPairsJointAndHitTest () =
    let
      val book = FontBook.default ()
      val s1 = makeNormalSample (11, 30, 0.0, 1.0)
      val s2 = Vector.tabulate (30, fn i => Vector.sub (s1, i) * 0.7 + 0.3 * Real.fromInt (i mod 5))
      val s3 = makeNormalSample (13, 30, 3.0, 0.5)
      val pts = Vector.tabulate (30, fn i => (Vector.sub (s1, i), Vector.sub (s2, i)))

      (* Pairs matrix 3x3 -> 9 panels, all disjoint *)
      val figPairs = Plot.pairs {names = Vector.fromList ["A", "B", "C"], theme = PlotTheme.publication}
        (Vector.fromList [s1, s2, s3])
      val cfPairs = Plot.compile book figPairs
      val pairsPans = #panels2d cfPairs
      val nPairs = Vector.length pairsPans
      val pairsDisjoint =
        let
          fun chk (i, j) =
            if i >= nPairs then true
            else if j >= nPairs then chk (i + 1, i + 2)
            else
              boxesDisjoint (#screenRectPt (Vector.sub (pairsPans, i)),
                             #screenRectPt (Vector.sub (pairsPans, j)))
              andalso chk (i, j + 1)
        in chk (0, 1) end

      (* JointPlot -> 3 panels with aligned xLim/yLim *)
      val figJoint = Plot.jointPlot {
        title = SOME "Joint $X$ vs $Y$", xLabel = "$X$", yLabel = "$Y$", theme = PlotTheme.publication
      } pts
      val cfJoint = Plot.compile book figJoint
      val jPans = #panels2d cfJoint
      val mainP = Vector.sub (jPans, 0)
      val topP = Vector.sub (jPans, 1)
      val rightP = Vector.sub (jPans, 2)

      (* Interactive picking & inverse screenToData test on scatter + bar + boxplot + legend *)
      val scPts = Vector.fromList [(1.0, 2.0), (5.0, 8.0), (9.0, 4.0)]
      val figPickScatter = Plot.single (
        Plot.withXLim (0.0, 10.0) (
          Plot.withYLim (0.0, 10.0) (
            Plot.withLegend Plot.LegendTopRight (
              Plot.plot2d [
                Plot.withLabel "obs" (Plot.withMarker (Plot.MarkerCircle, 5.0) (Plot.scatter scPts))
              ]))))
      val cfSc = Plot.compile book figPickScatter
      val pvSc = Vector.sub (#panels2d cfSc, 0)
      val sp1 = #dataToScreen pvSc (5.0, 8.0)
      val inv1 = #screenToData pvSc sp1
      val hits1 = Plot.hitTestFigure (cfSc, sp1, 2.0)
      val hitPtOk = List.exists (fn
        Plot.HitPoint2d {series = "obs", index = 1, x, y, ...} =>
          approx (1.0e~9, x, 5.0) andalso approx (1.0e~9, y, 8.0)
      | _ => false) hits1

      (* Hit test a bar and a boxplot *)
      val figBar = Plot.single (Plot.plot2d [
        Plot.withLabel "sales" (Plot.bar [("Alpha", 10.0), ("Beta", 25.0), ("Gamma", 15.0)])
      ])
      val cfBar = Plot.compile book figBar
      val pvBar = Vector.sub (#panels2d cfBar, 0)
      val spBeta = #dataToScreen pvBar (1.0, 12.0)
      val hitBarOk = List.exists (fn
        Plot.HitBar {series = "sales", category = "Beta", value, ...} => approx (1.0e~9, value, 25.0)
      | _ => false) (Plot.hitTestFigure (cfBar, spBeta, 1.0))

      val figBox = Plot.single (Plot.plot2d [
        Plot.boxplot {notched = false} [
          ("Ctrl", Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0]),
          ("Treat", Vector.fromList [6.0, 7.0, 8.0, 9.0, 10.0])
        ]
      ])
      val cfBox = Plot.compile book figBox
      val pvBox = Vector.sub (#panels2d cfBox, 0)
      val spTreat = #dataToScreen pvBox (1.0, 8.0)
      val hitBoxOk = List.exists (fn
        Plot.HitBoxplot {category = "Treat", stats, ...} => approx (1.0e~9, #median stats, 8.0)
      | _ => false) (Plot.hitTestFigure (cfBox, spTreat, 1.0))

      (* Grid shifted panel round-trip & hit test in second cell *)
      val figGrid2 = Plot.grid {rows = 1, cols = 2, gapPt = 12.0} [figPickScatter, figBar]
      val cfGrid2 = Plot.compile book figGrid2
      val pvG1 = Vector.sub (#panels2d cfGrid2, 1)
      val spBetaG = #dataToScreen pvG1 (1.0, 12.0)
      val invBetaG = #screenToData pvG1 spBetaG
      val hitBarGridOk = List.exists (fn
        Plot.HitBar {category = "Beta", panelId = 1, ...} => true
      | _ => false) (Plot.hitTestFigure (cfGrid2, spBetaG, 1.0))
    in
      check ("Plot.pairs builds 9 disjoint panels for 3 variables",
        nPairs = 9 andalso pairsDisjoint);
      check ("Plot.jointPlot builds 3 panels with aligned xLim (top) and yLim (right)",
        Vector.length jPans = 3
        andalso approx (1.0e~9, #1 (#xLim mainP), #1 (#xLim topP))
        andalso approx (1.0e~9, #2 (#xLim mainP), #2 (#xLim topP))
        andalso approx (1.0e~9, #1 (#yLim mainP), #1 (#yLim rightP))
        andalso approx (1.0e~9, #2 (#yLim mainP), #2 (#yLim rightP)));
      check ("screenToData o dataToScreen recovers exact (5.0, 8.0) within 1e-9",
        case inv1 of SOME (x, y) => approx (1.0e~9, x, 5.0) andalso approx (1.0e~9, y, 8.0) | NONE => false);
      check ("screenToData returns NONE outside screenRectPt",
        not (Option.isSome (#screenToData pvSc (G2.pt (~5.0, ~5.0)))));
      check ("hitTestFigure resolves HitPoint2d with exact series/index/coords", hitPtOk);
      check ("hitTestFigure resolves HitBar with exact category/value", hitBarOk);
      check ("hitTestFigure resolves HitBoxplot with computed Stats.boxplot_stats", hitBoxOk);
      check ("Plot.grid preserves exact shifted screenToData round-trip and picking on panel 1",
        hitBarGridOk
        andalso (case invBetaG of SOME (x, y) => approx (1.0e~9, x, 1.0) andalso approx (1.0e~9, y, 12.0) | NONE => false))
    end

  fun testStatPlotEdgeCasesAndInvariants () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0

      fun collectFills (n : Draw.node) : G2.segment list list =
        case n of
          Draw.Fill {contours, ...} => contours
        | Draw.FillAndStroke {contours, ...} => contours
        | Draw.Tagged {child, ...} => collectFills child
        | Draw.Group ns => List.concat (List.map collectFills ns)
        | Draw.Transform (_, c) => collectFills c
        | Draw.Clip {child, ...} => collectFills child
        | Draw.Opacity (_, c) => collectFills c
        | _ => []

      fun collectClippedFills (n : Draw.node) : G2.segment list list =
        case n of
          Draw.Clip {child, ...} => collectFills child
        | Draw.Tagged {child, ...} => collectClippedFills child
        | Draw.Group ns => List.concat (List.map collectClippedFills ns)
        | Draw.Transform (_, c) => collectClippedFills c
        | Draw.Opacity (_, c) => collectClippedFills c
        | _ => []

      fun collectStrokeSegs (n : Draw.node) : (G2.point * G2.point) list =
        case n of
          Draw.Stroke {contours, ...} =>
            List.concat (List.map (List.mapPartial (fn
              G2.SegLine (a, b) => SOME (a, b)
            | _ => NONE)) contours)
        | Draw.Tagged {child, ...} => collectStrokeSegs child
        | Draw.Group ns => List.concat (List.map collectStrokeSegs ns)
        | Draw.Transform (_, c) => collectStrokeSegs c
        | Draw.Clip {child, ...} => collectStrokeSegs child
        | Draw.Opacity (_, c) => collectStrokeSegs c
        | _ => []

      fun collectClippedStrokeSegs (n : Draw.node) : (G2.point * G2.point) list =
        case n of
          Draw.Clip {child, ...} => collectStrokeSegs child
        | Draw.Tagged {child, ...} => collectClippedStrokeSegs child
        | Draw.Group ns => List.concat (List.map collectClippedStrokeSegs ns)
        | Draw.Transform (_, c) => collectClippedStrokeSegs c
        | Draw.Opacity (_, c) => collectClippedStrokeSegs c
        | _ => []

      (* 1. Hexbin top-25% coverage regression: point at (5.0, 9.5) in [0, 10]^2 *)
      val cfHex = Plot.compile book (Plot.single (
        Plot.withXLim (~1.0, 11.0) (
          Plot.withYLim (~1.0, 11.0) (
            Plot.plot2d [
              Plot.hexbin {bins = 8} (Vector.fromList [(0.0, 0.0), (10.0, 10.0), (5.0, 9.5)])
            ]))))
      val pvHex = Vector.sub (#panels2d cfHex, 0)
      val hexFills = collectClippedFills (#root (#scene cfHex))
      fun contourCentroidY (segs : G2.segment list) : real option =
        let
          val pts = List.mapPartial (fn G2.SegLine (a, _) => SOME a | _ => NONE) segs
          val n = List.length pts
        in
          if n = 0 then NONE
          else
            let
              val sx = List.foldl (fn (p, a) => a + #x p) 0.0 pts / Real.fromInt n
              val sy = List.foldl (fn (p, a) => a + #y p) 0.0 pts / Real.fromInt n
            in
              case #screenToData pvHex (G2.pt (sx, sy)) of
                SOME (_, y) => SOME y
              | NONE => NONE
            end
        end
      val hexHasTopRow = List.exists (fn cs =>
        case contourCentroidY cs of SOME y => y > 9.0 | NONE => false) hexFills

      (* 2. ECDF zoomed withXLim must remain monotonically non-decreasing in X *)
      val cfEcdfZoom = Plot.compile book (Plot.single (
        Plot.withXLim (3.5, 12.0) (
          Plot.plot2d [
            Plot.ecdf {showConfidence95 = false}
              (Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 10.0, 20.0])
          ])))
      val ecdfSegs = collectClippedStrokeSegs (#root (#scene cfEcdfZoom))
      val ecdfMonotone =
        not (List.null ecdfSegs) andalso
        List.all (fn (a, b) => #x b >= #x a - 1.0e~6) ecdfSegs

      (* 3. Boxplot edge cases: empty, all-NaN, single-value, constant notched *)
      val cfBoxEdge = Plot.compile book (Plot.single (Plot.plot2d [
        Plot.boxplot {notched = true} [
          ("Empty", Vector.fromList []),
          ("NaNs", Vector.fromList [nan, nan]),
          ("One", Vector.fromList [4.0]),
          ("Const", Vector.fromList [7.0, 7.0, 7.0, 7.0]),
          ("Norm", Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0])
        ]
      ]))
      fun hasBoxHit cat =
        Vector.exists (fn (_, Plot.HitBoxplot {category, ...}) => category = cat | _ => false) (#hits cfBoxEdge)

      (* 4. Violin on Log10 scale with single-value + wide group *)
      val cfVioLog = Plot.compile book (Plot.single (
        Plot.withYScale VizScale.Log10 (
          Plot.plot2d [
            Plot.violin {showBoxplot = true} [
              ("One", Vector.fromList [10.0]),
              ("Wide", Vector.fromList [1.0, 2.0, 5.0, 10.0, 50.0, 100.0])
            ]
          ])))
      val pvVioLog = Vector.sub (#panels2d cfVioLog, 0)

      (* 5. StackedBar with negative/NaN values and on Log10 scale *)
      val cfStackNeg = Plot.compile book (Plot.single (Plot.plot2d [
        Plot.stackedBar [
          ("A", [("pos", 10.0), ("neg", ~4.0), ("bad", nan)]),
          ("B", [("pos", 5.0), ("neg", ~8.0)])
        ]
      ]))
      val pvStackNeg = Vector.sub (#panels2d cfStackNeg, 0)

      val cfStackLog = Plot.compile book (Plot.single (
        Plot.withYScale VizScale.Log10 (
          Plot.plot2d [
            Plot.stackedBar [("A", [("s1", 10.0), ("s2", 20.0)])]
          ])))
      val stackLogFills = collectClippedFills (#root (#scene cfStackLog))

      (* 6. Bubble with sub-unit sizes (< 1.0) must normalize against actual maxS, not 1.0 *)
      val cfSmallBub = Plot.compile book (Plot.single (Plot.plot2d [
        Plot.bubble (Vector.fromList [(1.0, 1.0, 0.01), (2.0, 2.0, 0.02), (3.0, 3.0, 0.05)])
      ]))
      val smallBubFills = collectClippedFills (#root (#scene cfSmallBub))
      val smallBubHasFullRadius = List.exists (fn cs =>
        case Draw.bounds (Draw.Fill {contours = [cs], rule = Draw.NonZero, paint = Draw.Solid Color.black}) of
          G2.Box b => (#maxX b - #minX b) >= 24.0
        | G2.EmptyBox => false) smallBubFills

      (* 7. Heatmap with ragged rows and NaN masked cell *)
      val cfRagHeat = Plot.compile book (Plot.single (Plot.plot2d [
        Plot.heatmap {
          xLabels = Vector.fromList ["c0", "c1", "c2"],
          yLabels = Vector.fromList ["r0", "r1"],
          annotate = false
        } (Vector.fromList [
          Vector.fromList [1.0, nan],
          Vector.fromList [2.0, 3.0, 4.0]
        ])
      ]))
      val ragHeatFills = collectClippedFills (#root (#scene cfRagHeat))

      (* 8. Histogram rules on n=1, constant (std=0, IQR=0), and FD outlier bomb *)
      val oneVal = Vector.fromList [42.0]
      val constVals = Vector.fromList [5.0, 5.0, 5.0, 5.0]
      val outlierBomb = Vector.tabulate (100, fn i =>
        if i = 99 then 1.0e10 else if i >= 50 then 1.0e~6 else 0.0)
      val cfHistEdge = Plot.compile book (Plot.single (Plot.plot2d [
        Plot.histogram {bins = Stats.FreedmanDiaconis, density = true} oneVal,
        Plot.histogram {bins = Stats.Scott, density = false} constVals,
        Plot.histogram {bins = Stats.Sturges, density = true} constVals,
        Plot.histogram {bins = Stats.Doane, density = false} oneVal
      ]))
      val cfHistBomb = Plot.compile book (Plot.single (Plot.plot2d [
        Plot.histogram {bins = Stats.FreedmanDiaconis, density = false} outlierBomb
      ]))
      val bombFills = collectClippedFills (#root (#scene cfHistBomb))
    in
      check ("Hexbin covers top 25% of Y range (centroid reaches y > 9.0)", hexHasTopRow);
      check ("Zoomed ECDF remains strictly non-decreasing in X without backward zig-zag", ecdfMonotone);
      check ("Boxplot handles empty, all-NaN, single-value, and constant notched groups",
        hasBoxHit "One" andalso hasBoxHit "Const" andalso hasBoxHit "Norm");
      check ("Violin on Log10 keeps positive Y bounds and draws filled violins",
        #1 (#yLim pvVioLog) > 0.0 andalso not (List.null (collectClippedFills (#root (#scene cfVioLog)))));
      check ("StackedBar handles negative/NaN values and draws all bars on Log10 scale",
        #1 (#yLim pvStackNeg) < ~5.0 andalso #2 (#yLim pvStackNeg) > 9.0
        andalso List.length stackLogFills >= 2);
      check ("Bubble normalizes sub-unit sizes to full max radius without collapsing",
        List.length smallBubFills = 3 andalso smallBubHasFullRadius);
      check ("Ragged heatmap skips NaN cell and renders all 4 finite cells",
        List.length ragHeatFills = 4);
      check ("Histogram rules handle n=1, constant data, and cap FD outlier bomb to <= 512 bins",
        Vector.length (#panels2d cfHistEdge) = 1
        andalso List.length bombFills >= 1 andalso List.length bombFills <= 512)
    end

  val tests =
    Test.describe "plot/stats-plots"
      [Test.it "all-stat-layers-compile-and-render" testAllStatLayersCompileAndRender,
       Test.it "grid-pairs-joint-and-hit-test" testGridPairsJointAndHitTest,
       Test.it "stat-plot-edge-cases-and-invariants" testStatPlotEdgeCasesAndInvariants]
end

structure PlotStatsPlotsTestsMain =
  Main (struct val name = "plot/stats-plots" val tests = PlotStatsPlotsTests.tests end)
val () = PlotStatsPlotsTestsMain.main ()
