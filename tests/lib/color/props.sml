(* libraries: test/unit test/property random unicode *)
(* Color & ColorPalette: QuickCheck property laws (1,700+ cases):
   1. Color-space bijections: sRGB <-> LinearRGB <-> XYZ D65 <-> Lab <-> LCH.
   2. Perceptual Oklab/Oklch bijections (in-gamut & signed-cbrt out-of-gamut).
   3. Cylindrical & subtractive bijections: sRGB <-> HSL, HWB, CMYK.
   4. WCAG 2.1 contrast symmetry, [1, 21] bounds, and bestTextColor optimality.
   5. CSS Color 4 (toCss4, toOklchCss) round-trip and no-tilde guarantee.
   6. Hex, CSS3, and SVG 1.1 alpha-split round-trip on 8-bit colors.
   7. Palette mix endpoints and Cartesian symmetry across interpolation spaces. *)
structure ColorPropsTests =
struct
  val check = Expect.that

  fun hasTilde s =
    let
      val n = String.size s
      fun go i = i < n andalso (String.sub (s, i) = #"~" orelse go (i + 1))
    in
      go 0
    end

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  val genUnit : real Gen.gen =
    Gen.oneOf [
      Gen.map (fn n => Real.fromInt n / 255.0) (Gen.intRange (0, 255)),
      Gen.map (fn n => Real.fromInt n / 100000.0) (Gen.intRange (0, 100000))
    ]

  val genExtComp : real Gen.gen =
    Gen.map (fn n => Real.fromInt n / 10000.0) (Gen.intRange (~3000, 13000))

  val genColor : Color.t Gen.gen =
    Gen.map2
      (fn ((r, g), (b, a)) => Color.fromSrgb {r = r, g = g, b = b, a = a})
      (Gen.pair (genUnit, genUnit), Gen.pair (genUnit, genUnit))

  val genExtColor : Color.t Gen.gen =
    Gen.map2
      (fn ((r, g), (b, a)) => Color.fromSrgb {r = r, g = g, b = b, a = a})
      (Gen.pair (genExtComp, genExtComp), Gen.pair (genExtComp, genUnit))

  val genRgb8Color : Color.t Gen.gen =
    Gen.map2
      (fn ((r, g), (b, a8)) =>
        Color.fromRgba8 (r, g, b, Real.fromInt a8 / 255.0))
      (Gen.pair (Gen.intRange (0, 255), Gen.intRange (0, 255)),
       Gen.pair (Gen.intRange (0, 255), Gen.intRange (0, 255)))

  fun showColor c = Color.toCss4 c

  fun showColorPair (c1, c2) = "(" ^ showColor c1 ^ ", " ^ showColor c2 ^ ")"

  (* 1. sRGB <-> LinearRGB <-> XYZ D65 <-> Lab <-> LCH (250 cases) *)
  fun lawLinearXyzLabLch () =
    runProp ("bijection-linear-xyz-lab-lch", 250,
      Prop.forAllGen (genColor, showColor) (fn c =>
        let
          val cLin = Color.fromLinearRgb (Color.toLinearRgb c)
          val cXyz = Color.fromXyzD65 (Color.toXyzD65 c)
          val cLab = Color.fromLab (Color.toLab c)
          val cLch = Color.fromLch (Color.toLch c)
          val lch = Color.toLch c
          val hueOk = #h lch >= 0.0 andalso #h lch < 360.0 andalso #c lch >= 0.0
        in
          Prop.holds (
            Color.approxEqual 1e~5 (c, cLin)
            andalso Color.approxEqual 1e~5 (c, cXyz)
            andalso Color.approxEqual 1e~5 (c, cLab)
            andalso Color.approxEqual 1e~5 (c, cLch)
            andalso hueOk)
        end))

  (* 2. Oklab & Oklch bijections on in-gamut & signed-cbrt extended colors (250 cases) *)
  fun lawOklabOklch () =
    runProp ("bijection-oklab-oklch", 250,
      Prop.forAllGen (Gen.pair (genColor, genExtColor), showColorPair) (fn (c, ext) =>
        let
          val cOk = Color.fromOklab (Color.toOklab c)
          val cOkch = Color.fromOklch (Color.toOklch c)
          val okch = Color.toOklch c
          val hueOk = #h okch >= 0.0 andalso #h okch < 360.0 andalso #c okch >= 0.0
          val extOk = Color.fromOklab (Color.toOklab ext)
        in
          Prop.holds (
            Color.approxEqual 1e~5 (c, cOk)
            andalso Color.approxEqual 1e~5 (c, cOkch)
            andalso hueOk
            andalso Color.approxEqual 1e~5 (ext, extOk))
        end))

  (* 3. HSL, HWB, CMYK bijections inside sRGB gamut (250 cases) *)
  fun lawHslHwbCmyk () =
    runProp ("bijection-hsl-hwb-cmyk", 250,
      Prop.forAllGen (genColor, showColor) (fn c =>
        let
          val hsl = Color.toHsl c
          val hwb = Color.toHwb c
          val cmyk = Color.toCmyk c
          val cHsl = Color.fromHsl hsl
          val cHwb = Color.fromHwb hwb
          val cCmyk = Color.fromCmyk cmyk
          val rangesOk =
            #h hsl >= 0.0 andalso #h hsl < 360.0
            andalso #s hsl >= 0.0 andalso #s hsl <= 1.0
            andalso #l hsl >= 0.0 andalso #l hsl <= 1.0
            andalso #h hwb >= 0.0 andalso #h hwb < 360.0
            andalso #w hwb >= 0.0 andalso #w hwb <= 1.0
            andalso #b hwb >= 0.0 andalso #b hwb <= 1.0
            andalso #c cmyk >= 0.0 andalso #c cmyk <= 1.0
            andalso #k cmyk >= 0.0 andalso #k cmyk <= 1.0
        in
          Prop.holds (
            Color.approxEqual 1e~5 (c, cHsl)
            andalso Color.approxEqual 1e~5 (c, cHwb)
            andalso Color.approxEqual 1e~5 (c, cCmyk)
            andalso rangesOk)
        end))

  (* 4. WCAG 2.1 contrast symmetry, [1, 21] bounds, and bestTextColor (250 cases) *)
  fun lawWcagContrast () =
    runProp ("wcag-contrast-symmetry-and-bounds", 250,
      Prop.forAllGen (Gen.pair (genColor, genColor), showColorPair) (fn (a, b) =>
        let
          val lumA = Color.luminance a
          val rAB = Color.contrastRatio (a, b)
          val rBA = Color.contrastRatio (b, a)
          val rAA = Color.contrastRatio (a, a)
          val best = Color.bestTextColor a
          val rBest = Color.contrastRatio (a, best)
          val rBlack = Color.contrastRatio (a, Color.black)
          val rWhite = Color.contrastRatio (a, Color.white)
        in
          Prop.holds (
            lumA >= 0.0 andalso lumA <= 1.0
            andalso Real.== (rAB, rBA)
            andalso Real.== (rAA, 1.0)
            andalso rAB >= 1.0 andalso rAB <= 21.0 + 1e~12
            andalso rBest >= rBlack - 1e~12
            andalso rBest >= rWhite - 1e~12)
        end))

  (* 5. CSS Color 4 (toCss4 and toOklchCss) round-trips and ASCII minus (250 cases) *)
  fun lawCss4AndOklchRoundTrip () =
    runProp ("css4-and-oklch-roundtrip", 250,
      Prop.forAllGen (genColor, showColor) (fn c =>
        let
          val s4 = Color.toCss4 c
          val sOk = Color.toOklchCss c
          val ok4 =
            not (hasTilde s4)
            andalso (case Color.parse s4 of
                       SOME c' => Color.approxEqual 1e~3 (c, c')
                     | NONE => false)
          val okLch =
            not (hasTilde sOk)
            andalso (case Color.parse sOk of
                       SOME c'' => Color.approxEqual 1e~3 (c, c'')
                     | NONE => false)
        in
          Prop.holds (ok4 andalso okLch)
        end))

  (* 6. Hex, CSS3, and SVG 1.1 round-trip on 8-bit colors (250 cases) *)
  fun lawHexCss3Svg11RoundTrip () =
    runProp ("hex-css3-svg11-roundtrip", 250,
      Prop.forAllGen (genRgb8Color, showColor) (fn c =>
        let
          val hx = Color.toHex c
          val c3 = Color.toCss3 c
          val svg = Color.toSvg1_1 c
          val okHex =
            not (hasTilde hx)
            andalso (case Color.fromHex hx of
                       SOME c' => Color.approxEqual 1e~6 (c, c')
                     | NONE => false)
          val okCss3 =
            not (hasTilde c3)
            andalso (case Color.parse c3 of
                       SOME c' => Color.approxEqual 1e~3 (c, c')
                     | NONE => false)
          val okSvg =
            not (hasTilde (#color svg))
            andalso (case Color.fromHex (#color svg) of
                       NONE => false
                     | SOME rgbOnly =>
                         let
                           val a = case #opacity svg of NONE => 1.0 | SOME v => v
                           val recon = Color.withAlpha a rgbOnly
                         in
                           Color.approxEqual 1e~6 (c, recon)
                         end)
        in
          Prop.holds (okHex andalso okCss3 andalso okSvg)
        end))

  (* 7. ColorPalette.mix endpoints and Cartesian symmetry (200 cases) *)
  fun lawPaletteMix () =
    let
      val genTriple = Gen.triple (genColor, genColor, genUnit)
      fun showTriple (c1, c2, t) =
        "(" ^ showColor c1 ^ ", " ^ showColor c2 ^ ", " ^ Real.toString t ^ ")"
    in
      runProp ("palette-mix-symmetry-and-endpoints", 200,
        Prop.forAllGen (genTriple, showTriple) (fn (c1, c2, t) =>
          let
            val spaces = [
              ColorPalette.InterpOklab,
              ColorPalette.InterpOklch,
              ColorPalette.InterpLinearRgb,
              ColorPalette.InterpSrgb
            ]
            val endpointsOk =
              List.all (fn sp =>
                Color.approxEqual 1e~6 (ColorPalette.mix sp 0.0 (c1, c2), c1)
                andalso Color.approxEqual 1e~6 (ColorPalette.mix sp 1.0 (c1, c2), c2))
                spaces
            val cartSymOk =
              List.all (fn sp =>
                Color.approxEqual 1e~5
                  (ColorPalette.mix sp t (c1, c2),
                   ColorPalette.mix sp (1.0 - t) (c2, c1)))
                [ColorPalette.InterpOklab, ColorPalette.InterpLinearRgb, ColorPalette.InterpSrgb]
          in
            Prop.holds (endpointsOk andalso cartSymOk)
          end))
    end

  val tests =
    Test.describe "color/props"
      [Test.it "law-linear-xyz-lab-lch" lawLinearXyzLabLch,
       Test.it "law-oklab-oklch" lawOklabOklch,
       Test.it "law-hsl-hwb-cmyk" lawHslHwbCmyk,
       Test.it "law-wcag-contrast" lawWcagContrast,
       Test.it "law-css4-and-oklch-roundtrip" lawCss4AndOklchRoundTrip,
       Test.it "law-hex-css3-svg11-roundtrip" lawHexCss3Svg11RoundTrip,
       Test.it "law-palette-mix" lawPaletteMix]
end

structure ColorPropsTestsMain =
  Main (struct val name = "color/props" val tests = ColorPropsTests.tests end)
val () = ColorPropsTestsMain.main ()
