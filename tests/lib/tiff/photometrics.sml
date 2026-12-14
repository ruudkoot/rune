(* libraries: test/unit unicode compress color icc exif image jpeg *)
(* TIFF PhotometricInterpretation (0 WhiteIsZero, 1 BlackIsZero, 2 RGB,
   3 PaletteColor, 5 CMYK, 6 YCbCr, 8 CIELab, 9 ICCLab), ExtraSamples alpha
   (Associated/Premultiplied vs. Unassociated), and 1/2/4/8/16/32-bit int +
   32/64-bit IEEE float sample formats. *)
structure TiffPhotometricsTests =
struct
  val check = Expect.that

  fun u16le n = [Word8.fromInt (n mod 256), Word8.fromInt ((n div 256) mod 256)]
  fun u32le n = [
    Word8.fromInt (n mod 256),
    Word8.fromInt ((n div 256) mod 256),
    Word8.fromInt ((n div 65536) mod 256),
    Word8.fromInt ((n div 16777216) mod 256)
  ]

  (* Generic Classic Little-Endian single-strip TIFF builder for crafted photometric tests *)
  fun buildCraftedTiff (extraTags : (int * int * int * Word8Vector.vector) list,
                        strip : Word8Vector.vector) : Word8Vector.vector =
    let
      (* Sort by tag *)
      fun insert (e as (t, _, _, _), []) = [e]
        | insert (e as (t, _, _, _), (x as (tx, _, _, _)) :: xs) =
            if t < tx then e :: x :: xs
            else if t = tx then e :: xs
            else x :: insert (e, xs)
      val sorted = List.foldl insert [] extraTags
      (* Add StripOffsets (273) and StripByteCounts (279) *)
      val sLen = Word8Vector.length strip
      val withCnt = insert ((279, 4, 1, Word8Vector.fromList (u32le sLen)), sorted)
      val withDummyOff = insert ((273, 4, 1, Word8Vector.fromList (u32le 0)), withCnt)
      val nTags = List.length withDummyOff
      val ifdSize = 2 + nTags * 12 + 4
      val oolStart = 8 + ifdSize
      fun calcOol ([], cur, acc) = (cur, List.rev acc)
        | calcOol ((tg, ft, cnt, bv) :: rest, cur, acc) =
            let val bl = Word8Vector.length bv
            in
              if bl <= 4 then calcOol (rest, cur, (tg, ft, cnt, bv, NONE) :: acc)
              else
                let val pad = bl + (bl mod 2)
                in calcOol (rest, cur + pad, (tg, ft, cnt, bv, SOME cur) :: acc) end
            end
      val (stripOff, laid) = calcOol (withDummyOff, oolStart, [])
      val laidFinal = List.map (fn (tg, ft, cnt, bv, offOpt) =>
        if tg = 273 then (tg, ft, cnt, Word8Vector.fromList (u32le stripOff), NONE)
        else (tg, ft, cnt, bv, offOpt)) laid
      fun emitEntry (tg, ft, cnt, bv, offOpt) =
        let
          val slot =
            case offOpt of
              SOME oOff => Word8Vector.fromList (u32le oOff)
            | NONE =>
                Word8Vector.tabulate (4, fn k =>
                  if k < Word8Vector.length bv then Word8Vector.sub (bv, k) else 0w0)
        in
          Word8Vector.concat [Word8Vector.fromList (u16le tg @ u16le ft @ u32le cnt), slot]
        end
      val oolChunks =
        List.mapPartial (fn (_, _, _, bv, offOpt) =>
          case offOpt of
            NONE => NONE
          | SOME _ =>
              if Word8Vector.length bv mod 2 = 1 then
                SOME (Word8Vector.concat [bv, Word8Vector.fromList [0w0]])
              else SOME bv) laidFinal
      val header = Word8Vector.fromList ([0wx49, 0wx49] @ u16le 42 @ u32le 8 @ u16le nTags)
    in
      Word8Vector.concat (
        [header]
        @ List.map emitEntry laidFinal
        @ [Word8Vector.fromList (u32le 0)]
        @ oolChunks
        @ [strip])
    end

  fun tagShort (t, xs) = (t, 3, List.length xs, Word8Vector.fromList (List.concat (List.map u16le xs)))
  fun tagLong (t, xs) = (t, 4, List.length xs, Word8Vector.fromList (List.concat (List.map u32le xs)))

  fun testWhiteIsZeroAndSubByteDepths () =
    let
      (* 4x1 2-bit WhiteIsZero: values [0, 1, 2, 3] packed as 00_01_10_11 = 0x1B
         Inverted WhiteIsZero -> [255, 170, 85, 0] *)
      val tif2 = buildCraftedTiff (
        [tagLong (256, [4]), tagLong (257, [1]), tagShort (258, [2]),
         tagShort (259, [1]), tagShort (262, [0]), tagShort (277, [1]),
         tagLong (278, [1])],
        Word8Vector.fromList [0wx1B])
      val im2 = Tiff.decode tif2

      (* 4x1 4-bit BlackIsZero: values [0, 5, 10, 15] -> 0x05, 0xAF -> [0, 85, 170, 255] *)
      val tif4 = buildCraftedTiff (
        [tagLong (256, [4]), tagLong (257, [1]), tagShort (258, [4]),
         tagShort (259, [1]), tagShort (262, [1]), tagShort (277, [1]),
         tagLong (278, [1])],
        Word8Vector.fromList [0wx05, 0wxAF])
      val im4 = Tiff.decode tif4

      (* 2x1 8-bit WhiteIsZero + Unassociated alpha: (0, 128), (255, 64)
         Luma MUST invert -> (255, 128), (0, 64); alpha MUST NOT invert! *)
      val tifWA = buildCraftedTiff (
        [tagLong (256, [2]), tagLong (257, [1]), tagShort (258, [8, 8]),
         tagShort (259, [1]), tagShort (262, [0]), tagShort (277, [2]),
         tagLong (278, [1]), tagShort (338, [2])],
        Word8Vector.fromList [0w0, 0w128, 0w255, 0w64])
      val imWA = Tiff.decode tifWA

      (* 2x1 32-bit unsigned int BlackIsZero: 0x12340000, 0xABCD0000 -> Gray16 0x1234, 0xABCD *)
      val tifU32 = buildCraftedTiff (
        [tagLong (256, [2]), tagLong (257, [1]), tagShort (258, [32]),
         tagShort (259, [1]), tagShort (262, [1]), tagShort (277, [1]),
         tagLong (278, [1]), tagShort (339, [1])],
        Word8Vector.fromList [0wx00, 0wx00, 0wx34, 0wx12, 0wx00, 0wx00, 0wxCD, 0wxAB])
      val imU32 = Tiff.decode tifU32

      (* 2x1 8-bit signed int (SampleFormat=2) BlackIsZero: ~128 (0x80)->0, 127 (0x7F)->255 *)
      val tifS8 = buildCraftedTiff (
        [tagLong (256, [2]), tagLong (257, [1]), tagShort (258, [8]),
         tagShort (259, [1]), tagShort (262, [1]), tagShort (277, [1]),
         tagLong (278, [1]), tagShort (339, [2])],
        Word8Vector.fromList [0wx80, 0wx7F])
      val imS8 = Tiff.decode tifS8
    in
      check ("2-bit WhiteIsZero decoded",
             Image.toCompactBytes im2 = Word8Vector.fromList [0w255, 0w170, 0w85, 0w0]);
      check ("4-bit BlackIsZero decoded",
             Image.toCompactBytes im4 = Word8Vector.fromList [0w0, 0w85, 0w170, 0w255]);
      check ("WhiteIsZero+Alpha inverts luma only, not alpha",
             Image.layout imWA = Image.GrayAlpha8
             andalso Image.alphaMode imWA = Image.Unassociated
             andalso Image.toCompactBytes imWA = Word8Vector.fromList [0w255, 0w128, 0w0, 0w64]);
      check ("32-bit uint decoded to Gray16 top 16 bits",
             Image.layout imU32 = Image.Gray16
             andalso Image.toCompactBytes imU32 = Word8Vector.fromList [0wx34, 0wx12, 0wxCD, 0wxAB]);
      check ("8-bit signed int (SampleFormat=2) mapped to 0..255",
             Image.toCompactBytes imS8 = Word8Vector.fromList [0w0, 0w255])
    end

  fun testPaletteCmykAndExtraSamples () =
    let
      (* Opaque Indexed8 round-trip via PaletteColor (3) + ColorMap (320) *)
      val pal = Word8Vector.fromList [
        0w255,0w0,0w0,0w255, 0w0,0w255,0w0,0w255,
        0w0,0w0,0w255,0w255, 0w120,0w130,0w140,0w255
      ]
      val imgIdx = Image.fromBytes {
        width = 2, height = 2, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0w1, 0w2, 0w3]
      }
      val encIdx = Tiff.encode imgIdx
      val hdrIdx = Vector.sub (Tiff.inspectHeaders encIdx, 0)
      val decIdx = Tiff.decode encIdx

      (* CMYK8 and CMYK16 round-trip *)
      val imgCmyk8 = Image.fromBytes {
        width = 2, height = 1, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w10,0w20,0w30,0w40, 0w200,0w150,0w100,0w50]
      }
      val imgCmyk16 = Image.fromBytes {
        width = 2, height = 1, layout = Image.Cmyk16,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 15))
      }

      (* Associated (Premultiplied) vs Unassociated alpha *)
      val imgPremul = Image.fromBytes {
        width = 2, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Premultiplied,
        bytes = Word8Vector.fromList [0w50,0w100,0w25,0w128, 0w0,0w0,0w0,0w0]
      }
      val imgStraight = Image.fromBytes {
        width = 2, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w100,0w200,0w50,0w128, 0w10,0w20,0w30,0w0]
      }
      val imgBgra = Image.fromBytes {
        width = 1, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w200]
      }
      val decPremul = Tiff.decode (Tiff.encode imgPremul)
      val decStraight = Tiff.decode (Tiff.encode imgStraight)
      val decBgra = Tiff.decode (Tiff.encode imgBgra)
    in
      check ("Indexed8 uses Photometric=3", #photometric hdrIdx = 3);
      check ("Indexed8 pixels match RGBA",
             Image.getRgba8 (decIdx, 0, 0) = (0w255, 0w0, 0w0, 0w255)
             andalso Image.getRgba8 (decIdx, 1, 1) = (0w120, 0w130, 0w140, 0w255));
      check ("CMYK8 exact round-trip",
             Image.layout (Tiff.decode (Tiff.encode imgCmyk8)) = Image.Cmyk8
             andalso Image.toCompactBytes (Tiff.decode (Tiff.encode imgCmyk8)) = Image.toCompactBytes imgCmyk8);
      check ("CMYK16 exact round-trip",
             Image.layout (Tiff.decode (Tiff.encode imgCmyk16)) = Image.Cmyk16
             andalso Image.toCompactBytes (Tiff.decode (Tiff.encode imgCmyk16)) = Image.toCompactBytes imgCmyk16);
      check ("Associated alpha -> Premultiplied",
             Image.alphaMode decPremul = Image.Premultiplied
             andalso Image.toCompactBytes decPremul = Image.toCompactBytes imgPremul);
      check ("Unassociated alpha -> Unassociated",
             Image.alphaMode decStraight = Image.Unassociated
             andalso Image.toCompactBytes decStraight = Image.toCompactBytes imgStraight);
      check ("Bgra8 swizzled cleanly to Rgba8",
             Image.getRgba8 (decBgra, 0, 0) = (0w10, 0w20, 0w30, 0w200))
    end

  fun testYCbCrAndLab () =
    let
      (* 2x2 YCbCr 4:2:0 (subsampling 2,2): 1 MCU block = [Y00, Y10, Y01, Y11, Cb, Cr]
         Pure neutral gray Y=128, Cb=128, Cr=128 -> R=128, G=128, B=128
         Plus pure white Y=255, Cb=128, Cr=128 -> (255,255,255) *)
      val ycbcrStrip = Word8Vector.fromList [0w128, 0w255, 0w0, 0w64, 0w128, 0w128]
      val tifYcc = buildCraftedTiff (
        [tagLong (256, [2]), tagLong (257, [2]), tagShort (258, [8, 8, 8]),
         tagShort (259, [1]), tagShort (262, [6]), tagShort (277, [3]),
         tagLong (278, [2]), tagShort (530, [2, 2]), tagShort (531, [1])],
        ycbcrStrip)
      val imYcc = Tiff.decode tifYcc

      (* 2x1 8-bit CIELab (Photometric=8): signed a*,b*!
         Pixel 0: L=255 (100.0), a=0xF6 (-10), b=0x14 (+20)
         Pixel 1: L=0 (0.0), a=0x80 (-128), b=0x7F (+127) *)
      val tifCieLab = buildCraftedTiff (
        [tagLong (256, [2]), tagLong (257, [1]), tagShort (258, [8, 8, 8]),
         tagShort (259, [1]), tagShort (262, [8]), tagShort (277, [3]),
         tagLong (278, [1])],
        Word8Vector.fromList [0w255, 0wxF6, 0wx14, 0w0, 0wx80, 0wx7F])
      val imCieLab = Tiff.decode tifCieLab
      val (l0, a0, b0, al0) = Image.getChannelsF64 (imCieLab, 0, 0)
      val (l1, a1, b1, _) = Image.getChannelsF64 (imCieLab, 1, 0)

      (* 2x1 8-bit ICCLab (Photometric=9): unsigned biased a*+128, b*+128!
         Pixel 0: L=255 (100.0), a=118 (-10), b=148 (+20) *)
      val tifIccLab = buildCraftedTiff (
        [tagLong (256, [2]), tagLong (257, [1]), tagShort (258, [8, 8, 8]),
         tagShort (259, [1]), tagShort (262, [9]), tagShort (277, [3]),
         tagLong (278, [1])],
        Word8Vector.fromList [0w255, 0w118, 0w148, 0w0, 0w0, 0w255])
      val imIccLab = Tiff.decode tifIccLab
      val (il0, ia0, ib0, _) = Image.getChannelsF64 (imIccLab, 0, 0)
      val (il1, ia1, ib1, _) = Image.getChannelsF64 (imIccLab, 1, 0)
    in
      check ("YCbCr neutral grays exact",
             Image.layout imYcc = Image.Rgb8
             andalso Image.getRgba8 (imYcc, 0, 0) = (0w128, 0w128, 0w128, 0w255)
             andalso Image.getRgba8 (imYcc, 1, 0) = (0w255, 0w255, 0w255, 0w255)
             andalso Image.getRgba8 (imYcc, 0, 1) = (0w0, 0w0, 0w0, 0w255)
             andalso Image.getRgba8 (imYcc, 1, 1) = (0w64, 0w64, 0w64, 0w255));
      check ("CIELab layout=Float32x4 colorSpace=CieLabD50",
             Image.layout imCieLab = Image.Float32x4
             andalso (case Image.colorSpace imCieLab of Image.CieLabD50 => true | _ => false));
      check ("CIELab pixel 0 values exact",
             Real.abs (l0 - 100.0) < 1e~3 andalso Real.abs (a0 - ~10.0) < 1e~3
             andalso Real.abs (b0 - 20.0) < 1e~3 andalso Real.abs (al0 - 1.0) < 1e~3);
      check ("CIELab pixel 1 extremes exact",
             Real.abs l1 < 1e~3 andalso Real.abs (a1 - ~128.0) < 1e~3 andalso Real.abs (b1 - 127.0) < 1e~3);
      check ("ICCLab pixel 0 matches CIELab",
             Real.abs (il0 - 100.0) < 1e~3 andalso Real.abs (ia0 - ~10.0) < 1e~3 andalso Real.abs (ib0 - 20.0) < 1e~3);
      check ("ICCLab pixel 1 extremes exact",
             Real.abs il1 < 1e~3 andalso Real.abs (ia1 - ~128.0) < 1e~3 andalso Real.abs (ib1 - 127.0) < 1e~3)
    end

  fun testFloat32AndFloat64 () =
    let
      val f32Rgb = Image.tabulate {
        width = 3, height = 2, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x * 0.25, Real.fromInt y * 1.5 - 0.5, 42.125, 1.0))
      val f64Gray = Image.tabulate {
        width = 3, height = 2, layout = Image.Float64x4,
        colorSpace = Image.LinearGray, alpha = Image.Unassociated
      } (fn (x, y) =>
        let val g = Real.fromInt (x + y * 3) * 0.123456789012345
        in (g, g, g, 0.75) end)
      val f64Lab = Image.tabulate {
        width = 2, height = 2, layout = Image.Float64x4,
        colorSpace = Image.CieLabD50, alpha = Image.Opaque
      } (fn (x, y) => (50.0 + Real.fromInt x * 10.0, ~25.5 + Real.fromInt y * 5.0, 33.25, 1.0))

      fun checkF (label, im, bo, pred) =
        let
          val opts : Tiff.encode_options = {
            byteOrder = bo, bigTiff = false,
            compression = Tiff.Deflate, predictor = pred,
            storage = Tiff.Strips 2, jpegQuality = 85,
            dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
          }
          val dec = Tiff.decode (Tiff.encodeWith opts im)
        in
          check (label ^ " bit-exact", Image.toCompactBytes dec = Image.toCompactBytes im)
        end
    in
      checkF ("f32-rgb-le-none", f32Rgb, Tiff.LittleEndian, Tiff.PredNone);
      checkF ("f32-rgb-be-none", f32Rgb, Tiff.BigEndian, Tiff.PredNone);
      checkF ("f32-rgb-le-pred3", f32Rgb, Tiff.LittleEndian, Tiff.PredFloatingPoint);
      checkF ("f32-rgb-be-pred3", f32Rgb, Tiff.BigEndian, Tiff.PredFloatingPoint);
      checkF ("f64-gray-alpha-le-none", f64Gray, Tiff.LittleEndian, Tiff.PredNone);
      checkF ("f64-gray-alpha-be-pred3", f64Gray, Tiff.BigEndian, Tiff.PredFloatingPoint);
      checkF ("f64-lab-le-pred3", f64Lab, Tiff.LittleEndian, Tiff.PredFloatingPoint)
    end

  val tests =
    Test.describe "tiff/photometrics"
      [Test.it "whiteiszero-and-subbyte-and-32bit-int" testWhiteIsZeroAndSubByteDepths,
       Test.it "palette-cmyk-and-extrasamples" testPaletteCmykAndExtraSamples,
       Test.it "ycbcr-cielab-icclab" testYCbCrAndLab,
       Test.it "float32-and-float64-all-orders-predictors" testFloat32AndFloat64]
end

structure TiffPhotometricsTestsMain =
  Main (struct val name = "tiff/photometrics" val tests = TiffPhotometricsTests.tests end)
val () = TiffPhotometricsTestsMain.main ()
