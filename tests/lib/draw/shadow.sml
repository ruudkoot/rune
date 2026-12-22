(* libraries: test/unit color geom2d image font draw svg svg/draw pdf pdf/draw *)
(* Unit tests for Draw.DropShadow and Draw.labelHalo (M9):
   - Draw.bounds union with shifted + 3.0 * blurRadiusPt padded shadow box
   - Draw.hitTest delegates strictly to child (no phantom shadow hit region)
   - Draw.flattenStrokes recurses into child
   - DrawScanline linear-sRGB Gaussian blur, <= 32.0 pt radius clamp,
     RasterLimitError guard, and exact pixel-for-pixel clipRectPx parity
   - Draw.labelHalo wrapping text and shapes while preserving Tagged hitTest
   - SvgDraw <filter><feDropShadow> (Svg2) and SVG 1.1 filter chain (static)
   - PdfDraw valid PDF 2.0 soft-offset alpha shadow fallback *)
structure DrawShadowTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure P = DrawPath

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testBoundsHitTestAndFlatten () =
    let
      val box = Draw.Tagged {
        id = 17, role = "node",
        child = Draw.Stroke {
          contours = P.rect {minX = 20.0, minY = 20.0, maxX = 40.0, maxY = 40.0},
          style = {widthPt = 2.0, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
          paint = Draw.Solid Color.black
        }
      }
      val ds = Draw.DropShadow {
        dxPt = 6.0, dyPt = 8.0, blurRadiusPt = 4.0,
        color = Color.fromRgba8 (0, 0, 0, 0.5),
        child = box
      }
      val sc : Draw.scene = {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white, root = ds
      }
      val flat = Draw.flattenStrokes sc
      fun hasNoStroke (Draw.Stroke _) = false
        | hasNoStroke (Draw.FillAndStroke _) = false
        | hasNoStroke (Draw.DropShadow {child, ...}) = hasNoStroke child
        | hasNoStroke (Draw.Tagged {child, ...}) = hasNoStroke child
        | hasNoStroke (Draw.Group ns) = List.all hasNoStroke ns
        | hasNoStroke _ = true
    in
      check ("DropShadow bounds union child [19,41]x[19,41] and shifted+padded [13,59]x[15,61]",
             case Draw.bounds ds of
               G.Box b =>
                 approx (1.0e~6, #minX b, 13.0)
                 andalso approx (1.0e~6, #minY b, 15.0)
                 andalso approx (1.0e~6, #maxX b, 59.0)
                 andalso approx (1.0e~6, #maxY b, 61.0)
             | G.EmptyBox => false);
      check ("hitTest hits child edge [17] and ignores shadow offset region",
             Draw.hitTest (sc, G.pt (20.0, 30.0), 0.5) = [17]
             andalso List.null (Draw.hitTest (sc, G.pt (47.0, 48.0), 0.5)));
      check ("flattenStrokes recurses into DropShadow child",
             hasNoStroke (#root flat))
    end

  fun testRasterBlurAndClipRectParity () =
    let
      val rect = P.rect {minX = 24.0, minY = 24.0, maxX = 48.0, maxY = 48.0}
      val sc : Draw.scene = {
        widthPt = 96.0, heightPt = 96.0, background = SOME Color.white,
        root = Draw.DropShadow {
          dxPt = 8.0, dyPt = 6.0, blurRadiusPt = 4.0,
          color = Color.fromRgba8 (0, 0, 0, 0.75),
          child = Draw.Fill {contours = rect, rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (30, 100, 220))}
        }
      }
      val fullImg = DrawRaster.rasterize opts72 sc

      (* Inside the square is blue foreground; to the right-bottom (54, 48) is soft gray shadow halo *)
      val (fgR, _, fgB, _) = Image.getRgba8 (fullImg, 36, 36)
      val (shR, shG, shB, _) = Image.getRgba8 (fullImg, 52, 46)
      val (bgR, bgG, bgB, _) = Image.getRgba8 (fullImg, 4, 4)

      (* Dirty-rect clipRectPx cutting right across the blur halo must match full crop pixel-for-pixel *)
      val clip1 : DrawRaster.rect_px = {x = 40, y = 30, width = 32, height = 36}
      val clip2 : DrawRaster.rect_px = {x = 12, y = 16, width = 28, height = 28}
      fun optsClip r : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = SOME r, limits = DrawRaster.defaultLimits
      }
      val sub1 = DrawRaster.rasterize (optsClip clip1) sc
      val sub2 = DrawRaster.rasterize (optsClip clip2) sc
      val diff1 = ImageConvert.maxChannelDiff (sub1, Image.crop (fullImg, clip1))
      val diff2 = ImageConvert.maxChannelDiff (sub2, Image.crop (fullImg, clip2))

      (* Radius clamp <= 32.0 pt *)
      val hugeBlurSc : Draw.scene = {
        widthPt = 40.0, heightPt = 40.0, background = SOME Color.white,
        root = Draw.DropShadow {
          dxPt = 2.0, dyPt = 2.0, blurRadiusPt = 500.0,
          color = Color.fromRgba8 (0, 0, 0, 0.5),
          child = Draw.Fill {contours = P.rect {minX = 12.0, minY = 12.0, maxX = 28.0, maxY = 28.0},
                             rule = Draw.NonZero, paint = Draw.Solid Color.black}
        }
      }
      val clampedImg = DrawRaster.rasterize opts72 hugeBlurSc

      (* RasterLimitError when padded offscreen buffer exceeds maxWidthPx *)
      val tightOpts : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = NONE,
        limits = {maxWidthPx = 64, maxHeightPx = 64, maxPixels = 4096, maxDepth = 16}
      }
      val limitErr =
        (ignore (DrawRaster.rasterize tightOpts hugeBlurSc); false)
        handle DrawRaster.RasterLimitError _ => true
    in
      check ("Gaussian shadow darkens offset halo region while preserving blue foreground and white corner",
             Word8.toInt fgB > 180 andalso Word8.toInt fgR < 60
             andalso Word8.toInt shR < 245 andalso Word8.toInt shR > 80
             andalso Word8.toInt shR = Word8.toInt shG andalso Word8.toInt shG = Word8.toInt shB
             andalso Word8.toInt bgR = 255 andalso Word8.toInt bgG = 255 andalso Word8.toInt bgB = 255);
      check ("clipRectPx across DropShadow blur halo has maxChannelDiff = 0 vs full crop",
             diff1 = 0 andalso diff2 = 0);
      check ("blurRadiusPt > 32.0 clamps cleanly and respects tight RasterLimitError",
             Image.width clampedImg = 40 andalso limitErr)
    end

  fun testLabelHalo () =
    let
      val book = FontBook.default ()
      val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 14.0, "X")
      val lbl = Draw.Tagged {
        id = 99, role = "label",
        child = Draw.GlyphRun {origin = G.pt (14.0, 28.0), glyphs = glyphs, paint = Draw.Solid Color.black}
      }
      val haloLbl = Draw.labelHalo {
        haloColor = Color.white, haloWidthPt = 2.5, node = lbl
      }
      val sc : Draw.scene = {
        widthPt = 48.0, heightPt = 40.0, background = SOME (Color.fromRgb8 (0, 0, 0)),
        root = haloLbl
      }
      val img = DrawRaster.rasterize opts72 sc
      val hasWhiteHalo =
        Image.foldPixels (fn (_, _, (r, g, b, _), ok) =>
          ok orelse (r > 0.9 andalso g > 0.9 andalso b > 0.9)) false img
      val hits = Draw.hitTest (sc, G.pt (18.0, 22.0), 1.0)
    in
      check ("labelHalo emits bright white halo around dark glyph over black background",
             hasWhiteHalo);
      check ("labelHalo preserves Tagged id [99] in hitTest",
             hits = [99])
    end

  fun testSvgAndPdfBackends () =
    let
      val book = FontBook.default ()
      val sc : Draw.scene = {
        widthPt = 100.0, heightPt = 80.0, background = SOME Color.white,
        root = Draw.DropShadow {
          dxPt = 4.0, dyPt = 4.0, blurRadiusPt = 3.0,
          color = Color.fromRgba8 (15, 23, 42, 0.5),
          child = Draw.Fill {
            contours = P.roundedRect ({minX = 20.0, minY = 20.0, maxX = 70.0, maxY = 55.0}, 6.0, 6.0),
            rule = Draw.NonZero,
            paint = Draw.Solid (Color.fromRgb8 (37, 99, 235))
          }
        }
      }
      (* SVG 2 default export: <filter><feDropShadow .../></filter> *)
      val svg2Doc = SvgDraw.fromDraw sc
      val svg2Str = Svg.toString svg2Doc
      val svg2Diags = SvgValidate.validate Svg.Svg2 svg2Doc
      val roundTrip = SvgDraw.toDraw book svg2Doc

      (* SVG 1.1 static export: valid under SvgValidate Svg1_1 *)
      val svg11Doc = SvgDraw.fromDrawWith SvgDraw.staticExportOptions sc
      val svg11Diags = SvgValidate.validate Svg.Svg1_1 svg11Doc

      (* PDF 2.0 soft-offset alpha shadow fallback *)
      val pdfDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) sc
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val pdfErrors = List.filter (fn d => #severity d = PdfValidate.SeverityError) pdfDiags
      val pdfBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) sc
    in
      check ("SvgDraw.fromDraw emits <feDropShadow> and validates under SVG 2",
             String.isSubstring "feDropShadow" svg2Str andalso List.null svg2Diags);
      check ("SvgDraw.toDraw round-trips DropShadow bounds cleanly",
             case Draw.bounds (#root roundTrip) of
               G.Box b => #maxX b > 72.0 andalso #maxY b > 57.0
             | _ => false);
      check ("SvgDraw.fromDrawWith staticExportOptions validates cleanly under SVG 1.1",
             List.null svg11Diags);
      check ("PdfDraw emits valid PDF 2.0 with soft-offset shadow fallback",
             List.null pdfErrors andalso Word8Vector.length pdfBytes > 100)
    end

  val tests =
    Test.describe "draw/shadow"
      [Test.it "bounds-hittest-flatten" testBoundsHitTestAndFlatten,
       Test.it "raster-blur-and-cliprect-parity" testRasterBlurAndClipRectParity,
       Test.it "label-halo" testLabelHalo,
       Test.it "svg-and-pdf-backends" testSvgAndPdfBackends]
end

structure DrawShadowTestsMain =
  Main (struct val name = "draw/shadow" val tests = DrawShadowTests.tests end)
val () = DrawShadowTestsMain.main ()
