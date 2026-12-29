(* libraries: test/unit color geom2d font image draw viz *)
(* Unit tests for VizText (legend_pos, image_options, layoutText, drawText,
   haloNode) and VizFigure.toImage supersampling/validation. *)
structure VizTextTests =
struct
  val check = Expect.that
  structure G2 = Geom2d

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun countNonBg (img : Image.t, bg : Color.t) : int =
    let
      val w = Image.width img
      val h = Image.height img
      val bg8 = Color.toSrgb8 bg
      val cnt = ref 0
      fun row y =
        if y >= h then ()
        else
          let
            fun col x =
              if x >= w then ()
              else
                let val (r, g, b, _) = Image.getRgba8 (img, x, y)
                in
                  if r <> #r bg8 orelse g <> #g bg8 orelse b <> #b bg8 then
                    cnt := !cnt + 1
                  else ();
                  col (x + 1)
                end
          in col 0; row (y + 1) end
    in
      row 0; !cnt
    end

  fun testLegendPosAndImageOptions () =
    let
      val allPos = [
        VizText.LegendAuto,
        VizText.LegendNone,
        VizText.LegendTopRight,
        VizText.LegendTopLeft,
        VizText.LegendBottomRight,
        VizText.LegendBottomLeft,
        VizText.LegendOutsideRight,
        VizText.LegendOutsideBottom
      ]
      val defOpts = VizText.defaultImageOptions
    in
      check ("VizText exposes all 8 legend_pos constructors",
        List.length allPos = 8);
      check ("VizText.defaultImageOptions has dpi=144.0 and supersample=1",
        approx (1.0e~12, #dpi defOpts, 144.0) andalso #supersample defOpts = 1)
    end

  fun testLayoutTextAndDrawText () =
    let
      val book = FontBook.default ()
      val th = VizTheme.publication
      val single = VizText.layoutText {
        book = book, theme = th, sizePt = 10.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "The quick brown fox jumps over the lazy dog"
      val wrapped = VizText.layoutText {
        book = book, theme = th, sizePt = 10.0,
        maxWidthPt = SOME 75.0, align = FontLayout.AlignLeft, tabularNums = true
      } "The quick brown fox jumps over the lazy dog"
      val mathPara = VizText.layoutText {
        book = book, theme = th, sizePt = 10.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "Area $A = \\pi r^2$"
      val fallbackPara = VizText.layoutText {
        book = book, theme = th, sizePt = 10.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = false
      } "Malformed $x^{$"

      val origin = G2.pt (100.0, 50.0)
      val nTL = VizText.drawText {
        book = book, theme = th, sizePt = 10.0, color = Color.black,
        origin = origin, anchorX = 0.0, anchorY = 0.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "Anchor"
      val nCtr = VizText.drawText {
        book = book, theme = th, sizePt = 10.0, color = Color.black,
        origin = origin, anchorX = 0.5, anchorY = 0.5,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "Anchor"
      val nBR = VizText.drawText {
        book = book, theme = th, sizePt = 10.0, color = Color.black,
        origin = origin, anchorX = 1.0, anchorY = 1.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "Anchor"
      val nEmpty = VizText.drawText {
        book = book, theme = th, sizePt = 10.0, color = Color.black,
        origin = origin, anchorX = 0.5, anchorY = 0.5,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } ""
      val nNan = VizText.drawText {
        book = book, theme = th, sizePt = 10.0, color = Color.black,
        origin = G2.pt (0.0 / 0.0, 10.0), anchorX = 0.0, anchorY = 0.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "Bad"
      val nOverflowPos = VizText.drawText {
        book = book, theme = th, sizePt = 10.0, color = Color.black,
        origin = G2.pt (1.0e308, 10.0), anchorX = ~1.0e308, anchorY = 0.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "Overflow"

      val shiftOk =
        case (Draw.bounds nTL, Draw.bounds nCtr, Draw.bounds nBR) of
          (G2.Box bTL, G2.Box bCtr, G2.Box bBR) =>
            #minX bBR < #minX bCtr andalso #minX bCtr < #minX bTL
            andalso #minY bBR < #minY bCtr andalso #minY bCtr < #minY bTL
        | _ => false
    in
      check ("layoutText wraps when maxWidthPt is SOME and stays single-line for NONE",
        List.length (#lines single) = 1
        andalso List.length (#lines wrapped) >= 2
        andalso #widthPt wrapped < #widthPt single
        andalso #heightPt wrapped > #heightPt single);
      check ("layoutText supports inline LaTeX math and graceful fallback",
        #widthPt mathPara > 0.0 andalso #widthPt fallbackPara > 0.0);
      check ("drawText shifts bounds monotonically with anchorX and anchorY",
        shiftOk);
      check ("drawText returns Draw.Empty on empty string, non-finite origin, or overflowed anchor",
        (case nEmpty of Draw.Empty => true | _ => false)
        andalso (case nNan of Draw.Empty => true | _ => false)
        andalso (case nOverflowPos of Draw.Empty => true | _ => false))
    end

  fun testHaloNode () =
    let
      val book = FontBook.default ()
      val th = VizTheme.publication
      val rawText = VizText.drawText {
        book = book, theme = th, sizePt = 12.0, color = Color.black,
        origin = G2.pt (20.0, 20.0), anchorX = 0.0, anchorY = 0.0,
        maxWidthPt = NONE, align = FontLayout.AlignLeft, tabularNums = true
      } "Halo"
      val taggedText = Draw.Tagged {id = 42, role = "lbl", child = rawText}
      val haloed = VizText.haloNode {
        haloColor = Color.white, haloWidthPt = 2.0, node = taggedText
      }

      val para = VizText.layoutText {
        book = book, theme = th, sizePt = 10.0,
        maxWidthPt = NONE, align = FontLayout.AlignCenter, tabularNums = true
      } "Curved"
      val pathText = DrawTextPath.placeParagraphAlongPath {
        path = [G2.SegLine (G2.pt (10.0, 60.0), G2.pt (110.0, 60.0))],
        paragraph = para,
        paint = Draw.Solid Color.black,
        align = FontLayout.AlignCenter,
        normalOffsetPt = 0.0,
        upright = true
      }
      val haloedPath = VizText.haloNode {
        haloColor = Color.fromRgb8 (240, 240, 240), haloWidthPt = 1.5, node = pathText
      }

      val scNoHalo : Draw.scene = {
        widthPt = 120.0, heightPt = 80.0,
        background = SOME (Color.fromRgb8 (50, 80, 120)),
        root = rawText
      }
      val scWithHalo : Draw.scene = {
        widthPt = 120.0, heightPt = 80.0,
        background = SOME (Color.fromRgb8 (50, 80, 120)),
        root = haloed
      }
      val opts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE, limits = DrawRaster.defaultLimits
      }
      val imgPlain = DrawRaster.rasterize opts scNoHalo
      val imgHalo = DrawRaster.rasterize opts scWithHalo
      val bg = Color.fromRgb8 (50, 80, 120)
      val hits = Draw.hitTest (scWithHalo, G2.pt (28.0, 26.0), 2.0)

      val noOpZero = VizText.haloNode {
        haloColor = Color.white, haloWidthPt = 0.0, node = rawText
      }
      val noOpTrans = VizText.haloNode {
        haloColor = Color.transparent, haloWidthPt = 2.0, node = rawText
      }
      val hugeHalo = VizText.haloNode {
        haloColor = Color.white, haloWidthPt = 1.0e308, node = rawText
      }
      val hugeHaloFinite =
        case Draw.bounds hugeHalo of
          G2.Box b => Real.isFinite (#minX b) andalso Real.isFinite (#maxX b)
        | G2.EmptyBox => false
    in
      check ("haloNode preserves Tagged hitTest ID and increases rendered pixel coverage",
        List.exists (fn id => id = 42) hits
        andalso countNonBg (imgHalo, bg) > countNonBg (imgPlain, bg));
      check ("haloNode wraps DrawTextPath Group output cleanly",
        case haloedPath of Draw.Group _ => true | _ => false);
      check ("haloNode is a no-op for non-positive width or zero alpha, and clamps huge width cleanly",
        (case noOpZero of Draw.Paragraph _ => true | _ => false)
        andalso (case noOpTrans of Draw.Paragraph _ => true | _ => false)
        andalso hugeHaloFinite)
    end

  fun testFigureToImageSupersample () =
    let
      val book = FontBook.default ()
      val diagTri = Draw.Fill {
        contours = DrawPath.polygon (Vector.fromList [
          G2.pt (8.0, 8.0), G2.pt (56.0, 16.0), G2.pt (20.0, 56.0)
        ]),
        rule = Draw.NonZero,
        paint = Draw.Solid (Color.fromRgb8 (20, 90, 180))
      }
      val fig = VizFigure.single (VizFigure.fromScene {
        widthPt = 64.0, heightPt = 64.0,
        background = SOME Color.white,
        root = diagTri
      })
      val img1 = VizFigure.toImage (book, {dpi = 72.0, supersample = 1}) fig
      val img2 = VizFigure.toImage (book, {dpi = 72.0, supersample = 2}) fig
      val imgDef = VizFigure.toImage (book, VizText.defaultImageOptions) fig

      val zeroRaised =
        (ignore (VizFigure.toImage (book, {dpi = 72.0, supersample = 0}) fig); false)
        handle DrawRaster.RasterLimitError _ => true
      val negRaised =
        (ignore (VizFigure.toImage (book, {dpi = 72.0, supersample = ~2}) fig); false)
        handle DrawRaster.RasterLimitError _ => true
      val badDpiRaised =
        (ignore (VizFigure.toImage (book, {dpi = 0.0, supersample = 1}) fig); false)
        handle DrawRaster.RasterLimitError _ => true
    in
      check ("VizFigure.toImage preserves dimensions across supersample=1 and supersample=2 and scales with defaultImageOptions",
        Image.width img1 = 64 andalso Image.height img1 = 64
        andalso Image.width img2 = 64 andalso Image.height img2 = 64
        andalso Image.width imgDef = 128 andalso Image.height imgDef = 128
        andalso countNonBg (img2, Color.white) > 100);
      check ("VizFigure.toImage raises DrawRaster.RasterLimitError on supersample < 1 or dpi <= 0",
        zeroRaised andalso negRaised andalso badDpiRaised)
    end

  val tests =
    Test.describe "viz/text"
      [Test.it "legend-pos-and-image-options" testLegendPosAndImageOptions,
       Test.it "layout-text-and-draw-text" testLayoutTextAndDrawText,
       Test.it "halo-node" testHaloNode,
       Test.it "figure-to-image-supersample" testFigureToImageSupersample]
end

structure VizTextTestsMain =
  Main (struct val name = "viz/text" val tests = VizTextTests.tests end)
val () = VizTextTestsMain.main ()
