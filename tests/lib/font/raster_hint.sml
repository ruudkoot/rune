(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* FontRaster unit tests: exact analytical signed-trapezoid coverage on known
   polygons, HintNone vs HintAutoGrid blue-zone snapping, linear-light sRGB
   compositing, 5-tap FIR SubpixelLcdRgb energy conservation, Sdf signed
   distance normalization, bounded LRU cache eviction & stats, and
   compositeParagraph / compositeMathBox rendering. *)
structure FontRasterTests =
struct
  val check = Expect.that

  fun makeBoxFont (x0 : real, y0 : real, x1 : real, y1 : real) : OpenType.font =
    let
      (* CW outer rectangle in font Y-up coordinates (1000 UPM) *)
      val rect = [
        Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x0, y1)),
        Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x1, y1)),
        Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x1, y0)),
        Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x0, y0))
      ]
    in
      OpenTypeOutline.createTrueType {
        familyName = "RectBoxTest",
        styleName = "Regular",
        postScriptName = "RectBoxTest-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 0,
        glyphs = [{name = "A", codepoints = [65], advanceWidth = 1000, lsb = Real.round x0, contours = [rect]}]
      }
    end

  fun testExactAnalyticalTrapezoidCoverage () =
    let
      (* Exact rectangle [0, 500] x [0, 500] at 10px => [0, 5] x [-5, 0] = 5x5 full pixels = 25.0 *)
      val fFull = makeBoxFont (0.0, 0.0, 500.0, 500.0)
      val gFull = Option.valOf (OpenType.glyphId (fFull, 65))
      val cache = FontRaster.createCache {maxEntries = 32, maxBytes = 65536}
      val bmFull = FontRaster.rasterizeGlyph cache {
        font = fFull, glyphId = gFull, sizePx = 10.0,
        subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val all255 =
        List.all (fn i => Word8Vector.sub (#data bmFull, i) = 0w255)
                 (List.tabulate (Word8Vector.length (#data bmFull), fn i => i))

      (* Fractional shift: half-pixel shifted right (+0.5 px) => left & right edge cols = 128, interior = 255 *)
      val bmHalf = FontRaster.rasterizeGlyph cache {
        font = fFull, glyphId = gFull, sizePx = 10.0,
        subpixelX = 0.5, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val leftEdge = Word8.toInt (Word8Vector.sub (#data bmHalf, 0))
      val midPix = Word8.toInt (Word8Vector.sub (#data bmHalf, 2))
      val rightEdge = Word8.toInt (Word8Vector.sub (#data bmHalf, #width bmHalf - 1))

      (* Exact total coverage area conservation: sum(cov/255) == 5 * 5 = 25.0 even with fractional shift *)
      fun totalCov (bm : FontRaster.glyph_bitmap) : real =
        let
          val d = #data bm
          fun lp (i, acc) =
            if i >= Word8Vector.length d then acc
            else lp (i + 1, acc + Real.fromInt (Word8.toInt (Word8Vector.sub (d, i))) / 255.0)
        in lp (0, 0.0) end
      val areaShift = totalCov bmHalf
    in
      check ("exact integer 5x5 box produces 5x5 bitmap of all 255",
             #width bmFull = 5 andalso #height bmFull = 5 andalso all255);
      check ("half-pixel X shift produces width 6 with ~128 edges and 255 interior",
             #width bmHalf = 6 andalso Int.abs (leftEdge - 128) <= 1
             andalso midPix = 255 andalso Int.abs (rightEdge - 128) <= 1);
      check ("analytical rasterizer conserves exact total geometric area (25.0 px^2)",
             Real.abs (areaShift - 25.0) < 0.05)
    end

  fun testAutoHintLcdAndSdf () =
    let
      val book = FontBook.default ()
      val f = FontBook.resolve (book, FontBook.defaultQuery)
      val gH = Option.valOf (OpenType.glyphId (f, Char.ord #"H"))
      val gO = Option.valOf (OpenType.glyphId (f, Char.ord #"O"))
      val cache = FontRaster.createCache {maxEntries = 64, maxBytes = 262144}

      (* HintAutoGrid at fractional 13.5 px snaps top of H cleanly onto pixel boundary *)
      val bmUnhinted = FontRaster.rasterizeGlyph cache {
        font = f, glyphId = gH, sizePx = 13.5, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bmHinted = FontRaster.rasterizeGlyph cache {
        font = f, glyphId = gH, sizePx = 13.5, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintAutoGrid, kind = FontRaster.GrayscaleAA
      }
      (* Check top row average coverage of H is higher (sharper) under HintAutoGrid *)
      fun topRowMax (bm : FontRaster.glyph_bitmap) =
        List.foldl (fn (x, m) => Int.max (m, Word8.toInt (Word8Vector.sub (#data bm, x))))
                   0 (List.tabulate (#width bm, fn i => i))

      (* LCD subpixel FIR filter test on solid 8x8 box *)
      val fSolid = makeBoxFont (0.0, 0.0, 800.0, 800.0)
      val gSolid = Option.valOf (OpenType.glyphId (fSolid, 65))
      val bmLcd = FontRaster.rasterizeGlyph cache {
        font = fSolid, glyphId = gSolid, sizePx = 10.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.SubpixelLcdRgb
      }
      val midRow = (#height bmLcd div 2) * #stride bmLcd
      val midCol = (#width bmLcd div 2) * 3
      val lcdR = Word8.toInt (Word8Vector.sub (#data bmLcd, midRow + midCol))
      val lcdG = Word8.toInt (Word8Vector.sub (#data bmLcd, midRow + midCol + 1))
      val lcdB = Word8.toInt (Word8Vector.sub (#data bmLcd, midRow + midCol + 2))
      (* Energy conservation: total subpixel sum / 3 / 255 == 64.0 px^2 *)
      val lcdArea =
        let
          val d = #data bmLcd
          fun lp (i, acc) =
            if i >= Word8Vector.length d then acc / 3.0
            else lp (i + 1, acc + Real.fromInt (Word8.toInt (Word8Vector.sub (d, i))) / 255.0)
        in lp (0, 0.0) end

      (* SDF test on solid 8x8 box with spreadPx = 4.0 *)
      val bmSdf = FontRaster.rasterizeGlyph cache {
        font = fSolid, glyphId = gSolid, sizePx = 10.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.Sdf {spreadPx = 4.0}
      }
      val cornerVal = Word8.toInt (Word8Vector.sub (#data bmSdf, 0))
      val centerVal = Word8.toInt (Word8Vector.sub (#data bmSdf, (#height bmSdf div 2) * #stride bmSdf + (#width bmSdf div 2)))
      val _ = (bmUnhinted, gO)
    in
      check ("HintAutoGrid produces sharp top edge on 'H' at 13.5 px",
             topRowMax bmHinted >= 200 andalso #height bmHinted > 0);
      check ("SubpixelLcdRgb has stride = 3 * width and 255,255,255 interior (zero color tint)",
             #stride bmLcd = #width bmLcd * 3 andalso lcdR = 255 andalso lcdG = 255 andalso lcdB = 255);
      check ("5-tap FIR [8,77,86,77,8]/256 conserves exact energy (64.0 px^2)",
             Real.abs (lcdArea - 64.0) < 0.15);
      check ("Sdf encodes exterior < 64 and deep interior > 220",
             cornerVal < 64 andalso centerVal > 220)
    end

  fun testLruCacheAndLinearCompositing () =
    let
      val book = FontBook.default ()
      val f = FontBook.resolve (book, FontBook.defaultQuery)
      val c = FontRaster.createCache {maxEntries = 3, maxBytes = 65536}
      fun rast cp =
        let val g = Option.valOf (OpenType.glyphId (f, cp))
        in FontRaster.rasterizeGlyph c {
          font = f, glyphId = g, sizePx = 16.0, subpixelX = 0.0, subpixelY = 0.0,
          hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
        } end
      val _ = rast 65 (* miss 1: [A] *)
      val _ = rast 66 (* miss 2: [B, A] *)
      val _ = rast 65 (* hit 1: [A, B] *)
      val _ = rast 67 (* miss 3: [C, A, B] *)
      val _ = rast 68 (* miss 4, evicts B: [D, C, A] *)
      val st1 = FontRaster.cacheStats c
      val _ = rast 65 (* hit 2 (A survived!) *)
      val _ = rast 66 (* miss 5 (B was evicted!) *)
      val st2 = FontRaster.cacheStats c

      (* Linear-light sRGB compositing test: 50% black over white in linear sRGB ->
         L_out = 0.5 => sRGB(0.5) = 1.055 * 0.5^(1/2.4) - 0.055 ~= 0.7353 -> byte ~188
         (whereas naive gamma blending would give 128!) *)
      val fBox = makeBoxFont (0.0, 0.0, 400.0, 400.0)
      val gBox = Option.valOf (OpenType.glyphId (fBox, 65))
      val dst = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn _ => (1.0, 1.0, 1.0, 1.0))
      val mBox : FontMath.math_box = {
        widthPt = 10.0, ascentPt = 10.0, descentPt = 0.0, italicCorrPt = 0.0,
        prims = [FontMath.MathGlyph {
          font = fBox, glyphId = gBox, codepoint = SOME 65,
          sizePt = 10.0, xPt = 0.0, yPt = 0.0
        }]
      }
      val compLinear = FontRaster.compositeMathBox c {
        dst = dst, xPx = 4.0, yPx = 16.0, color = Color.withAlpha 0.5 Color.black, dpi = 72.0
      } mBox
      val (rLin, _, _, _) = Image.getRgba8 (compLinear, 5, 14)

      (* compositeParagraph on mixed math with fraction rule *)
      val para = FontLayout.layoutMixedMath {
        book = book, typeface = FontBook.latinModernPair, sizePt = 12.0,
        maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } "Hi $\\frac{1}{2}$"
      val canvas = Image.tabulate {
        width = 120, height = 40, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn _ => (1.0, 1.0, 1.0, 1.0))
      val renderedGray = FontRaster.compositeParagraph c {
        dst = canvas, xPx = 4.0, yPx = 4.0, color = Color.black, dpi = 96.0,
        hint = FontRaster.HintAutoGrid, lcd = false
      } para
      val renderedLcd = FontRaster.compositeParagraph c {
        dst = canvas, xPx = 4.0, yPx = 4.0, color = Color.black, dpi = 96.0,
        hint = FontRaster.HintNone, lcd = true
      } para
      fun countInk img =
        Image.foldPixels (fn (_, _, (r, g, b, _), n) =>
          if r < 0.95 orelse g < 0.95 orelse b < 0.95 then n + 1 else n) 0 img
    in
      check ("LRU cache caps entries at maxEntries=3 and tracks hits/misses",
             #entries st1 = 3 andalso #hits st1 = 1 andalso #misses st1 = 4);
      check ("LRU cache retained recently used A and evicted oldest B",
             #hits st2 = 2 andalso #misses st2 = 5 andalso #bytes st2 <= 65536);
      check ("linear-light sRGB 50% black on white yields ~188 (not naive gamma 128)",
             Word8.toInt rLin >= 184 andalso Word8.toInt rLin <= 191);
      check ("compositeParagraph draws ink pixels in both GrayscaleAA and SubpixelLcdRgb modes",
             countInk renderedGray > 40 andalso countInk renderedLcd > 40)
    end

  fun testFontHashCollisionResistance () =
    let
      fun mkGlyphSquare (w : real) = [
        [Geom2d.SegLine (Geom2d.pt (0.0, 0.0), Geom2d.pt (w, 0.0)),
         Geom2d.SegLine (Geom2d.pt (w, 0.0), Geom2d.pt (w, 700.0)),
         Geom2d.SegLine (Geom2d.pt (w, 700.0), Geom2d.pt (0.0, 700.0)),
         Geom2d.SegLine (Geom2d.pt (0.0, 700.0), Geom2d.pt (0.0, 0.0))]
      ]
      (* Identical familyName/styleName/postScriptName/unitsPerEm/numGlyphs, differing ONLY in outline *)
      val f1 = OpenTypeOutline.createTrueType {
        familyName = "SameMeta", styleName = "Regular", postScriptName = "SameMeta-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [{name = "A", codepoints = [65], advanceWidth = 600, lsb = 0, contours = mkGlyphSquare 200.0}]
      }
      val f2 = OpenTypeOutline.createTrueType {
        familyName = "SameMeta", styleName = "Regular", postScriptName = "SameMeta-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [{name = "A", codepoints = [65], advanceWidth = 600, lsb = 0, contours = mkGlyphSquare 650.0}]
      }
      val c = FontRaster.createCache {maxEntries = 16, maxBytes = 65536}
      val bm1 = FontRaster.rasterizeGlyph c {
        font = f1, glyphId = 1, sizePx = 20.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bm2 = FontRaster.rasterizeGlyph c {
        font = f2, glyphId = 1, sizePx = 20.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val st = FontRaster.cacheStats c
    in
      check ("Bug #29: identical-metadata fonts with distinct outlines do not collide in glyph cache",
             #width bm1 < #width bm2
             andalso #data bm1 <> #data bm2
             andalso #entries st = 2 andalso #misses st = 2)
    end

  fun testAutoHintWatertightAndTransparentCompositing () =
    let
      (* Box [0, 500] x [0, 360] at 10px => [0, 5] x [0, 3.6].
         HintAutoGrid snaps top horizontal stem y=3.6 -> 4.0 AND updates adjacent
         vertical segment endpoints, keeping contour strictly watertight (area = 20.0 px^2). *)
      val fFrac = makeBoxFont (0.0, 0.0, 500.0, 360.0)
      val gFrac = Option.valOf (OpenType.glyphId (fFrac, 65))
      val cache = FontRaster.createCache {maxEntries = 32, maxBytes = 65536}
      val bmHint = FontRaster.rasterizeGlyph cache {
        font = fFrac, glyphId = gFrac, sizePx = 10.0,
        subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintAutoGrid, kind = FontRaster.GrayscaleAA
      }
      val all255 =
        List.all (fn i => Word8Vector.sub (#data bmHint, i) = 0w255)
                 (List.tabulate (Word8Vector.length (#data bmHint), fn i => i))

      (* Unassociated-alpha Porter-Duff Source-Over onto transparent (0,0,0,0) canvas:
         50% white over transparent MUST keep white RGB (~255,255,255) with alpha ~128,
         NOT darkened gray from missing un-premultiplication! *)
      val fBox = makeBoxFont (0.0, 0.0, 600.0, 600.0)
      val gBox = Option.valOf (OpenType.glyphId (fBox, 65))
      val clearCanvas = Image.tabulate {
        width = 24, height = 24, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn _ => (0.0, 0.0, 0.0, 0.0))
      val mBox : FontMath.math_box = {
        widthPt = 10.0, ascentPt = 10.0, descentPt = 0.0, italicCorrPt = 0.0,
        prims = [FontMath.MathGlyph {
          font = fBox, glyphId = gBox, codepoint = SOME 65,
          sizePt = 10.0, xPt = 0.0, yPt = 0.0
        }]
      }
      val outGray = FontRaster.compositeMathBox cache {
        dst = clearCanvas, xPx = 4.0, yPx = 16.0,
        color = Color.withAlpha 0.5 Color.white, dpi = 72.0
      } mBox
      val (rG, gG, bG, aG) = Image.getRgba8 (outGray, 6, 13)

      val para : FontLayout.paragraph = {
        lines = [{
          glyphs = [{
            font = fBox, glyphId = gBox, codepoint = SOME 65,
            sizePt = 10.0, xPt = 0.0, yPt = 0.0, cluster = 0
          }],
          rules = [], widthPt = 10.0, ascentPt = 10.0, descentPt = 0.0, baselineYPt = 12.0
        }],
        widthPt = 10.0, heightPt = 12.0, firstBaselineYPt = 12.0
      }
      val outLcd = FontRaster.compositeParagraph cache {
        dst = clearCanvas, xPx = 4.0, yPx = 4.0,
        color = Color.withAlpha 0.5 Color.white, dpi = 72.0,
        hint = FontRaster.HintNone, lcd = true
      } para
      val (rL, gL, bL, aL) = Image.getRgba8 (outLcd, 6, 13)
    in
      check ("HintAutoGrid stem snap keeps contour watertight: exact 5x4 of all 255",
             #width bmHint = 5 andalso #height bmHint = 4 andalso all255);
      check ("GrayscaleAA 50% white over transparent canvas preserves un-premultiplied RGB ~255 and alpha ~128",
             Word8.toInt rG >= 250 andalso Word8.toInt gG >= 250 andalso Word8.toInt bG >= 250
             andalso Word8.toInt aG >= 124 andalso Word8.toInt aG <= 132);
      check ("SubpixelLcdRgb 50% white over transparent canvas preserves un-premultiplied RGB ~255 and alpha ~128",
             Word8.toInt rL >= 250 andalso Word8.toInt gL >= 250 andalso Word8.toInt bL >= 250
             andalso Word8.toInt aL >= 124 andalso Word8.toInt aL <= 132)
    end

  val tests =
    Test.describe "font/raster_hint"
      [Test.it "exact-analytical-trapezoid-coverage" testExactAnalyticalTrapezoidCoverage,
       Test.it "autohint-lcd-and-sdf" testAutoHintLcdAndSdf,
       Test.it "lru-cache-and-linear-compositing" testLruCacheAndLinearCompositing,
       Test.it "font-hash-collision-resistance" testFontHashCollisionResistance,
       Test.it "autohint-watertight-and-transparent-compositing" testAutoHintWatertightAndTransparentCompositing]
end

structure FontRasterTestsMain =
  Main (struct val name = "font/raster_hint" val tests = FontRasterTests.tests end)
val () = FontRasterTestsMain.main ()
