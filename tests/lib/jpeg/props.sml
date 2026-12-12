(* libraries: test/unit test/property random unicode color icc exif image *)
(* JPEG M7-M8 QuickCheck property laws:
   1. Progressive SOF2 equals Baseline SOF0 bit-for-bit across random
      dimensions, qualities, subsamplings, restart intervals, and Huffman modes.
   2. Q=95 Sub444 achieves PSNR >= 40 dB on smooth random gradients.
   3. FastIntLlm vs FloatReference decode agrees within <= 2 LSB.
   4. inspectHeader agrees with decodeDocument header_info across random encodings. *)
structure JpegPropsTests =
struct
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

  fun subOfInt i =
    case i mod 5 of
      0 => Jpeg.Sub444
    | 1 => Jpeg.Sub422
    | 2 => Jpeg.Sub420
    | 3 => Jpeg.Sub440
    | _ => Jpeg.Grayscale

  fun makeRandomRgb (w : int, h : int, seed : int) : Image.t =
    let
      val bytes = Word8Vector.tabulate (w * h * 3, fn i =>
        Word8.fromInt ((i * 53 + seed * 97 + (i div 3) * 17) mod 256))
    in
      Image.fromBytes {
        width = w, height = h, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = bytes
      }
    end

  fun makeSmoothRgb (w : int, h : int, seed : int) : Image.t =
    let
      val ph = Real.fromInt (seed mod 100) * 0.0628
      val baseR = Real.fromInt ((seed * 13) mod 128) / 255.0
      val baseG = Real.fromInt ((seed * 29) mod 128) / 255.0
      val baseB = Real.fromInt ((seed * 47) mod 128) / 255.0
    in
      Image.tabulate {
        width = w, height = h, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val fx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
          val fy = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
          val r = baseR + 0.45 * (0.5 + 0.5 * Math.sin (fx * 2.5 + ph))
          val g = baseG + 0.45 * (0.5 + 0.5 * Math.cos (fy * 2.5 - ph))
          val b = baseB + 0.45 * (0.5 * fx + 0.5 * fy)
        in (r, g, b, 1.0) end)
    end

  fun gen4 (a, b, c, d) =
    Gen.map (fn ((x, y), (z, w)) => (x, y, z, w)) (Gen.pair (Gen.pair (a, b), Gen.pair (c, d)))

  fun lawProgressiveEqualsBaseline () =
    let
      val gen = gen4 (Gen.intRange (1, 25), Gen.intRange (1, 25),
                      Gen.intRange (25, 100), Gen.intRange (0, 999))
      fun show (w, h, q, s) =
        Int.toString w ^ "x" ^ Int.toString h ^ " Q=" ^ Int.toString q ^ " s=" ^ Int.toString s
    in
      runProp ("progressive-equals-baseline-bit-exact", 60,
        Prop.forAllGen (gen, show) (fn (w, h, q, s) =>
          let
            val img = makeRandomRgb (w, h, s)
            val sub = subOfInt s
            val optH = (s mod 2 = 0)
            val rst = case (s div 2) mod 3 of 0 => 0 | 1 => 1 | _ => 3
            val b0 = Jpeg.encodeWith {
              quality = q, subsampling = sub, progressive = false,
              optimizeHuffman = optH, restartInterval = rst, dct = Jpeg.FastIntLlm,
              customQuantTables = NONE, metadata = Jpeg.defaultMetadata
            } img
            val b2 = Jpeg.encodeWith {
              quality = q, subsampling = sub, progressive = true,
              optimizeHuffman = optH, restartInterval = rst, dct = Jpeg.FastIntLlm,
              customQuantTables = NONE, metadata = Jpeg.defaultMetadata
            } img
            val d0 = Jpeg.decode b0
            val d2 = Jpeg.decode b2
          in
            Prop.holds (
              Image.width d0 = w andalso Image.height d0 = h
              andalso Image.toCompactBytes d0 = Image.toCompactBytes d2)
          end))
    end

  fun lawHighQualitySmoothPsnr () =
    let
      val gen = Gen.triple (Gen.intRange (4, 29), Gen.intRange (4, 29), Gen.intRange (0, 500))
      fun show (w, h, s) = Int.toString w ^ "x" ^ Int.toString h ^ " s=" ^ Int.toString s
    in
      runProp ("q95-sub444-smooth-psnr-ge-40db", 40,
        Prop.forAllGen (gen, show) (fn (w, h, s) =>
          let
            val img = makeSmoothRgb (w, h, s)
            val prog = (s mod 2 = 1)
            val bs = Jpeg.encodeWith {
              quality = 95, subsampling = Jpeg.Sub444, progressive = prog,
              optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
              customQuantTables = NONE, metadata = Jpeg.defaultMetadata
            } img
            val dec = Jpeg.decode bs
          in
            Prop.holds (ImageConvert.psnr (img, dec) >= 40.0)
          end))
    end

  fun lawLlmVsFloatAndInspectParity () =
    let
      val gen = Gen.triple (Gen.intRange (1, 20), Gen.intRange (1, 20), Gen.intRange (0, 500))
      fun show (w, h, s) = Int.toString w ^ "x" ^ Int.toString h ^ " s=" ^ Int.toString s
    in
      runProp ("llm-vs-float-and-inspect-header-parity", 40,
        Prop.forAllGen (gen, show) (fn (w, h, s) =>
          let
            val img = makeRandomRgb (w, h, s)
            val sub = subOfInt s
            val prog = (s mod 2 = 0)
            val bs = Jpeg.encodeWith {
              quality = 90, subsampling = sub, progressive = prog,
              optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
              customQuantTables = NONE, metadata = Jpeg.defaultMetadata
            } img
            val hdr = Jpeg.inspectHeader bs
            val docLlm = Jpeg.decodeDocument {
              limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
              dct = Jpeg.FastIntLlm, applyExifOrientation = false
            } bs
            val dFlt = Jpeg.decodeWith {
              limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
              dct = Jpeg.FloatReference, applyExifOrientation = false
            } bs
            val info = #info docLlm
          in
            Prop.holds (
              #width hdr = #width info andalso #height hdr = #height info
              andalso #precision hdr = #precision info
              andalso #components hdr = #components info
              andalso #mode hdr = #mode info
              andalso #subsampling hdr = #subsampling info
              andalso ImageConvert.maxChannelDiff (#image docLlm, dFlt) <= 2)
          end))
    end

  val tests =
    Test.describe "jpeg/props"
      [Test.it "law-progressive-equals-baseline" lawProgressiveEqualsBaseline,
       Test.it "law-high-quality-smooth-psnr" lawHighQualitySmoothPsnr,
       Test.it "law-llm-vs-float-and-inspect-parity" lawLlmVsFloatAndInspectParity]
end

structure JpegPropsMain =
  Main (struct val name = "jpeg/props" val tests = JpegPropsTests.tests end)
val () = JpegPropsMain.main ()
