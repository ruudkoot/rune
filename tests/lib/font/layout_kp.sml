(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* FontLayout unit tests: NoWrap, GreedyWrap, KnuthPlassOptimal (1981) balanced
   breaking, AlignLeft/AlignCenter/AlignRight/AlignJustify, mandatory newlines,
   mixed LTR/RTL visual line reordering, layoutMixedMath ($...$, \$, shared
   y = 0 baseline), and layoutRich. *)
structure FontLayoutTests =
struct
  val check = Expect.that

  fun baseOpts (book, maxW, wrap, align) : FontLayout.paragraph_options = {
    book = book,
    typeface = FontBook.latinModernPair,
    sizePt = 12.0,
    maxWidthPt = maxW,
    lineHeightFactor = 1.25,
    baseDir = FontBidi.DirAuto,
    wrap = wrap,
    align = align,
    tabularNums = true
  }

  fun testWrapModesAndKnuthPlass () =
    let
      val book = FontBook.default ()
      val text =
        "The quick brown fox jumps gracefully over the sleepy hound beside the quiet river bank"
      val noWrap = FontLayout.layoutParagraph (baseOpts (book, SOME 150.0, FontLayout.NoWrap, FontLayout.AlignLeft)) text
      val greedy = FontLayout.layoutParagraph (baseOpts (book, SOME 150.0, FontLayout.GreedyWrap, FontLayout.AlignLeft)) text
      val kp = FontLayout.layoutParagraph (baseOpts (book, SOME 150.0, FontLayout.KnuthPlassOptimal, FontLayout.AlignLeft)) text

      fun raggedVariance (lines : FontLayout.line list, target : real) : real =
        let
          fun sumSq [] = 0.0
            | sumSq [last] =
                let val d = Real.max (0.0, target * 0.4 - #widthPt last) in d * d end
            | sumSq (l :: r) =
                let val d = target - #widthPt l in d * d + sumSq r end
        in sumSq lines end

      val varGreedy = raggedVariance (#lines greedy, 150.0)
      val varKp = raggedVariance (#lines kp, 150.0)
      val greedyLastW = #widthPt (List.last (#lines greedy))
      val kpLastW = #widthPt (List.last (#lines kp))

      (* Hard newlines split lines even under NoWrap *)
      val multiHard = FontLayout.layoutParagraph (baseOpts (book, NONE, FontLayout.NoWrap, FontLayout.AlignLeft)) "Line one\nLine two\nLine three"
    in
      check ("NoWrap keeps single line despite maxWidthPt", List.length (#lines noWrap) = 1);
      check ("GreedyWrap wraps into multiple lines <= maxWidthPt",
             List.length (#lines greedy) >= 3
             andalso List.all (fn l => #widthPt l <= 150.5) (#lines greedy));
      check ("KnuthPlassOptimal wraps into multiple lines <= maxWidthPt",
             List.length (#lines kp) >= 3
             andalso List.all (fn l => #widthPt l <= 150.5) (#lines kp));
      check ("Knuth-Plass produces balanced lines (lower or equal raggedness / no worse orphan)",
             varKp <= varGreedy + 1.0 orelse kpLastW >= greedyLastW);
      check ("hard newlines produce 3 lines with strictly increasing baselineYPt",
             List.length (#lines multiHard) = 3
             andalso #baselineYPt (List.nth (#lines multiHard, 1)) > #baselineYPt (List.nth (#lines multiHard, 0))
             andalso #baselineYPt (List.nth (#lines multiHard, 2)) > #baselineYPt (List.nth (#lines multiHard, 1)))
    end

  fun testAlignmentsAndJustify () =
    let
      val book = FontBook.default ()
      val s = "Short title"
      val leftP = FontLayout.layoutParagraph (baseOpts (book, SOME 200.0, FontLayout.GreedyWrap, FontLayout.AlignLeft)) s
      val centP = FontLayout.layoutParagraph (baseOpts (book, SOME 200.0, FontLayout.GreedyWrap, FontLayout.AlignCenter)) s
      val rightP = FontLayout.layoutParagraph (baseOpts (book, SOME 200.0, FontLayout.GreedyWrap, FontLayout.AlignRight)) s
      val xL = #xPt (List.hd (#glyphs (List.hd (#lines leftP))))
      val xC = #xPt (List.hd (#glyphs (List.hd (#lines centP))))
      val xR = #xPt (List.hd (#glyphs (List.hd (#lines rightP))))

      val paraText = "One two three four five six seven eight nine ten eleven twelve"
      val justP = FontLayout.layoutParagraph (baseOpts (book, SOME 120.0, FontLayout.KnuthPlassOptimal, FontLayout.AlignJustify)) paraText
      val firstLineW = #widthPt (List.hd (#lines justP))
    in
      check ("AlignLeft starts near 0, AlignCenter > AlignLeft, AlignRight > AlignCenter",
             xL < 1.0 andalso xC > xL + 20.0 andalso xR > xC + 20.0);
      check ("AlignJustify expands non-final line to measure 120 pt",
             List.length (#lines justP) >= 2 andalso Real.abs (firstLineW - 120.0) < 1.0)
    end

  fun testMixedMathSharedBaselineAndEscapes () =
    let
      val book = FontBook.default ()
      val opts = baseOpts (book, NONE, FontLayout.NoWrap, FontLayout.AlignLeft)
      val pEsc = FontLayout.layoutMixedMath opts "Cost is \\$50 and $x^2 + \\frac{1}{2}$ total."
      val ln = List.hd (#lines pEsc)
      val hasDollarGlyph =
        List.exists (fn g : FontLayout.positioned_glyph => #codepoint g = SOME 0x24) (#glyphs ln)
      val hasBaselineProse =
        List.exists (fn g : FontLayout.positioned_glyph =>
          #codepoint g = SOME (Char.ord #"C") andalso Real.abs (#yPt g) < 1.0e~9) (#glyphs ln)
      val hasBaselineMath =
        List.exists (fn g : FontLayout.positioned_glyph =>
          #codepoint g = SOME 0x1D465 andalso Real.abs (#yPt g) < 1.0e~9) (#glyphs ln)
      val hasSupElevated =
        List.exists (fn g : FontLayout.positioned_glyph =>
          #codepoint g = SOME (Char.ord #"2") andalso #yPt g > 1.5) (#glyphs ln)
      val hasFracRule = not (List.null (#rules ln))

      (* Unmatched lone $ stays prose without throwing *)
      val pLone = FontLayout.layoutMixedMath opts "Only $5 left"

      (* Rich inline spans *)
      val pRich = FontLayout.layoutRich {
        book = book, maxWidthPt = SOME 200.0, lineHeightFactor = 1.2,
        baseDir = FontBidi.DirLtr, wrap = FontLayout.GreedyWrap, align = FontLayout.AlignLeft
      } [
        FontLayout.TextSpan {text = "Let ", query = FontBook.defaultQuery, sizePt = 12.0, features = []},
        FontLayout.InlineMath {latex = "\\alpha + \\beta", sizePt = 12.0, style = FontMath.TextStyle},
        FontLayout.TextSpan {text = " be real.", query = FontBook.defaultQuery, sizePt = 12.0, features = []}
      ]
    in
      check ("escaped \\$ renders literal dollar glyph in prose", hasDollarGlyph);
      check ("prose glyph 'C' sits on y = 0 baseline", hasBaselineProse);
      check ("inline math variable 'x' shares exact y = 0 baseline", hasBaselineMath);
      check ("superscript '2' sits above baseline (yPt > 1.5)", hasSupElevated);
      check ("inline fraction emits math rule on the same line", hasFracRule);
      check ("unmatched single '$' treated gracefully as prose",
             List.length (#lines pLone) = 1 andalso #widthPt pLone > 0.0);
      check ("layoutRich lays out mixed TextSpan and InlineMath cleanly",
             List.length (#lines pRich) = 1 andalso List.length (#glyphs (List.hd (#lines pRich))) >= 10)
    end

  fun testEdgeMeasuresAndOverfullJustify () =
    let
      val book = FontBook.default ()
      val sample = "Alpha beta gamma delta epsilon"
      val pInf = FontLayout.layoutParagraph (baseOpts (book, SOME Real.posInf, FontLayout.KnuthPlassOptimal, FontLayout.AlignLeft)) sample
      val pNan = FontLayout.layoutParagraph (baseOpts (book, SOME (0.0 / 0.0), FontLayout.KnuthPlassOptimal, FontLayout.AlignLeft)) sample
      val pNeg = FontLayout.layoutParagraph (baseOpts (book, SOME (~10.0), FontLayout.KnuthPlassOptimal, FontLayout.AlignJustify)) sample
      val pOver = FontLayout.layoutParagraph (baseOpts (book, SOME 30.0, FontLayout.KnuthPlassOptimal, FontLayout.AlignJustify))
                    "Supercalifragilisticexpialidocious word\nnext line"

      fun isMonotonicLine (ln : FontLayout.line) : bool =
        let
          fun lp [] = true
            | lp [_] = true
            | lp ((g1 : FontLayout.positioned_glyph) :: (rest as (g2 :: _))) =
                Real.isFinite (#xPt g1) andalso Real.isFinite (#xPt g2)
                andalso #xPt g2 >= #xPt g1 - 1.0e~6 andalso lp rest
        in lp (#glyphs ln) end
    in
      check ("KnuthPlassOptimal with maxWidthPt=SOME +inf preserves paragraph (does not vanish)",
             List.length (#lines pInf) = 1 andalso #widthPt pInf > 0.0 andalso Real.isFinite (#widthPt pInf));
      check ("KnuthPlassOptimal with maxWidthPt=SOME NaN preserves paragraph safely",
             List.length (#lines pNan) = 1 andalso #widthPt pNan > 0.0 andalso Real.isFinite (#widthPt pNan));
      check ("KnuthPlassOptimal with maxWidthPt=SOME -10 produces non-empty finite lines",
             List.length (#lines pNeg) >= 1 andalso List.all isMonotonicLine (#lines pNeg));
      check ("AlignJustify on overfull line never moves words backward (monotonic X)",
             List.length (#lines pOver) >= 2 andalso List.all isMonotonicLine (#lines pOver))
    end

  val tests =
    Test.describe "font/layout_kp"
      [Test.it "wrap-modes-and-knuth-plass" testWrapModesAndKnuthPlass,
       Test.it "alignments-and-justify" testAlignmentsAndJustify,
       Test.it "mixed-math-shared-baseline-and-escapes" testMixedMathSharedBaselineAndEscapes,
       Test.it "edge-measures-and-overfull-justify" testEdgeMeasuresAndOverfullJustify]
end

structure FontLayoutTestsMain =
  Main (struct val name = "font/layout_kp" val tests = FontLayoutTests.tests end)
val () = FontLayoutTestsMain.main ()
