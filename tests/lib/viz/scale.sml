(* libraries: test/unit color font viz *)
(* Unit tests for VizScale: continuous forward/inverse transforms,
   Talbot-Lin-Hanrahan Extended Wilkinson nice ticks, minor ticks, ASCII '-',
   LaTeX power formatting, perceptual colormaps, and size scales. *)
structure VizScaleTests =
struct
  val check = Expect.that
  structure S = VizScale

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
      val sym1 = S.Symlog {linThresh = 1.0}
      val sq = S.Sqrt
      val revLin = S.Reverse S.Linear
      val revSym = S.Reverse sym1
    in
      check ("Linear round-trip",
        List.all (fn x => approx (1.0e~12, S.inverse lin (S.forward lin x), x)) [~100.5, 0.0, 3.14, 1.0e6]);
      check ("Log10 and LogBase 2 round-trip",
        approx (1.0e~12, S.forward l10 1000.0, 3.0)
        andalso approx (1.0e~12, S.forward l2 64.0, 6.0)
        andalso approx (1.0e~10, S.inverse l10 (S.forward l10 42.5), 42.5));
      check ("Symlog C1 continuity and round-trip",
        approx (1.0e~12, S.forward sym1 0.0, 0.0)
        andalso approx (1.0e~10, S.inverse sym1 (S.forward sym1 ~25.0), ~25.0));
      check ("Sqrt and Reverse round-trip",
        approx (1.0e~12, S.forward sq 16.0, 4.0)
        andalso S.forward revLin 5.0 < S.forward revLin 1.0
        andalso approx (1.0e~10, S.inverse revSym (S.forward revSym ~15.0), ~15.0));
      check ("Out-of-domain inputs return NaN safely",
        Real.isNan (S.forward l10 0.0)
        andalso Real.isNan (S.forward l10 ~5.0)
        andalso Real.isNan (S.forward sq ~0.01)
        andalso Real.isNan (S.inverse sq ~1.0))
    end

  fun isStrictlyIncreasing ([] : S.tick list) = true
    | isStrictlyIncreasing [_] = true
    | isStrictlyIncreasing (a :: (rest as (b :: _))) =
        #value a < #value b andalso isStrictlyIncreasing rest

  fun testTicks () =
    let
      val tLin = S.ticks {
        scale = S.Linear, minVal = ~3.7, maxVal = 8.4,
        targetCount = 6, availablePt = 320.0, labelSizePt = 8.5
      }
      val tLog = S.ticks {
        scale = S.Log10, minVal = 0.01, maxVal = 1000.0,
        targetCount = 6, availablePt = 300.0, labelSizePt = 8.5
      }
      val tSym = S.ticks {
        scale = S.Symlog {linThresh = 1.0}, minVal = ~1000.0, maxVal = 1000.0,
        targetCount = 7, availablePt = 320.0, labelSizePt = 8.5
      }
    in
      check ("Linear Talbot ticks sorted with ASCII '-' and minor ticks",
        List.length (List.filter #major tLin) >= 3
        andalso not (List.null (List.filter (not o #major) tLin))
        andalso isStrictlyIncreasing tLin
        andalso List.all (fn tk => not (containsTilde (#label tk))) (tLin @ tLog @ tSym));
      check ("Log10 and Symlog ticks emit LaTeX powers",
        List.all (fn tk => containsSub (#label tk, "$10^{")) (List.filter #major tLog)
        andalso isStrictlyIncreasing tLog
        andalso isStrictlyIncreasing tSym)
    end

  fun testColorAndSizeScales () =
    let
      val seqV = S.Sequential ColorPalette.viridis
      val divCW = S.Diverging {cmap = ColorPalette.coolwarm, pivot = 0.0}
      val catOI = S.Categorical ColorPalette.okabeIto
      val c0 = S.sampleColor (seqV, (0.0, 10.0)) 0.0
      val c10 = S.sampleColor (seqV, (0.0, 10.0)) 10.0
      val dMid = S.sampleColor (divCW, (~1.0, 1.0)) 0.0

      val nan = 0.0 / 0.0
      val rArea = S.sampleSize (S.AreaLinear, (0.0, 100.0), (0.0, 10.0)) 25.0
      val rRad = S.sampleSize (S.RadiusLinear, (0.0, 100.0), (2.0, 12.0)) 50.0
      val rLog = S.sampleSize (S.LogSize, (1.0, 100.0), (2.0, 10.0)) 10.0
      val rClampLo = S.sampleSize (S.AreaLinear, (10.0, 100.0), (3.0, 15.0)) ~5.0
      val rClampHi = S.sampleSize (S.AreaLinear, (10.0, 100.0), (3.0, 15.0)) 999.0
      val rDeg = S.sampleSize (S.LogSize, (5.0, 5.0), (4.0, 12.0)) nan
    in
      check ("Sequential and categorical color scales evaluate and clamp cleanly",
        Color.luminance c0 < Color.luminance c10
        andalso Real.abs (#r (Color.toSrgb dMid) - #b (Color.toSrgb dMid)) < 0.1
        andalso Color.approxEqual 1.0e~6 (S.sampleColor (catOI, (0.0, 7.0)) 8.0, Vector.sub (ColorPalette.okabeIto, 0)));
      check ("AreaLinear scales radius as sqrt of data value",
        approx (1.0e~9, rArea, 5.0));
      check ("RadiusLinear scales radius linearly",
        approx (1.0e~9, rRad, 7.0));
      check ("LogSize maps geometric midpoint to radius midpoint",
        approx (1.0e~9, rLog, 6.0));
      check ("Size scale clamps endpoints and handles NaN/degenerate domain without NaN",
        approx (1.0e~9, rClampLo, 3.0)
        andalso approx (1.0e~9, rClampHi, 15.0)
        andalso Real.isFinite rDeg andalso approx (1.0e~9, rDeg, 8.0))
    end

  val tests =
    Test.describe "viz/scale"
      [Test.it "forward-inverse" testForwardInverse,
       Test.it "talbot-wilkinson-and-scale-ticks" testTicks,
       Test.it "color-and-size-scales" testColorAndSizeScales]
end

structure VizScaleTestsMain =
  Main (struct val name = "viz/scale" val tests = VizScaleTests.tests end)
val () = VizScaleTestsMain.main ()
