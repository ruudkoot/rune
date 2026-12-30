(* libraries: test/unit unicode color icc *)
(* Image M4 tests: Bayer 4x4 ordered dithering, Floyd-Steinberg error diffusion,
   and Heckbert median-cut Indexed8 palette quantization with transparency. *)
structure ImageQuantTests =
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

  fun testOrderedBayer4x4 () =
    let
      (* Endpoints 0.0 and 1.0 stay speckle-free *)
      val blackF = Image.tabulate {
        width = 8, height = 8, layout = Image.Float32x4,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn _ => (0.0, 0.0, 0.0, 1.0))
      val whiteF = Image.tabulate {
        width = 8, height = 8, layout = Image.Float32x4,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn _ => (1.0, 1.0, 1.0, 1.0))
      val bBlack = ImageConvert.convertWith {
        layout = Image.Gray8, colorSpace = Image.LinearGray, alpha = Image.Opaque,
        intent = Icc.RelativeColorimetric, dither = ImageConvert.OrderedBayer4x4
      } blackF
      val bWhite = ImageConvert.convertWith {
        layout = Image.Gray8, colorSpace = Image.LinearGray, alpha = Image.Opaque,
        intent = Icc.RelativeColorimetric, dither = ImageConvert.OrderedBayer4x4
      } whiteF

      (* Exact halfway level 10.5/255 over 8x8 block: Bayer produces exact 50/50 mix of 10 and 11 *)
      val halfF = Image.tabulate {
        width = 8, height = 8, layout = Image.Float64x4,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn _ => (10.5 / 255.0, 10.5 / 255.0, 10.5 / 255.0, 1.0))
      val bHalf = ImageConvert.convertWith {
        layout = Image.Gray8, colorSpace = Image.LinearGray, alpha = Image.Opaque,
        intent = Icc.RelativeColorimetric, dither = ImageConvert.OrderedBayer4x4
      } halfF
      val v = Image.toCompactBytes bHalf
      val (c10, c11, other) =
        let
          fun count (i, a, b, o_) =
            if i >= 64 then (a, b, o_)
            else
              case Word8.toInt (Word8Vector.sub (v, i)) of
                10 => count (i + 1, a + 1, b, o_)
              | 11 => count (i + 1, a, b + 1, o_)
              | _ => count (i + 1, a, b, o_ + 1)
        in count (0, 0, 0, 0) end
    in
      check ("Bayer black speckle-free",
             Word8Vector.all (fn b => b = 0w0) (Image.toCompactBytes bBlack));
      check ("Bayer white speckle-free",
             Word8Vector.all (fn b => b = 0w255) (Image.toCompactBytes bWhite));
      check ("Bayer 10.5/255 produces exact 32x10 and 32x11",
             c10 = 32 andalso c11 = 32 andalso other = 0)
    end

  fun testFloydSteinbergErrorDiffusion () =
    let
      (* Constant 10.25/255 float image quantized to Gray8:
         RoundNearest yields mean 10.0; Floyd-Steinberg yields mean ~ 10.25 *)
      val target = 10.25 / 255.0
      val fImg = Image.tabulate {
        width = 32, height = 32, layout = Image.Float64x4,
        colorSpace = Image.LinearGray, alpha = Image.Opaque
      } (fn _ => (target, target, target, 1.0))
      val fsImg = ImageConvert.convertWith {
        layout = Image.Gray8, colorSpace = Image.LinearGray, alpha = Image.Opaque,
        intent = Icc.RelativeColorimetric, dither = ImageConvert.FloydSteinberg
      } fImg
      val v = Image.toCompactBytes fsImg
      val sum =
        let
          fun go (i, acc) =
            if i >= 1024 then acc
            else go (i + 1, acc + Word8.toInt (Word8Vector.sub (v, i)))
        in go (0, 0) end
      val mean = Real.fromInt sum / 1024.0
    in
      check ("Floyd-Steinberg preserves fractional mean 10.25 within 0.05",
             near 0.05 (mean, 10.25))
    end

  fun testQuantizeExactAndMedianCut () =
    let
      (* 1. Image with 5 unique colors -> maxColors = 8 uses exact palette (0 error) *)
      val colors = [
        (0w255, 0w0, 0w0),
        (0w0, 0w255, 0w0),
        (0w0, 0w0, 0w255),
        (0w255, 0w255, 0w0),
        (0w40, 0w80, 0w160)
      ]
      val exactImg = Image.tabulate {
        width = 10, height = 5, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
          let
            val (r, g, b) = List.nth (colors, (x + y) mod 5)
          in
            (Real.fromInt (Word8.toInt r) / 255.0,
             Real.fromInt (Word8.toInt g) / 255.0,
             Real.fromInt (Word8.toInt b) / 255.0,
             1.0)
          end)
      val qExact = ImageConvert.quantizeToIndexed8 {
        maxColors = 8, dither = ImageConvert.RoundNearest
      } exactImg
      val () = check ("exact palette 0 diff", ImageConvert.maxChannelDiff (exactImg, qExact) = 0)
      val () = check ("exact palette <= 5 entries",
                      case Image.layout qExact of
                        Image.Indexed8 pal => Word8Vector.length pal = 20
                      | _ => false)

      (* 2. Smooth 32x32 rich RGB gradient (> 1000 unique colors) -> median cut at 16, 64, 256 *)
      val grad = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
          (Real.fromInt x / 31.0,
           Real.fromInt y / 31.0,
           Real.fromInt ((x + y) mod 32) / 31.0,
           1.0))
      val q16 = ImageConvert.quantizeToIndexed8 {maxColors = 16, dither = ImageConvert.RoundNearest} grad
      val q64 = ImageConvert.quantizeToIndexed8 {maxColors = 64, dither = ImageConvert.RoundNearest} grad
      val q256 = ImageConvert.quantizeToIndexed8 {maxColors = 256, dither = ImageConvert.RoundNearest} grad
      val q256Bayer = ImageConvert.quantizeToIndexed8 {maxColors = 256, dither = ImageConvert.OrderedBayer4x4} grad
      val q256Fs = ImageConvert.quantizeToIndexed8 {maxColors = 256, dither = ImageConvert.FloydSteinberg} grad

      fun palSize im =
        case Image.layout im of
          Image.Indexed8 p => Word8Vector.length p div 4
        | _ => ~1

      val p16 = ImageConvert.psnr (grad, q16)
      val p64 = ImageConvert.psnr (grad, q64)
      val p256 = ImageConvert.psnr (grad, q256)
      val () = check ("q16 palette <= 16", palSize q16 >= 1 andalso palSize q16 <= 16)
      val () = check ("q64 palette <= 64", palSize q64 >= 1 andalso palSize q64 <= 64)
      val () = check ("q256 palette <= 256", palSize q256 >= 1 andalso palSize q256 <= 256)
      val () = check ("PSNR improves 16 < 64 < 256", p16 < p64 andalso p64 < p256)
      val () = check ("q256 PSNR >= 30 dB", p256 >= 30.0)
      val () = check ("q256 Bayer PSNR >= 25 dB", ImageConvert.psnr (grad, q256Bayer) >= 25.0)
      val () = check ("q256 Floyd-Steinberg PSNR >= 28 dB", ImageConvert.psnr (grad, q256Fs) >= 28.0)

      (* 3. Transparency preservation (alpha < 128) on > maxColors image *)
      val transGrad = Image.tabulate {
        width = 24, height = 24, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated
      } (fn (x, y) =>
          if x < 6 andalso y < 6 then (0.5, 0.5, 0.5, 0.0)
          else (Real.fromInt x / 23.0, Real.fromInt y / 23.0, Real.fromInt ((x * 3 + y) mod 24) / 23.0, 1.0))
      val qTrans = ImageConvert.quantizeToIndexed8 {maxColors = 32, dither = ImageConvert.FloydSteinberg} transGrad
      val (_, _, _, aCorner) = Image.getRgba8 (qTrans, 0, 0)
      val (_, _, _, aOpaque) = Image.getRgba8 (qTrans, 20, 20)
      val () = check ("transparent pixel stays transparent", aCorner = 0w0)
      val () = check ("opaque pixel stays opaque", aOpaque = 0w255)
      val () = check ("transparent palette <= 32", palSize qTrans <= 32)

      (* 4. Non-RGB input (Gray8) quantizes cleanly to Indexed8 SRgb *)
      val gray = Image.tabulate {
        width = 16, height = 16, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque
      } (fn (x, y) => let val v = Real.fromInt (x + y * 16) / 255.0 in (v, v, v, 1.0) end)
      val qGray = ImageConvert.quantizeToIndexed8 {maxColors = 16, dither = ImageConvert.RoundNearest} gray
      val () = check ("Gray8 -> Indexed8 pal <= 16", palSize qGray <= 16)

      (* 5. maxColors = 1 edge case & invalid maxColors *)
      val q1 = ImageConvert.quantizeToIndexed8 {maxColors = 1, dither = ImageConvert.RoundNearest} grad
      val () = check ("maxColors = 1 produces 1-entry palette", palSize q1 = 1)

      (* 6. Custom Indexed8 palette with transparent entry at non-zero slot 3 *)
      val customPal = Word8Vector.fromList [
        0w0,   0w0,   0w0,   0w255, (* slot 0: opaque black *)
        0w255, 0w0,   0w0,   0w255, (* slot 1: opaque red *)
        0w255, 0w255, 0w255, 0w255, (* slot 2: opaque white *)
        0w0,   0w0,   0w0,   0w0    (* slot 3: transparent *)
      ]
      val twoPx = Image.fromBytes {
        width = 2, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w0, 0w0, 0w0, 0w255,  0w0, 0w0, 0w0, 0w0]
      }
      val () = List.app (fn dith =>
        let
          val mapped = ImageConvert.convertWith {
            layout = Image.Indexed8 customPal,
            colorSpace = Image.SRgb,
            alpha = Image.Unassociated,
            intent = Icc.RelativeColorimetric,
            dither = dith
          } twoPx
          val bs = Image.toCompactBytes mapped
        in
          check ("custom non-zero transparent slot maps opaque black to 0 and transparent to 3",
                 Word8Vector.sub (bs, 0) = 0w0 andalso Word8Vector.sub (bs, 1) = 0w3)
        end) [ImageConvert.RoundNearest, ImageConvert.OrderedBayer4x4, ImageConvert.FloydSteinberg]
    in
      expectError ("maxColors = 0", Image.InvalidPalette, fn () =>
        ImageConvert.quantizeToIndexed8 {maxColors = 0, dither = ImageConvert.RoundNearest} grad);
      expectError ("maxColors = 257", Image.InvalidPalette, fn () =>
        ImageConvert.quantizeToIndexed8 {maxColors = 257, dither = ImageConvert.RoundNearest} grad)
    end

  val tests =
    Test.describe "image/quant"
      [Test.it "ordered-bayer-4x4" testOrderedBayer4x4,
       Test.it "floyd-steinberg-error-diffusion" testFloydSteinbergErrorDiffusion,
       Test.it "quantize-exact-and-median-cut" testQuantizeExactAndMedianCut]
end

structure ImageQuantTestsMain =
  Main (struct val name = "image/quant" val tests = ImageQuantTests.tests end)
val () = ImageQuantTestsMain.main ()
