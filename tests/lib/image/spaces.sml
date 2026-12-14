(* libraries: test/unit unicode color icc *)
(* Image M4 tests: all 24 color_space variants, exhaustive 8<->16 and
   sRGB8<->Linear LUT precision, HDR PQ/HLG, custom chromaticities, YCbCr,
   CIE XYZ D50/D65, CIE Lab D50, Oklab, DeviceCMYK, ICC profiles, and lib/color parity. *)
structure ImageSpacesTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun makeSingleFloat (cs, (c0, c1, c2, c3)) =
    Image.tabulate {
      width = 1, height = 1, layout = Image.Float64x4,
      colorSpace = cs, alpha = Image.Opaque
    } (fn _ => (c0, c1, c2, c3))

  fun convFloat (dstCs, img) =
    ImageConvert.convertWith {
      layout = Image.Float64x4,
      colorSpace = dstCs,
      alpha = Image.Opaque,
      intent = Icc.RelativeColorimetric,
      dither = ImageConvert.RoundNearest
    } img

  fun testExhaustive8Bit16BitAndSrgbLut () =
    let
      (* All 256 byte values 8-bit -> 16-bit -> 8-bit exact identity *)
      val ramp8 = Image.fromBytes {
        width = 256, height = 1, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (256, Word8.fromInt)
      }
      val ramp16 = ImageConvert.convert {layout = Image.Gray16, colorSpace = Image.SGray} ramp8
      val ramp8Back = ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.SGray} ramp16
      val () = check ("8->16->8 bit-exact for all 256 values",
                      ImageConvert.maxChannelDiff (ramp8, ramp8Back) = 0)

      (* Check all 65,536 16-bit values map to exact nearest floor(v/257 + 0.5) *)
      val all16Bytes = Word8Array.array (65536 * 2, 0w0)
      val () =
        let
          fun fill i =
            if i >= 65536 then ()
            else (Word8Array.update (all16Bytes, i * 2, Word8.fromInt (i mod 256));
                  Word8Array.update (all16Bytes, i * 2 + 1, Word8.fromInt (i div 256));
                  fill (i + 1))
        in fill 0 end
      val img16All = Image.fromBytes {
        width = 256, height = 256, layout = Image.Gray16,
        colorSpace = Image.LinearGray, alpha = Image.Opaque,
        bytes = Word8Array.vector all16Bytes
      }
      val img8All = ImageConvert.convert {layout = Image.Gray8, colorSpace = Image.LinearGray} img16All
      val exactAll65536 =
        let
          val v = Image.toCompactBytes img8All
          fun ok i =
            if i >= 65536 then true
            else
              let
                val got = Word8.toInt (Word8Vector.sub (v, i))
                val exp = Real.floor (Real.fromInt i / 257.0 + 0.5)
              in
                got = exp andalso ok (i + 1)
              end
        in ok 0 end
      val () = check ("all 65536 u16->u8 values exact nearest", exactAll65536)

      (* Exhaustive sRGB8 -> LinearSRgb (Float32x4) -> SRgb (Rgb8 fast LUT) for all 256 values *)
      val srgbRamp = Image.fromBytes {
        width = 256, height = 1, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (256 * 3, fn i => Word8.fromInt (i div 3))
      }
      val linF32 = ImageConvert.convert {layout = Image.Float32x4, colorSpace = Image.LinearSRgb} srgbRamp
      val srgbBack = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} linF32
      val () = check ("sRGB8 -> Linear F32 -> sRGB8 fast LUT bit-exact for all 256 values",
                      ImageConvert.maxChannelDiff (srgbRamp, srgbBack) = 0)
    in
      ()
    end

  fun testAllSpacesRoundTrip () =
    let
      val testRgb = (0.72, 0.31, 0.58, 1.0)
      val srgbImg = makeSingleFloat (Image.SRgb, testRgb)

      val customCs = Image.CustomRgbChromaticities {
        chromaticities = {
          wx = 0.3127, wy = 0.3290,
          rx = 0.67, ry = 0.33,
          gx = 0.21, gy = 0.71,
          bx = 0.14, by = 0.08
        },
        gamma = 2.2
      }

      val trichromaticSpaces = [
        ("LinearSRgb", Image.LinearSRgb, 1e~11),
        ("DisplayP3", Image.DisplayP3, 1e~11),
        ("LinearDisplayP3", Image.LinearDisplayP3, 1e~11),
        ("AdobeRgb1998", Image.AdobeRgb1998, 1e~11),
        ("ProPhotoRgb", Image.ProPhotoRgb, 1e~11),
        ("Rec709", Image.Rec709, 1e~11),
        ("Rec2020", Image.Rec2020, 1e~11),
        ("Rec2100Pq", Image.Rec2100Pq, 1e~10),
        ("Rec2100Hlg", Image.Rec2100Hlg, 1e~10),
        ("CustomRgb", customCs, 1e~11),
        ("YCbCrBt601Full", Image.YCbCrBt601Full, 1e~11),
        ("YCbCrBt601Limited", Image.YCbCrBt601Limited, 1e~11),
        ("YCbCrBt709Full", Image.YCbCrBt709Full, 1e~11),
        ("YCbCrBt2020Full", Image.YCbCrBt2020Full, 1e~11),
        ("DeviceCmyk", Image.DeviceCmyk, 1e~11),
        ("CieXyzD65", Image.CieXyzD65, 1e~11),
        ("CieXyzD50", Image.CieXyzD50, 1e~11),
        ("CieLabD50", Image.CieLabD50, 1e~11),
        ("Oklab", Image.Oklab, 1e~9),
        ("IccSrgb", Image.IccProfile {profile = Icc.srgbProfile (), intent = Icc.RelativeColorimetric}, 1e~4),
        ("IccDisplayP3", Image.IccProfile {profile = Icc.displayP3Profile (), intent = Icc.RelativeColorimetric}, 1e~4),
        ("IccAdobeRgb", Image.IccProfile {profile = Icc.adobeRgb1998Profile (), intent = Icc.RelativeColorimetric}, 1e~4)
      ]

      val () = List.app (fn (name, cs, tol) =>
        let
          val mid = convFloat (cs, srgbImg)
          val back = convFloat (Image.SRgb, mid)
          val (r, g, b, _) = Image.getChannelsF64 (back, 0, 0)
        in
          check ("roundtrip SRgb <-> " ^ name,
                 near tol (r, 0.72) andalso near tol (g, 0.31) andalso near tol (b, 0.58))
        end) trichromaticSpaces

      (* Gray spaces round-trip *)
      val grayImg = makeSingleFloat (Image.SGray, (0.62, 0.62, 0.62, 1.0))
      val graySpaces = [
        ("LinearGray", Image.LinearGray, 1e~11),
        ("GrayGamma 2.2", Image.GrayGamma 2.2, 1e~11),
        ("IccSGray", Image.IccProfile {profile = Icc.sgrayProfile (), intent = Icc.RelativeColorimetric}, 1e~4)
      ]
      val () = List.app (fn (name, cs, tol) =>
        let
          val mid = convFloat (cs, grayImg)
          val back = convFloat (Image.SGray, mid)
          val (g, _, _, _) = Image.getChannelsF64 (back, 0, 0)
        in
          check ("roundtrip SGray <-> " ^ name, near tol (g, 0.62))
        end) graySpaces
    in
      ()
    end

  fun testReferenceColorimetryAndHdr () =
    let
      (* Reference white (1, 1, 1) in sRGB -> D50 XYZ, Lab (100, 0, 0), Oklab (1, 0, 0) *)
      val white = makeSingleFloat (Image.SRgb, (1.0, 1.0, 1.0, 1.0))
      val (x50, y50, z50, _) = Image.getChannelsF64 (convFloat (Image.CieXyzD50, white), 0, 0)
      val (labL, labA, labB, _) = Image.getChannelsF64 (convFloat (Image.CieLabD50, white), 0, 0)
      val (okL, okA, okB, _) = Image.getChannelsF64 (convFloat (Image.Oklab, white), 0, 0)
      val () = check ("white -> D50 XYZ",
                      near 1e~5 (x50, 63190.0 / 65536.0)
                      andalso near 1e~5 (y50, 1.0)
                      andalso near 1e~5 (z50, 54061.0 / 65536.0))
      val () = check ("white -> Lab (100, 0, 0)",
                      near 1e~4 (labL, 100.0) andalso near 1e~4 (labA, 0.0) andalso near 1e~4 (labB, 0.0))
      val () = check ("white -> Oklab (1, 0, 0)",
                      near 1e~5 (okL, 1.0) andalso near 1e~5 (okA, 0.0) andalso near 1e~5 (okB, 0.0))

      (* HDR Rec2100Pq: ITU-R BT.2408 diffuse white 1.0 linear = 203 cd/m^2 -> PQ ~ 0.58068888;
         peak HDR 10000/203 linear -> PQ = 1.0 *)
      val pqWhite = convFloat (Image.Rec2100Pq, white)
      val (pqr, pqg, pqb, _) = Image.getChannelsF64 (pqWhite, 0, 0)
      val () = check ("Rec2100Pq SDR white (203 nits) ~ 0.5807",
                      near 1e~3 (pqr, 0.58068888) andalso near 1e~3 (pqg, 0.58068888)
                      andalso near 1e~3 (pqb, 0.58068888))
      val hdrPeak = makeSingleFloat (Image.LinearSRgb, (10000.0 / 203.0, 10000.0 / 203.0, 10000.0 / 203.0, 1.0))
      val (pkR, _, _, _) = Image.getChannelsF64 (convFloat (Image.Rec2100Pq, hdrPeak), 0, 0)
      val () = check ("Rec2100Pq 10000 nits -> 1.0", near 1e~5 (pkR, 1.0))

      (* Rec2100Hlg: linear 1/12 maps to 0.5, linear 1.0 maps to 1.0 *)
      val hlgMid = makeSingleFloat (Image.Rec2100Hlg, (0.5, 0.5, 0.5, 1.0))
      val (_, hlgY, _, _) = Image.getChannelsF64 (convFloat (Image.CieXyzD50, hlgMid), 0, 0)
      val () = check ("Rec2100Hlg 0.5 -> linear 1/12", near 1e~5 (hlgY, 1.0 / 12.0))

      (* Parity with lib/color for Lab and Oklab *)
      val sample = makeSingleFloat (Image.SRgb, (0.8, 0.25, 0.45, 1.0))
      val (iL, iA, iB, _) = Image.getChannelsF64 (convFloat (Image.Oklab, sample), 0, 0)
      val cOk = Color.toOklab (Color.fromSrgb {r = 0.8, g = 0.25, b = 0.45, a = 1.0})
      val () = check ("Oklab matches lib/color to 1e-12",
                      near 1e~12 (iL, #l cOk) andalso near 1e~12 (iA, #a cOk) andalso near 1e~12 (iB, #b cOk))

      val (ilL, ilA, ilB, _) = Image.getChannelsF64 (convFloat (Image.CieLabD50, sample), 0, 0)
      val cLab = Color.toLab (Color.fromSrgb {r = 0.8, g = 0.25, b = 0.45, a = 1.0})
      val () = check ("Lab matches lib/color within 0.05",
                      near 0.05 (ilL, #l cLab) andalso near 0.05 (ilA, #a cLab) andalso near 0.05 (ilB, #b cLab))
    in
      ()
    end

  val tests =
    Test.describe "image/spaces"
      [Test.it "exhaustive-8-16-and-srgb-lut" testExhaustive8Bit16BitAndSrgbLut,
       Test.it "all-24-spaces-roundtrip" testAllSpacesRoundTrip,
       Test.it "reference-colorimetry-and-hdr" testReferenceColorimetryAndHdr]
end

structure ImageSpacesTestsMain =
  Main (struct val name = "image/spaces" val tests = ImageSpacesTests.tests end)
val () = ImageSpacesTestsMain.main ()
