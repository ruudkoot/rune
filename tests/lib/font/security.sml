(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* Font security & resource-bound tests (docs/plans/lib/plot.md D8):
   deep BiDi embedding/isolate/bracket bombs, cyclic GSUB/GPOS lookup recursion
   (<= 64), MultipleSubst expansion bomb (<= 8x), truncated/corrupt GDEF/GSUB/
   GPOS/kern/MATH tables, LaTeX nesting bombs (> 64), extreme raster dimensions,
   strict cache byte bounds, and ill-formed UTF-8 resilience. *)
structure FontSecurityTests =
struct
  val check = Expect.that

  fun putU16 x =
    let val u = Word.andb (Word.fromInt x, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (u, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (u, 0wxFF)))] end

  fun putU32 x =
    let val u = Word32.fromInt x
    in [Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w24), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w16), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (u, 0w8), 0wxFF))),
        Word8.fromInt (Word32.toInt (Word32.andb (u, 0wxFF)))] end

  fun putTag s = List.tabulate (4, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))
  fun cov1 gids = putU16 1 @ putU16 (List.length gids) @ List.concat (List.map putU16 gids)

  fun repeatStr (s : string, k : int) : string =
    String.concat (List.tabulate (k, fn _ => s))

  fun testBidiDepthAndMalformedUtf8 () =
    let
      (* 200 nested RLI + RLE + LRE isolates/embeddings: must cap cleanly at depth 125 *)
      val rli = Utf8.encode 0x2067
      val pdi = Utf8.encode 0x2069
      val rle = Utf8.encode 0x202B
      val pdf = Utf8.encode 0x202C
      val deepIso = repeatStr (rli, 200) ^ "abc" ^ repeatStr (pdi, 200)
      val deepEmb = repeatStr (rle, 200) ^ "xyz" ^ repeatStr (pdf, 200)
      (* 120 nested parentheses: BD16 caps bracket stack at 63 *)
      val deepBr = repeatStr ("(", 120) ^ "a" ^ repeatStr (")", 120)
      (* Invalid UTF-8 byte sequences *)
      val badUtf8 = "ok\255\254\192\128\240\128\128end"

      val r1 = FontBidi.itemize FontBidi.DirAuto deepIso
      val r2 = FontBidi.itemize FontBidi.DirAuto deepEmb
      val r3 = FontBidi.itemize FontBidi.DirAuto deepBr
      val r4 = FontBidi.itemize FontBidi.DirAuto badUtf8
      val lb4 = FontBidi.lineBreakOpportunities badUtf8
      val maxLvl1 = List.foldl (fn (r : FontBidi.bidi_run, m) => Int.max (#level r, m)) 0 (#runs r1)
      val maxLvl2 = List.foldl (fn (r : FontBidi.bidi_run, m) => Int.max (#level r, m)) 0 (#runs r2)
    in
      check ("200 nested isolates capped safely (<= 127)", maxLvl1 <= 127 andalso not (List.null (#runs r1)));
      check ("200 nested embeddings capped safely (<= 127)", maxLvl2 <= 127 andalso not (List.null (#runs r2)));
      check ("120 nested brackets handled cleanly", not (List.null (#runs r3)));
      check ("ill-formed UTF-8 produces valid runs and line-break table without crashing",
             not (List.null (#runs r4)) andalso Vector.length lb4 > 0)
    end

  fun testCyclicGsubGposAndExpansionBomb () =
    let
      val base = OpenTypeOutline.createTrueType {
        familyName = "BombFont", styleName = "Regular", postScriptName = "BombFont-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [{name = "a", codepoints = [97], advanceWidth = 500, lsb = 0, contours = []}]
      }

      (* Cyclic ContextSubst Lookup 0 referencing itself at seqIdx 0 *)
      fun wrapSingleLk (feat, lkType, subBytes) =
        let
          val sl = putU16 1 @ putTag "DFLT" @ putU16 8 @ putU16 4 @ putU16 0
                   @ putU16 0 @ putU16 0xFFFF @ putU16 1 @ putU16 0
          val fl = putU16 1 @ putTag feat @ putU16 8 @ putU16 0 @ putU16 1 @ putU16 0
          val ll = putU16 1 @ putU16 4 @ putU16 lkType @ putU16 0 @ putU16 1 @ putU16 8 @ subBytes
          val slOff = 10
          val flOff = slOff + List.length sl
          val llOff = flOff + List.length fl
        in Word8Vector.fromList (putU32 0x00010000 @ putU16 slOff @ putU16 flOff @ putU16 llOff @ sl @ fl @ ll) end

      (* Context Fmt 3: 1 glyph cov [1], 1 nested lookup (seqIdx=0, lookupIdx=0) -> infinite loop if uncapped! *)
      val cycSub = putU16 3 @ putU16 1 @ putU16 1 @ putU16 12 @ putU16 0 @ putU16 0 @ cov1 [1]
      val cycGsub = wrapSingleLk ("liga", 5, cycSub)
      val cycGpos = wrapSingleLk ("kern", 7, cycSub)
      val fCyc = OpenType.withRawTable (OpenType.withRawTable (base, "GSUB", cycGsub), "GPOS", cycGpos)
      val bCyc = FontBook.addFont (FontBook.default (), fCyc)
      val q : FontBook.query = {
        families = ["BombFont"], weight = 400, slant = FontBook.Upright,
        stretch = FontBook.NormalStretch, monospace = false
      }
      val gsCyc = FontShape.shapeRun (bCyc, q, FontShape.defaultOptions 12.0, "aaa")

      (* Expansion bomb: MultipleSubst 1 -> 16 glyphs repeated across 4 lookups (16^4 = 65536x if uncapped!) *)
      val multSub =
        putU16 1 @ putU16 8 @ putU16 1 @ putU16 14 @ cov1 [1]
        @ putU16 16 @ List.concat (List.tabulate (16, fn _ => putU16 1))
      val sl = putU16 1 @ putTag "DFLT" @ putU16 8 @ putU16 4 @ putU16 0
               @ putU16 0 @ putU16 0xFFFF @ putU16 1 @ putU16 0
      val fl = putU16 1 @ putTag "liga" @ putU16 8 @ putU16 0 @ putU16 4
               @ putU16 0 @ putU16 1 @ putU16 2 @ putU16 3
      val oneLk = putU16 2 @ putU16 0 @ putU16 1 @ putU16 8 @ multSub
      val lsz = List.length oneLk
      val ll =
        putU16 4 @ putU16 10 @ putU16 (10 + lsz) @ putU16 (10 + 2 * lsz) @ putU16 (10 + 3 * lsz)
        @ oneLk @ oneLk @ oneLk @ oneLk
      val expGsub = Word8Vector.fromList (
        putU32 0x00010000 @ putU16 10 @ putU16 (10 + List.length sl)
        @ putU16 (10 + List.length sl + List.length fl) @ sl @ fl @ ll)
      val fExp = OpenType.withRawTable (base, "GSUB", expGsub)
      val bExp = FontBook.addFont (FontBook.default (), fExp)
      val gsExp = FontShape.shapeRun (bExp, q, FontShape.defaultOptions 12.0, "aaaaaaaaaa")

      (* Truncated & corrupt GDEF/GSUB/GPOS/kern/MATH tables *)
      val junk = Word8Vector.fromList [0w0, 0w1, 0w255, 0w255, 0w255, 0w255, 0w128]
      val fJunk =
        OpenType.withRawTable (
          OpenType.withRawTable (
            OpenType.withRawTable (
              OpenType.withRawTable (
                OpenType.withRawTable (base, "GDEF", junk),
                "GSUB", junk),
              "GPOS", junk),
            "kern", junk),
          "MATH", junk)
      val bJunk = FontBook.addFont (FontBook.default (), fJunk)
      val gsJunk = FontShape.shapeRun (bJunk, q, FontShape.defaultOptions 12.0, "aaa")
      val mJunk = FontMath.typeset (bJunk, {
        typeface = {prose = q, mathFamily = "BombFont", scaleMathToExHeight = true},
        sizePt = 12.0, style = FontMath.DisplayStyle
      }) "\\frac{a}{a}"
    in
      check ("cyclic GSUB/GPOS Context recursion terminates safely under depth <= 64 cap",
             List.length gsCyc = 3);
      check ("MultipleSubst expansion bomb capped strictly <= 8x input (80 glyphs for 10 input)",
             List.length gsExp <= 80);
      check ("truncated GDEF/GSUB/GPOS/kern/MATH tables never crash shaper or math engine",
             List.length gsJunk = 3 andalso #widthPt mJunk >= 0.0)
    end

  fun testLatexNestingBombsAndRasterCaps () =
    let
      val braceBomb = repeatStr ("{", 80) ^ "x" ^ repeatStr ("}", 80)
      val fracBomb = repeatStr ("\\frac{1}{", 70) ^ "x" ^ repeatStr ("}", 70)
      val leftBomb = repeatStr ("\\left(", 70) ^ "x" ^ repeatStr ("\\right)", 70)
      fun raisesParseErr s =
        (ignore (FontMath.parseLatex s); false)
        handle FontMath.MathParseError _ => true

      val book = FontBook.default ()
      val f = FontBook.resolve (book, FontBook.defaultQuery)
      val gA = Option.valOf (OpenType.glyphId (f, 65))
      val tinyCache = FontRaster.createCache {maxEntries = 10, maxBytes = 512}
      val bmHuge = FontRaster.rasterizeGlyph tinyCache {
        font = f, glyphId = gA, sizePx = 1.0e8, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bmNeg = FontRaster.rasterizeGlyph tinyCache {
        font = f, glyphId = gA, sizePx = ~10.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bmNan = FontRaster.rasterizeGlyph tinyCache {
        font = f, glyphId = gA, sizePx = 0.0 / 0.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.GrayscaleAA
      }
      val bmBigSdf = FontRaster.rasterizeGlyph tinyCache {
        font = f, glyphId = gA, sizePx = 20.0, subpixelX = 0.0, subpixelY = 0.0,
        hint = FontRaster.HintNone, kind = FontRaster.Sdf {spreadPx = 5000.0}
      }
      val st = FontRaster.cacheStats tinyCache
    in
      check ("80-deep brace bomb raises MathParseError", raisesParseErr braceBomb);
      check ("70-deep \\frac bomb raises MathParseError", raisesParseErr fracBomb);
      check ("70-deep \\left/\\right bomb raises MathParseError", raisesParseErr leftBomb);
      check ("huge/negative/NaN raster sizePx returns empty bitmap safely",
             #width bmHuge = 0 andalso #width bmNeg = 0 andalso #width bmNan = 0);
      check ("huge SDF spreadPx is clamped cleanly without OOM", #width bmBigSdf <= 200);
      check ("cache bytes never exceed maxBytes = 512", #bytes st <= 512)
    end

  val tests =
    Test.describe "font/security"
      [Test.it "bidi-depth-and-malformed-utf8" testBidiDepthAndMalformedUtf8,
       Test.it "cyclic-gsub-gpos-and-expansion-bomb" testCyclicGsubGposAndExpansionBomb,
       Test.it "latex-nesting-bombs-and-raster-caps" testLatexNestingBombsAndRasterCaps]
end

structure FontSecurityTestsMain =
  Main (struct val name = "font/security" val tests = FontSecurityTests.tests end)
val () = FontSecurityTestsMain.main ()
