(* libraries: test/unit test/property random unicode color geom2d opentype icc image font *)
(* Font QuickCheck property laws:
   1. UAX #9 BiDi runs partition [0, size s) contiguously, level parity matches
      dir, and reorderLineVisual preserves total byte count.
   2. UAX #14 lineBreakOpportunities has exact length Utf8.size s with strictly
      increasing byte offsets ending at (size s, BreakMandatory).
   3. FontShape preserves monotonic byte clusters and non-negative advance on
      arbitrary ASCII/mixed strings.
   4. FontLayout GreedyWrap & KnuthPlassOptimal preserve every non-space glyph
      and emit strictly increasing line baselines.
   5. FontRaster exact analytical GrayscaleAA and 5-tap FIR SubpixelLcdRgb
      conserve exact geometric area under arbitrary subpixel shifts. *)
structure FontPropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 1000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  val alphabet : int vector = Vector.fromList [
    0x41, 0x62, 0x63, 0x20, 0x31, 0x32, 0x28, 0x29, 0x2D, 0x2E,
    0x05D0, 0x05D1, 0x05E9, 0x0627, 0x0633, 0x0644, 0x0645,
    0x03B1, 0x03B2, 0x4E2D, 0x6587, 0x00A0
  ]

  fun genMixedString (len : int, seed : int) : string =
    let
      val alen = Vector.length alphabet
      val cps = List.tabulate (len, fn i =>
        Vector.sub (alphabet, ((seed * 31 + i * 17 + i * i * 7) mod alen + alen) mod alen))
    in Utf8.implode cps end

  fun lawBidiRunPartition () =
    let
      val gen = Gen.triple (Gen.intRange (0, 2), Gen.intRange (1, 35), Gen.intRange (0, 10000))
      fun show (d, n, s) = "dir=" ^ Int.toString d ^ " len=" ^ Int.toString n ^ " seed=" ^ Int.toString s
    in
      runProp ("font-bidi-run-partition", 80,
        Prop.forAllGen (gen, show) (fn (d, n, seed) =>
          let
            val bdir = if d = 0 then FontBidi.DirAuto else if d = 1 then FontBidi.DirLtr else FontBidi.DirRtl
            val str = genMixedString (n, seed)
            val res = FontBidi.itemize bdir str
            val runs = #runs res
            val vis = FontBidi.reorderLineVisual runs
            fun checkContig ([], cur) = cur = String.size str
              | checkContig ((r : FontBidi.bidi_run) :: rs, cur) =
                  #startByte r = cur andalso #endByte r > cur
                  andalso ((#level r mod 2 = 0 andalso #dir r = FontBidi.Ltr)
                           orelse (#level r mod 2 = 1 andalso #dir r = FontBidi.Rtl))
                  andalso String.size (#script r) = 4
                  andalso checkContig (rs, #endByte r)
            val visBytes = List.foldl (fn (r : FontBidi.bidi_run, s) => s + (#endByte r - #startByte r)) 0 vis
          in
            Prop.holds (
              (#baseLevel res = 0 orelse #baseLevel res = 1)
              andalso checkContig (runs, 0)
              andalso List.length vis = List.length runs
              andalso visBytes = String.size str
            )
          end))
    end

  fun lawLineBreakBoundaries () =
    let
      val gen = Gen.pair (Gen.intRange (1, 40), Gen.intRange (0, 10000))
      fun show (n, s) = "len=" ^ Int.toString n ^ " seed=" ^ Int.toString s
    in
      runProp ("font-linebreak-boundaries", 80,
        Prop.forAllGen (gen, show) (fn (n, seed) =>
          let
            val str = genMixedString (n, seed)
            val ops = FontBidi.lineBreakOpportunities str
            val m = Vector.length ops
            fun strictlyInc (i, prev) =
              if i >= m then prev = String.size str
              else
                let val (off, _) = Vector.sub (ops, i)
                in off > prev andalso strictlyInc (i + 1, off) end
          in
            Prop.holds (
              m = Utf8.size str
              andalso strictlyInc (0, 0)
              andalso #2 (Vector.sub (ops, m - 1)) = FontBidi.BreakMandatory
            )
          end))
    end

  fun lawShapeClusterMonotonicity () =
    let
      val book = FontBook.default ()
      val gen = Gen.triple (Gen.intRange (0, 1), Gen.intRange (1, 30), Gen.intRange (0, 10000))
      fun show (rtl, n, s) = "rtl=" ^ Int.toString rtl ^ " len=" ^ Int.toString n ^ " seed=" ^ Int.toString s
    in
      runProp ("font-shape-cluster-monotonicity", 60,
        Prop.forAllGen (gen, show) (fn (rtl, n, seed) =>
          let
            val str = CharVector.tabulate (n, fn i =>
              Char.chr (32 + ((seed * 13 + i * 29) mod 90)))
            val dir = if rtl = 1 then FontBidi.Rtl else FontBidi.Ltr
            val opts : FontShape.shape_options = {
              sizePt = 12.0, script = SOME "Latn", language = NONE,
              dir = dir, features = [], tabularNums = true
            }
            val gs = FontShape.shapeRun (book, FontBook.defaultQuery, opts, str)
            val cl = List.map #cluster gs
            fun mono [] = true
              | mono [_] = true
              | mono (a :: (r as (b :: _))) =
                  (if rtl = 1 then a >= b else a <= b) andalso mono r
            val m = FontShape.measureRun gs
          in
            Prop.holds (List.length gs = n andalso mono cl andalso #advancePt m >= 0.0)
          end))
    end

  fun lawLayoutPreservesGlyphs () =
    let
      val book = FontBook.default ()
      val words = Vector.fromList ["alpha", "beta", "gamma", "delta", "epsilon", "theta", "omega", "vector", "matrix"]
      val gen = Gen.triple (Gen.intRange (4, 18), Gen.intRange (60, 220), Gen.intRange (0, 5000))
      fun show (nw, mw, s) = "words=" ^ Int.toString nw ^ " maxW=" ^ Int.toString mw ^ " seed=" ^ Int.toString s
    in
      runProp ("font-layout-preserves-glyphs", 40,
        Prop.forAllGen (gen, show) (fn (nw, mw, seed) =>
          let
            val ws = List.tabulate (nw, fn i =>
              Vector.sub (words, (seed + i * 7) mod Vector.length words))
            val text = String.concatWith " " ws
            fun mkOpts wrap : FontLayout.paragraph_options = {
              book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
              maxWidthPt = SOME (Real.fromInt mw), lineHeightFactor = 1.2,
              baseDir = FontBidi.DirLtr, wrap = wrap, align = FontLayout.AlignLeft, tabularNums = true
            }
            val pNo = FontLayout.layoutParagraph (mkOpts FontLayout.NoWrap) text
            val pGr = FontLayout.layoutParagraph (mkOpts FontLayout.GreedyWrap) text
            val pKp = FontLayout.layoutParagraph (mkOpts FontLayout.KnuthPlassOptimal) text
            fun nonSpaceCount (p : FontLayout.paragraph) =
              List.foldl (fn (l : FontLayout.line, acc) =>
                acc + List.length (List.filter (fn g : FontLayout.positioned_glyph =>
                  #codepoint g <> SOME 32) (#glyphs l))) 0 (#lines p)
            fun incBaselines (ls : FontLayout.line list) =
              case ls of
                [] => true
              | [_] => true
              | a :: (r as (b :: _)) => #baselineYPt b > #baselineYPt a andalso incBaselines r
            val n0 = nonSpaceCount pNo
          in
            Prop.holds (
              nonSpaceCount pGr = n0
              andalso nonSpaceCount pKp = n0
              andalso incBaselines (#lines pGr)
              andalso incBaselines (#lines pKp)
            )
          end))
    end

  fun lawRasterAreaConservation () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (2, 12), Gen.intRange (2, 12)),
                          Gen.pair (Gen.intRange (0, 99), Gen.intRange (0, 99)))
      fun show ((w, h), (sx, sy)) =
        "w=" ^ Int.toString w ^ " h=" ^ Int.toString h ^ " sx=" ^ Int.toString sx ^ " sy=" ^ Int.toString sy
    in
      runProp ("font-raster-area-conservation", 50,
        Prop.forAllGen (gen, show) (fn ((w, h), (sx, sy)) =>
          let
            val wf = Real.fromInt w * 100.0
            val hf = Real.fromInt h * 100.0
            val rect = [
              Geom2d.SegLine (Geom2d.pt (0.0, 0.0), Geom2d.pt (0.0, hf)),
              Geom2d.SegLine (Geom2d.pt (0.0, hf), Geom2d.pt (wf, hf)),
              Geom2d.SegLine (Geom2d.pt (wf, hf), Geom2d.pt (wf, 0.0)),
              Geom2d.SegLine (Geom2d.pt (wf, 0.0), Geom2d.pt (0.0, 0.0))
            ]
            val f = OpenTypeOutline.createTrueType {
              familyName = "AreaProp", styleName = "Regular", postScriptName = "AreaProp-Regular",
              unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
              glyphs = [{name = "A", codepoints = [65], advanceWidth = 1000, lsb = 0, contours = [rect]}]
            }
            val gA = Option.valOf (OpenType.glyphId (f, 65))
            val c = FontRaster.createCache {maxEntries = 8, maxBytes = 65536}
            val subX = Real.fromInt sx / 100.0
            val subY = Real.fromInt sy / 100.0
            val bmG = FontRaster.rasterizeGlyph c {
              font = f, glyphId = gA, sizePx = 10.0, subpixelX = subX, subpixelY = subY,
              hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
            }
            val bmL = FontRaster.rasterizeGlyph c {
              font = f, glyphId = gA, sizePx = 10.0, subpixelX = subX, subpixelY = subY,
              hint = FontRaster.HintNone, kind = FontRaster.SubpixelLcdRgb
            }
            fun sumBytes v =
              let
                fun lp (i, acc) =
                  if i >= Word8Vector.length v then acc
                  else lp (i + 1, acc + Real.fromInt (Word8.toInt (Word8Vector.sub (v, i))) / 255.0)
              in lp (0, 0.0) end
            val expected = Real.fromInt (w * h)
            val areaG = sumBytes (#data bmG)
            val areaL = sumBytes (#data bmL) / 3.0
          in
            Prop.holds (
              Real.abs (areaG - expected) < 0.25
              andalso Real.abs (areaL - expected) < 0.35
            )
          end))
    end

  val tests =
    Test.describe "font/props"
      [Test.it "law-bidi-run-partition" lawBidiRunPartition,
       Test.it "law-linebreak-boundaries" lawLineBreakBoundaries,
       Test.it "law-shape-cluster-monotonicity" lawShapeClusterMonotonicity,
       Test.it "law-layout-preserves-glyphs" lawLayoutPreservesGlyphs,
       Test.it "law-raster-area-conservation" lawRasterAreaConservation]
end

structure FontPropsTestsMain =
  Main (struct val name = "font/props" val tests = FontPropsTests.tests end)
val () = FontPropsTestsMain.main ()
