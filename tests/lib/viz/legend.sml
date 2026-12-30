(* libraries: test/unit color geom2d font image draw viz *)
(* Unit tests for VizLegend: discrete swatch/shape/line legends with Tagged
   picking, vertical and horizontal Oklab colorbars, and nested size legends. *)
structure VizLegendTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  fun countNonBgPixels (img : Image.t, bg : Color.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      val bg8 = Color.toSrgb8 bg
      val cnt = ref 0
      fun loopY y =
        if y >= h then ()
        else
          let
            fun loopX x =
              if x >= w then ()
              else
                let val (r, g, b, _) = Image.getRgba8 (img, x, y)
                in
                  if r <> #r bg8 orelse g <> #g bg8 orelse b <> #b bg8 then
                    cnt := !cnt + 1
                  else ();
                  loopX (x + 1)
                end
          in loopX 0; loopY (y + 1) end
    in
      loopY 0;
      !cnt
    end

  fun testDiscreteColorbarAndSizeLegend () =
    let
      val book = FontBook.default ()
      val th = VizTheme.publication
      val entries : VizLegend.entry list = [
        {label = "Series A", color = Vector.sub (#palette th, 4), dash = [], isPatch = false, marker = VizLegend.MarkerCircle, tagId = 101},
        {label = "Series B", color = Vector.sub (#palette th, 5), dash = [4.0, 2.0], isPatch = false, marker = VizLegend.MarkerTriangle, tagId = 102},
        {label = "Band C", color = Vector.sub (#palette th, 2), dash = [], isPatch = true, marker = VizLegend.MarkerNone, tagId = 103},
        {label = "Untagged", color = Vector.sub (#palette th, 0), dash = [], isPatch = false, marker = VizLegend.MarkerDiamond, tagId = ~1}
      ]
      val measured = VizLegend.measure {book = book, theme = th, fontSizePt = 8.5, entries = entries}
      val legOrigin = G2.pt (10.0, 10.0)
      val legN = VizLegend.build {theme = th, origin = legOrigin, fontSizePt = 8.5, measured = measured}

      val cbVert = VizLegend.buildColorbar {
        book = book, theme = th,
        rect = {minX = 140.0, minY = 12.0, maxX = 154.0, maxY = 122.0},
        fontSizePt = 8.0,
        spec = {
          colorScale = VizScale.Sequential ColorPalette.viridis,
          minVal = 0.0, maxVal = 100.0, label = SOME "Density", orientation = VizLegend.Vertical
        }
      }
      val cbHoriz = VizLegend.buildColorbar {
        book = book, theme = th,
        rect = {minX = 12.0, minY = 145.0, maxX = 162.0, maxY = 157.0},
        fontSizePt = 8.0,
        spec = {
          colorScale = VizScale.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0},
          minVal = ~1.0, maxVal = 1.0, label = SOME "Corr", orientation = VizLegend.Horizontal
        }
      }

      val szRes = VizLegend.buildSizeLegend {
        book = book, theme = th,
        origin = G2.pt (210.0, 14.0),
        fontSizePt = 8.0,
        spec = {
          sizeScale = VizScale.AreaLinear,
          domain = (10.0, 100.0),
          radiusRangePt = (4.0, 18.0),
          values = [10.0, 40.0, 100.0],
          title = SOME "Degree",
          fillColor = Color.withAlpha 0.35 (Vector.sub (#palette th, 4)),
          strokeColor = Vector.sub (#palette th, 4)
        }
      }

      val sc : Draw.scene = {
        widthPt = 340.0,
        heightPt = 190.0,
        background = SOME (#background th),
        root = Draw.Group [legN, cbVert, cbHoriz, #node szRes]
      }
      val hitIds = Draw.hitTest (sc, G2.pt (24.0, 22.0), 2.0)

      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val img = DrawRaster.rasterize opts sc

      (* Empty legend and empty size legend should degrade cleanly to Draw.Empty *)
      val emptyMeas = VizLegend.measure {book = book, theme = th, fontSizePt = 8.5, entries = []}
      val emptyLeg = VizLegend.build {theme = th, origin = G2.origin, fontSizePt = 8.5, measured = emptyMeas}
      val emptySz = VizLegend.buildSizeLegend {
        book = book, theme = th, origin = G2.origin, fontSizePt = 8.0,
        spec = {sizeScale = VizScale.LogSize, domain = (1.0, 10.0), radiusRangePt = (2.0, 10.0),
                values = [], title = NONE, fillColor = Color.black, strokeColor = Color.black}
      }
    in
      check ("Measured discrete legend has positive width and height",
        #widthPt measured > 50.0 andalso #heightPt measured > 40.0);
      check ("Draw.hitTest finds tagged legend entry 101",
        List.exists (fn id => id = 101) hitIds);
      check ("Size legend returns positive dimensions and bounded Draw.node",
        #widthPt szRes > 30.0 andalso #heightPt szRes > 30.0
        andalso (case Draw.bounds (#node szRes) of G2.Box _ => true | G2.EmptyBox => false));
      check ("Combined legend, vertical/horizontal colorbars, and size legend rasterize cleanly",
        Image.width img = 340 andalso Image.height img = 190
        andalso countNonBgPixels (img, #background th) > 1000);
      check ("Empty legend and empty size legend emit Draw.Empty cleanly",
        (case emptyLeg of Draw.Empty => true | _ => false)
        andalso (case #node emptySz of Draw.Empty => true | _ => false))
    end

  fun testBinnedLegend () =
    let
      val book = FontBook.default ()
      val th = VizTheme.publication
      val brks = Vector.fromList [~10.0, 0.0, 25.5, 100.0]
      val cols = Vector.fromList [
        Color.fromRgb8 (68, 1, 84),
        Color.fromRgb8 (33, 145, 140),
        Color.fromRgb8 (253, 231, 37)
      ]
      val res = VizLegend.buildBinnedLegend {
        book = book,
        theme = th,
        origin = G2.pt (12.0, 12.0),
        fontSizePt = 8.5,
        spec = {
          breaks = brks,
          colors = cols,
          title = SOME "Population Density",
          noDataColor = SOME (Color.fromRgb8 (200, 200, 200)),
          noDataLabel = SOME "Missing",
          precision = SOME 1
        }
      }
      val sc : Draw.scene = {
        widthPt = 200.0,
        heightPt = 140.0,
        background = SOME (#background th),
        root = #node res
      }
      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val img = DrawRaster.rasterize opts sc

      val emptyBinned = VizLegend.buildBinnedLegend {
        book = book, theme = th, origin = G2.origin, fontSizePt = 8.0,
        spec = {
          breaks = Vector.fromList [],
          colors = Vector.fromList [],
          title = NONE,
          noDataColor = NONE,
          noDataLabel = NONE,
          precision = NONE
        }
      }
      val ndOnly = VizLegend.buildBinnedLegend {
        book = book, theme = th, origin = G2.origin, fontSizePt = 8.0,
        spec = {
          breaks = Vector.fromList [],
          colors = Vector.fromList [],
          title = NONE,
          noDataColor = SOME (Color.fromRgb8 (128, 128, 128)),
          noDataLabel = NONE,
          precision = NONE
        }
      }
    in
      check ("Binned legend returns positive dimensions and bounded Draw.node",
        #widthPt res > 40.0 andalso #heightPt res > 50.0
        andalso (case Draw.bounds (#node res) of G2.Box _ => true | G2.EmptyBox => false));
      check ("Binned legend rasterizes cleanly",
        countNonBgPixels (img, #background th) > 400);
      check ("Empty binned legend without NoData returns Draw.Empty",
        (case #node emptyBinned of Draw.Empty => true | _ => false)
        andalso Real.== (#widthPt emptyBinned, 0.0));
      check ("Binned legend with only NoData swatch renders cleanly",
        #widthPt ndOnly > 20.0 andalso #heightPt ndOnly > 15.0)
    end

  fun testEdgeCasesAndHardening () =
    let
      val book = FontBook.default ()
      val th = VizTheme.publication
      val nan = 0.0 / 0.0
      val badPt = G2.pt (nan, 10.0)

      (* 1. Long multi-byte UTF-8 label (> 512 bytes) truncated on UTF-8 boundary cleanly *)
      val longUtf8 = String.concat (List.tabulate (180, fn _ => "\206\177\206\178\206\179"))
      val mUtf8 = VizLegend.measure {
        book = book, theme = th, fontSizePt = 8.5,
        entries = [{label = longUtf8, color = Color.black, dash = [], isPatch = false, marker = VizLegend.MarkerCircle, tagId = 1}]
      }
      val nUtf8 = VizLegend.build {theme = th, origin = G2.pt (0.0, 0.0), fontSizePt = 8.5, measured = mUtf8}

      (* 2. Non-finite origin / radius / rect return Draw.Empty *)
      val nBadOrig = VizLegend.build {theme = th, origin = badPt, fontSizePt = 8.5, measured = mUtf8}
      val nBadMark = VizLegend.markerNode (VizLegend.MarkerCircle, G2.pt (5.0, 5.0), nan, Color.black, Color.black, nan)
      val nBadSz = VizLegend.buildSizeLegend {
        book = book, theme = th, origin = badPt, fontSizePt = 8.0,
        spec = {sizeScale = VizScale.AreaLinear, domain = (1.0, 10.0), radiusRangePt = (2.0, 8.0),
                values = [1.0, 10.0], title = SOME "T", fillColor = Color.black, strokeColor = Color.black}
      }
      val nBadBin = VizLegend.buildBinnedLegend {
        book = book, theme = th, origin = badPt, fontSizePt = 8.0,
        spec = {breaks = Vector.fromList [0.0, 10.0], colors = Vector.fromList [Color.black],
                title = NONE, noDataColor = NONE, noDataLabel = NONE, precision = NONE}
      }
      val nBadCb = VizLegend.buildColorbar {
        book = book, theme = th,
        rect = {minX = nan, minY = 0.0, maxX = 14.0, maxY = 100.0},
        fontSizePt = 8.0,
        spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 1.0,
                label = NONE, orientation = VizLegend.Vertical}
      }
      val nZeroCb = VizLegend.buildColorbar {
        book = book, theme = th,
        rect = {minX = 10.0, minY = 10.0, maxX = 10.0, maxY = 100.0},
        fontSizePt = 8.0,
        spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 1.0,
                label = NONE, orientation = VizLegend.Vertical}
      }

      (* 3. Extreme colorbar domains ([1e-20, 2e-20], [-1e308, 1e308], inverted) and thin colorbar *)
      val cbTiny = VizLegend.buildColorbar {
        book = book, theme = th,
        rect = {minX = 0.0, minY = 0.0, maxX = 14.0, maxY = 100.0},
        fontSizePt = 8.0,
        spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 1.0e~20, maxVal = 2.0e~20,
                label = NONE, orientation = VizLegend.Vertical}
      }
      val cbHuge = VizLegend.buildColorbar {
        book = book, theme = th,
        rect = {minX = 100.0, minY = 20.0, maxX = 0.0, maxY = 10.0}, (* inverted rect too *)
        fontSizePt = 8.0,
        spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = ~1.0e308, maxVal = 1.0e308,
                label = NONE, orientation = VizLegend.Horizontal}
      }
      val cbThin = VizLegend.buildColorbar {
        book = book, theme = th,
        rect = {minX = 10.0, minY = 50.0, maxX = 24.0, maxY = 54.0},
        fontSizePt = 8.0,
        spec = {colorScale = VizScale.Sequential ColorPalette.viridis, minVal = 0.0, maxVal = 10.0,
                label = NONE, orientation = VizLegend.Vertical}
      }

      (* 4. Huge finite values (1e30, 1e300) in size & binned legends do not raise Overflow in fmtValue *)
      val szHuge = VizLegend.buildSizeLegend {
        book = book, theme = th, origin = G2.pt (0.0, 0.0), fontSizePt = 8.0,
        spec = {sizeScale = VizScale.AreaLinear, domain = (1.0e20, 1.0e30), radiusRangePt = (3.0, 12.0),
                values = [1.0e20, 1.0e30], title = SOME "Big", fillColor = Color.black, strokeColor = Color.black}
      }
      val binHuge = VizLegend.buildBinnedLegend {
        book = book, theme = th, origin = G2.pt (0.0, 0.0), fontSizePt = 8.0,
        spec = {breaks = Vector.fromList [~1.0e30, 0.0, 1.0e300],
                colors = Vector.fromList [Color.fromRgb8 (40, 80, 160), Color.fromRgb8 (200, 80, 40)],
                title = NONE, noDataColor = NONE, noDataLabel = NONE, precision = SOME 2}
      }
      fun hasFiniteBox (n : Draw.node) : bool =
        case Draw.bounds n of
          G2.Box b =>
            Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
            andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
        | G2.EmptyBox => false
    in
      check ("Long multi-byte UTF-8 legend label measures and builds cleanly",
        #widthPt mUtf8 > 20.0 andalso hasFiniteBox nUtf8);
      check ("Non-finite origins, radii, and degenerate colorbar rects emit Draw.Empty",
        (case nBadOrig of Draw.Empty => true | _ => false)
        andalso (case nBadMark of Draw.Empty => true | _ => false)
        andalso (case #node nBadSz of Draw.Empty => true | _ => false)
        andalso (case #node nBadBin of Draw.Empty => true | _ => false)
        andalso (case nBadCb of Draw.Empty => true | _ => false)
        andalso (case nZeroCb of Draw.Empty => true | _ => false));
      check ("Extreme colorbar domains (1e-20, +/-1e308, inverted, thin) build finite bounds",
        hasFiniteBox cbTiny andalso hasFiniteBox cbHuge andalso hasFiniteBox cbThin);
      check ("Huge 1e30 / 1e300 values in size and binned legends format without Overflow",
        #widthPt szHuge > 20.0 andalso hasFiniteBox (#node szHuge)
        andalso #widthPt binHuge > 20.0 andalso hasFiniteBox (#node binHuge))
    end

  val tests =
    Test.describe "viz/legend"
      [Test.it "discrete-colorbar-and-size-legend" testDiscreteColorbarAndSizeLegend,
       Test.it "binned-legend" testBinnedLegend,
       Test.it "edge-cases-and-hardening" testEdgeCasesAndHardening]
end

structure VizLegendTestsMain =
  Main (struct val name = "viz/legend" val tests = VizLegendTests.tests end)
val () = VizLegendTestsMain.main ()
