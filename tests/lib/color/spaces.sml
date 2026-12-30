(* libraries: test/unit unicode *)
(* Color: color-space conversions (sRGB, LinearRGB, HSL, HWB, XYZ D65,
   CIE Lab/LCH D50, Oklab/Oklch, CMYK) and WCAG 2.1 luminance/contrast. *)
structure ColorSpacesTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun nearHue (eps : real) (a : real, b : real) : bool =
    let
      val d = Real.abs (a - b)
      val dWrap = Real.min (d, 360.0 - d)
    in
      Real.isFinite a andalso Real.isFinite b andalso dWrap <= eps
    end

  fun srgbAndLinear () =
    let
      val half = Color.fromSrgb {r = 0.5, g = 0.5, b = 0.5, a = 1.0}
      val halfLin = Color.toLinearRgb half
      (* IEC 61966-2-1 threshold 0.04045 / 0.0031308 *)
      val loSrgb = Color.fromSrgb {r = 0.04045, g = 0.02, b = 0.0, a = 1.0}
      val loLin = Color.toLinearRgb loSrgb
      val hiSrgb = Color.fromSrgb {r = 0.04046, g = 0.5, b = 1.0, a = 1.0}
      val hiLin = Color.toLinearRgb hiSrgb
      (* Extended sRGB (out-of-gamut negative and > 1) *)
      val ext = Color.fromSrgb {r = ~0.15, g = 0.5, b = 1.25, a = 0.75}
      val extRt = Color.fromLinearRgb (Color.toLinearRgb ext)
      val clamped = Color.fromRgba8 (300, ~20, 128, 1.5)
      val c8 = Color.toSrgb8 clamped
      val withA = Color.withAlpha 0.35 Color.white
    in
      check ("black srgb", Color.approxEqual 1e~12 (Color.black, Color.fromRgb8 (0, 0, 0)));
      check ("white srgb", Color.approxEqual 1e~12 (Color.white, Color.fromRgb8 (255, 255, 255)));
      check ("transparent alpha", Real.== (Color.alpha Color.transparent, 0.0));
      check ("withAlpha sets alpha", near 1e~12 (Color.alpha withA, 0.35));
      check ("withAlpha clamps low", Real.== (Color.alpha (Color.withAlpha ~0.5 Color.white), 0.0));
      check ("withAlpha clamps high", Real.== (Color.alpha (Color.withAlpha 2.5 Color.white), 1.0));
      check ("fromRgba8 clamps bytes and alpha",
             #r c8 = 0w255 andalso #g c8 = 0w0 andalso #b c8 = 0w128 andalso #a c8 = 0w255);
      check ("sRGB 0.5 -> linear 0.214041", near 1e~6 (#r halfLin, 0.21404114048223255));
      check ("threshold 0.04045 linear segment", near 1e~9 (#r loLin, 0.04045 / 12.92));
      check ("threshold 0.02 linear segment", near 1e~9 (#g loLin, 0.02 / 12.92));
      check ("threshold continuity at 0.04045..0.04046",
             near 1e~5 (#r loLin, #r hiLin) andalso #r hiLin > #r loLin);
      check ("linearToSrgb threshold 0.0031308",
             near 1e~9 (#r (Color.toSrgb (Color.fromLinearRgb {r = 0.0031308, g = 0.0, b = 1.0, a = 1.0})),
                        12.92 * 0.0031308));
      check ("extended linear round-trip preserves negative and >1",
             Color.approxEqual 1e~12 (ext, extRt))
    end

  fun hslAndHwb () =
    let
      val red = Color.fromRgb8 (255, 0, 0)
      val lime = Color.fromRgb8 (0, 255, 0)
      val blue = Color.fromRgb8 (0, 0, 255)
      val rebecca = Color.fromRgb8 (102, 51, 153)
      val hRed = Color.toHsl red
      val hLime = Color.toHsl lime
      val hBlue = Color.toHsl blue
      val hReb = Color.toHsl rebecca
      val wRed = Color.toHwb red
      val wWhite = Color.toHwb Color.white
      val wBlack = Color.toHwb Color.black
      val hwbGray = Color.fromHwb {h = 45.0, w = 0.8, b = 0.4, a = 1.0}
      val hwbGrayS = Color.toSrgb hwbGray
      val negHue = Color.fromHsl {h = ~120.0, s = 1.0, l = 0.5, a = 1.0}
      val wrapHue = Color.fromHsl {h = 480.0, s = 1.0, l = 0.5, a = 1.0}
    in
      check ("red HSL", nearHue 1e~6 (#h hRed, 0.0) andalso near 1e~6 (#s hRed, 1.0) andalso near 1e~6 (#l hRed, 0.5));
      check ("lime HSL", nearHue 1e~6 (#h hLime, 120.0) andalso near 1e~6 (#s hLime, 1.0) andalso near 1e~6 (#l hLime, 0.5));
      check ("blue HSL", nearHue 1e~6 (#h hBlue, 240.0) andalso near 1e~6 (#s hBlue, 1.0) andalso near 1e~6 (#l hBlue, 0.5));
      check ("rebeccapurple HSL",
             nearHue 1e~4 (#h hReb, 270.0) andalso near 1e~4 (#s hReb, 0.5) andalso near 1e~4 (#l hReb, 0.4));
      check ("negative hue -120 = blue", Color.approxEqual 1e~6 (negHue, blue));
      check ("wrapped hue 480 = lime", Color.approxEqual 1e~6 (wrapHue, lime));
      check ("red HWB", nearHue 1e~6 (#h wRed, 0.0) andalso near 1e~6 (#w wRed, 0.0) andalso near 1e~6 (#b wRed, 0.0));
      check ("white HWB", near 1e~6 (#w wWhite, 1.0) andalso near 1e~6 (#b wWhite, 0.0));
      check ("black HWB", near 1e~6 (#w wBlack, 0.0) andalso near 1e~6 (#b wBlack, 1.0));
      check ("HWB w+b >= 1 normalizes to gray w/(w+b)",
             near 1e~6 (#r hwbGrayS, 2.0 / 3.0)
             andalso near 1e~6 (#g hwbGrayS, 2.0 / 3.0)
             andalso near 1e~6 (#b hwbGrayS, 2.0 / 3.0));
      check ("rebeccapurple HWB round-trip",
             Color.approxEqual 1e~6 (Color.fromHwb (Color.toHwb rebecca), rebecca))
    end

  fun xyzLabLch () =
    let
      val red = Color.fromRgb8 (255, 0, 0)
      val lime = Color.fromRgb8 (0, 255, 0)
      val blue = Color.fromRgb8 (0, 0, 255)
      val rebecca = Color.fromRgb8 (102, 51, 153)
      val xyzW = Color.toXyzD65 Color.white
      val labW = Color.toLab Color.white
      val labK = Color.toLab Color.black
      val labR = Color.toLab red
      val labG = Color.toLab lime
      val labB = Color.toLab blue
      val labP = Color.toLab rebecca
      val lchR = Color.toLch red
      val wideLab = {l = 70.0, a = ~85.0, b = 60.0, alpha = 0.8}
      val wideRt = Color.toLab (Color.fromLab wideLab)
    in
      check ("D65 white XYZ",
             near 1e~5 (#x xyzW, 0.950455927)
             andalso near 1e~5 (#y xyzW, 1.0)
             andalso near 1e~5 (#z xyzW, 1.089057751));
      check ("white Lab D50",
             near 1e~4 (#l labW, 100.0) andalso near 1e~4 (#a labW, 0.0) andalso near 1e~4 (#b labW, 0.0));
      check ("black Lab D50",
             near 1e~4 (#l labK, 0.0) andalso near 1e~4 (#a labK, 0.0) andalso near 1e~4 (#b labK, 0.0));
      check ("red Lab D50 (CSS4 ref)",
             near 1e~2 (#l labR, 54.2905) andalso near 1e~2 (#a labR, 80.8049) andalso near 1e~2 (#b labR, 69.8910));
      check ("lime Lab D50 (CSS4 ref)",
             near 1e~2 (#l labG, 87.8185) andalso near 1e~2 (#a labG, ~79.2711) andalso near 1e~2 (#b labG, 80.9946));
      check ("blue Lab D50 (CSS4 ref)",
             near 1e~2 (#l labB, 29.5683) andalso near 1e~2 (#a labB, 68.2874) andalso near 1e~2 (#b labB, ~112.0297));
      check ("rebeccapurple Lab D50 (CSS4 ref)",
             near 1e~2 (#l labP, 32.3927) andalso near 1e~2 (#a labP, 38.4230) andalso near 1e~2 (#b labP, ~47.6911));
      check ("red LCH D50",
             near 1e~2 (#l lchR, 54.2905) andalso near 1e~2 (#c lchR, 106.839) andalso nearHue 1e~2 (#h lchR, 40.853));
      check ("red LCH round-trip", Color.approxEqual 1e~6 (Color.fromLch lchR, red));
      check ("wide-gamut Lab round-trip via extended sRGB",
             near 1e~4 (#l wideRt, #l wideLab)
             andalso near 1e~4 (#a wideRt, #a wideLab)
             andalso near 1e~4 (#b wideRt, #b wideLab)
             andalso near 1e~6 (#alpha wideRt, #alpha wideLab))
    end

  fun oklabOklchCmyk () =
    let
      val red = Color.fromRgb8 (255, 0, 0)
      val lime = Color.fromRgb8 (0, 255, 0)
      val blue = Color.fromRgb8 (0, 0, 255)
      val okW = Color.toOklab Color.white
      val okK = Color.toOklab Color.black
      val okR = Color.toOklab red
      val okG = Color.toOklab lime
      val okB = Color.toOklab blue
      val lchR = Color.toOklch red
      val lchG = Color.toOklch lime
      val lchB = Color.toOklch blue
      (* Negative linear RGB exercises signed cube root cbrt (~x) = ~(cbrt x) *)
      val negLin = Color.fromLinearRgb {r = ~0.2, g = 0.8, b = ~0.1, a = 0.6}
      val negOkRt = Color.fromOklab (Color.toOklab negLin)
      val cyan = Color.fromCmyk {c = 1.0, m = 0.0, y = 0.0, k = 0.0, a = 1.0}
      val mag = Color.fromCmyk {c = 0.0, m = 1.0, y = 0.0, k = 0.0, a = 1.0}
      val yel = Color.fromCmyk {c = 0.0, m = 0.0, y = 1.0, k = 0.0, a = 1.0}
      val blk = Color.fromCmyk {c = 0.0, m = 0.0, y = 0.0, k = 1.0, a = 1.0}
      val cmykK = Color.toCmyk Color.black
      val cmykW = Color.toCmyk Color.white
      val steel = Color.fromRgb8 (70, 130, 180)
    in
      check ("white Oklab",
             near 1e~6 (#l okW, 1.0) andalso near 1e~6 (#a okW, 0.0) andalso near 1e~6 (#b okW, 0.0));
      check ("black Oklab",
             near 1e~6 (#l okK, 0.0) andalso near 1e~6 (#a okK, 0.0) andalso near 1e~6 (#b okK, 0.0));
      check ("red Oklab (Ottosson ref)",
             near 1e~4 (#l okR, 0.627955) andalso near 1e~4 (#a okR, 0.224863) andalso near 1e~4 (#b okR, 0.125846));
      check ("lime Oklab (Ottosson ref)",
             near 1e~4 (#l okG, 0.866440) andalso near 1e~4 (#a okG, ~0.233888) andalso near 1e~4 (#b okG, 0.179498));
      check ("blue Oklab (Ottosson ref)",
             near 1e~4 (#l okB, 0.452014) andalso near 1e~4 (#a okB, ~0.032457) andalso near 1e~4 (#b okB, ~0.311528));
      check ("red Oklch",
             near 1e~4 (#l lchR, 0.627955) andalso near 1e~4 (#c lchR, 0.257683) andalso nearHue 1e~2 (#h lchR, 29.2339));
      check ("lime Oklch",
             near 1e~4 (#l lchG, 0.866440) andalso near 1e~4 (#c lchG, 0.294827) andalso nearHue 1e~2 (#h lchG, 142.4953));
      check ("blue Oklch",
             near 1e~4 (#l lchB, 0.452014) andalso near 1e~4 (#c lchB, 0.313214) andalso nearHue 1e~2 (#h lchB, 264.0520));
      check ("signed cbrt negative linear RGB Oklab round-trip",
             Color.approxEqual 1e~6 (negLin, negOkRt));
      check ("CMYK primaries",
             Color.toHex cyan = "#00ffff"
             andalso Color.toHex mag = "#ff00ff"
             andalso Color.toHex yel = "#ffff00"
             andalso Color.toHex blk = "#000000");
      check ("CMYK black", near 1e~9 (#k cmykK, 1.0) andalso near 1e~9 (#c cmykK, 0.0));
      check ("CMYK white", near 1e~9 (#k cmykW, 0.0) andalso near 1e~9 (#c cmykW, 0.0));
      check ("CMYK round-trip steelblue",
             Color.approxEqual 1e~6 (Color.fromCmyk (Color.toCmyk steel), steel))
    end

  fun wcagContrast () =
    let
      val red = Color.fromRgb8 (255, 0, 0)
      val lime = Color.fromRgb8 (0, 255, 0)
      val blue = Color.fromRgb8 (0, 0, 255)
      val yellow = Color.fromRgb8 (255, 255, 0)
      val navy = Color.fromRgb8 (0, 0, 128)
      val grayAA = Color.fromRgb8 (118, 118, 118)  (* #767676: ~4.54:1 on white *)
      val grayAAA = Color.fromRgb8 (89, 89, 89)    (* #595959: ~7.00:1 on white *)
    in
      check ("luminance black = 0", Real.== (Color.luminance Color.black, 0.0));
      check ("luminance white = 1", Real.== (Color.luminance Color.white, 1.0));
      check ("luminance red = 0.2126", near 1e~6 (Color.luminance red, 0.2126));
      check ("luminance lime = 0.7152", near 1e~6 (Color.luminance lime, 0.7152));
      check ("luminance blue = 0.0722", near 1e~6 (Color.luminance blue, 0.0722));
      check ("contrast black/white = 21", near 1e~9 (Color.contrastRatio (Color.black, Color.white), 21.0));
      check ("contrast symmetric",
             Real.== (Color.contrastRatio (red, navy), Color.contrastRatio (navy, red)));
      check ("contrast self = 1", Real.== (Color.contrastRatio (red, red), 1.0));
      check ("#767676 on white passes WCAG AA (>= 4.5)",
             Color.contrastRatio (grayAA, Color.white) >= 4.5
             andalso Color.contrastRatio (grayAA, Color.white) < 4.6);
      check ("#595959 on white passes WCAG AAA (>= 7.0)",
             Color.contrastRatio (grayAAA, Color.white) >= 7.0);
      check ("bestTextColor on dark -> white",
             Color.toHex (Color.bestTextColor Color.black) = "#ffffff"
             andalso Color.toHex (Color.bestTextColor navy) = "#ffffff");
      check ("bestTextColor on light -> black",
             Color.toHex (Color.bestTextColor Color.white) = "#000000"
             andalso Color.toHex (Color.bestTextColor yellow) = "#000000")
    end

  fun numericEdgeCases () =
    let
      val nanVal = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      (* Catastrophic cancellation near l=0 and l=1 in toHsl *)
      val tinyRed = Color.fromSrgb {r = 1e~17, g = 0.0, b = 0.0, a = 1.0}
      val nearWhite = Color.fromSrgb {r = 1.0, g = 1.0, b = 1.0 - 1.1102230246251565e~16, a = 1.0}
      val hTiny = Color.toHsl tinyRed
      val hNearW = Color.toHsl nearWhite
      (* Overflow-safe fromHwb with huge w and b *)
      val hugeHwb = Color.fromHwb {h = 0.0, w = 1e308, b = 1e308, a = 1.0}
      val hugeHwbS = Color.toSrgb hugeHwb
      (* Negative zero normalization *)
      val negZero = Color.fromSrgb {r = ~0.0, g = ~0.0, b = ~0.0, a = ~0.0}
      val negZeroS = Color.toSrgb negZero
      (* Overflow-safe LCH / Oklch chroma on extreme extended sRGB *)
      val extreme = Color.fromSrgb {r = 1e100, g = 0.0, b = 0.0, a = 1.0}
      val exLch = Color.toLch extreme
      val exOk = Color.toOklch extreme
    in
      check ("toHsl tiny red saturation = 1.0 (no cancellation near l=0)",
             near 1e~12 (#s hTiny, 1.0) andalso nearHue 1e~9 (#h hTiny, 0.0));
      check ("toHsl near-white saturation = 1.0 (no cancellation near l=1)",
             near 1e~12 (#s hNearW, 1.0) andalso nearHue 1e~9 (#h hNearW, 60.0));
      check ("fromHwb huge w=1e308, b=1e308 produces mid-gray 0.5",
             near 1e~12 (#r hugeHwbS, 0.5)
             andalso near 1e~12 (#g hugeHwbS, 0.5)
             andalso near 1e~12 (#b hugeHwbS, 0.5));
      check ("withAlpha clamps +inf to 1.0, -inf and NaN to 0.0",
             Real.== (Color.alpha (Color.withAlpha posInf Color.black), 1.0)
             andalso Real.== (Color.alpha (Color.withAlpha negInf Color.white), 0.0)
             andalso Real.== (Color.alpha (Color.withAlpha nanVal Color.white), 0.0));
      check ("fromSrgb normalizes -0.0 to +0.0",
             not (Real.signBit (#r negZeroS))
             andalso not (Real.signBit (#g negZeroS))
             andalso not (Real.signBit (#b negZeroS))
             andalso not (Real.signBit (#a negZeroS)));
      check ("toLch/toOklch stay finite on extreme extended sRGB",
             Real.isFinite (#l exLch) andalso Real.isFinite (#c exLch) andalso Real.isFinite (#h exLch)
             andalso Real.isFinite (#l exOk) andalso Real.isFinite (#c exOk) andalso Real.isFinite (#h exOk))
    end

  val tests =
    Test.describe "color/spaces"
      [Test.it "srgb-and-linear" srgbAndLinear,
       Test.it "hsl-and-hwb" hslAndHwb,
       Test.it "xyz-lab-lch" xyzLabLch,
       Test.it "oklab-oklch-cmyk" oklabOklchCmyk,
       Test.it "wcag-contrast" wcagContrast,
       Test.it "numeric-edge-cases" numericEdgeCases]
end

structure ColorSpacesTestsMain =
  Main (struct val name = "color/spaces" val tests = ColorSpacesTests.tests end)
val () = ColorSpacesTestsMain.main ()
