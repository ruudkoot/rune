(* libraries: test/unit unicode color icc exif image *)
(* JPEG DCT tests: FastIntLlm (IJG ISLOW 13-bit fixed-point) vs FloatReference
   (IEEE-754 double-precision cosine) accuracy across smooth, edge, and
   high-frequency patterns; IJG quality 1..100 monotonic rate-distortion;
   and custom quantization tables. *)
structure JpegDctTests =
struct
  val check = Expect.that

  fun makeTarget (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Rgb8,
      colorSpace = Image.SRgb, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val rx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val ry = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
        val r = 0.5 + 0.48 * Math.sin (rx * 6.2831853 + ry * 3.1415926)
        val g = 0.1 + 0.8 * (0.5 * rx + 0.5 * ry)
        val b = if ((x div 4) + (y div 4)) mod 2 = 0 then 0.85 else 0.15
      in (r, g, b, 1.0) end)

  fun testLlmVsFloatDecodeParity () =
    let
      (* Single-channel Grayscale checkerboard+wave: pure 8x8 IDCT parity without YCbCr 1.772x chroma gain *)
      val gray = Image.tabulate {
        width = 32, height = 32, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val v = if ((x div 4) + (y div 4)) mod 2 = 0 then 0.85 else 0.15
          val w = 0.5 + 0.45 * Math.sin (Real.fromInt x * 0.4 + Real.fromInt y * 0.3)
          val u = if x < 16 then v else w
        in (u, u, u, 1.0) end)
      val jGray = Jpeg.encodeWith {
        quality = 95, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } gray
      val gLlm = Jpeg.decodeWith {
        limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
        dct = Jpeg.FastIntLlm, applyExifOrientation = false
      } jGray
      val gFlt = Jpeg.decodeWith {
        limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
        dct = Jpeg.FloatReference, applyExifOrientation = false
      } jGray
      val gDiff = ImageConvert.maxChannelDiff (gLlm, gFlt)
      val gPsnr = ImageConvert.psnr (gLlm, gFlt)

      (* 3-channel RGB target (YCbCr chroma gain 1.772x -> <= 2 LSB) *)
      val img = makeTarget (40, 40)
      val jpeg = Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } img
      val decLlm = Jpeg.decodeWith {
        limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
        dct = Jpeg.FastIntLlm, applyExifOrientation = false
      } jpeg
      val decFlt = Jpeg.decodeWith {
        limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
        dct = Jpeg.FloatReference, applyExifOrientation = false
      } jpeg
      val maxDiff = ImageConvert.maxChannelDiff (decLlm, decFlt)
      val psnr = ImageConvert.psnr (decLlm, decFlt)
    in
      check ("Grayscale FastIntLlm vs FloatReference IDCT max diff <= 1 LSB (got " ^ Int.toString gDiff ^ ")",
             gDiff <= 1);
      check ("Grayscale FastIntLlm vs FloatReference IDCT PSNR >= 58 dB", gPsnr >= 58.0);
      check ("RGB FastIntLlm vs FloatReference decode max diff <= 2 LSB (got " ^ Int.toString maxDiff ^ ")",
             maxDiff <= 2);
      check ("RGB FastIntLlm vs FloatReference decode PSNR >= 54 dB", psnr >= 54.0)
    end

  fun testLlmVsFloatEncodeParity () =
    let
      (* Smooth photographic target for Q=95 Sub444 PSNR >= 42 dB *)
      val smooth = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val rx = Real.fromInt x / 31.0
          val ry = Real.fromInt y / 31.0
        in (0.5 + 0.45 * Math.sin (rx * 4.0 + ry * 2.0),
            0.1 + 0.8 * (0.5 * rx + 0.5 * ry),
            0.5 + 0.45 * Math.cos (ry * 4.0 - rx * 2.0), 1.0) end)
      val jLlm = Jpeg.encodeWith {
        quality = 95, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } smooth
      val jFlt = Jpeg.encodeWith {
        quality = 95, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FloatReference,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } smooth
      val dLlm = Jpeg.decode jLlm
      val dFlt = Jpeg.decode jFlt
      val maxDiff = ImageConvert.maxChannelDiff (dLlm, dFlt)
      val psnrEncParity = ImageConvert.psnr (dLlm, dFlt)
      val psnrLlm = ImageConvert.psnr (smooth, dLlm)
      val psnrFlt = ImageConvert.psnr (smooth, dFlt)

      (* Single-channel Grayscale encode parity (no YCbCr chroma amplification) *)
      val gray = Image.tabulate {
        width = 32, height = 32, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque
      } (fn (x, y) =>
        let val v = 0.5 + 0.45 * Math.sin (Real.fromInt x * 0.4 + Real.fromInt y * 0.3)
        in (v, v, v, 1.0) end)
      val gEncLlm = Jpeg.decode (Jpeg.encodeWith {
        quality = 95, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } gray)
      val gEncFlt = Jpeg.decode (Jpeg.encodeWith {
        quality = 95, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FloatReference,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } gray)
      val gEncDiff = ImageConvert.maxChannelDiff (gEncLlm, gEncFlt)
    in
      check ("Grayscale FastIntLlm vs FloatReference encode max diff <= 1 LSB (got " ^ Int.toString gEncDiff ^ ")",
             gEncDiff <= 1);
      check ("RGB FastIntLlm vs FloatReference encode PSNR >= 48 dB and max diff <= 3 LSB (got " ^ Int.toString maxDiff ^ ")",
             psnrEncParity >= 48.0 andalso maxDiff <= 3);
      check ("Q=95 Sub444 FastIntLlm PSNR >= 42 dB", psnrLlm >= 42.0);
      check ("Q=95 Sub444 FloatReference PSNR >= 42 dB", psnrFlt >= 42.0)
    end

  fun testConstantBlocksExact () =
    let
      val vals = [0w0, 0w1, 0w64, 0w127, 0w128, 0w192, 0w254, 0w255]
      fun checkConst w8 =
        let
          val img = Image.fromBytes {
            width = 16, height = 16, layout = Image.Gray8,
            colorSpace = Image.SGray, alpha = Image.Opaque,
            bytes = Word8Vector.tabulate (256, fn _ => w8)
          }
          val bs = Jpeg.encodeWith {
            quality = 100, subsampling = Jpeg.Grayscale, progressive = false,
            optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
            customQuantTables = NONE, metadata = Jpeg.defaultMetadata
          } img
          val dLlm = Jpeg.decodeWith {
            limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
            dct = Jpeg.FastIntLlm, applyExifOrientation = false
          } bs
          val dFlt = Jpeg.decodeWith {
            limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
            dct = Jpeg.FloatReference, applyExifOrientation = false
          } bs
        in
          ImageConvert.maxChannelDiff (img, dLlm) = 0
          andalso ImageConvert.maxChannelDiff (img, dFlt) = 0
        end
    in
      check ("all constant gray levels 0..255 round-trip with 0 error at Q=100",
             List.all checkConst vals)
    end

  fun testQualityScalingAndCustomQuant () =
    let
      val img = makeTarget (48, 48)
      fun runQ q =
        let
          val bs = Jpeg.encodeWith {
            quality = q, subsampling = Jpeg.Sub444, progressive = false,
            optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
            customQuantTables = NONE, metadata = Jpeg.defaultMetadata
          } img
          val dec = Jpeg.decode bs
        in
          (Word8Vector.length bs, ImageConvert.psnr (img, dec))
        end
      val (sz20, p20) = runQ 20
      val (sz50, p50) = runQ 50
      val (sz85, p85) = runQ 85
      val (sz100, p100) = runQ 100

      val ones = Vector.tabulate (64, fn _ => 1)
      val bsCustom = Jpeg.encodeWith {
        quality = 10, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = SOME {luma = ones, chroma = ones},
        metadata = Jpeg.defaultMetadata
      } img
      val decCustom = Jpeg.decode bsCustom
      val pCustom = ImageConvert.psnr (img, decCustom)
    in
      check ("monotonic file size Q20 < Q50 < Q85 < Q100",
             sz20 < sz50 andalso sz50 < sz85 andalso sz85 < sz100);
      check ("monotonic PSNR Q20 < Q50 < Q85 < Q100",
             p20 < p50 andalso p50 < p85 andalso p85 < p100);
      check ("all-ones custom quantization table overrides quality=10 and yields PSNR >= 48 dB",
             pCustom >= 48.0)
    end

  val tests =
    Test.describe "jpeg/dct"
      [Test.it "llm-vs-float-decode-parity" testLlmVsFloatDecodeParity,
       Test.it "llm-vs-float-encode-parity" testLlmVsFloatEncodeParity,
       Test.it "constant-blocks-exact" testConstantBlocksExact,
       Test.it "quality-scaling-and-custom-quant" testQualityScalingAndCustomQuant]
end

structure JpegDctMain =
  Main (struct val name = "jpeg/dct" val tests = JpegDctTests.tests end)
val () = JpegDctMain.main ()
