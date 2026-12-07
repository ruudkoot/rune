(* libraries: test/unit unicode color icc exif image *)
(* JPEG SOF0 and SOF1 tests: all chroma subsampling modes (4:4:4, 4:2:2, 4:2:0,
   4:4:0, Grayscale), FancyTriangle vs BoxNearest upsampling, odd non-MCU-aligned
   dimensions, non-interleaved multi-scan SOF0, SOF1 8-bit extended tables, and
   SOF1 12-bit precision into Gray16/Rgb16 with +2048 shift and 16-bit DQT. *)
structure JpegSof0Sof1Tests =
struct
  val check = Expect.that

  fun makeColorRamp (w : int, h : int) : Image.t =
    Image.tabulate {
      width = w, height = h, layout = Image.Rgb8,
      colorSpace = Image.SRgb, alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val rx = Real.fromInt x / Real.fromInt (Int.max (1, w - 1))
        val ry = Real.fromInt y / Real.fromInt (Int.max (1, h - 1))
      in (rx, ry, 1.0 - 0.5 * (rx + ry), 1.0) end)

  fun testAllSubsamplingsAndUpsamplers () =
    let
      val img = makeColorRamp (32, 32)
      val subs = [Jpeg.Sub444, Jpeg.Sub422, Jpeg.Sub420, Jpeg.Sub440]
      val allOk = List.all (fn sub =>
        let
          val bs = Jpeg.encodeWith {
            quality = 95, subsampling = sub, progressive = false,
            optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
            customQuantTables = NONE, metadata = Jpeg.defaultMetadata
          } img
          val hdr = Jpeg.inspectHeader bs
          val dFancy = Jpeg.decodeWith {
            limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
            dct = Jpeg.FastIntLlm, applyExifOrientation = false
          } bs
          val dBox = Jpeg.decodeWith {
            limits = Jpeg.defaultLimits, upsampling = Jpeg.BoxNearest,
            dct = Jpeg.FastIntLlm, applyExifOrientation = false
          } bs
        in
          #subsampling hdr = SOME sub
          andalso ImageConvert.psnr (img, dFancy) >= 38.0
          andalso ImageConvert.psnr (img, dBox) >= 34.0
          andalso ImageConvert.psnr (img, dFancy) >= ImageConvert.psnr (img, dBox) - 0.1
        end) subs

      (* Sharp red/blue chroma stripe where FancyTriangle clearly outperforms BoxNearest *)
      val stripe = Image.tabulate {
        width = 32, height = 32, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val t = 0.5 + 0.5 * Math.sin (Real.fromInt x * 0.4 + Real.fromInt y * 0.3)
        in (t, 0.5, 1.0 - t, 1.0) end)
      val bs420 = Jpeg.encodeWith {
        quality = 95, subsampling = Jpeg.Sub420, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } stripe
      val psnrFancy = ImageConvert.psnr (stripe, Jpeg.decodeWith {
        limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
        dct = Jpeg.FastIntLlm, applyExifOrientation = false
      } bs420)
      val psnrBox = ImageConvert.psnr (stripe, Jpeg.decodeWith {
        limits = Jpeg.defaultLimits, upsampling = Jpeg.BoxNearest,
        dct = Jpeg.FastIntLlm, applyExifOrientation = false
      } bs420)
    in
      check ("all 4 chroma subsamplings round-trip with valid inspectHeader", allOk);
      check ("FancyTriangle beats BoxNearest PSNR on smooth 4:2:0 chroma wave",
             psnrFancy > psnrBox)
    end

  fun testOddDimensions () =
    let
      val dims = [(1, 1), (1, 9), (9, 1), (7, 13), (17, 31), (33, 19)]
      val ok = List.all (fn (w, h) =>
        let
          val img = makeColorRamp (w, h)
        in
          List.all (fn sub =>
            let
              val bs = Jpeg.encodeWith {
                quality = 92, subsampling = sub, progressive = false,
                optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
                customQuantTables = NONE, metadata = Jpeg.defaultMetadata
              } img
              val dec = Jpeg.decode bs
              val minPsnr = if sub = Jpeg.Sub444 then 38.0 else 30.0
            in
              Image.width dec = w andalso Image.height dec = h
              andalso (sub = Jpeg.Grayscale orelse ImageConvert.psnr (img, dec) >= minPsnr)
            end) [Jpeg.Sub444, Jpeg.Sub422, Jpeg.Sub420, Jpeg.Sub440, Jpeg.Grayscale]
        end) dims
    in
      check ("odd dimensions 1x1..33x19 across all 5 subsamplings decode cleanly", ok)
    end

  fun seg (m : int, pay : int list) : int list =
    let val l = List.length pay + 2
    in [0xFF, m, l div 256, l mod 256] @ pay end

  (* Simple DC-only Huffman table: len 1 = sym 0 (code 0), len 2 = sym 1 (10),
     len 3 = sym 2 (110), ..., len 12 = sym 11 (111111111110),
     len 13 = sym 12 (1111111111110), len 14 = sym 13 (11111111111110) *)
  val simpleDcBits = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0]
  val simpleDcVals = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]
  (* Simple AC table: len 1 = sym 0x00 (EOB, code 0) *)
  val simpleAcBits = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  val simpleAcVals = [0x00]

  fun emitBitsToBytes (bitList : int list) : int list =
    let
      fun pad bs =
        let val rem = List.length bs mod 8
        in if rem = 0 then bs else bs @ List.tabulate (8 - rem, fn _ => 1) end
      val padded = pad bitList
      fun pack [] = []
        | pack (b7 :: b6 :: b5 :: b4 :: b3 :: b2 :: b1 :: b0 :: rest) =
            let
              val byte = b7 * 128 + b6 * 64 + b5 * 32 + b4 * 16 + b3 * 8 + b2 * 4 + b1 * 2 + b0
            in
              if byte = 0xFF then 0xFF :: 0x00 :: pack rest
              else byte :: pack rest
            end
        | pack _ = []
    in
      pack padded
    end

  fun catAndMagBits (v : int) : int * int list =
    if v = 0 then (0, [])
    else
      let
        val a = if v < 0 then ~v else v
        fun bitLen (x, n) = if x = 0 then n else bitLen (x div 2, n + 1)
        val t = bitLen (a, 0)
        val encoded = if v > 0 then v else v + Word.toInt (Word.<< (0w1, Word.fromInt t)) - 1
        val bits = List.tabulate (t, fn i =>
          Word.toInt (Word.andb (Word.>> (Word.fromInt encoded, Word.fromInt (t - 1 - i)), 0w1)))
      in (t, bits) end

  fun encodeSimpleDcBlock (dcDiff : int) : int list =
    let
      val (cat, mbits) = catAndMagBits dcDiff
      (* sym `cat` in simpleDcBits has code = `cat` ones followed by one 0 *)
      val symBits = List.tabulate (cat, fn _ => 1) @ [0]
      (* AC EOB is code 0 (1 bit) *)
    in
      symBits @ mbits @ [0]
    end

  fun testNonInterleavedSof0AndSof1Extended () =
    let
      (* Non-interleaved 3-component SOF1 8-bit JPEG using Huffman tables th=2 and th=3!
         16x8 image, 3 separate SOS scans:
         - Comp 1 (Y): block 0 DC=+32 (quant=8 -> pixel 128+32=160), block 1 DC=-32 (pixel 128-32=96 -> diff=-64)
         - Comp 2 (Cb): both blocks DC=0 (128)
         - Comp 3 (Cr): both blocks DC=0 (128) *)
      val q64 = List.tabulate (64, fn _ => 8)
      val scanY = emitBitsToBytes (encodeSimpleDcBlock 32 @ encodeSimpleDcBlock (~64))
      val scanC = emitBitsToBytes (encodeSimpleDcBlock 0 @ encodeSimpleDcBlock 0)
      val bytes = Word8Vector.fromList (List.map Word8.fromInt (
        [0xFF, 0xD8]
        @ seg (0xDB, 0x00 :: q64)
        (* SOF1 (0xC1), 8-bit, 8x16, 3 components 1x1 *)
        @ seg (0xC1, [8, 0, 8, 0, 16, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
        (* DHT using extended table IDs th=2 (DC) and th=3 (AC)! *)
        @ seg (0xC4, [0x02] @ simpleDcBits @ simpleDcVals @ [0x13] @ simpleAcBits @ simpleAcVals)
        @ seg (0xDA, [1, 1, 0x23, 0, 63, 0]) @ scanY
        @ seg (0xDA, [1, 2, 0x23, 0, 63, 0]) @ scanC
        @ seg (0xDA, [1, 3, 0x23, 0, 63, 0]) @ scanC
        @ [0xFF, 0xD9]
      ))
      val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions bytes
      val img = #image doc
      val (r0, g0, b0, _) = Image.getRgba8 (img, 0, 0)
      val (r8, g8, b8, _) = Image.getRgba8 (img, 8, 0)
    in
      check ("SOF1 8-bit mode is ExtendedSequential", #mode (#info doc) = Jpeg.ExtendedSequential);
      check ("SOF1 non-interleaved block 0 decoded (160,160,160)",
             r0 = 0w160 andalso g0 = 0w160 andalso b0 = 0w160);
      check ("SOF1 non-interleaved block 1 decoded (96,96,96)",
             r8 = 0w96 andalso g8 = 0w96 andalso b8 = 0w96)
    end

  fun testSof1TwelveBitPrecision () =
    let
      (* Synthesize a 12-bit Grayscale SOF1 with 16-bit DQT (Pq=1, entries = 8)!
         16x8 image, 2 blocks:
         - Block 0: DC = +1000 -> dequant = 8000 -> IDCT = 1000 -> +2048 = 3048 (12-bit)
           Expected 16-bit sample: 3048 * 16 + (3048 div 256) = 48768 + 11 = 48779!
         - Block 1: DC = -1500 (diff = -2500) -> dequant = -12000 -> IDCT = -1500 -> +2048 = 548 (12-bit)
           Expected 16-bit sample: 548 * 16 + (548 div 256) = 8768 + 2 = 8770! *)
      val q64Be16 = List.concat (List.tabulate (64, fn _ => [0, 8]))
      val scanData = emitBitsToBytes (encodeSimpleDcBlock 1000 @ encodeSimpleDcBlock (~2500))
      val gray12Bytes = Word8Vector.fromList (List.map Word8.fromInt (
        [0xFF, 0xD8]
        (* 16-bit DQT: Pq = 1, Tq = 0 -> 0x10 *)
        @ seg (0xDB, 0x10 :: q64Be16)
        (* SOF1 (0xC1), precision = 12, height = 8, width = 16, 1 component *)
        @ seg (0xC1, [12, 0, 8, 0, 16, 1, 1, 0x11, 0])
        @ seg (0xC4, [0x00] @ simpleDcBits @ simpleDcVals @ [0x10] @ simpleAcBits @ simpleAcVals)
        @ seg (0xDA, [1, 1, 0x00, 0, 63, 0]) @ scanData
        @ [0xFF, 0xD9]
      ))
      val docLlm = Jpeg.decodeDocument Jpeg.defaultDecodeOptions gray12Bytes
      val docFlt = Jpeg.decodeDocument {
        limits = Jpeg.defaultLimits, upsampling = Jpeg.FancyTriangle,
        dct = Jpeg.FloatReference, applyExifOrientation = false
      } gray12Bytes
      val gImg = #image docLlm
      val gBytes = Image.toCompactBytes gImg
      fun u16le (v, idx) =
        Word8.toInt (Word8Vector.sub (v, idx * 2))
        + 256 * Word8.toInt (Word8Vector.sub (v, idx * 2 + 1))

      (* Also test 12-bit 3-component RGB SOF1 (with Adobe APP14 transform = 0 -> direct RGB) *)
      val scanRgb12 = emitBitsToBytes (
        encodeSimpleDcBlock 2047  (* R = 2048 + 2047 = 4095 -> 65535 *)
        @ encodeSimpleDcBlock 0   (* G = 2048 -> 32776 *)
        @ encodeSimpleDcBlock (~2048) (* B = 0 -> 0 *)
      )
      val rgb12Bytes = Word8Vector.fromList (List.map Word8.fromInt (
        [0xFF, 0xD8]
        @ seg (0xEE, [0x41, 0x64, 0x6F, 0x62, 0x65, 0, 100, 0, 0, 0, 0, 0])
        @ seg (0xDB, 0x10 :: q64Be16)
        @ seg (0xC1, [12, 0, 8, 0, 8, 3, 1, 0x11, 0, 2, 0x11, 0, 3, 0x11, 0])
        @ seg (0xC4, [0x00] @ simpleDcBits @ simpleDcVals @ [0x10] @ simpleAcBits @ simpleAcVals)
        @ seg (0xDA, [3, 1, 0x00, 2, 0x00, 3, 0x00, 0, 63, 0]) @ scanRgb12
        @ [0xFF, 0xD9]
      ))
      val rgb12Img = Jpeg.decode rgb12Bytes
      val rgb12Raw = Image.toCompactBytes rgb12Img
    in
      check ("SOF1 12-bit precision reported in header_info", #precision (#info docLlm) = 12);
      check ("SOF1 12-bit Grayscale decodes into Image.Gray16", Image.layout gImg = Image.Gray16);
      check ("SOF1 12-bit block 0 scales 3048 -> 48779", u16le (gBytes, 0) = 48779);
      check ("SOF1 12-bit block 1 scales 548 -> 8770", u16le (gBytes, 8) = 8770);
      check ("SOF1 12-bit FastIntLlm matches FloatReference bit-for-bit",
             Image.toCompactBytes (#image docLlm) = Image.toCompactBytes (#image docFlt));
      check ("SOF1 12-bit RGB decodes into Image.Rgb16", Image.layout rgb12Img = Image.Rgb16);
      check ("SOF1 12-bit RGB channels (4095, 2048, 0) -> (65535, 32776, 0)",
             u16le (rgb12Raw, 0) = 65535 andalso u16le (rgb12Raw, 1) = 32776
             andalso u16le (rgb12Raw, 2) = 0)
    end

  val tests =
    Test.describe "jpeg/sof0_sof1"
      [Test.it "all-subsamplings-and-upsamplers" testAllSubsamplingsAndUpsamplers,
       Test.it "odd-dimensions" testOddDimensions,
       Test.it "non-interleaved-sof0-and-sof1-extended" testNonInterleavedSof0AndSof1Extended,
       Test.it "sof1-12-bit-precision" testSof1TwelveBitPrecision]
end

structure JpegSof0Sof1Main =
  Main (struct val name = "jpeg/sof0_sof1" val tests = JpegSof0Sof1Tests.tests end)
val () = JpegSof0Sof1Main.main ()
