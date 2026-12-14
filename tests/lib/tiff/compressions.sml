(* libraries: test/unit unicode compress color icc exif image jpeg *)
(* All TIFF compressions (Uncompressed, CCITT 1D/G3/G4 with FillOrder=1/2 &
   T4Options 1D/2D/byte-aligned, LZW, PackBits, Deflate 8 & 32946 + raw DEFLATE,
   Tech Note #2 JPEG 7 with and without JPEGTables, Legacy JPEG 6 rejection),
   Predictors 1/2/3, and O(1) extractRawBilevelG4. *)
structure TiffCompressionsTests =
struct
  val check = Expect.that

  fun u16le n = [Word8.fromInt (n mod 256), Word8.fromInt ((n div 256) mod 256)]
  fun u32le n = [
    Word8.fromInt (n mod 256),
    Word8.fromInt ((n div 256) mod 256),
    Word8.fromInt ((n div 65536) mod 256),
    Word8.fromInt ((n div 16777216) mod 256)
  ]

  fun buildSingleStripTiff (tags : (int * int * int * Word8Vector.vector) list,
                            strip : Word8Vector.vector) : Word8Vector.vector =
    let
      fun insert (e as (t, _, _, _), []) = [e]
        | insert (e as (t, _, _, _), (x as (tx, _, _, _)) :: xs) =
            if t < tx then e :: x :: xs
            else if t = tx then e :: xs
            else x :: insert (e, xs)
      val sLen = Word8Vector.length strip
      val t1 = List.foldl insert [] tags
      val t2 = insert ((279, 4, 1, Word8Vector.fromList (u32le sLen)), t1)
      val t3 = insert ((273, 4, 1, Word8Vector.fromList (u32le 0)), t2)
      val nTags = List.length t3
      val oolStart = 8 + 2 + nTags * 12 + 4
      fun calc ([], cur, acc) = (cur, List.rev acc)
        | calc ((tg, ft, cnt, bv) :: rest, cur, acc) =
            let val bl = Word8Vector.length bv
            in
              if bl <= 4 then calc (rest, cur, (tg, ft, cnt, bv, NONE) :: acc)
              else calc (rest, cur + bl + (bl mod 2), (tg, ft, cnt, bv, SOME cur) :: acc)
            end
      val (stripOff, laid) = calc (t3, oolStart, [])
      val laidF = List.map (fn (tg, ft, cnt, bv, offOpt) =>
        if tg = 273 then (tg, ft, cnt, Word8Vector.fromList (u32le stripOff), NONE)
        else (tg, ft, cnt, bv, offOpt)) laid
      fun emit (tg, ft, cnt, bv, offOpt) =
        let
          val slot =
            case offOpt of
              SOME oo => Word8Vector.fromList (u32le oo)
            | NONE => Word8Vector.tabulate (4, fn k =>
                if k < Word8Vector.length bv then Word8Vector.sub (bv, k) else 0w0)
        in Word8Vector.concat [Word8Vector.fromList (u16le tg @ u16le ft @ u32le cnt), slot] end
      val ools = List.mapPartial (fn (_, _, _, bv, offOpt) =>
        case offOpt of NONE => NONE
        | SOME _ => SOME (if Word8Vector.length bv mod 2 = 1
                          then Word8Vector.concat [bv, Word8Vector.fromList [0w0]] else bv)) laidF
    in
      Word8Vector.concat (
        [Word8Vector.fromList ([0wx49, 0wx49] @ u16le 42 @ u32le 8 @ u16le nTags)]
        @ List.map emit laidF
        @ [Word8Vector.fromList (u32le 0)]
        @ ools
        @ [strip])
    end

  fun tagShort (t, xs) = (t, 3, List.length xs, Word8Vector.fromList (List.concat (List.map u16le xs)))
  fun tagLong (t, xs) = (t, 4, List.length xs, Word8Vector.fromList (List.concat (List.map u32le xs)))

  fun testAllLosslessCompressions () =
    let
      val img8 = Image.fromBytes {
        width = 17, height = 11, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (17 * 11 * 3, fn i => Word8.fromInt ((i * 23 + (i div 17) * 5) mod 256))
      }
      val img16 = Image.fromBytes {
        width = 13, height = 9, layout = Image.Rgb16,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (13 * 9 * 6, fn i => Word8.fromInt ((i * 41 + 13) mod 256))
      }
      fun run (label, im, bo, comp, pred) =
        let
          val opts : Tiff.encode_options = {
            byteOrder = bo, bigTiff = false,
            compression = comp, predictor = pred,
            storage = Tiff.Strips 5, jpegQuality = 85,
            dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
          }
          val enc = Tiff.encodeWith opts im
          val hdr = Vector.sub (Tiff.inspectHeaders enc, 0)
          val dec = Tiff.decode enc
        in
          check (label ^ " compression tag", #compression hdr = comp);
          check (label ^ " exact pixels", Image.toCompactBytes dec = Image.toCompactBytes im)
        end
    in
      run ("uncomp-le", img8, Tiff.LittleEndian, Tiff.Uncompressed, Tiff.PredNone);
      run ("packbits-le", img8, Tiff.LittleEndian, Tiff.PackBits, Tiff.PredNone);
      run ("packbits-be", img8, Tiff.BigEndian, Tiff.PackBits, Tiff.PredNone);
      run ("lzw-none", img8, Tiff.LittleEndian, Tiff.Lzw, Tiff.PredNone);
      run ("lzw-pred2-8b", img8, Tiff.LittleEndian, Tiff.Lzw, Tiff.PredHorizontal);
      run ("lzw-pred2-16b-le", img16, Tiff.LittleEndian, Tiff.Lzw, Tiff.PredHorizontal);
      run ("lzw-pred2-16b-be", img16, Tiff.BigEndian, Tiff.Lzw, Tiff.PredHorizontal);
      run ("deflate-none", img8, Tiff.LittleEndian, Tiff.Deflate, Tiff.PredNone);
      run ("deflate-pred2-16b-le", img16, Tiff.LittleEndian, Tiff.Deflate, Tiff.PredHorizontal);
      run ("deflate-pred2-16b-be", img16, Tiff.BigEndian, Tiff.Deflate, Tiff.PredHorizontal)
    end

  fun testDeflate32946AndRawFallback () =
    let
      val raw = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 17))
      val rawDefl = Deflate.compress Deflate.Default raw
      val tif32946 = buildSingleStripTiff (
        [tagLong (256, [4]), tagLong (257, [4]), tagShort (258, [8]),
         tagShort (259, [32946]), tagShort (262, [1]), tagShort (277, [1]),
         tagLong (278, [4])],
        rawDefl)
      val hdr = Vector.sub (Tiff.inspectHeaders tif32946, 0)
      val dec = Tiff.decode tif32946
    in
      check ("32946 maps to Deflate", #compression hdr = Tiff.Deflate);
      check ("raw DEFLATE fallback decodes exact", Image.toCompactBytes dec = raw)
    end

  fun testCcittModesFillOrderAndExtractG4 () =
    let
      val w = 23
      val h = 9
      val biImg = Image.fromBytes {
        width = w, height = h, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (w * h, fn i =>
          if ((i mod w) + (i div w) * 3) mod 5 < 2 then 0w0 else 0w255)
      }
      fun runFax (label, comp, storage) =
        let
          val opts : Tiff.encode_options = {
            byteOrder = Tiff.LittleEndian, bigTiff = false,
            compression = comp, predictor = Tiff.PredNone,
            storage = storage, jpegQuality = 85,
            dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
          }
          val enc = Tiff.encodeWith opts biImg
          val dec = Tiff.decode enc
        in
          check (label ^ " exact bilevel round-trip", Image.toCompactBytes dec = Image.toCompactBytes biImg);
          enc
        end

      val enc1D = runFax ("ccitt1d-strips", Tiff.Ccitt1D, Tiff.Strips 4)
      val _ = runFax ("ccittg3-strips", Tiff.CcittGroup3, Tiff.Strips 5)
      val encG4Single = runFax ("ccittg4-single", Tiff.CcittGroup4, Tiff.Strips h)
      val encG4Multi = runFax ("ccittg4-multi", Tiff.CcittGroup4, Tiff.Strips 4)
      val encG4Tiled = runFax ("ccittg4-tiled", Tiff.CcittGroup4, Tiff.Tiles {tileWidth = 16, tileHeight = 16})

      (* Craft FillOrder = 2 (lsbFirst) Group 3 2D (T4Options = 5: 2D + byteAlign) and Group 4 *)
      val bitsWhite0 = Word8Vector.fromList [0wxA5, 0wx5A, 0wxFF, 0wx00] (* 16x2, WhiteIsZero *)
      val g3_2d_lsb = Ccitt.encode {
        mode = Ccitt.Group3_2D 4, columns = 16, rows = SOME 2,
        blackIs1 = true, endOfLine = true, encodedByteAlign = true,
        endOfBlock = true, lsbFirst = true, maxOutput = NONE
      } bitsWhite0
      val tifG3_2D = buildSingleStripTiff (
        [tagLong (256, [16]), tagLong (257, [2]), tagShort (258, [1]),
         tagShort (259, [3]), tagShort (262, [0]), tagShort (266, [2]),
         tagShort (277, [1]), tagLong (278, [2]), tagLong (292, [5])],
        g3_2d_lsb)
      val decG3_2D = Tiff.decode tifG3_2D

      val g4_lsb = Ccitt.encode {
        mode = Ccitt.Group4, columns = 16, rows = SOME 2,
        blackIs1 = true, endOfLine = false, encodedByteAlign = false,
        endOfBlock = true, lsbFirst = true, maxOutput = NONE
      } bitsWhite0
      val tifG4_Lsb = buildSingleStripTiff (
        [tagLong (256, [16]), tagLong (257, [2]), tagShort (258, [1]),
         tagShort (259, [4]), tagShort (262, [0]), tagShort (266, [2]),
         tagShort (277, [1]), tagLong (278, [2])],
        g4_lsb)
      val decG4_Lsb = Tiff.decode tifG4_Lsb
      val exp16x2 = Word8Vector.tabulate (32, fn i =>
        let
          val b = Word8.toInt (Word8Vector.sub (bitsWhite0, i div 8))
          val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt b, Word.fromInt (7 - (i mod 8))), 0w1))
        in if bit = 0 then 0w255 else 0w0 end)
    in
      check ("G3 2D + byteAlign + FillOrder=2 exact", Image.toCompactBytes decG3_2D = exp16x2);
      check ("G4 + FillOrder=2 exact", Image.toCompactBytes decG4_Lsb = exp16x2);
      check ("extractRawBilevelG4 succeeds on single-strip G4",
             case Tiff.extractRawBilevelG4 encG4Single of
               SOME {width, height, blackIs1, data} =>
                 width = w andalso height = h andalso not blackIs1
                 andalso Word8Vector.length data > 0
                 andalso (let
                            val rawBits = Ccitt.decode {
                              mode = Ccitt.Group4, columns = width, rows = SOME height,
                              blackIs1 = blackIs1, endOfLine = false, encodedByteAlign = false,
                              endOfBlock = true, lsbFirst = false, maxOutput = SOME 4096
                            } data
                            val rb = (w + 7) div 8
                            val ok = List.all (fn y => List.all (fn x =>
                              let
                                val b = Word8.toInt (Word8Vector.sub (rawBits, y * rb + x div 8))
                                val bit = Word.toInt (Word.andb (Word.>> (Word.fromInt b, Word.fromInt (7 - (x mod 8))), 0w1))
                                val expWhite = (#1 (Image.getRgba8 (biImg, x, y)) = 0w255)
                              in (bit = 1) = expWhite end) (List.tabulate (w, fn x => x)))
                              (List.tabulate (h, fn y => y))
                          in ok end)
             | NONE => false);
      check ("extractRawBilevelG4 NONE on multi-strip G4",
             not (Option.isSome (Tiff.extractRawBilevelG4 encG4Multi)));
      check ("extractRawBilevelG4 NONE on tiled G4",
             not (Option.isSome (Tiff.extractRawBilevelG4 encG4Tiled)));
      check ("extractRawBilevelG4 NONE on CCITT 1D",
             not (Option.isSome (Tiff.extractRawBilevelG4 enc1D)));
      check ("extractRawBilevelG4 NONE on FillOrder=2 G4",
             not (Option.isSome (Tiff.extractRawBilevelG4 tifG4_Lsb)))
    end

  fun testLegacyJpeg6AlwaysRejected () =
    let
      val tif6 = buildSingleStripTiff (
        [tagLong (256, [4]), tagLong (257, [4]), tagShort (258, [8]),
         tagShort (259, [6]), tagShort (262, [1]), tagShort (277, [1]),
         tagLong (278, [4])],
        Word8Vector.fromList [0wxFF, 0wxD8, 0wxFF, 0wxD9])
      val rInspect =
        (ignore (Tiff.inspectHeaders tif6); false)
        handle Tiff.TiffError {code = Tiff.UnsupportedLegacyJpeg6, ...} => true
             | _ => false
      val rDecode =
        (ignore (Tiff.decode tif6); false)
        handle Tiff.TiffError {code = Tiff.UnsupportedLegacyJpeg6, ...} => true
             | _ => false
    in
      check ("inspectHeaders rejects Compression=6 with UnsupportedLegacyJpeg6", rInspect);
      check ("decode rejects Compression=6 with UnsupportedLegacyJpeg6", rDecode)
    end

  fun testJpegTechNote2StripsTilesAndTables () =
    let
      val rgbImg = Image.tabulate {
        width = 16, height = 16, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x / 15.0, Real.fromInt y / 15.0, 0.4, 1.0))
      val grayImg = Image.tabulate {
        width = 16, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque
      } (fn (x, _) => let val g = Real.fromInt x / 15.0 in (g, g, g, 1.0) end)

      val optsStrip : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Jpeg, predictor = Tiff.PredNone,
        storage = Tiff.Strips 8, jpegQuality = 95,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val optsTile : Tiff.encode_options = {
        byteOrder = Tiff.BigEndian, bigTiff = false,
        compression = Tiff.Jpeg, predictor = Tiff.PredNone,
        storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16}, jpegQuality = 95,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val decRgbS = Tiff.decode (Tiff.encodeWith optsStrip rgbImg)
      val decRgbT = Tiff.decode (Tiff.encodeWith optsTile rgbImg)
      val decGray = Tiff.decode (Tiff.encodeWith optsStrip grayImg)

      (* Explicitly test JPEGTables (347) splitting: split a valid JPEG stream at SOF0
         into tables = [SOI .. before SOF0 .. EOI] and strip = [SOI .. SOF0 .. EOI]! *)
      val fullJpeg = Jpeg.encodeWith {
        quality = 95, subsampling = Jpeg.Sub444, progressive = false,
        optimizeHuffman = true, restartInterval = 0, dct = Jpeg.FastIntLlm,
        customQuantTables = NONE, metadata = Jpeg.defaultMetadata
      } rgbImg
      val jLen = Word8Vector.length fullJpeg
      fun findSof0 pos =
        if pos + 1 >= jLen then jLen
        else if Word8Vector.sub (fullJpeg, pos) = 0wxFF
                andalso Word8Vector.sub (fullJpeg, pos + 1) = 0wxC0 then pos
        else findSof0 (pos + 1)
      val sofPos = findSof0 2
      val jpegTables = Word8Vector.concat [
        Word8VectorSlice.vector (Word8VectorSlice.slice (fullJpeg, 0, SOME sofPos)),
        Word8Vector.fromList [0wxFF, 0wxD9]
      ]
      val jpegStrip = Word8Vector.concat [
        Word8Vector.fromList [0wxFF, 0wxD8],
        Word8VectorSlice.vector (Word8VectorSlice.slice (fullJpeg, sofPos, SOME (jLen - sofPos)))
      ]
      val tifWithTables = buildSingleStripTiff (
        [tagLong (256, [16]), tagLong (257, [16]), tagShort (258, [8, 8, 8]),
         tagShort (259, [7]), tagShort (262, [6]), tagShort (277, [3]),
         tagLong (278, [16]), (347, 7, Word8Vector.length jpegTables, jpegTables)],
        jpegStrip)
      val decTables = Tiff.decode tifWithTables
      val expectedJpeg = Jpeg.decode fullJpeg
    in
      check ("JPEG-in-TIFF strips PSNR > 35 dB", ImageConvert.psnr (rgbImg, decRgbS) > 35.0);
      check ("JPEG-in-TIFF tiles PSNR > 35 dB", ImageConvert.psnr (rgbImg, decRgbT) > 35.0);
      check ("JPEG-in-TIFF gray PSNR > 35 dB", ImageConvert.psnr (grayImg, decGray) > 35.0);
      check ("JPEG-in-TIFF JPEGTables (347) 0-bit exact match with direct Jpeg.decode",
             Image.toCompactBytes decTables = Image.toCompactBytes expectedJpeg)
    end

  val tests =
    Test.describe "tiff/compressions"
      [Test.it "all-lossless-compressions-and-predictors" testAllLosslessCompressions,
       Test.it "deflate-32946-and-raw-fallback" testDeflate32946AndRawFallback,
       Test.it "ccitt-modes-fillorder-and-extract-g4" testCcittModesFillOrderAndExtractG4,
       Test.it "legacy-jpeg-6-rejected" testLegacyJpeg6AlwaysRejected,
       Test.it "jpeg-tech-note-2-strips-tiles-tables" testJpegTechNote2StripsTilesAndTables]
end

structure TiffCompressionsTestsMain =
  Main (struct val name = "tiff/compressions" val tests = TiffCompressionsTests.tests end)
val () = TiffCompressionsTestsMain.main ()
