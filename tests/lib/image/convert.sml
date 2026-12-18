(* libraries: test/unit unicode color icc *)
(* Image M4 tests: ImageConvert fast paths vs general hub, alpha association
   transitions, ICC profile-to-profile and ICC-to-builtin transforms,
   toColor, psnr, and maxChannelDiff. *)
structure ImageConvertTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectError (label : string, expected : Image.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle Image.ImageError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun testFastPathLayoutSwaps () =
    let
      val rgb8 = Image.fromBytes {
        width = 3, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [
          0w10, 0w20, 0w30,   0w40, 0w50, 0w60,   0w70, 0w80, 0w90,
          0w100, 0w110, 0w120, 0w130, 0w140, 0w150, 0w255, 0w0, 0w128
        ]
      }
      val rgba8 = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} rgb8
      val bgra8 = ImageConvert.convert {layout = Image.Bgra8, colorSpace = Image.SRgb} rgba8
      val rgbBack = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} bgra8
      val rgb16 = ImageConvert.convert {layout = Image.Rgb16, colorSpace = Image.SRgb} rgb8
      val rgba16 = ImageConvert.convert {layout = Image.Rgba16, colorSpace = Image.SRgb} rgb16
      val rgb16Back = ImageConvert.convert {layout = Image.Rgb16, colorSpace = Image.SRgb} rgba16
      val rgb8From16 = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} rgb16Back

      val g8 = Image.fromBytes {
        width = 2, height = 1, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w42, 0w200]
      }
      val gToRgb = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} g8
      val gToRgba = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} g8
    in
      check ("Rgb8 -> Rgba8 alpha=255", Image.getRgba8 (rgba8, 2, 1) = (0w255, 0w0, 0w128, 0w255));
      check ("Rgba8 -> Bgra8 memory order",
             let val b = Image.toCompactBytes bgra8
             in Word8Vector.sub (b, 0) = 0w30 andalso Word8Vector.sub (b, 1) = 0w20
                andalso Word8Vector.sub (b, 2) = 0w10 andalso Word8Vector.sub (b, 3) = 0w255 end);
      check ("Rgb8 -> Rgba8 -> Bgra8 -> Rgb8 exact",
             ImageConvert.maxChannelDiff (rgb8, rgbBack) = 0);
      check ("Rgb8 -> Rgb16 -> Rgba16 -> Rgb16 -> Rgb8 exact",
             ImageConvert.maxChannelDiff (rgb8, rgb8From16) = 0);
      check ("Gray8 SGray -> Rgb8 SRgb exact",
             Image.getRgba8 (gToRgb, 0, 0) = (0w42, 0w42, 0w42, 0w255)
             andalso Image.getRgba8 (gToRgb, 1, 0) = (0w200, 0w200, 0w200, 0w255));
      check ("Gray8 SGray -> Rgba8 SRgb exact",
             Image.getRgba8 (gToRgba, 0, 0) = (0w42, 0w42, 0w42, 0w255))
    end

  fun testSrgbLinearLutPaths () =
    let
      val img = Image.fromBytes {
        width = 4, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [
          0w0, 0w0, 0w0, 0w255,
          0w128, 0w64, 0w192, 0w180,
          0w255, 0w255, 0w255, 0w128,
          0w13, 0w27, 0w240, 0w0
        ]
      }
      val lin8 = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.LinearSRgb} img
      val lin16 = ImageConvert.convert {layout = Image.Rgba16, colorSpace = Image.LinearSRgb} img
      val backFrom16 = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} lin16
      val (r1, g1, b1, a1) = Image.getRgba8 (lin8, 1, 0)
    in
      (* sRGB 128/255 = 0.50196 -> linear ~ 0.21586 -> byte ~ 55 *)
      check ("SRgb 128 -> LinearSRgb8 ~ 55", Int.abs (Word8.toInt r1 - 55) <= 1);
      (* sRGB 192/255 = 0.75294 -> linear ~ 0.52712 -> byte ~ 134 *)
      check ("SRgb 192 -> LinearSRgb8 ~ 134", Int.abs (Word8.toInt b1 - 134) <= 1);
      check ("alpha preserved unchanged", a1 = 0w180);
      check ("SRgb8 -> LinearSRgb16 -> SRgb8 exact", ImageConvert.maxChannelDiff (img, backFrom16) = 0)
    end

  fun testAlphaAssociationTransitions () =
    let
      (* Unassociated -> Premultiplied -> Unassociated in float and 8-bit *)
      val fImg = Image.tabulate {
        width = 3, height = 1, layout = Image.Float64x4,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, _) =>
          case x of
            0 => (0.8, 0.4, 0.2, 0.5)
          | 1 => (0.9, 0.1, 0.3, 0.0)
          | _ => (0.7, 0.6, 0.5, 1.0))

      val pm = ImageConvert.convertAlpha Image.Premultiplied fImg
      val (r0, g0, b0, a0) = Image.getChannelsF64 (pm, 0, 0)
      val (r1, g1, b1, a1) = Image.getChannelsF64 (pm, 1, 0)
      val () = check ("premultiply a=0.5",
                      near 1e~12 (r0, 0.4) andalso near 1e~12 (g0, 0.2)
                      andalso near 1e~12 (b0, 0.1) andalso near 1e~12 (a0, 0.5))
      val () = check ("premultiply a=0.0 zeroes rgb",
                      near 1e~12 (r1, 0.0) andalso near 1e~12 (g1, 0.0)
                      andalso near 1e~12 (b1, 0.0) andalso near 1e~12 (a1, 0.0))

      val unpm = ImageConvert.convertAlpha Image.Unassociated pm
      val (ur0, ug0, ub0, ua0) = Image.getChannelsF64 (unpm, 0, 0)
      val (ur1, ug1, ub1, ua1) = Image.getChannelsF64 (unpm, 1, 0)
      val () = check ("unpremultiply roundtrip a=0.5",
                      near 1e~12 (ur0, 0.8) andalso near 1e~12 (ug0, 0.4)
                      andalso near 1e~12 (ub0, 0.2) andalso near 1e~12 (ua0, 0.5))
      val () = check ("unpremultiply a=0 safe (no NaN)",
                      Real.isFinite ur1 andalso near 1e~12 (ur1, 0.0) andalso near 1e~12 (ua1, 0.0))

      (* Opaque flattens over black consistently from Unassociated and Premultiplied *)
      val opqFromUn = ImageConvert.convertAlpha Image.Opaque fImg
      val opqFromPm = ImageConvert.convertAlpha Image.Opaque pm
      val (o1r, o1g, o1b, o1a) = Image.getChannelsF64 (opqFromUn, 0, 0)
      val (o2r, o2g, o2b, o2a) = Image.getChannelsF64 (opqFromPm, 0, 0)
      val () = check ("Opaque flatten matches from Unassociated and Premultiplied",
                      near 1e~12 (o1r, 0.4) andalso near 1e~12 (o1r, o2r)
                      andalso near 1e~12 (o1g, o2g) andalso near 1e~12 (o1b, o2b)
                      andalso Real.== (o1a, 1.0) andalso Real.== (o2a, 1.0))

      (* Cross-space SRgb Premultiplied -> LinearSRgb Premultiplied -> SRgb Premultiplied *)
      val linPm = ImageConvert.convertWith {
        layout = Image.Float64x4, colorSpace = Image.LinearSRgb,
        alpha = Image.Premultiplied, intent = Icc.RelativeColorimetric,
        dither = ImageConvert.RoundNearest
      } pm
      val srgbPmBack = ImageConvert.convertWith {
        layout = Image.Float64x4, colorSpace = Image.SRgb,
        alpha = Image.Premultiplied, intent = Icc.RelativeColorimetric,
        dither = ImageConvert.RoundNearest
      } linPm
      val (br0, bg0, bb0, ba0) = Image.getChannelsF64 (srgbPmBack, 0, 0)
      val () = check ("cross-space SRgb Premul <-> LinearSRgb Premul roundtrip",
                      near 1e~10 (br0, 0.4) andalso near 1e~10 (bg0, 0.2)
                      andalso near 1e~10 (bb0, 0.1) andalso near 1e~10 (ba0, 0.5))

      (* Reject IncompatibleAlphaMode on Rgb8 *)
      val rgb = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w10, 0w20, 0w30]
      }
      val () = expectError ("convertAlpha Premultiplied on Rgb8", Image.IncompatibleAlphaMode, fn () =>
        ImageConvert.convertAlpha Image.Premultiplied rgb)
    in
      ()
    end

  fun testIccProfileToProfileAndBuiltin () =
    let
      val pSrgb = Icc.srgbProfile ()
      val pP3 = Icc.displayP3Profile ()
      val pAdobe = Icc.adobeRgb1998Profile ()
      val pGray = Icc.sgrayProfile ()

      val src = Image.fromBytes {
        width = 3, height = 1, layout = Image.Rgb8,
        colorSpace = Image.IccProfile {profile = pSrgb, intent = Icc.RelativeColorimetric},
        alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w220, 0w40, 0w60,  0w30, 0w180, 0w90,  0w255, 0w255, 0w255]
      }
      val inP3 = ImageConvert.convert {
        layout = Image.Rgb16,
        colorSpace = Image.IccProfile {profile = pP3, intent = Icc.RelativeColorimetric}
      } src
      val inAdobe = ImageConvert.convert {
        layout = Image.Rgb16,
        colorSpace = Image.IccProfile {profile = pAdobe, intent = Icc.RelativeColorimetric}
      } inP3
      val backSrgb = ImageConvert.convert {
        layout = Image.Rgb8,
        colorSpace = Image.IccProfile {profile = pSrgb, intent = Icc.RelativeColorimetric}
      } inAdobe
      val builtinSrgb = ImageConvert.convert {
        layout = Image.Rgb8,
        colorSpace = Image.SRgb
      } inP3
      val toGray = ImageConvert.convert {
        layout = Image.Gray8,
        colorSpace = Image.IccProfile {profile = pGray, intent = Icc.RelativeColorimetric}
      } src
    in
      check ("ICC sRGB -> P3 -> Adobe -> sRGB within 1 LSB",
             ImageConvert.maxChannelDiff (src, backSrgb) <= 1);
      check ("ICC P3 -> built-in sRGB agrees with ICC sRGB within 1 LSB",
             ImageConvert.maxChannelDiff (src, builtinSrgb) <= 1);
      check ("ICC sRGB white -> ICC sGray white = 255",
             #1 (Image.getRgba8 (toGray, 2, 0)) = 0w255)
    end

  fun testToColorAndMetrics () =
    let
      (* toColor across DisplayP3, Oklab, Premultiplied RGBA *)
      val pmRgba = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Premultiplied,
        bytes = Word8Vector.fromList [0w128, 0w0, 0w64, 0w128]
      }
      val c = ImageConvert.toColor (pmRgba, 0, 0)
      val srgb = Color.toSrgb c
      val () = check ("toColor unpremultiplies Premultiplied RGBA",
                      near 0.01 (#r srgb, 1.0) andalso near 0.01 (#g srgb, 0.0)
                      andalso near 0.01 (#b srgb, 0.5) andalso near 0.01 (#a srgb, 128.0 / 255.0))

      val p3Red = Image.tabulate {
        width = 1, height = 1, layout = Image.Float64x4,
        colorSpace = Image.DisplayP3, alpha = Image.Opaque
      } (fn _ => (1.0, 0.0, 0.0, 1.0))
      val cP3 = ImageConvert.toColor (p3Red, 0, 0)
      val () = check ("toColor preserves wide-gamut DisplayP3 R > 1.0 in extended sRGB",
                      #r (Color.toSrgb cP3) > 1.05)

      (* PSNR analytical value: constant delta = 1/255 across all channels ->
         PSNR = 20 * log10(255) = 48.1308036 dB *)
      val imgA = Image.fromBytes {
        width = 2, height = 2, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w100, 0w100, 0w100, 0w100]
      }
      val imgB = Image.fromBytes {
        width = 2, height = 2, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w101, 0w101, 0w101, 0w101]
      }
      val imgDiffDim = Image.fromBytes {
        width = 1, height = 1, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w100]
      }
      val pIdent = ImageConvert.psnr (imgA, imgA)
      val p1 = ImageConvert.psnr (imgA, imgB)
    in
      check ("psnr identical = +Inf", not (Real.isFinite pIdent) andalso pIdent > 0.0);
      check ("psnr delta=1/255 = 48.1308 dB", near 1e~3 (p1, 48.1308036));
      check ("maxChannelDiff identical = 0", ImageConvert.maxChannelDiff (imgA, imgA) = 0);
      check ("maxChannelDiff delta = 1", ImageConvert.maxChannelDiff (imgA, imgB) = 1);
      expectError ("psnr dim mismatch", Image.InvalidDimensions, fn () =>
        ImageConvert.psnr (imgA, imgDiffDim));
      expectError ("maxChannelDiff dim mismatch", Image.InvalidDimensions, fn () =>
        ImageConvert.maxChannelDiff (imgA, imgDiffDim))
    end

  fun testImageResample () =
    let
      (* Left half opaque red (255,0,0,255), right half transparent black (0,0,0,0):
         premultiplyAlpha = true keeps green=0, blue=0 and prevents dark RGB halos
         when upscaling across the transparent boundary. *)
      val edgeImg = Image.fromBytes {
        width = 4, height = 2, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [
          0w255, 0w0, 0w0, 0w255,   0w255, 0w0, 0w0, 0w255,   0w0, 0w0, 0w0, 0w0,   0w0, 0w0, 0w0, 0w0,
          0w255, 0w0, 0w0, 0w255,   0w255, 0w0, 0w0, 0w255,   0w0, 0w0, 0w0, 0w0,   0w0, 0w0, 0w0, 0w0
        ]
      }
      val filters = [
        ImageResample.Nearest, ImageResample.Box, ImageResample.Bilinear,
        ImageResample.BicubicCatmullRom, ImageResample.MitchellNetravali, ImageResample.Lanczos3
      ]
      val allFiltersOk =
        List.all (fn k =>
          let
            val opts : ImageResample.options = {filter = k, linearLight = true, premultiplyAlpha = true}
            val out = ImageResample.resizeWith opts {width = 8, height = 4} edgeImg
            val (rL, gL, bL, aL) = Image.getRgba8 (out, 0, 1)
            val (rM, gM, bM, aM) = Image.getRgba8 (out, 4, 1)
          in
            Image.width out = 8 andalso Image.height out = 4
            andalso rL >= 0w240 andalso gL = 0w0 andalso bL = 0w0 andalso aL >= 0w240
            andalso gM = 0w0 andalso bM = 0w0
            andalso (aM = 0w0 orelse rM >= 0w240)
          end) filters
      val defaultScaled = ImageResample.resize {width = 2, height = 2} edgeImg
    in
      check ("ImageResample all 6 filters + linearLight + premultiplied alpha", allFiltersOk);
      check ("ImageResample.resize downsample dimensions",
             Image.width defaultScaled = 2 andalso Image.height defaultScaled = 2);
      expectError ("ImageResample rejects zero width", Image.InvalidDimensions, fn () =>
        ImageResample.resize {width = 0, height = 2} edgeImg);
      expectError ("ImageResample rejects negative height", Image.InvalidDimensions, fn () =>
        ImageResample.resize {width = 2, height = ~1} edgeImg)
    end

  val tests =
    Test.describe "image/convert"
      [Test.it "fast-path-layout-swaps" testFastPathLayoutSwaps,
       Test.it "srgb-linear-lut-paths" testSrgbLinearLutPaths,
       Test.it "alpha-association-transitions" testAlphaAssociationTransitions,
       Test.it "icc-profile-to-profile-and-builtin" testIccProfileToProfileAndBuiltin,
       Test.it "toColor-and-metrics" testToColorAndMetrics,
       Test.it "image-resample-all-filters" testImageResample]
end

structure ImageConvertTestsMain =
  Main (struct val name = "image/convert" val tests = ImageConvertTests.tests end)
val () = ImageConvertTestsMain.main ()
