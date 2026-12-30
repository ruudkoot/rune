(* libraries: test/unit color geom2d geom3d font image draw viz plot *)
(* Unit tests for VizFigure heterogeneous multi-panel composition and Plot
   unification: composing Plot.toPanel, Plot.toPanel3d, VizFigure.fromScene,
   custom VizFigure.makePanel with non-Plot payloads, grid/row/col/inset,
   withTitle/withTheme, shifted coordinates, and Plot.hitTestFigure ignoring
   non-Plot Tagged IDs and payloads. *)
structure VizFigureTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  exception CustomGraphPayload of string

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testHeterogeneousCompositionAndPlotBridge () =
    let
      val book = FontBook.default ()
      val p2d =
        Plot.withSizePt (200.0, 140.0) (
          Plot.withXLim (0.0, 10.0) (
            Plot.withYLim (0.0, 10.0) (
              Plot.withTitle "Plot Panel" (
                Plot.plot2d [
                  Plot.withLabel "pts" (
                    Plot.withMarker (Plot.MarkerCircle, 5.0) (
                      Plot.scatter (Vector.fromList [(2.0, 3.0), (5.0, 7.0), (8.0, 4.0)])))
                ]))))

      val customPanel = VizFigure.makePanel {
        sizePt = (150.0, 140.0),
        render = fn _ => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val (w, h) = Option.getOpt (overrideSizePt, (150.0, 140.0))
            val boxNode = Draw.Tagged {
              id = nextTag,
              role = "custom-node",
              child = Draw.Fill {
                contours = DrawPath.rect {minX = 10.0, minY = 10.0, maxX = w - 10.0, maxY = h - 10.0},
                rule = Draw.NonZero,
                paint = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 2))
              }
            }
          in
            {
              scene = {widthPt = w, heightPt = h, background = SOME Color.white, root = boxNode},
              nextTag = nextTag + 1,
              payload = SOME (CustomGraphPayload "graph-panel")
            }
          end
      }

      val staticPanel = VizFigure.fromScene {
        widthPt = 120.0,
        heightPt = 80.0,
        background = SOME Color.white,
        root = Draw.Fill {
          contours = DrawPath.circle (G2.pt (60.0, 40.0), 20.0),
          rule = Draw.NonZero,
          paint = Draw.Solid (Vector.sub (ColorPalette.okabeIto, 0))
        }
      }

      val figMain = VizFigure.withTheme VizTheme.publication (
        VizFigure.withTitle "Heterogeneous Dashboard" (
          VizFigure.row 10.0 [
            VizFigure.single customPanel,
            VizFigure.inset {
              parent = VizFigure.single (Plot.toPanel p2d),
              overlay = staticPanel,
              rectFrac = {minX = 0.62, minY = 0.12, maxX = 0.94, maxY = 0.48}
            }
          ]))

      val vComp = VizFigure.compile book figMain
      val pComp = Plot.compile book figMain
      val img = VizFigure.toImage (book, {dpi = 72.0, supersample = 1}) figMain
      val imgSs2 = VizFigure.toImage (book, {dpi = 72.0, supersample = 2}) figMain
      val badSsRaised =
        (ignore (VizFigure.toImage (book, {dpi = 72.0, supersample = 0}) figMain); false)
        handle DrawRaster.RasterLimitError _ => true

      (* Custom panel is panel 0 (x in [0, 150]), Plot panel is panel 1 (x >= 160), inset is panel 2 *)
      val vpCustom = Vector.sub (#panels vComp, 0)
      val vpPlot = Vector.sub (#panels vComp, 1)
      val pvPlot = Vector.sub (#panels2d pComp, 0)
      val spPt1 = #dataToScreen pvPlot (5.0, 7.0)
      val rtPt1 = #screenToData pvPlot spPt1
      val plotHitsAtPt1 = Plot.hitTestFigure (pComp, spPt1, 2.0)

      (* Hit-testing inside custom panel where Draw.Tagged id belongs to customPanel must NOT crash
         and must return [] from Plot.hitTestFigure *)
      val customHitCenter = G2.pt (#minX (#screenRectPt vpCustom) + 50.0, #minY (#screenRectPt vpCustom) + 50.0)
      val drawHitsInCustom = Draw.hitTest (#scene pComp, customHitCenter, 2.0)
      val plotHitsInCustom = Plot.hitTestFigure (pComp, customHitCenter, 2.0)
    in
      check ("VizFigure.compile produces 3 panels (custom, plot, inset) with shifted screenRectPt",
        Vector.length (#panels vComp) = 3
        andalso #minX (#screenRectPt vpPlot) >= 159.0
        andalso #minY (#screenRectPt vpPlot) > 5.0);
      check ("Plot.compile extracts only the 1 Plot panel2d_view and ignores CustomGraphPayload",
        Vector.length (#panels2d pComp) = 1
        andalso #minX (#screenRectPt pvPlot) > 160.0);
      check ("Shifted panel2d_view screenToData o dataToScreen round-trips (5.0, 7.0) within 1e-9",
        case rtPt1 of
          SOME (x, y) => approx (1.0e~9, x, 5.0) andalso approx (1.0e~9, y, 7.0)
        | NONE => false);
      check ("Plot.hitTestFigure hits Plot point at shifted screen coordinates",
        List.exists (fn
          Plot.HitPoint2d {series = "pts", index = 1, ...} => true
        | _ => false) plotHitsAtPt1);
      check ("Plot.hitTestFigure cleanly ignores non-Plot Tagged IDs in heterogeneous figures",
        not (List.null drawHitsInCustom) andalso List.null plotHitsInCustom);
      check ("Heterogeneous figure rasterizes cleanly via VizFigure.toImage",
        Image.width img > 300 andalso Image.height img > 140
        andalso Image.width imgSs2 = Image.width img
        andalso Image.height imgSs2 = Image.height img
        andalso badSsRaised)
    end

  fun test3dPanelAndThemeOverride () =
    let
      val book = FontBook.default ()
      val p3 = Plot.withSizePt3d (180.0, 140.0) (
        Plot.withTheme3d (PlotTheme.withBase VizTheme.tikz PlotTheme.publication) (
          Plot.plot3d [Plot.curve3d ((0.0, 6.28), fn t => Geom3d.pt3 (Math.cos t, Math.sin t, t * 0.2))]))
      val fig = VizFigure.col 8.0 [
        VizFigure.single (Plot.toPanel3d p3),
        VizFigure.single (VizFigure.fromScene {
          widthPt = 180.0, heightPt = 60.0, background = SOME Color.white, root = Draw.Empty
        })
      ]
      val pComp = Plot.compile book fig
    in
      check ("Plot.toPanel3d composes inside VizFigure and compiles 1 panel3d_view",
        Vector.length (#panels3d pComp) = 1
        andalso Vector.length (#panels2d pComp) = 0)
    end

  fun testForeignFromSceneTagCollision () =
    let
      val book = FontBook.default ()
      val drawPanel = VizFigure.fromScene {
        widthPt = 120.0,
        heightPt = 100.0,
        background = SOME Color.white,
        root = Draw.Tagged {
          id = 1,
          role = "foreign-shape",
          child = Draw.Fill {
            contours = DrawPath.rect {minX = 10.0, minY = 10.0, maxX = 110.0, maxY = 90.0},
            rule = Draw.NonZero,
            paint = Draw.Solid (Color.fromRgb8 (80, 140, 200))
          }
        }
      }
      val plt = Plot.withSizePt (160.0, 100.0) (
        Plot.withLegend Plot.LegendNone (
          Plot.plot2d [
            Plot.withLabel "pts" (
              Plot.withMarker (Plot.MarkerCircle, 4.0) (
                Plot.scatter (Vector.fromList [(1.0, 2.0), (3.0, 4.0)])))
          ]))
      val fig = VizFigure.row 10.0 [
        VizFigure.single drawPanel,
        VizFigure.single (Plot.toPanel plt)
      ]
      val cf = Plot.compile book fig
      val ptInForeign = G2.pt (60.0, 50.0)
      val drawHits = Draw.hitTest (#scene cf, ptInForeign, 1.0)
      val plotHits = Plot.hitTestFigure (cf, ptInForeign, 1.0)
    in
      check ("Plot.hitTestFigure ignores colliding id=1 inside foreign VizFigure.fromScene panel",
        not (List.null drawHits) andalso List.null plotHits)
    end

  fun testDegenerateAndOverflowHardening () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val maxId = Option.getOpt (Int.maxInt, 1073741823)

      (* 1. fromScene with Int.maxInt tag does not overflow remapForeignTags *)
      val maxTagPanel = VizFigure.fromScene {
        widthPt = 40.0,
        heightPt = 30.0,
        background = SOME Color.white,
        root = Draw.Tagged {
          id = maxId,
          role = "max-tag",
          child = Draw.Fill {
            contours = DrawPath.rect {minX = 2.0, minY = 2.0, maxX = 20.0, maxY = 20.0},
            rule = Draw.NonZero,
            paint = Draw.Solid Color.black
          }
        }
      }
      val cMaxTag = VizFigure.compile book (VizFigure.single maxTagPanel)

      (* 2. fromScene with NaN / negative dimensions sanitizes cleanly *)
      val badDimPanel = VizFigure.fromScene {
        widthPt = nan,
        heightPt = ~10.0,
        background = SOME Color.white,
        root = Draw.Empty
      }
      val cBadDim = VizFigure.compile book (VizFigure.single badDimPanel)

      (* 3. Inset on tiny parent / edge rectFrac stays within parent bounds *)
      val tinyParent = VizFigure.fromScene {
        widthPt = 20.0, heightPt = 16.0, background = SOME Color.white, root = Draw.Empty
      }
      val tinyOv = VizFigure.fromScene {
        widthPt = 10.0, heightPt = 8.0, background = SOME Color.white, root = Draw.Empty
      }
      val cTinyInset = VizFigure.compile book (VizFigure.inset {
        parent = VizFigure.single tinyParent,
        overlay = tinyOv,
        rectFrac = {minX = 0.9, minY = 0.9, maxX = 1.0, maxY = 1.0}
      })
      val ovRect = #screenRectPt (Vector.sub (#panels cTinyInset, 1))

      (* 4. toImage with huge dpi=1e25 or NaN raises RasterLimitError instead of Overflow *)
      val okFig = VizFigure.single maxTagPanel
      val hugeDpiRaised =
        (ignore (VizFigure.toImage (book, {dpi = 1.0e25, supersample = 2}) okFig); false)
        handle DrawRaster.RasterLimitError _ => true
      val nanDpiRaised =
        (ignore (VizFigure.toImage (book, {dpi = nan, supersample = 2}) okFig); false)
        handle DrawRaster.RasterLimitError _ => true
    in
      check ("fromScene remaps Int.maxInt Tagged ID without Overflow",
        Vector.length (#panels cMaxTag) = 1
        andalso Real.isFinite (#widthPt (#scene cMaxTag)));
      check ("fromScene with NaN/negative dimensions compiles to finite positive scene",
        Real.isFinite (#widthPt (#scene cBadDim)) andalso #widthPt (#scene cBadDim) > 0.0
        andalso Real.isFinite (#heightPt (#scene cBadDim)) andalso #heightPt (#scene cBadDim) > 0.0);
      check ("Inset on tiny parent stays inside [0, pw] x [0, ph]",
        #minX ovRect >= 0.0 andalso #maxX ovRect <= 20.0 + 1.0e~9
        andalso #minY ovRect >= 0.0 andalso #maxY ovRect <= 16.0 + 1.0e~9);
      check ("VizFigure.toImage raises RasterLimitError on huge/NaN DPI with supersample=2 (no Overflow)",
        hugeDpiRaised andalso nanDpiRaised)
    end

  val tests =
    Test.describe "viz/figure"
      [Test.it "heterogeneous-composition-and-plot-bridge" testHeterogeneousCompositionAndPlotBridge,
       Test.it "3d-panel-and-withBase" test3dPanelAndThemeOverride,
       Test.it "foreign-fromscene-tag-collision" testForeignFromSceneTagCollision,
       Test.it "degenerate-and-overflow-hardening" testDegenerateAndOverflowHardening]
end

structure VizFigureTestsMain =
  Main (struct val name = "viz/figure" val tests = VizFigureTests.tests end)
val () = VizFigureTestsMain.main ()
