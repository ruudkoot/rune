(* libraries: test/unit unicode color icc *)
(* Image M3 tests: all 14 pixel_layouts, strided views, packed little-endian
   16-bit and IEEE-754 F32/F64 codecs (aligned and unaligned), BGRA byte order,
   Indexed8 palettes, functional traversals, and all ImageError validation codes. *)
structure ImageLayoutTests =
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

  val samplePal : Word8Vector.vector =
    Word8Vector.fromList [
      0w0,   0w0,   0w0,   0w0,
      0w255, 0w0,   0w0,   0w255,
      0w0,   0w255, 0w0,   0w255,
      0w0,   0w0,   0w255, 0w128
    ]

  fun testLayoutMetadata () =
    let
      val cases = [
        (Image.Gray8, 1, 1, false),
        (Image.GrayAlpha8, 2, 2, true),
        (Image.Rgb8, 3, 3, false),
        (Image.Rgba8, 4, 4, true),
        (Image.Bgra8, 4, 4, true),
        (Image.Cmyk8, 4, 4, false),
        (Image.Indexed8 samplePal, 1, 4, true),
        (Image.Gray16, 2, 1, false),
        (Image.GrayAlpha16, 4, 2, true),
        (Image.Rgb16, 6, 3, false),
        (Image.Rgba16, 8, 4, true),
        (Image.Cmyk16, 8, 4, false),
        (Image.Float32x4, 16, 4, true),
        (Image.Float64x4, 32, 4, true)
      ]
    in
      List.app (fn (lay, bpp, ch, ha) =>
        (check ("bpp", Image.bytesPerPixel lay = bpp);
         check ("channelCount", Image.channelCount lay = ch);
         check ("hasAlpha", Image.hasAlpha lay = ha))) cases
    end

  fun testAll14LayoutsRoundTrip () =
    let
      (* Gray8 *)
      val g8 = Image.fromBytes {
        width = 2, height = 1, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0w128]
      }
      val () = check ("Gray8 px 0", Image.getRgba8 (g8, 0, 0) = (0w0, 0w0, 0w0, 0w255))
      val () = check ("Gray8 px 1", Image.getRgba8 (g8, 1, 0) = (0w128, 0w128, 0w128, 0w255))
      val (g1, g2, g3, ga) = Image.getChannelsF64 (g8, 1, 0)
      val () = check ("Gray8 f64 uniform",
                      near 1e~9 (g1, 128.0 / 255.0)
                      andalso Real.== (g1, g2) andalso Real.== (g2, g3)
                      andalso Real.== (ga, 1.0))

      (* GrayAlpha8 *)
      val ga8 = Image.fromBytes {
        width = 1, height = 1, layout = Image.GrayAlpha8,
        colorSpace = Image.LinearGray, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w200, 0w64]
      }
      val () = check ("GrayAlpha8", Image.getRgba8 (ga8, 0, 0) = (0w200, 0w200, 0w200, 0w64))

      (* Rgb8 & Rgba8 *)
      val rgb8 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w12, 0w34, 0w56]
      }
      val () = check ("Rgb8", Image.getRgba8 (rgb8, 0, 0) = (0w12, 0w34, 0w56, 0w255))

      val rgba8 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w12, 0w34, 0w56, 0w78]
      }
      val () = check ("Rgba8", Image.getRgba8 (rgba8, 0, 0) = (0w12, 0w34, 0w56, 0w78))

      (* Bgra8 memory (B, G, R, A) vs logical (R, G, B, A) *)
      val bgra8 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Premultiplied,
        bytes = Word8Vector.fromList [0w56, 0w34, 0w12, 0w200]
      }
      val () = check ("Bgra8 logical rgba8", Image.getRgba8 (bgra8, 0, 0) = (0w12, 0w34, 0w56, 0w200))
      val (br, bg, bb, ba) = Image.getChannelsF64 (bgra8, 0, 0)
      val () = check ("Bgra8 logical f64",
                      near 1e~9 (br, 12.0 / 255.0)
                      andalso near 1e~9 (bg, 34.0 / 255.0)
                      andalso near 1e~9 (bb, 56.0 / 255.0)
                      andalso near 1e~9 (ba, 200.0 / 255.0))

      (* Cmyk8 *)
      val cmyk8 = Image.fromBytes {
        width = 1, height = 1, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w255, 0w0, 0w0, 0w0]
      }
      val (cc, cm, cy, ck) = Image.getChannelsF64 (cmyk8, 0, 0)
      val () = check ("Cmyk8 raw channels",
                      Real.== (cc, 1.0) andalso Real.== (cm, 0.0)
                      andalso Real.== (cy, 0.0) andalso Real.== (ck, 0.0))
      val () = check ("Cmyk8 getRgba8 pure cyan",
                      Image.getRgba8 (cmyk8, 0, 0) = (0w0, 0w255, 0w255, 0w255))

      (* Indexed8 + out-of-range index safety *)
      val idx8 = Image.fromBytes {
        width = 4, height = 1, layout = Image.Indexed8 samplePal,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w0, 0w1, 0w3, 0w99]
      }
      val () = check ("Indexed8 idx 0", Image.getRgba8 (idx8, 0, 0) = (0w0, 0w0, 0w0, 0w0))
      val () = check ("Indexed8 idx 1", Image.getRgba8 (idx8, 1, 0) = (0w255, 0w0, 0w0, 0w255))
      val () = check ("Indexed8 idx 3", Image.getRgba8 (idx8, 2, 0) = (0w0, 0w0, 0w255, 0w128))
      val () = check ("Indexed8 out-of-range safe", Image.getRgba8 (idx8, 3, 0) = (0w0, 0w0, 0w0, 0w0))

      (* 16-bit little-endian: 0x0102 = 258 -> LE bytes [0x02, 0x01]; 0x8080 = 32896 = 128 * 257 *)
      val g16 = Image.fromBytes {
        width = 2, height = 1, layout = Image.Gray16,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0wx02, 0wx01, 0wx80, 0wx80]
      }
      val (g16v0, _, _, _) = Image.getChannelsF64 (g16, 0, 0)
      val () = check ("Gray16 LE exact", near 1e~9 (g16v0, 258.0 / 65535.0))
      val () = check ("Gray16 -> u8", Image.getRgba8 (g16, 1, 0) = (0w128, 0w128, 0w128, 0w255))

      val ga16 = Image.tabulate {
        width = 1, height = 1, layout = Image.GrayAlpha16,
        colorSpace = Image.LinearGray, alpha = Image.Unassociated
      } (fn _ => (0.25, 0.0, 0.0, 0.75))
      val (ga16g, _, _, ga16a) = Image.getChannelsF64 (ga16, 0, 0)
      val () = check ("GrayAlpha16 tabulate",
                      near 1e~4 (ga16g, 0.25) andalso near 1e~4 (ga16a, 0.75))

      val rgb16 = Image.tabulate {
        width = 1, height = 1, layout = Image.Rgb16,
        colorSpace = Image.DisplayP3, alpha = Image.Opaque
      } (fn _ => (0.1, 0.5, 0.9, 1.0))
      val (r16, g16c, b16, a16) = Image.getChannelsF64 (rgb16, 0, 0)
      val () = check ("Rgb16 tabulate",
                      near 1e~4 (r16, 0.1) andalso near 1e~4 (g16c, 0.5)
                      andalso near 1e~4 (b16, 0.9) andalso Real.== (a16, 1.0))

      val rgba16 = Image.tabulate {
        width = 1, height = 1, layout = Image.Rgba16,
        colorSpace = Image.AdobeRgb1998, alpha = Image.Unassociated
      } (fn _ => (0.2, 0.4, 0.6, 0.8))
      val (rr16, gg16, bb16, aa16) = Image.getChannelsF64 (rgba16, 0, 0)
      val () = check ("Rgba16 tabulate",
                      near 1e~4 (rr16, 0.2) andalso near 1e~4 (gg16, 0.4)
                      andalso near 1e~4 (bb16, 0.6) andalso near 1e~4 (aa16, 0.8))

      val cmyk16 = Image.tabulate {
        width = 1, height = 1, layout = Image.Cmyk16,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque
      } (fn _ => (0.15, 0.35, 0.55, 0.75))
      val (c16, m16, y16, k16) = Image.getChannelsF64 (cmyk16, 0, 0)
      val () = check ("Cmyk16 tabulate",
                      near 1e~4 (c16, 0.15) andalso near 1e~4 (m16, 0.35)
                      andalso near 1e~4 (y16, 0.55) andalso near 1e~4 (k16, 0.75))

      (* Float32x4 preserves HDR (> 1.0) and negative values *)
      val f32 = Image.tabulate {
        width = 1, height = 1, layout = Image.Float32x4,
        colorSpace = Image.CieLabD50, alpha = Image.Unassociated
      } (fn _ => (65.25, ~34.5, 48.75, 0.5))
      val (l32, a32, b32, al32) = Image.getChannelsF64 (f32, 0, 0)
      val () = check ("Float32x4 HDR/negative exact",
                      near 1e~5 (l32, 65.25) andalso near 1e~5 (a32, ~34.5)
                      andalso near 1e~5 (b32, 48.75) andalso near 1e~5 (al32, 0.5))

      (* Float64x4 preserves full double precision *)
      val f64 = Image.tabulate {
        width = 1, height = 1, layout = Image.Float64x4,
        colorSpace = Image.Oklab, alpha = Image.Unassociated
      } (fn _ => (0.123456789012345, ~0.234567890123456, 0.345678901234567, 0.999999999999))
      val (l64, a64, b64, al64) = Image.getChannelsF64 (f64, 0, 0)
      val () = check ("Float64x4 double precision exact",
                      near 1e~15 (l64, 0.123456789012345)
                      andalso near 1e~15 (a64, ~0.234567890123456)
                      andalso near 1e~15 (b64, 0.345678901234567)
                      andalso near 1e~15 (al64, 0.999999999999))
    in
      ()
    end

  fun testStridedAndUnalignedFloat () =
    let
      (* Unaligned Float32x4: offset = 3, pitch = 19 (16 bytes + 3 padding bytes) *)
      val srcF32 = Image.tabulate {
        width = 1, height = 2, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Unassociated
      } (fn (_, y) => if y = 0 then (1.5, ~0.25, 3.75, 1.0) else (0.125, 2.5, ~4.0, 0.5))
      val arr32 = Word8Array.array (3 + 19 + 16 + 5, 0wxAA)
      val () = Image.copyToStrided srcF32 {bytes = arr32, offset = 3, pitch = 19}
      val view32 = Image.fromStridedBytes {
        width = 1, height = 2, offset = 3, pitch = 19,
        layout = Image.Float32x4, colorSpace = Image.LinearSRgb,
        alpha = Image.Unassociated, bytes = Word8Array.vector arr32
      }
      val (r0, g0, b0, a0) = Image.getChannelsF64 (view32, 0, 0)
      val (r1, g1, b1, a1) = Image.getChannelsF64 (view32, 0, 1)
      val () = check ("unaligned Float32x4 row 0",
                      near 1e~6 (r0, 1.5) andalso near 1e~6 (g0, ~0.25)
                      andalso near 1e~6 (b0, 3.75) andalso near 1e~6 (a0, 1.0))
      val () = check ("unaligned Float32x4 row 1",
                      near 1e~6 (r1, 0.125) andalso near 1e~6 (g1, 2.5)
                      andalso near 1e~6 (b1, ~4.0) andalso near 1e~6 (a1, 0.5))
      val () = check ("strided view not compact", not (Image.isCompact view32))
      val () = check ("toCompactBytes matches src",
                      Image.toCompactBytes view32 = Image.toCompactBytes srcF32)

      (* Unaligned Float64x4: offset = 5, pitch = 37 *)
      val srcF64 = Image.tabulate {
        width = 1, height = 2, layout = Image.Float64x4,
        colorSpace = Image.CieXyzD50, alpha = Image.Opaque
      } (fn (_, y) => if y = 0 then (0.96420288, 1.0, 0.82490540, 1.0)
                      else (~1.234567890123, 2.345678901234, 3.456789012345, 1.0))
      val arr64 = Word8Array.array (5 + 37 + 32, 0wx55)
      val () = Image.copyToStrided srcF64 {bytes = arr64, offset = 5, pitch = 37}
      val view64 = Image.fromStridedBytes {
        width = 1, height = 2, offset = 5, pitch = 37,
        layout = Image.Float64x4, colorSpace = Image.CieXyzD50,
        alpha = Image.Opaque, bytes = Word8Array.vector arr64
      }
      val (x1, y1, z1, _) = Image.getChannelsF64 (view64, 0, 1)
      val () = check ("unaligned Float64x4 row 1",
                      near 1e~12 (x1, ~1.234567890123)
                      andalso near 1e~12 (y1, 2.345678901234)
                      andalso near 1e~12 (z1, 3.456789012345))
      val () = check ("rawBytes matches offset/pitch",
                      let val rb = Image.rawBytes view64
                      in #offset rb = 5 andalso #pitch rb = 37 end)
      val () = check ("rowSlice length",
                      Word8VectorSlice.length (Image.rowSlice (view64, 1)) = 32)
    in
      ()
    end

  fun testFunctionalTraversalsAndRetag () =
    let
      val img = Image.tabulate {
        width = 3, height = 2, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) => (Real.fromInt x / 2.0, Real.fromInt y, 0.5, 1.0))
      val mapped = Image.mapPixels (fn (r, g, b, a) => (1.0 - r, g, b, a)) img
      val () = check ("mapPixels (0,0)", #1 (Image.getRgba8 (mapped, 0, 0)) = 0w255)
      val () = check ("mapPixels (2,1)", #1 (Image.getRgba8 (mapped, 2, 1)) = 0w0)
      val order = List.rev (Image.foldPixels (fn (x, y, _, acc) => (x, y) :: acc) [] img)
      val () = check ("foldPixels row-major order",
                      order = [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1)])
      val retagged = Image.retagColorSpace Image.DisplayP3 img
      val () = check ("retagColorSpace preserves bytes",
                      #bytes (Image.rawBytes retagged) = #bytes (Image.rawBytes img))
      val () = check ("retagColorSpace updates colorSpace",
                      case Image.colorSpace retagged of Image.DisplayP3 => true | _ => false)
    in
      ()
    end

  fun testValidationErrors () =
    let
      val srgbProf = Icc.srgbProfile ()
      val grayProf = Icc.sgrayProfile ()
      val emptyV = Word8Vector.fromList []
      val oneV = Word8Vector.fromList [0w0]
      val fourV = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0]
      val maxI = Option.getOpt (Int.maxInt, 1073741823)
    in
      (* InvalidDimensions *)
      expectError ("width = 0", Image.InvalidDimensions, fn () =>
        Image.fromBytes {width = 0, height = 1, layout = Image.Gray8,
                         colorSpace = Image.SGray, alpha = Image.Opaque, bytes = emptyV});
      expectError ("height = -1", Image.InvalidDimensions, fn () =>
        Image.fromBytes {width = 1, height = ~1, layout = Image.Gray8,
                         colorSpace = Image.SGray, alpha = Image.Opaque, bytes = emptyV});
      expectError ("width * bpp overflow", Image.InvalidDimensions, fn () =>
        Image.fromStridedBytes {width = maxI div 2, height = 1, offset = 0, pitch = 100,
                                layout = Image.Rgba8, colorSpace = Image.SRgb,
                                alpha = Image.Opaque, bytes = fourV});

      (* InvalidPalette *)
      expectError ("palette empty", Image.InvalidPalette, fn () =>
        Image.fromBytes {width = 1, height = 1, layout = Image.Indexed8 emptyV,
                         colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = oneV});
      expectError ("palette len 5", Image.InvalidPalette, fn () =>
        Image.fromBytes {width = 1, height = 1,
                         layout = Image.Indexed8 (Word8Vector.tabulate (5, fn _ => 0w0)),
                         colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = oneV});
      expectError ("palette len 1028", Image.InvalidPalette, fn () =>
        Image.fromBytes {width = 1, height = 1,
                         layout = Image.Indexed8 (Word8Vector.tabulate (1028, fn _ => 0w0)),
                         colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = oneV});

      (* InvalidStride & InvalidBufferSize *)
      expectError ("pitch < width * bpp", Image.InvalidStride, fn () =>
        Image.fromStridedBytes {width = 2, height = 2, offset = 0, pitch = 5,
                                layout = Image.Rgb8, colorSpace = Image.SRgb,
                                alpha = Image.Opaque,
                                bytes = Word8Vector.tabulate (20, fn _ => 0w0)});
      expectError ("negative offset", Image.InvalidBufferSize, fn () =>
        Image.fromStridedBytes {width = 1, height = 1, offset = ~1, pitch = 1,
                                layout = Image.Gray8, colorSpace = Image.SGray,
                                alpha = Image.Opaque, bytes = fourV});
      expectError ("strided height*pitch overflow", Image.InvalidBufferSize, fn () =>
        Image.fromStridedBytes {width = 1, height = maxI div 2, offset = 0, pitch = 4,
                                layout = Image.Gray8, colorSpace = Image.SGray,
                                alpha = Image.Opaque, bytes = fourV});
      expectError ("fromBytes wrong size", Image.InvalidBufferSize, fn () =>
        Image.fromBytes {width = 2, height = 2, layout = Image.Gray8,
                         colorSpace = Image.SGray, alpha = Image.Opaque, bytes = oneV});

      (* IncompatibleColorSpace *)
      check ("Gray8 + SRgb incompatible", not (Image.isCompatibleColorSpace (Image.Gray8, Image.SRgb)));
      check ("Rgb8 + SGray incompatible", not (Image.isCompatibleColorSpace (Image.Rgb8, Image.SGray)));
      check ("Bgra8 + YCbCr incompatible", not (Image.isCompatibleColorSpace (Image.Bgra8, Image.YCbCrBt601Full)));
      check ("Rgb8 + YCbCr compatible", Image.isCompatibleColorSpace (Image.Rgb8, Image.YCbCrBt601Full));
      check ("Cmyk8 + SRgb incompatible", not (Image.isCompatibleColorSpace (Image.Cmyk8, Image.SRgb)));
      check ("Gray8 + sRGB ICC incompatible",
             not (Image.isCompatibleColorSpace (Image.Gray8,
                    Image.IccProfile {profile = srgbProf, intent = Icc.RelativeColorimetric})));
      check ("Gray8 + sGray ICC compatible",
             Image.isCompatibleColorSpace (Image.Gray8,
               Image.IccProfile {profile = grayProf, intent = Icc.RelativeColorimetric}));
      check ("GrayGamma 0.0 invalid", not (Image.isCompatibleColorSpace (Image.Gray8, Image.GrayGamma 0.0)));
      check ("GrayGamma neg invalid", not (Image.isCompatibleColorSpace (Image.Gray8, Image.GrayGamma ~2.2)));
      check ("Float32x4 + Oklab compatible", Image.isCompatibleColorSpace (Image.Float32x4, Image.Oklab));
      check ("Float64x4 + DeviceCmyk compatible", Image.isCompatibleColorSpace (Image.Float64x4, Image.DeviceCmyk));
      expectError ("fromBytes incompatible space", Image.IncompatibleColorSpace, fn () =>
        Image.fromBytes {width = 1, height = 1, layout = Image.Gray8,
                         colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = oneV});
      expectError ("CustomRgb degenerate primaries", Image.IncompatibleColorSpace, fn () =>
        Image.fromBytes {
          width = 1, height = 1, layout = Image.Rgb8,
          colorSpace = Image.CustomRgbChromaticities {
            chromaticities = {wx = 0.3127, wy = 0.3290, rx = 0.5, ry = 0.5,
                              gx = 0.5, gy = 0.5, bx = 0.5, by = 0.5},
            gamma = 2.2
          },
          alpha = Image.Opaque,
          bytes = Word8Vector.fromList [0w0, 0w0, 0w0]
        });

      (* IncompatibleAlphaMode *)
      expectError ("Rgb8 Unassociated", Image.IncompatibleAlphaMode, fn () =>
        Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8,
                         colorSpace = Image.SRgb, alpha = Image.Unassociated,
                         bytes = Word8Vector.fromList [0w0, 0w0, 0w0]});
      expectError ("Cmyk8 Premultiplied", Image.IncompatibleAlphaMode, fn () =>
        Image.fromBytes {width = 1, height = 1, layout = Image.Cmyk8,
                         colorSpace = Image.DeviceCmyk, alpha = Image.Premultiplied,
                         bytes = fourV});

      (* OutOfBounds *)
      let
        val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8,
                                   colorSpace = Image.SGray, alpha = Image.Opaque, bytes = fourV}
      in
        expectError ("getRgba8 x=-1", Image.OutOfBounds, fn () => Image.getRgba8 (img, ~1, 0));
        expectError ("getRgba8 y=2", Image.OutOfBounds, fn () => Image.getRgba8 (img, 0, 2));
        expectError ("rowSlice y=2", Image.OutOfBounds, fn () => Image.rowSlice (img, 2));
        expectError ("retag incompatible", Image.IncompatibleColorSpace, fn () =>
          Image.retagColorSpace Image.SRgb img)
      end
    end

  val tests =
    Test.describe "image/layout"
      [Test.it "layout-metadata" testLayoutMetadata,
       Test.it "all-14-layouts-roundtrip" testAll14LayoutsRoundTrip,
       Test.it "strided-and-unaligned-float" testStridedAndUnalignedFloat,
       Test.it "functional-traversals-and-retag" testFunctionalTraversalsAndRetag,
       Test.it "validation-errors" testValidationErrors]
end

structure ImageLayoutTestsMain =
  Main (struct val name = "image/layout" val tests = ImageLayoutTests.tests end)
val () = ImageLayoutTestsMain.main ()
