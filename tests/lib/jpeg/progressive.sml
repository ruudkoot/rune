(* libraries: test/unit unicode color icc exif image *)
(* JPEG SOF2 Progressive tests: multi-scan spectral selection and successive
   approximation (DC initial/refinement, AC initial/refinement, multi-block
   EOBn, ZRL interleaved with nonzeros), odd non-MCU-aligned dimensions, DRI
   restarts, optimal vs standard Huffman, and bit-exact Baseline == Progressive
   identity. *)
structure JpegProgressiveTests =
struct
  val check = Expect.that

  fun makeRichRgb (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Rgb8,
      colorSpace = Image.SRgb, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val rx = Real.fromInt x
        val ry = Real.fromInt y
        val r = 0.5 + 0.45 * Math.sin (rx * 0.31 + ry * 0.17)
        val g = 0.5 + 0.45 * Math.cos (rx * 0.19 - ry * 0.27)
        val b = if ((x div 5) + (y div 7)) mod 2 = 0 then 0.88 else 0.12
      in (r, g, b, 1.0) end)

  fun testProgressiveMatchesBaselineExactly () =
    let
      val img = makeRichRgb (43, 37)
      val subs = [Jpeg.Sub444, Jpeg.Sub422, Jpeg.Sub420, Jpeg.Sub440, Jpeg.Grayscale]
      val okAll = List.all (fn sub =>
        List.all (fn optHuff =>
          List.all (fn rst =>
            let
              val baseBytes = Jpeg.encodeWith {
                quality = 88, subsampling = sub, progressive = false,
                optimizeHuffman = optHuff, restartInterval = rst, dct = Jpeg.FastIntLlm,
                customQuantTables = NONE, metadata = Jpeg.defaultMetadata
              } img
              val progBytes = Jpeg.encodeWith {
                quality = 88, subsampling = sub, progressive = true,
                optimizeHuffman = optHuff, restartInterval = rst, dct = Jpeg.FastIntLlm,
                customQuantTables = NONE, metadata = Jpeg.defaultMetadata
              } img
              val hdr = Jpeg.inspectHeader progBytes
              val dBase = Jpeg.decode baseBytes
              val dProg = Jpeg.decode progBytes
            in
              #mode hdr = Jpeg.Progressive
              andalso Image.toCompactBytes dBase = Image.toCompactBytes dProg
            end) [0, 3]) [true, false]) subs
    in
      check ("SOF2 Progressive equals SOF0 Baseline bit-for-bit across all subsamplings, optHuff, and DRI",
             okAll)
    end

  fun testOddDimensionsProgressive () =
    let
      val dims = [(1, 1), (1, 17), (17, 1), (7, 13), (9, 9), (17, 31), (25, 19)]
      val ok = List.all (fn (w, h) =>
        let val img = makeRichRgb (w, h)
        in
          List.all (fn sub =>
            let
              val b0 = Jpeg.encodeWith {
                quality = 90, subsampling = sub, progressive = false,
                optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
                customQuantTables = NONE, metadata = Jpeg.defaultMetadata
              } img
              val b2 = Jpeg.encodeWith {
                quality = 90, subsampling = sub, progressive = true,
                optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
                customQuantTables = NONE, metadata = Jpeg.defaultMetadata
              } img
            in
              Image.toCompactBytes (Jpeg.decode b0) = Image.toCompactBytes (Jpeg.decode b2)
            end) [Jpeg.Sub444, Jpeg.Sub422, Jpeg.Sub420, Jpeg.Sub440]
        end) dims
    in
      check ("odd non-MCU-aligned dimensions 1x1..25x19 progressive == baseline bit-for-bit", ok)
    end

  fun testProgressiveCmyk () =
    let
      val cmyk = Image.tabulate {
        width = 23, height = 19, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val fx = Real.fromInt x / 22.0
          val fy = Real.fromInt y / 18.0
        in (fx, fy, 1.0 - fx, 0.25 * fy) end)
      val b0 = Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub420, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } cmyk
      val b2 = Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub420, progressive = true,
        optimizeHuffman = true, restartInterval = 2, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } cmyk
      val d0 = Jpeg.decode b0
      val d2 = Jpeg.decode b2
    in
      check ("progressive 4-component YCCK matches baseline bit-for-bit",
             Image.layout d2 = Image.Cmyk8
             andalso Image.toCompactBytes d0 = Image.toCompactBytes d2)
    end

  (* Exercise AC refinement ZRL interleaved with previously-nonzero coeffs AND
     negative DC refinement AND multi-block EOBn via a targeted sparse block image! *)
  fun testSparseHighFreqRefinementAndNegativeDc () =
    let
      (* Create a 64x32 grayscale image containing:
         - dark regions (negative DC coefficients, exercising two's-complement DC refinement!)
         - flat blocks (triggering long multi-block EOBn runs in AC initial & AC refinement!)
         - sharp high-frequency impulses (triggering ZRL 0xF0 interleaved with nonzeros in AC refinement!) *)
      val img = Image.tabulate {
        width = 64, height = 32, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val bx = x div 8
          val by = y div 8
          val g =
            if bx < 2 then 0.05 (* dark negative DC, flat AC -> EOBn *)
            else if bx < 4 then 0.50 (* neutral flat AC -> long EOBn run *)
            else if (x + y) mod 2 = 0 then 0.98 else 0.02 (* extreme high-freq AC -> ZRL + refinement *)
          val g2 = if by = 3 andalso bx = 5 andalso (x mod 8 = 7) andalso (y mod 8 = 7) then 0.99 else g
        in (g2, g2, g2, 1.0) end)
      val b0 = Jpeg.encodeWith {
        quality = 100, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } img
      val b2Opt = Jpeg.encodeWith {
        quality = 100, subsampling = Jpeg.Grayscale, progressive = true,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } img
      val b2Std = Jpeg.encodeWith {
        quality = 100, subsampling = Jpeg.Grayscale, progressive = true,
        optimizeHuffman = false, restartInterval = 5, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } img
      val d0 = Jpeg.decode b0
      val d2Opt = Jpeg.decode b2Opt
      val d2Std = Jpeg.decode b2Std
    in
      check ("Q=100 dark+flat+impulse progressive optHuff matches baseline bit-for-bit",
             Image.toCompactBytes d0 = Image.toCompactBytes d2Opt);
      check ("Q=100 dark+flat+impulse progressive stdHuff+DRI matches baseline bit-for-bit",
             Image.toCompactBytes d0 = Image.toCompactBytes d2Std);
      check ("Q=100 progressive recovers extreme image with PSNR >= 50 dB",
             ImageConvert.psnr (img, d2Opt) >= 50.0)
    end

  val tests =
    Test.describe "jpeg/progressive"
      [Test.it "progressive-matches-baseline-exactly" testProgressiveMatchesBaselineExactly,
       Test.it "odd-dimensions-progressive" testOddDimensionsProgressive,
       Test.it "progressive-cmyk" testProgressiveCmyk,
       Test.it "sparse-high-freq-refinement-and-negative-dc" testSparseHighFreqRefinementAndNegativeDc]
end

structure JpegProgressiveMain =
  Main (struct val name = "jpeg/progressive" val tests = JpegProgressiveTests.tests end)
val () = JpegProgressiveMain.main ()
