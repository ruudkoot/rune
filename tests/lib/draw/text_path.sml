(* libraries: test/unit color geom2d image font draw *)
(* Unit tests for DrawTextPath (M9): curved glyph and paragraph placement
   along line segments and cubic Beziers, normalOffsetPt shifting above/below
   the path, upright enforcement on right-to-left paths, alignment modes, and
   inline LaTeX math rules along curved paths. *)
structure DrawTextPathTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure TP = DrawTextPath

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  fun countInk (img : Image.t) : int =
    Image.foldPixels (fn (_, _, (r, g, b, _), n) =>
      if r < 0.7 orelse g < 0.7 orelse b < 0.7 then n + 1 else n) 0 img

  fun testGlyphsAlongPath () =
    let
      val book = FontBook.default ()
      val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, "Graph")

      (* Left-to-right horizontal path at y = 40 *)
      val ltrPath = [G.SegLine (G.pt (10.0, 40.0), G.pt (150.0, 40.0))]
      val nAbove = TP.placeGlyphsAlongPath {
        path = ltrPath, glyphs = glyphs, paint = Draw.Solid Color.black,
        startOffsetPt = 10.0, normalOffsetPt = 12.0, upright = true
      }
      val nBelow = TP.placeGlyphsAlongPath {
        path = ltrPath, glyphs = glyphs, paint = Draw.Solid Color.black,
        startOffsetPt = 10.0, normalOffsetPt = ~12.0, upright = true
      }

      (* Right-to-left path at y = 40: upright=true must orient glyphs upright and readable *)
      val rtlPath = [G.SegLine (G.pt (150.0, 40.0), G.pt (10.0, 40.0))]
      val nRtlUpright = TP.placeGlyphsAlongPath {
        path = rtlPath, glyphs = glyphs, paint = Draw.Solid Color.black,
        startOffsetPt = 10.0, normalOffsetPt = 8.0, upright = true
      }
      val nRtlRaw = TP.placeGlyphsAlongPath {
        path = rtlPath, glyphs = glyphs, paint = Draw.Solid Color.black,
        startOffsetPt = 10.0, normalOffsetPt = 8.0, upright = false
      }

      (* Curved cubic Bezier path *)
      val curvePath = [
        G.SegCubic (G.pt (10.0, 70.0), G.pt (50.0, 15.0), G.pt (110.0, 15.0), G.pt (150.0, 70.0))
      ]
      val nCurve = TP.placeGlyphsAlongPath {
        path = curvePath, glyphs = glyphs, paint = Draw.Solid Color.black,
        startOffsetPt = 20.0, normalOffsetPt = 4.0, upright = true
      }
      val imgCurve = DrawRaster.rasterize opts72 {
        widthPt = 160.0, heightPt = 90.0, background = SOME Color.white, root = nCurve
      }

      (* Off-path startOffsetPt drops glyphs cleanly *)
      val nOff = TP.placeGlyphsAlongPath {
        path = ltrPath, glyphs = glyphs, paint = Draw.Solid Color.black,
        startOffsetPt = 200.0, normalOffsetPt = 0.0, upright = true
      }

      val aboveCenterY =
        case Draw.bounds nAbove of G.Box b => 0.5 * (#minY b + #maxY b) | _ => 999.0
      val belowCenterY =
        case Draw.bounds nBelow of G.Box b => 0.5 * (#minY b + #maxY b) | _ => ~999.0
      val rtlUpCenterY =
        case Draw.bounds nRtlUpright of G.Box b => 0.5 * (#minY b + #maxY b) | _ => 999.0
      val rtlRawCenterY =
        case Draw.bounds nRtlRaw of G.Box b => 0.5 * (#minY b + #maxY b) | _ => ~999.0
    in
      check ("positive normalOffsetPt shifts above y=40; negative shifts below y=40",
             aboveCenterY < 35.0 andalso belowCenterY > 45.0);
      check ("upright=true flips RTL path so normalOffsetPt=+8 stays above y=40 (vs below when upright=false)",
             rtlUpCenterY < 38.0 andalso rtlRawCenterY > 42.0);
      check ("curved Bezier glyph placement produces finite bounds and crisp ink",
             (case Draw.bounds nCurve of G.Box _ => true | _ => false) andalso countInk imgCurve > 60);
      check ("startOffsetPt past path end yields Draw.Empty",
             case nOff of Draw.Empty => true | _ => false)
    end

  fun testParagraphAlongPath () =
    let
      val book = FontBook.default ()
      val para = FontLayout.layoutMixedMath {
        book = book,
        typeface = FontBook.latinModernPair,
        sizePt = 11.0,
        maxWidthPt = NONE,
        lineHeightFactor = 1.2,
        baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap,
        align = FontLayout.AlignLeft,
        tabularNums = true
      } "Rate $\\frac{a}{b}$"

      val path = [G.SegCubic (G.pt (10.0, 60.0), G.pt (60.0, 20.0), G.pt (120.0, 20.0), G.pt (170.0, 60.0))]
      val nLeft = TP.placeParagraphAlongPath {
        path = path, paragraph = para, paint = Draw.Solid Color.black,
        align = FontLayout.AlignLeft, normalOffsetPt = 4.0, upright = true
      }
      val nCenter = TP.placeParagraphAlongPath {
        path = path, paragraph = para, paint = Draw.Solid Color.black,
        align = FontLayout.AlignCenter, normalOffsetPt = 4.0, upright = true
      }
      val nRight = TP.placeParagraphAlongPath {
        path = path, paragraph = para, paint = Draw.Solid Color.black,
        align = FontLayout.AlignRight, normalOffsetPt = 4.0, upright = true
      }
      val imgCenter = DrawRaster.rasterize opts72 {
        widthPt = 180.0, heightPt = 90.0, background = SOME Color.white, root = nCenter
      }

      val xLeft = case Draw.bounds nLeft of G.Box b => #minX b | _ => 999.0
      val xCenter = case Draw.bounds nCenter of G.Box b => #minX b | _ => 0.0
      val xRight = case Draw.bounds nRight of G.Box b => #minX b | _ => 0.0
    in
      check ("AlignLeft < AlignCenter < AlignRight along curved path",
             xLeft < xCenter andalso xCenter < xRight);
      check ("mixed-math paragraph with fraction rule renders ink along curve",
             countInk imgCenter > 60)
    end

  val tests =
    Test.describe "draw/text_path"
      [Test.it "glyphs-along-path" testGlyphsAlongPath,
       Test.it "paragraph-along-path" testParagraphAlongPath]
end

structure DrawTextPathTestsMain =
  Main (struct val name = "draw/text_path" val tests = DrawTextPathTests.tests end)
val () = DrawTextPathTestsMain.main ()
