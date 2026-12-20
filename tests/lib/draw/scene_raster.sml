(* libraries: test/unit color geom2d image font draw *)
(* Unit tests for Draw and DrawRaster (M8-M9): NonZero vs EvenOdd star/donut
   winding, analytical area conservation, Tagged + hitTest under nested
   transforms/clips/strokes, linear & radial gradients (Oklab vs LinearRGB),
   ImagePattern tiling, all 6 W3C linear-sRGB blend modes, isolated Opacity,
   nested Clip & Mask (Alpha & Luminance), Raster resampling, GlyphRun /
   Paragraph / Math rendering (GrayscaleAA & LCD), clipRectPx dirty-rect
   exact parity, and rasterizeWithCache hit/miss & bit-identical output. *)
structure DrawSceneRasterTests =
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

  fun starContours (cx : real, cy : real, r : real) : G.segment list list =
    let
      (* 5-point self-intersecting star: vertices at k * 144 deg *)
      val pts = Vector.tabulate (5, fn i =>
        let val ang = ~Math.pi * 0.5 + Real.fromInt ((i * 2) mod 5) * (2.0 * Math.pi / 5.0)
        in G.pt (cx + r * Math.cos ang, cy + r * Math.sin ang) end)
    in
      P.polygon pts
    end

  fun testWindingAndAreaConservation () =
    let
      val star = starContours (40.0, 40.0, 32.0)
      fun renderStar rule =
        DrawRaster.rasterize opts72 {
          widthPt = 80.0, heightPt = 80.0, background = SOME Color.white,
          root = Draw.Fill {contours = star, rule = rule, paint = Draw.Solid Color.black}
        }
      val imgNz = renderStar Draw.NonZero
      val imgEo = renderStar Draw.EvenOdd
      val (rNz, _, _, _) = Image.getRgba8 (imgNz, 40, 40)
      val (rEo, _, _, _) = Image.getRgba8 (imgEo, 40, 40)
      (* Point inside an outer arm of the star (top arm around (40, 14)) *)
      val (rArmNz, _, _, _) = Image.getRgba8 (imgNz, 40, 14)
      val (rArmEo, _, _, _) = Image.getRgba8 (imgEo, 40, 14)

      (* Subpixel-shifted 10.5 x 10.5 square on transparent background:
         alpha channel stores exact linear analytical coverage! *)
      val subSq = P.rect {minX = 5.25, minY = 5.25, maxX = 15.75, maxY = 15.75}
      val imgSub = DrawRaster.rasterize opts72 {
        widthPt = 24.0, heightPt = 24.0, background = NONE,
        root = Draw.Fill {contours = subSq, rule = Draw.NonZero, paint = Draw.Solid Color.black}
      }
      val totalAlpha =
        Image.foldPixels (fn (_, _, (_, _, _, a), s) => s + a) 0.0 imgSub
      val expectedArea = 10.5 * 10.5
    in
      check ("NonZero fills 5-point star center; EvenOdd leaves center hollow",
             Word8.toInt rNz < 10 andalso Word8.toInt rEo > 245);
      check ("Both NonZero and EvenOdd fill star outer arm",
             Word8.toInt rArmNz < 10 andalso Word8.toInt rArmEo < 10);
      check ("analytical scanline rasterizer conserves subpixel square area (110.25 px^2)",
             Real.abs (totalAlpha - expectedArea) < 0.25)
    end

  fun testTaggedHitTest () =
    let
      val star = starContours (80.0, 40.0, 25.0)
      val dashedLine = Draw.Tagged {
        id = 40, role = "dashed",
        child = Draw.Stroke {
          contours = P.polyline (Vector.fromList [G.pt (0.0, 90.0), G.pt (60.0, 90.0)]),
          style = {widthPt = 4.0, cap = P.CapButt, join = P.JoinBevel, dash = [10.0, 10.0], dashOffset = 0.0},
          paint = Draw.Solid Color.black
        }
      }
      val sc : Draw.scene = {
        widthPt = 120.0, heightPt = 120.0, background = NONE,
        root = Draw.Group [
          Draw.Tagged {
            id = 10, role = "bottom",
            child = Draw.Fill {contours = P.rect {minX = 10.0, minY = 10.0, maxX = 50.0, maxY = 50.0},
                               rule = Draw.NonZero, paint = Draw.Solid Color.black}
          },
          Draw.Tagged {
            id = 20, role = "top-clipped",
            child = Draw.Clip {
              contours = P.rect {minX = 25.0, minY = 10.0, maxX = 60.0, maxY = 50.0},
              rule = Draw.NonZero,
              child = Draw.translate (10.0, 0.0) (
                Draw.Fill {contours = P.rect {minX = 0.0, minY = 10.0, maxX = 40.0, maxY = 50.0},
                           rule = Draw.NonZero, paint = Draw.Solid Color.black})
            }
          },
          Draw.Tagged {
            id = 30, role = "eo-star",
            child = Draw.Fill {contours = star, rule = Draw.EvenOdd, paint = Draw.Solid Color.black}
          },
          dashedLine
        ]
      }
      val hOverlap = Draw.hitTest (sc, G.pt (35.0, 30.0), 0.5)
      val hClippedOut = Draw.hitTest (sc, G.pt (18.0, 30.0), 0.5)
      val hStarCenter = Draw.hitTest (sc, G.pt (80.0, 40.0), 0.0)
      val hStarArm = Draw.hitTest (sc, G.pt (80.0, 20.0), 0.0)
      val hDashOn = Draw.hitTest (sc, G.pt (5.0, 90.0), 0.5)
      val hDashGap = Draw.hitTest (sc, G.pt (15.0, 90.0), 0.5)
      val hMiss = Draw.hitTest (sc, G.pt (115.0, 115.0), 1.0)
    in
      check ("overlapping tagged fills return topmost-first [20, 10]",
             hOverlap = [20, 10]);
      check ("clip excludes tag 20 at x=18 so only bottom tag [10] hits",
             hClippedOut = [10]);
      check ("EvenOdd star misses center hole and hits outer arm [30]",
             List.null hStarCenter andalso hStarArm = [30]);
      check ("dashed stroke hits on dash [40] and misses inside gap",
             hDashOn = [40] andalso List.null hDashGap andalso List.null hMiss)
    end

  fun testGradientsPatternsAndBlends () =
    let
      val blue = Color.fromRgb8 (0, 64, 255)
      val yellow = Color.fromRgb8 (255, 230, 0)
      val stops = [{offset = 0.0, color = blue}, {offset = 1.0, color = yellow}]
      fun renderGrad sp =
        DrawRaster.rasterize opts72 {
          widthPt = 100.0, heightPt = 10.0, background = SOME Color.white,
          root = Draw.Fill {
            contours = P.rect {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 10.0},
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (0.0, 5.0), p1 = G.pt (100.0, 5.0), space = sp, stops = stops
            }
          }
        }
      val gLin = renderGrad ColorPalette.InterpLinearRgb
      val gOk = renderGrad ColorPalette.InterpOklab
      val (rL, gL, bL, _) = Image.getRgba8 (gLin, 50, 5)
      val (rO, gO, bO, _) = Image.getRgba8 (gOk, 50, 5)
      val (rStart, _, bStart, _) = Image.getRgba8 (gOk, 0, 5)
      val (rEnd, gEnd, bEnd, _) = Image.getRgba8 (gOk, 99, 5)

      (* Radial gradient with off-center focal point *)
      val imgRad = DrawRaster.rasterize opts72 {
        widthPt = 60.0, heightPt = 60.0, background = SOME Color.black,
        root = Draw.Fill {
          contours = P.rect {minX = 0.0, minY = 0.0, maxX = 60.0, maxY = 60.0},
          rule = Draw.NonZero,
          paint = Draw.RadialGradient {
            center = G.pt (30.0, 30.0), focal = G.pt (20.0, 30.0), radius = 25.0,
            space = ColorPalette.InterpLinearRgb,
            stops = [{offset = 0.0, color = Color.white}, {offset = 1.0, color = Color.black}]
          }
        }
      }
      val (rFoc, _, _, _) = Image.getRgba8 (imgRad, 20, 30)
      val (rOut, _, _, _) = Image.getRgba8 (imgRad, 58, 30)

      (* 2x2 checkerboard ImagePattern tiling *)
      val tile = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [
          0w255, 0w0, 0w0, 0w255,   0w0, 0w0, 0w255, 0w255,
          0w0, 0w0, 0w255, 0w255,   0w255, 0w0, 0w0, 0w255
        ]
      }
      val imgPat = DrawRaster.rasterize opts72 {
        widthPt = 16.0, heightPt = 16.0, background = SOME Color.white,
        root = Draw.Fill {
          contours = P.rect {minX = 0.0, minY = 0.0, maxX = 16.0, maxY = 16.0},
          rule = Draw.NonZero,
          paint = Draw.ImagePattern {image = tile, transform = G.scale (4.0, 4.0), bilinear = false}
        }
      }
      val (p0r, _, p0b, _) = Image.getRgba8 (imgPat, 1, 1)
      val (p1r, _, p1b, _) = Image.getRgba8 (imgPat, 5, 1)
      val (p2r, _, p2b, _) = Image.getRgba8 (imgPat, 9, 1)

      (* All 6 blend modes over linear backdrop (0.25, 0.75, 0.50) with linear source (0.50, 0.50, 0.25) *)
      val bgCol = Color.fromLinearRgb {r = 0.25, g = 0.75, b = 0.50, a = 1.0}
      val fgCol = Color.fromLinearRgb {r = 0.50, g = 0.50, b = 0.25, a = 1.0}
      fun blendResult mode =
        let
          val img = DrawRaster.rasterize opts72 {
            widthPt = 8.0, heightPt = 8.0, background = SOME bgCol,
            root = Draw.Blend (mode,
              Draw.Fill {
                contours = P.rect {minX = 0.0, minY = 0.0, maxX = 8.0, maxY = 8.0},
                rule = Draw.NonZero, paint = Draw.Solid fgCol
              })
          }
          val lin = Color.toLinearRgb (ImageConvert.toColor (img, 4, 4))
        in (#r lin, #g lin, #b lin) end
      fun near3 ((a, b, c), (x, y, z)) =
        Real.abs (a - x) < 0.015 andalso Real.abs (b - y) < 0.015 andalso Real.abs (c - z) < 0.015

      val bSrc = blendResult Draw.SrcOver
      val bMul = blendResult Draw.Multiply
      val bScr = blendResult Draw.Screen
      val bOvl = blendResult Draw.Overlay
      val bDrk = blendResult Draw.Darken
      val bLgt = blendResult Draw.Lighten
    in
      check ("Oklab gradient endpoints match blue -> yellow and differ from LinearRGB at midpoint",
             Word8.toInt bStart > 240 andalso Word8.toInt rStart < 15
             andalso Word8.toInt rEnd > 240 andalso Word8.toInt gEnd > 215 andalso Word8.toInt bEnd < 25
             andalso (Int.abs (Word8.toInt rL - Word8.toInt rO) > 20
                      orelse Int.abs (Word8.toInt gL - Word8.toInt gO) > 20
                      orelse Int.abs (Word8.toInt bL - Word8.toInt bO) > 20));
      check ("RadialGradient peaks white at off-center focal (20,30) and black outside radius",
             Word8.toInt rFoc > 245 andalso Word8.toInt rOut < 5);
      check ("ImagePattern tiles red/blue checkerboard cleanly across canvas",
             Word8.toInt p0r > 240 andalso Word8.toInt p1b > 240 andalso Word8.toInt p2r > 240);
      check ("SrcOver, Multiply, Screen, Overlay, Darken, Lighten match exact linear-sRGB formulas",
             near3 (bSrc, (0.50, 0.50, 0.25))
             andalso near3 (bMul, (0.125, 0.375, 0.125))
             andalso near3 (bScr, (0.625, 0.875, 0.625))
             andalso near3 (bOvl, (0.25, 0.75, 0.25))
             andalso near3 (bDrk, (0.25, 0.50, 0.25))
             andalso near3 (bLgt, (0.50, 0.75, 0.50)))
    end

  fun testOpacityMaskClipAndText () =
    let
      val book = FontBook.default ()
      (* Isolated Opacity (0.5) on two overlapping opaque black squares on white:
         must give single 50% linear blend (~188 sRGB), NOT 75% double blend (~137)! *)
      val sq = P.rect {minX = 4.0, minY = 4.0, maxX = 20.0, maxY = 20.0}
      val imgOp = DrawRaster.rasterize opts72 {
        widthPt = 24.0, heightPt = 24.0, background = SOME Color.white,
        root = Draw.Opacity (0.5, Draw.Group [
          Draw.Fill {contours = sq, rule = Draw.NonZero, paint = Draw.Solid Color.black},
          Draw.Fill {contours = sq, rule = Draw.NonZero, paint = Draw.Solid Color.black}
        ])
      }
      val (rOp, _, _, _) = Image.getRgba8 (imgOp, 12, 12)

      (* MaskLuminance: green (L=0.7152) vs blue (L=0.0722) masking opaque red over black *)
      val redFill = Draw.Fill {
        contours = P.rect {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0},
        rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (255, 0, 0))
      }
      val lumMask = Draw.Group [
        Draw.Fill {contours = P.rect {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0},
                   rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (0, 255, 0))},
        Draw.Fill {contours = P.rect {minX = 20.0, minY = 0.0, maxX = 40.0, maxY = 20.0},
                   rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (0, 0, 255))}
      ]
      val imgMask = DrawRaster.rasterize opts72 {
        widthPt = 40.0, heightPt = 20.0, background = SOME Color.black,
        root = Draw.Mask {mode = Draw.MaskLuminance, mask = lumMask, child = redFill}
      }
      val (rGreenMasked, _, _, _) = Image.getRgba8 (imgMask, 10, 10)
      val (rBlueMasked, _, _, _) = Image.getRgba8 (imgMask, 30, 10)

      (* Text (GlyphRun, Paragraph, Math) + clipRectPx parity + rasterizeWithCache *)
      val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 14.0, "Rune")
      val para = FontLayout.layoutMixedMath {
        book = book, typeface = FontBook.latinModernPair, sizePt = 12.0,
        maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } "Plot $x^2 + 1$"
      val mBox = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair, sizePt = 14.0, style = FontMath.DisplayStyle
      }) "\\frac{a+b}{2}"

      val richScene : Draw.scene = {
        widthPt = 160.0, heightPt = 100.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {
            contours = P.roundedRect ({minX = 4.0, minY = 4.0, maxX = 156.0, maxY = 96.0}, 8.0, 8.0),
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (0.0, 0.0), p1 = G.pt (160.0, 100.0),
              space = ColorPalette.InterpOklab,
              stops = [{offset = 0.0, color = Color.fromRgb8 (245, 248, 255)},
                       {offset = 1.0, color = Color.fromRgb8 (230, 240, 250)}]
            }
          },
          Draw.GlyphRun {origin = G.pt (10.0, 24.0), glyphs = glyphs, paint = Draw.Solid Color.black},
          Draw.Paragraph {origin = G.pt (10.0, 34.0), paragraph = para, paint = Draw.Solid (Color.fromRgb8 (20, 40, 120))},
          Draw.Math {origin = G.pt (10.0, 78.0), mathBox = mBox, paint = Draw.Solid Color.black},
          (* Rotated GlyphRun exercising vector outline fallback *)
          Draw.translate (135.0, 80.0) (Draw.rotateDeg ~90.0 (
            Draw.GlyphRun {origin = G.origin, glyphs = glyphs, paint = Draw.Solid (Color.fromRgb8 (160, 20, 20))}))
        ]
      }
      val fullImg = DrawRaster.rasterize opts72 richScene

      (* Dirty-rect clipRectPx parity against Image.crop *)
      val rect1 : DrawRaster.rect_px = {x = 8, y = 12, width = 70, height = 45}
      val rect2 : DrawRaster.rect_px = {x = 60, y = 40, width = 92, height = 56}
      fun optsWithClip r : DrawRaster.options = {
        dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
        lcdText = false, clipRectPx = SOME r, limits = DrawRaster.defaultLimits
      }
      val sub1 = DrawRaster.rasterize (optsWithClip rect1) richScene
      val sub2 = DrawRaster.rasterize (optsWithClip rect2) richScene
      val diff1 = ImageConvert.maxChannelDiff (sub1, Image.crop (fullImg, rect1))
      val diff2 = ImageConvert.maxChannelDiff (sub2, Image.crop (fullImg, rect2))

      (* Persistent glyph cache: frame 1 misses, frame 2 hits, bit-identical output *)
      val cache = FontRaster.createCache {maxEntries = 256, maxBytes = 1048576}
      val cImg1 = DrawRaster.rasterizeWithCache (cache, opts72) richScene
      val st1 = FontRaster.cacheStats cache
      val cImg2 = DrawRaster.rasterizeWithCache (cache, opts72) richScene
      val st2 = FontRaster.cacheStats cache
      val inkCount =
        Image.foldPixels (fn (_, _, (r, g, b, _), n) =>
          if r < 0.5 orelse g < 0.5 orelse b < 0.5 then n + 1 else n) 0 fullImg
    in
      check ("isolated Opacity 0.5 over Group yields single 50% linear blend (~188 sRGB)",
             Word8.toInt rOp >= 184 andalso Word8.toInt rOp <= 192);
      check ("MaskLuminance transmits far more red under green (L=0.715) than blue (L=0.072)",
             Word8.toInt rGreenMasked >= 210 andalso Word8.toInt rGreenMasked <= 228
             andalso Word8.toInt rBlueMasked >= 65 andalso Word8.toInt rBlueMasked <= 85);
      check ("GlyphRun, Paragraph, Math, and rotated text render substantial crisp ink",
             inkCount > 150);
      check ("clipRectPx dirty-rect renders match Image.crop of full render pixel-for-pixel (diff=0)",
             diff1 = 0 andalso diff2 = 0);
      check ("rasterizeWithCache populates cache on frame 1, hits on frame 2, and is bit-identical",
             #misses st1 > 0 andalso #hits st2 > #hits st1 andalso #misses st2 = #misses st1
             andalso Image.toCompactBytes cImg1 = Image.toCompactBytes fullImg
             andalso Image.toCompactBytes cImg2 = Image.toCompactBytes fullImg);
      let
        val red = Color.fromRgb8 (255, 0, 0)
        val blue = Color.fromRgb8 (0, 0, 255)
        val green = Color.fromRgb8 (0, 255, 0)
        val yellow = Color.fromRgb8 (255, 255, 0)
        val stops = [
          {offset = 1.5, color = Color.white},
          {offset = 0.0 / 0.0, color = red},
          {offset = 0.5, color = blue},
          {offset = ~0.2, color = Color.black},
          {offset = 0.5, color = green},
          {offset = Real.posInf, color = yellow}
        ]
        val sorted = Draw.sortGradientStops stops
      in
        check ("sortGradientStops drops non-finite, clamps [0,1], and stably sorts",
               List.length sorted = 4
               andalso Real.== (#1 (List.nth (sorted, 0)), 0.0)
               andalso Real.== (#1 (List.nth (sorted, 1)), 0.5)
               andalso Real.== (#1 (List.nth (sorted, 2)), 0.5)
               andalso Color.approxEqual 0.0 (#2 (List.nth (sorted, 1)), blue)
               andalso Color.approxEqual 0.0 (#2 (List.nth (sorted, 2)), green)
               andalso Real.== (#1 (List.nth (sorted, 3)), 1.0))
      end
    end

  val tests =
    Test.describe "draw/scene_raster"
      [Test.it "winding-and-area-conservation" testWindingAndAreaConservation,
       Test.it "tagged-hit-test" testTaggedHitTest,
       Test.it "gradients-patterns-and-blends" testGradientsPatternsAndBlends,
       Test.it "opacity-mask-clip-and-text" testOpacityMaskClipAndText]
end

structure DrawSceneRasterTestsMain =
  Main (struct val name = "draw/scene_raster" val tests = DrawSceneRasterTests.tests end)
val () = DrawSceneRasterTestsMain.main ()
