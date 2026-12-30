(* libraries: test/unit color font viz plot *)
(* Unit tests for VizScale (forward/inverse across all continuous scales,
   Talbot-Lin-Hanrahan Extended Wilkinson nice ticks, minor ticks, ASCII '-',
   LaTeX power formatting, perceptual colormaps & categorical palettes) and
   PlotTheme (all 6 themes backed by FontBook.latinModernPair). *)
structure PlotScalesTicksTests =
struct
  val check = Expect.that
  structure S = VizScale
  structure T = PlotTheme

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun containsTilde (s : string) : bool =
    CharVector.exists (fn c => c = #"~") s

  fun containsSub (hay : string, needle : string) : bool =
    let
      val nh = String.size hay
      val nn = String.size needle
      fun scan i =
        if i + nn > nh then false
        else if String.substring (hay, i, nn) = needle then true
        else scan (i + 1)
    in
      nn = 0 orelse scan 0
    end

  fun testForwardInverse () =
    let
      val lin = S.Linear
      val l10 = S.Log10
      val l2 = S.LogBase 2.0
      val le = S.LogBase Math.e
      val sym1 = S.Symlog {linThresh = 1.0}
      val symSmall = S.Symlog {linThresh = 0.05}
      val sq = S.Sqrt
      val revLin = S.Reverse S.Linear
      val revLog = S.Reverse S.Log10
      val revSym = S.Reverse sym1
    in
      check ("Linear round-trip",
        List.all (fn x => approx (1.0e~12, S.inverse lin (S.forward lin x), x)) [~100.5, ~1.0, 0.0, 3.14, 1.0e6]);
      check ("Log10 forward/inverse values",
        approx (1.0e~12, S.forward l10 100.0, 2.0)
        andalso approx (1.0e~12, S.forward l10 0.01, ~2.0)
        andalso List.all (fn x => approx (1.0e~10 * Real.max (1.0, x), S.inverse l10 (S.forward l10 x), x)) [1.0e~5, 0.25, 1.0, 42.0, 1.0e7]);
      check ("LogBase 2 and e round-trip",
        approx (1.0e~12, S.forward l2 64.0, 6.0)
        andalso approx (1.0e~12, S.inverse l2 8.0, 256.0)
        andalso approx (1.0e~12, S.forward le (Math.exp 3.5), 3.5)
        andalso approx (1.0e~11, S.inverse le (S.forward le 17.3), 17.3));
      check ("Symlog C1 continuity and exact round-trip across negative/zero/positive",
        approx (1.0e~12, S.forward sym1 0.0, 0.0)
        andalso approx (1.0e~12, S.forward sym1 1.0, 1.0)
        andalso approx (1.0e~12, S.forward sym1 ~1.0, ~1.0)
        andalso List.all (fn x =>
          approx (1.0e~10 * Real.max (1.0, Real.abs x), S.inverse sym1 (S.forward sym1 x), x)
          andalso approx (1.0e~10 * Real.max (1.0, Real.abs x), S.inverse symSmall (S.forward symSmall x), x))
          [~1.0e5, ~25.0, ~1.0, ~0.4, 0.0, 0.02, 0.75, 1.0, 12.5, 1.0e4]);
      check ("Sqrt round-trip",
        approx (1.0e~12, S.forward sq 9.0, 3.0)
        andalso List.all (fn x => approx (1.0e~11 * Real.max (1.0, x), S.inverse sq (S.forward sq x), x)) [0.0, 0.25, 2.0, 144.0]);
      check ("Reverse scales invert orientation and round-trip",
        S.forward revLin 5.0 < S.forward revLin 1.0
        andalso S.forward revLog 100.0 < S.forward revLog 10.0
        andalso approx (1.0e~11, S.inverse revLin (S.forward revLin ~7.5), ~7.5)
        andalso approx (1.0e~10, S.inverse revLog (S.forward revLog 25.0), 25.0)
        andalso approx (1.0e~10, S.inverse revSym (S.forward revSym ~15.0), ~15.0));
      check ("Out-of-domain inputs return NaN safely",
        Real.isNan (S.forward l10 0.0)
        andalso Real.isNan (S.forward l10 ~5.0)
        andalso Real.isNan (S.forward l2 ~1.0)
        andalso Real.isNan (S.forward (S.LogBase 1.0) 10.0)
        andalso Real.isNan (S.forward (S.LogBase ~2.0) 10.0)
        andalso Real.isNan (S.forward sq ~0.01)
        andalso Real.isNan (S.inverse sq ~1.0))
    end

  fun isStrictlyIncreasing ([] : S.tick list) = true
    | isStrictlyIncreasing [_] = true
    | isStrictlyIncreasing (a :: (rest as (b :: _))) =
        #value a < #value b andalso isStrictlyIncreasing rest

  fun testWilkinsonAndScaleTicks () =
    let
      val tLin = S.ticks {
        scale = S.Linear, minVal = ~3.7, maxVal = 8.4,
        targetCount = 6, availablePt = 320.0, labelSizePt = 8.5
      }
      val tLinMaj = List.filter #major tLin
      val tLinMin = List.filter (not o #major) tLin

      val tLog = S.ticks {
        scale = S.Log10, minVal = 0.01, maxVal = 1000.0,
        targetCount = 6, availablePt = 300.0, labelSizePt = 8.5
      }
      val tLogMaj = List.filter #major tLog
      val tLogMin = List.filter (not o #major) tLog

      val tLog2 = S.ticks {
        scale = S.LogBase 2.0, minVal = 1.0, maxVal = 64.0,
        targetCount = 6, availablePt = 280.0, labelSizePt = 8.5
      }
      val tLog2Maj = List.filter #major tLog2

      val tSym = S.ticks {
        scale = S.Symlog {linThresh = 1.0}, minVal = ~1000.0, maxVal = 1000.0,
        targetCount = 7, availablePt = 320.0, labelSizePt = 8.5
      }
      val tSymMaj = List.filter #major tSym

      val tSqrt = S.ticks {
        scale = S.Sqrt, minVal = 0.0, maxVal = 100.0,
        targetCount = 5, availablePt = 260.0, labelSizePt = 8.5
      }
      val tSqrtMaj = List.filter #major tSqrt

      val tSci = S.ticks {
        scale = S.Linear, minVal = 0.0, maxVal = 5.0e7,
        targetCount = 5, availablePt = 300.0, labelSizePt = 8.5
      }
      val tSciMaj = List.filter #major tSci

      val tRev = S.ticks {
        scale = S.Reverse S.Linear, minVal = 0.0, maxVal = 10.0,
        targetCount = 5, availablePt = 260.0, labelSizePt = 8.5
      }
    in
      check ("Linear Talbot ticks non-empty, sorted, include zero, with minor ticks",
        List.length tLinMaj >= 3 andalso List.length tLinMaj <= 12
        andalso not (List.null tLinMin)
        andalso isStrictlyIncreasing tLin
        andalso List.exists (fn tk => approx (1.0e~9, #value tk, 0.0) andalso #label tk = "0") tLinMaj);
      check ("All negative tick labels use ASCII '-' and never SML '~'",
        List.all (fn tk => not (containsTilde (#label tk))) (tLin @ tLog @ tSym @ tSci)
        andalso List.exists (fn tk => String.size (#label tk) > 0 andalso String.sub (#label tk, 0) = #"-") tLinMaj);
      check ("Log10 ticks emit LaTeX $10^{k}$ powers and logarithmic minor ticks",
        List.length tLogMaj >= 5
        andalso not (List.null tLogMin)
        andalso List.all (fn tk => containsSub (#label tk, "$10^{")) tLogMaj
        andalso isStrictlyIncreasing tLog);
      check ("LogBase 2 ticks emit LaTeX $2^{k}$ powers",
        List.length tLog2Maj >= 4
        andalso List.all (fn tk => containsSub (#label tk, "$2^{")) tLog2Maj);
      check ("Symlog ticks span negative, zero, and positive decades",
        List.exists (fn tk => #value tk < ~50.0) tSymMaj
        andalso List.exists (fn tk => approx (1.0e~9, #value tk, 0.0)) tSymMaj
        andalso List.exists (fn tk => #value tk > 50.0) tSymMaj
        andalso isStrictlyIncreasing tSym);
      check ("Sqrt ticks are non-negative and strictly increasing",
        List.length tSqrtMaj >= 3
        andalso List.all (fn tk => #value tk >= ~1.0e~12) tSqrt
        andalso isStrictlyIncreasing tSqrt);
      check ("Large magnitude linear ticks use LaTeX scientific notation",
        List.exists (fn tk => containsSub (#label tk, "10^{")) tSciMaj);
      check ("Reverse scale produces valid sorted ticks",
        List.length (List.filter #major tRev) >= 3 andalso isStrictlyIncreasing tRev)
    end

  fun testColorScalesAndThemes () =
    let
      val seqV = S.Sequential ColorPalette.viridis
      val divCW = S.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}
      val catOI = S.Categorical ColorPalette.okabeIto

      val c0 = S.sampleColor (seqV, (0.0, 10.0)) 0.0
      val c5 = S.sampleColor (seqV, (0.0, 10.0)) 5.0
      val c10 = S.sampleColor (seqV, (0.0, 10.0)) 10.0
      val cLow = S.sampleColor (seqV, (0.0, 10.0)) ~50.0
      val cHigh = S.sampleColor (seqV, (0.0, 10.0)) 999.0

      val dMid = S.sampleColor (divCW, (~1.0, 1.0)) 0.0
      val dLo = S.sampleColor (divCW, (~1.0, 1.0)) ~1.0
      val dHi = S.sampleColor (divCW, (~1.0, 1.0)) 1.0

      val themes = [T.publication, T.classic, T.minimal, T.ggplotGray, T.dark, T.tufte]
    in
      check ("Sequential viridis endpoints clamp and increase in luminance",
        Color.approxEqual 1.0e~5 (c0, cLow)
        andalso Color.approxEqual 1.0e~5 (c10, cHigh)
        andalso Color.luminance c0 < Color.luminance c5
        andalso Color.luminance c5 < Color.luminance c10);
      check ("Diverging coolwarm maps pivot to neutral center and extremes to cool/warm",
        let
          val sLo = Color.toSrgb dLo
          val sHi = Color.toSrgb dHi
          val sMid = Color.toSrgb dMid
        in
          #b sLo > #r sLo
          andalso #r sHi > #b sHi
          andalso Real.abs (#r sMid - #b sMid) < 0.1
        end);
      check ("Categorical Okabe-Ito cycles cleanly and matches palette indices",
        Color.approxEqual 1.0e~6 (S.sampleColor (catOI, (0.0, 7.0)) 0.0, Vector.sub (ColorPalette.okabeIto, 0))
        andalso Color.approxEqual 1.0e~6 (S.sampleColor (catOI, (0.0, 7.0)) 8.0, Vector.sub (ColorPalette.okabeIto, 0))
        andalso Color.approxEqual 1.0e~6 (S.sampleColor (catOI, (0.0, 7.0)) 3.0, Vector.sub (ColorPalette.okabeIto, 3)));
      check ("All 6 PlotThemes use FontBook.latinModernPair and high WCAG foreground contrast",
        List.all (fn th =>
          #mathFamily (#typeface (#base th)) = "Latin Modern Math"
          andalso #scaleMathToExHeight (#typeface (#base th))
          andalso Color.contrastRatio (#panelBackground th, #foreground (#base th)) >= 7.0
          andalso Vector.length (#palette (#base th)) >= 8
          andalso List.length (#colormap (#base th)) >= 2) themes);
      check ("Dark theme has dark background while publication has bright background",
        Color.luminance (#background (#base T.dark)) < 0.05
        andalso Color.luminance (#background (#base T.publication)) > 0.95)
    end

  fun testPlotScaleOrientationAndExtremeDomains () =
    let
      val book = FontBook.default ()

      (* Reverse Linear on both X and Y must actually invert screen coordinates *)
      val cfRevLin = Plot.compile book (Plot.single (
        Plot.withXScale (S.Reverse S.Linear) (
          Plot.withYScale (S.Reverse S.Linear) (
            Plot.withXLim (0.0, 100.0) (
              Plot.withYLim (0.0, 50.0) (
                Plot.plot2d [Plot.scatter (Vector.fromList [(10.0, 10.0), (90.0, 40.0)])]))))))
      val pvRevLin = Vector.sub (#panels2d cfRevLin, 0)
      val pRevA = #dataToScreen pvRevLin (10.0, 10.0)
      val pRevB = #dataToScreen pvRevLin (90.0, 40.0)
      val rtRevA = #screenToData pvRevLin pRevA

      (* Reverse Log10 and decreasing LogBase 0.5 *)
      val cfRevLog = Plot.compile book (Plot.single (
        Plot.withXScale (S.Reverse S.Log10) (
          Plot.withXLim (1.0, 1000.0) (
            Plot.plot2d [Plot.scatter (Vector.fromList [(10.0, 1.0), (100.0, 2.0)])]))))
      val pvRevLog = Vector.sub (#panels2d cfRevLog, 0)
      val pLog10 = #dataToScreen pvRevLog (10.0, 1.0)
      val pLog100 = #dataToScreen pvRevLog (100.0, 1.0)
      val rtLog10 = #screenToData pvRevLog pLog10

      val cfLogHalf = Plot.compile book (Plot.single (
        Plot.withXScale (S.LogBase 0.5) (
          Plot.withXLim (1.0, 16.0) (
            Plot.plot2d [Plot.scatter (Vector.fromList [(2.0, 1.0), (8.0, 2.0)])]))))
      val pvLogHalf = Vector.sub (#panels2d cfLogHalf, 0)
      val pH2 = #dataToScreen pvLogHalf (2.0, 1.0)
      val pH8 = #dataToScreen pvLogHalf (8.0, 1.0)

      (* Invalid LogBase 1.0 must compile cleanly without NaN limits *)
      val cfBadBase = Plot.compile book (Plot.single (
        Plot.withXScale (S.LogBase 1.0) (
          Plot.plot2d [Plot.scatter (Vector.fromList [(1.0, 1.0), (10.0, 2.0)])])))
      val pvBadBase = Vector.sub (#panels2d cfBadBase, 0)

      (* Extreme tiny [1e-20, 2e-20] and huge [~1e300, 1e300] domains *)
      val cfTiny = Plot.compile book (Plot.single (
        Plot.plot2d [Plot.scatter (Vector.fromList [(1.0e~20, 1.0e~20), (2.0e~20, 3.0e~20)])]))
      val pvTiny = Vector.sub (#panels2d cfTiny, 0)
      val pT1 = #dataToScreen pvTiny (1.0e~20, 1.0e~20)
      val pT2 = #dataToScreen pvTiny (2.0e~20, 3.0e~20)
      val rtT1 = #screenToData pvTiny pT1

      val cfHuge = Plot.compile book (Plot.single (
        Plot.plot2d [Plot.scatter (Vector.fromList [(~1.0e300, ~1.0e300), (1.0e300, 1.0e300)])]))
      val pvHuge = Vector.sub (#panels2d cfHuge, 0)
      val pU1 = #dataToScreen pvHuge (~1.0e300, ~1.0e300)
      val pU2 = #dataToScreen pvHuge (1.0e300, 1.0e300)
      val rtU2 = #screenToData pvHuge pU2

      (* Constant extreme values (1e-20 and 1e20) produce strictly separated finite limits *)
      val cfConstTiny = Plot.compile book (Plot.single (
        Plot.plot2d [Plot.scatter (Vector.fromList [(1.0e~20, 1.0e~20)])]))
      val pvConstTiny = Vector.sub (#panels2d cfConstTiny, 0)
      val cfConstHuge = Plot.compile book (Plot.single (
        Plot.plot2d [Plot.scatter (Vector.fromList [(1.0e20, 1.0e20)])]))
      val pvConstHuge = Vector.sub (#panels2d cfConstHuge, 0)

      (* Inverted explicit limits and partial-valid Log10 limits *)
      val cfInv = Plot.compile book (Plot.single (
        Plot.withXLim (10.0, 0.0) (
          Plot.withYLim (5.0, ~5.0) (
            Plot.plot2d [Plot.scatter (Vector.fromList [(2.0, 1.0), (8.0, 3.0)])]))))
      val pvInv = Vector.sub (#panels2d cfInv, 0)

      val cfPartLog = Plot.compile book (Plot.single (
        Plot.withXScale S.Log10 (
          Plot.withXLim (~1.0, 100.0) (
            Plot.plot2d [Plot.scatter (Vector.fromList [(1.0, 2.0), (50.0, 3.0)])]))))
      val pvPartLog = Vector.sub (#panels2d cfPartLog, 0)

      val cfSym = Plot.compile book (Plot.single (
        Plot.withXScale (S.Symlog {linThresh = 1.0}) (
          Plot.plot2d [Plot.scatter (Vector.fromList [(~100.0, 0.0), (100.0, 1.0)])])))
      val pvSym = Vector.sub (#panels2d cfSym, 0)
    in
      check ("Reverse Linear actually inverts X and Y screen coordinates and round-trips",
        #x pRevB < #x pRevA - 50.0
        andalso #y pRevB > #y pRevA + 20.0
        andalso (case rtRevA of
                   SOME (x, y) => approx (1.0e~9, x, 10.0) andalso approx (1.0e~9, y, 10.0)
                 | NONE => false));
      check ("Reverse Log10 and LogBase 0.5 invert X direction and round-trip",
        #x pLog100 < #x pLog10 - 20.0
        andalso #x pH8 < #x pH2 - 20.0
        andalso (case rtLog10 of
                   SOME (x, _) => approx (1.0e~8, x, 10.0)
                 | NONE => false));
      check ("Invalid LogBase 1.0 compiles cleanly with finite limits",
        Real.isFinite (#1 (#xLim pvBadBase)) andalso Real.isFinite (#2 (#xLim pvBadBase)));
      check ("Tiny 1e-20 domain preserves tiny scale and distinct screen coordinates",
        #2 (#xLim pvTiny) < 1.0e~18 andalso #1 (#xLim pvTiny) > 0.0
        andalso #x pT2 > #x pT1 + 20.0 andalso #y pT2 < #y pT1 - 20.0
        andalso (case rtT1 of
                   SOME (x, y) => approx (1.0e~26, x, 1.0e~20) andalso approx (1.0e~26, y, 1.0e~20)
                 | NONE => false));
      check ("Huge 1e300 domain compiles without overflow and round-trips",
        Real.isFinite (#1 (#xLim pvHuge)) andalso Real.isFinite (#2 (#xLim pvHuge))
        andalso #x pU2 > #x pU1 + 20.0 andalso #y pU2 < #y pU1 - 20.0
        andalso (case rtU2 of
                   SOME (x, y) => approx (1.0e292, x, 1.0e300) andalso approx (1.0e292, y, 1.0e300)
                 | NONE => false));
      check ("Constant extreme values expand cleanly without collapsing to zero span",
        #1 (#xLim pvConstTiny) < 1.0e~20 andalso #2 (#xLim pvConstTiny) > 1.0e~20
        andalso #1 (#xLim pvConstHuge) < 1.0e20 andalso #2 (#xLim pvConstHuge) > 1.0e20);
      check ("Inverted explicit limits normalize to ordered bounds",
        approx (1.0e~9, #1 (#xLim pvInv), 0.0) andalso approx (1.0e~9, #2 (#xLim pvInv), 10.0)
        andalso approx (1.0e~9, #1 (#yLim pvInv), ~5.0) andalso approx (1.0e~9, #2 (#yLim pvInv), 5.0));
      check ("Partial-valid Log10 limit preserves valid positive bound and resolves positive lo",
        #1 (#xLim pvPartLog) > 0.0 andalso #1 (#xLim pvPartLog) < #2 (#xLim pvPartLog)
        andalso approx (1.0e~9, #2 (#xLim pvPartLog), 100.0));
      check ("Symlog auto-padding strictly contains extreme negative and positive data",
        #1 (#xLim pvSym) < ~100.0 andalso #2 (#xLim pvSym) > 100.0)
    end

  val tests =
    Test.describe "plot/scales-ticks"
      [Test.it "forward-inverse-all-scales" testForwardInverse,
       Test.it "talbot-wilkinson-and-scale-ticks" testWilkinsonAndScaleTicks,
       Test.it "color-scales-and-themes" testColorScalesAndThemes,
       Test.it "plot-scale-orientation-and-extreme-domains" testPlotScaleOrientationAndExtremeDomains]
end

structure PlotScalesTicksTestsMain =
  Main (struct val name = "plot/scales-ticks" val tests = PlotScalesTicksTests.tests end)
val () = PlotScalesTicksTestsMain.main ()
