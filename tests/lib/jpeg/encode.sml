(* libraries: test/unit unicode color icc exif image *)
(* JPEG encoder tests: all 14 Image.pixel_layouts (native Gray8/Rgb8/Cmyk8 and
   automatic ImageConvert normalization for Rgba8, Bgra8, Indexed8, 16-bit, and
   Float32x4/Float64x4), strided subimage views, and FloatReference encoding. *)
structure JpegEncodeTests =
struct
  val check = Expect.that

  val samplePal : Word8Vector.vector =
    Word8Vector.fromList [
      0w20,  0w40,  0w60,  0w255,
      0w220, 0w60,  0w40,  0w255,
      0w40,  0w200, 0w80,  0w255,
      0w60,  0w80,  0w230, 0w255
    ]

  fun testAll14PixelLayoutsEncode () =
    let
      val w = 16
      val h = 16
      fun mk (lay, cs, alpha) =
        Image.tabulate {width = w, height = h, layout = lay, colorSpace = cs, alpha = alpha}
          (fn (x, y) =>
            let
              val fx = Real.fromInt x / 15.0
              val fy = Real.fromInt y / 15.0
            in (fx, fy, 1.0 - 0.5 * fx, 1.0) end)

      val indexed = Image.fromBytes {
        width = w, height = h, layout = Image.Indexed8 samplePal,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (w * h, fn i => Word8.fromInt (i mod 4))
      }

      val cases : (string * Image.t * Image.pixel_layout) list = [
        ("Gray8",       mk (Image.Gray8, Image.SGray, Image.Opaque), Image.Gray8),
        ("GrayAlpha8",  mk (Image.GrayAlpha8, Image.SGray, Image.Unassociated), Image.Gray8),
        ("Rgb8",        mk (Image.Rgb8, Image.SRgb, Image.Opaque), Image.Rgb8),
        ("Rgba8",       mk (Image.Rgba8, Image.SRgb, Image.Unassociated), Image.Rgb8),
        ("Bgra8",       mk (Image.Bgra8, Image.SRgb, Image.Unassociated), Image.Rgb8),
        ("Cmyk8",       mk (Image.Cmyk8, Image.DeviceCmyk, Image.Opaque), Image.Cmyk8),
        ("Indexed8",    indexed, Image.Rgb8),
        ("Gray16",      mk (Image.Gray16, Image.SGray, Image.Opaque), Image.Gray8),
        ("GrayAlpha16", mk (Image.GrayAlpha16, Image.SGray, Image.Unassociated), Image.Gray8),
        ("Rgb16",       mk (Image.Rgb16, Image.SRgb, Image.Opaque), Image.Rgb8),
        ("Rgba16",      mk (Image.Rgba16, Image.SRgb, Image.Unassociated), Image.Rgb8),
        ("Cmyk16",      mk (Image.Cmyk16, Image.DeviceCmyk, Image.Opaque), Image.Cmyk8),
        ("Float32x4",   mk (Image.Float32x4, Image.LinearSRgb, Image.Unassociated), Image.Rgb8),
        ("Float64x4",   mk (Image.Float64x4, Image.Oklab, Image.Unassociated), Image.Rgb8)
      ]
    in
      List.app (fn (name, img, expectLay) =>
        let
          val bs = Jpeg.encode img
          val dec = Jpeg.decode bs
        in
          check ("encode+decode " ^ name ^ " preserves 16x16 and expected output layout",
                 Image.width dec = w andalso Image.height dec = h
                 andalso Image.layout dec = expectLay)
        end) cases
    end

  fun testStridedSubimageEncode () =
    let
      val big = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x / 31.0, Real.fromInt y / 31.0, 0.5, 1.0))
      val r = {x = 5, y = 7, width = 13, height = 11}
      val view = Image.subimage (big, r)
      val cropped = Image.crop (big, r)
      val bView = Jpeg.encode view
      val bCrop = Jpeg.encode cropped
    in
      check ("strided O(1) subimage encodes byte-for-byte identically to compact crop",
             bView = bCrop)
    end

  fun testRgbToGrayscaleAndFloatEncoder () =
    let
      val rgb = Image.tabulate {
        width = 24, height = 16, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x / 23.0, Real.fromInt y / 15.0, 0.3, 1.0))
      val bsGray = Jpeg.encodeWith {
        quality = 90, subsampling = Jpeg.Grayscale, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FloatReference,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } rgb
      val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions bsGray
      val bsProgFloat = Jpeg.encodeWith {
        quality = 92, subsampling = Jpeg.Sub422, progressive = true,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FloatReference,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } rgb
      val decProgFloat = Jpeg.decode bsProgFloat
    in
      check ("subsampling = Grayscale converts Rgb8 to 1-comp Gray8",
             #components (#info doc) = 1 andalso Image.layout (#image doc) = Image.Gray8);
      check ("FloatReference progressive Sub422 round-trips with PSNR >= 38 dB",
             ImageConvert.psnr (rgb, decProgFloat) >= 38.0)
    end

  val tests =
    Test.describe "jpeg/encode"
      [Test.it "all-14-pixel-layouts-encode" testAll14PixelLayoutsEncode,
       Test.it "strided-subimage-encode" testStridedSubimageEncode,
       Test.it "rgb-to-grayscale-and-float-encoder" testRgbToGrayscaleAndFloatEncoder]
end

structure JpegEncodeMain =
  Main (struct val name = "jpeg/encode" val tests = JpegEncodeTests.tests end)
val () = JpegEncodeMain.main ()
