(* libraries: test/unit unicode compress color icc exif image jpeg *)
(* 64-bit BigTIFF (0x002B): 'II' and 'MM' headers, 8-byte left-aligned inline
   Big-Endian slots, field types 16=LONG8, 17=SLONG8, 18=IFD8, strips & tiles,
   Exif/GPS sub-IFDs, Predictors 2 & 3, and multi-page BigTIFF documents. *)
structure TiffBigTiffTests =
struct
  val check = Expect.that

  fun testBigTiffHeaderAndRoundTrips () =
    let
      val img16 = Image.fromBytes {
        width = 17, height = 11, layout = Image.Rgb16,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (17 * 11 * 6, fn i => Word8.fromInt ((i * 29 + 7) mod 256))
      }
      val imgF32 = Image.tabulate {
        width = 9, height = 7, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Unassociated
      } (fn (x, y) => (Real.fromInt x * 0.125, Real.fromInt y * 0.25, ~1.5, 0.8))

      val ex = Exif.set (
        Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "BigTiffCam"}),
        {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 22:00:00"})

      (* Extra BigTIFF LONG8 (16) and SLONG8 (17) raw tags *)
      val long8Bytes = Word8Vector.fromList [0w1,0w2,0w3,0w4,0w5,0w0,0w0,0w0]
      val slong8Bytes = Word8Vector.fromList [0wxFF,0wxFF,0wxFF,0wxFF,0wxFF,0wxFF,0wxFF,0wxFF]
      val extra : Tiff.raw_tag list = [
        {tag = 65001, fieldType = 16, count = 1, bytes = long8Bytes},
        {tag = 65002, fieldType = 17, count = 1, bytes = slong8Bytes}
      ]

      val optsLE : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = true,
        compression = Tiff.Deflate, predictor = Tiff.PredHorizontal,
        storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16}, jpegQuality = 85,
        dpi = SOME {x = 600.0, y = 600.0}, orientation = SOME 8,
        exif = SOME ex, icc = SOME (Icc.adobeRgb1998Profile ()), extraTags = extra
      }
      val optsBE : Tiff.encode_options = {
        byteOrder = Tiff.BigEndian, bigTiff = true,
        compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
        storage = Tiff.Strips 4, jpegQuality = 85,
        dpi = SOME {x = 120.0, y = 240.0}, orientation = SOME 4,
        exif = SOME ex, icc = NONE, extraTags = []
      }

      val bsLE = Tiff.encodeWith optsLE img16
      val bsBE = Tiff.encodeWith optsBE imgF32

      val docLE = Tiff.decodeDocument bsLE
      val pLE = Vector.sub (#pages docLE, 0)
      val docBE = Tiff.decodeDocument bsBE
      val pBE = Vector.sub (#pages docBE, 0)
      fun findRaw (p : Tiff.page, tid) = List.find (fn (t : Tiff.raw_tag) => #tag t = tid) (#rawTags p)
    in
      (* Verify exact 16-byte BigTIFF headers *)
      check ("BigTIFF LE header II 0x002B 0x0008 0x0000",
             Word8Vector.sub (bsLE, 0) = 0wx49 andalso Word8Vector.sub (bsLE, 1) = 0wx49
             andalso Word8Vector.sub (bsLE, 2) = 0wx2B andalso Word8Vector.sub (bsLE, 3) = 0wx00
             andalso Word8Vector.sub (bsLE, 4) = 0wx08 andalso Word8Vector.sub (bsLE, 5) = 0wx00
             andalso Word8Vector.sub (bsLE, 6) = 0wx00 andalso Word8Vector.sub (bsLE, 7) = 0wx00);
      check ("BigTIFF BE header MM 0x002B 0x0008 0x0000",
             Word8Vector.sub (bsBE, 0) = 0wx4D andalso Word8Vector.sub (bsBE, 1) = 0wx4D
             andalso Word8Vector.sub (bsBE, 2) = 0wx00 andalso Word8Vector.sub (bsBE, 3) = 0wx2B
             andalso Word8Vector.sub (bsBE, 4) = 0wx00 andalso Word8Vector.sub (bsBE, 5) = 0wx08
             andalso Word8Vector.sub (bsBE, 6) = 0wx00 andalso Word8Vector.sub (bsBE, 7) = 0wx00);
      check ("BigTIFF LE doc flags", #bigTiff docLE andalso #byteOrder docLE = Tiff.LittleEndian);
      check ("BigTIFF BE doc flags", #bigTiff docBE andalso #byteOrder docBE = Tiff.BigEndian);
      check ("BigTIFF LE tiled 16-bit Pred2 exact", Image.toCompactBytes (#image pLE) = Image.toCompactBytes img16);
      check ("BigTIFF BE strips float32 Pred3 exact", Image.toCompactBytes (#image pBE) = Image.toCompactBytes imgF32);
      check ("BigTIFF BE inline orientation=4", #orientation (#info pBE) = SOME 4);
      check ("BigTIFF BE inline 8B RATIONAL DPI exact",
             case #dpi pBE of
               SOME {x, y} => Real.abs (x - 120.0) < 1e~3 andalso Real.abs (y - 240.0) < 1e~3
             | NONE => false);
      check ("BigTIFF IFD8 Exif sub-IFD round-tripped (LE & BE)",
             (case #exif pLE of
                SOME e => Exif.make e = SOME "BigTiffCam"
                          andalso Exif.dateTimeOriginal e = SOME "2026:12:07 22:00:00"
              | NONE => false)
             andalso
             (case #exif pBE of
                SOME e => Exif.make e = SOME "BigTiffCam"
                          andalso Exif.dateTimeOriginal e = SOME "2026:12:07 22:00:00"
              | NONE => false));
      check ("BigTIFF LONG8 (16) preserved inline",
             case findRaw (pLE, 65001) of
               SOME t => #fieldType t = 16 andalso #count t = 1 andalso #bytes t = long8Bytes
             | NONE => false);
      check ("BigTIFF SLONG8 (17) preserved inline",
             case findRaw (pLE, 65002) of
               SOME t => #fieldType t = 17 andalso #count t = 1 andalso #bytes t = slong8Bytes
             | NONE => false)
    end

  fun testBigTiffBigEndianInlineLeftAlignedExplicit () =
    let
      (* Hand-craft a Big-Endian 'MM' BigTIFF (0x002B) with 8-byte left-aligned inline
         slots for SHORT (2B), LONG (4B), RATIONAL (8B), and LONG8 (8B)! *)
      val px = Word8Vector.fromList [0w55, 0w66]
      val dataOff = 16 + 8 + 10 * 20 + 8 (* = 232 = 0xE8 *)
      val bytes : int list = [
        (* Header (16B): 'MM', 0x002B, 0x0008, 0x0000, firstIfd = 16 *)
        0x4D, 0x4D, 0x00, 0x2B, 0x00, 0x08, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10,
        (* Entry count (8B) = 10 *)
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0A,
        (* 256 ImageWidth = 2 (SHORT left-aligned in 8B: 00 02 00 00 00 00 00 00) *)
        0x01, 0x00, 0x00, 0x03,  0,0,0,0,0,0,0,1,  0x00, 0x02, 0,0,0,0,0,0,
        (* 257 ImageLength = 1 (LONG left-aligned in 8B: 00 00 00 01 00 00 00 00) *)
        0x01, 0x01, 0x00, 0x04,  0,0,0,0,0,0,0,1,  0x00, 0x00, 0x00, 0x01, 0,0,0,0,
        (* 258 BitsPerSample = 8 (SHORT left-aligned) *)
        0x01, 0x02, 0x00, 0x03,  0,0,0,0,0,0,0,1,  0x00, 0x08, 0,0,0,0,0,0,
        (* 259 Compression = 1 (SHORT left-aligned) *)
        0x01, 0x03, 0x00, 0x03,  0,0,0,0,0,0,0,1,  0x00, 0x01, 0,0,0,0,0,0,
        (* 262 Photometric = 1 (SHORT left-aligned) *)
        0x01, 0x06, 0x00, 0x03,  0,0,0,0,0,0,0,1,  0x00, 0x01, 0,0,0,0,0,0,
        (* 273 StripOffsets = 232 (LONG8 type 16, 8B inline!) *)
        0x01, 0x11, 0x00, 0x10,  0,0,0,0,0,0,0,1,  0,0,0,0,0,0,0, dataOff,
        (* 274 Orientation = 7 (BYTE type 1, 1B left-aligned in 8B: 07 00..00) *)
        0x01, 0x12, 0x00, 0x01,  0,0,0,0,0,0,0,1,  0x07, 0,0,0,0,0,0,0,
        (* 279 StripByteCounts = 2 (LONG8 type 16, 8B inline!) *)
        0x01, 0x17, 0x00, 0x10,  0,0,0,0,0,0,0,1,  0,0,0,0,0,0,0,2,
        (* 282 XResolution = 300/1 (RATIONAL 8B inline in BigTIFF!) *)
        0x01, 0x1A, 0x00, 0x05,  0,0,0,0,0,0,0,1,  0x00, 0x00, 0x01, 0x2C, 0x00, 0x00, 0x00, 0x01,
        (* 283 YResolution = 300/1 (RATIONAL 8B inline in BigTIFF!) *)
        0x01, 0x1B, 0x00, 0x05,  0,0,0,0,0,0,0,1,  0x00, 0x00, 0x01, 0x2C, 0x00, 0x00, 0x00, 0x01,
        (* Next IFD (8B) = 0 *)
        0,0,0,0,0,0,0,0,
        (* Pixel data at offset 232 *)
        55, 66
      ]
      val doc = Tiff.decodeDocument (Word8Vector.fromList (List.map Word8.fromInt bytes))
      val p = Vector.sub (#pages doc, 0)
    in
      check ("hand-crafted MM BigTIFF pixels exact", Image.toCompactBytes (#image p) = px);
      check ("hand-crafted MM BigTIFF 1B inline orientation=7", #orientation (#info p) = SOME 7);
      check ("hand-crafted MM BigTIFF 8B inline RATIONAL DPI=300",
             case #dpi p of
               SOME {x, y} => Real.abs (x - 300.0) < 1e~3 andalso Real.abs (y - 300.0) < 1e~3
             | NONE => false)
    end

  fun testMultiPageBigTiff () =
    let
      val p0 = Image.fromBytes {
        width = 4, height = 3, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 20))
      }
      val p1 = Image.fromBytes {
        width = 5, height = 4, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (60, fn i => Word8.fromInt ((i * 13 + 3) mod 256))
      }
      val oClassic = Tiff.defaultEncodeOptions
      val oBig : Tiff.encode_options = {
        byteOrder = Tiff.BigEndian, bigTiff = true,
        compression = Tiff.Lzw, predictor = Tiff.PredHorizontal,
        storage = Tiff.Strips 2, jpegQuality = 85,
        dpi = NONE, orientation = SOME 2, exif = NONE, icc = NONE, extraTags = []
      }
      (* Page 1 requests bigTiff = true -> whole document upgrades to BigTIFF *)
      val bs = Tiff.encodeDocument [(oClassic, p0), (oBig, p1)]
      val doc = Tiff.decodeDocument bs
    in
      check ("multi-page upgraded to BigTIFF", #bigTiff doc);
      check ("multi-page count = 2", Vector.length (#pages doc) = 2);
      check ("page 0 exact", Image.toCompactBytes (#image (Vector.sub (#pages doc, 0))) = Image.toCompactBytes p0);
      check ("page 1 exact", Image.toCompactBytes (#image (Vector.sub (#pages doc, 1))) = Image.toCompactBytes p1)
    end

  fun testTiffStreamAndUpdateMetadata () =
    let
      val strip0 = Image.fromBytes {
        width = 4, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (24, fn i => Word8.fromInt ((i * 5 + 1) mod 256))
      }
      val strip1 = Image.fromBytes {
        width = 4, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (24, fn i => Word8.fromInt ((i * 9 + 7) mod 256))
      }
      fun runOne (big : bool) =
        let
          val p = OS.FileSys.tmpName ()
          val ex = Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "StreamCam"})
          val opts : Tiff.encode_options = {
            byteOrder = if big then Tiff.BigEndian else Tiff.LittleEndian,
            bigTiff = big, compression = Tiff.Deflate, predictor = Tiff.PredNone,
            storage = Tiff.Strips 2, jpegQuality = 85,
            dpi = SOME {x = 150.0, y = 150.0}, orientation = SOME 1,
            exif = SOME ex, icc = NONE, extraTags = []
          }
          val w = TiffStream.openWriter {
            path = p, width = 4, height = 4, layout = Image.Rgb8,
            colorSpace = Image.SRgb, alpha = Image.Opaque, options = opts
          }
          val () = TiffStream.writeStrip (w, strip0)
          val () = TiffStream.writeStrip (w, strip1)
          val () = TiffStream.closeWriter w

          val r = TiffStream.openReader Tiff.defaultLimits p
          val info = TiffStream.readerInfo r
          val ord = TiffStream.readerByteOrder r
          val exOut = TiffStream.readerExif r
          val _ = TiffStream.readerIcc r
          val dpiOut = TiffStream.readerDpi r
          val rem0 = TiffStream.stripsRemaining r
          val s0 = Option.valOf (TiffStream.readStrip r)
          val s1 = Option.valOf (TiffStream.readStrip r)
          val s2 = TiffStream.readStrip r
          val () = TiffStream.closeReader r

          val folded =
            TiffStream.foldStrips Tiff.defaultLimits p (fn (img, acc) => acc + Image.height img) 0

          fun setOri (n : int) (m : Tiff.metadata) : Tiff.metadata = {
            dpi = #dpi m, orientation = SOME n, exif = #exif m,
            icc = #icc m, extraTags = #extraTags m
          }
          val () = Tiff.updateMetadataFile (setOri 6) p
          val dF = Tiff.decodeDocumentFile p
          val () = Tiff.updateMetadataAtomic (setOri 8) p
          val dA = Tiff.decodeDocumentFile p
          val p0A = Vector.sub (#pages dA, 0)
          val () = OS.FileSys.remove p
        in
          #width info = 4 andalso #height info = 4
          andalso ord = (if big then Tiff.BigEndian else Tiff.LittleEndian)
          andalso Option.isSome exOut andalso Option.isSome dpiOut
          andalso rem0 = 2
          andalso Image.toCompactBytes s0 = Image.toCompactBytes strip0
          andalso Image.toCompactBytes s1 = Image.toCompactBytes strip1
          andalso not (Option.isSome s2)
          andalso folded = 4
          andalso #orientation (#info (Vector.sub (#pages dF, 0))) = SOME 6
          andalso #orientation (#info p0A) = SOME 8
          andalso Image.toCompactBytes (#image p0A) = Word8Vector.concat [Image.toCompactBytes strip0, Image.toCompactBytes strip1]
        end
    in
      check ("TiffStream + updateMetadataFile/Atomic on Classic TIFF", runOne false);
      check ("TiffStream + updateMetadataFile/Atomic on BigTIFF", runOne true)
    end

  fun testStreamFloatAlphaAndClearMetadata () =
    let
      (* 1. Opaque Float32x4 via TiffStream.readStrip must initialize alpha = 1.0, not 0.0! *)
      val f32Img = Image.tabulate {
        width = 4, height = 4, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x * 0.25, Real.fromInt y * 0.25, 0.5, 1.0))
      val f32Path = OS.FileSys.tmpName () ^ ".f32stream.tif"
      val f32Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
        storage = Tiff.Strips 2, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val () = Tiff.writeFileWith f32Opts f32Path f32Img
      val fullDec = Tiff.decodeFile f32Path
      val r = TiffStream.openReader Tiff.defaultLimits f32Path
      val s0 = Option.valOf (TiffStream.readStrip r)
      val s1 = Option.valOf (TiffStream.readStrip r)
      val () = TiffStream.closeReader r
      val () = OS.FileSys.remove f32Path handle _ => ()
      val streamedBytes = Word8Vector.concat [Image.toCompactBytes s0, Image.toCompactBytes s1]

      (* 2. Clearing orientation = NONE and dpi = NONE in updateMetadata must NOT be
            resurrected from Exif.Ifd0! *)
      val ex = Exif.set (
        Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "ClearCam"}),
        {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:28 10:00:00"})
      val rgbImg = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 17))
      }
      val metaTiff = Tiff.encodeWith {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Uncompressed, predictor = Tiff.PredNone,
        storage = Tiff.Strips 2, jpegQuality = 85,
        dpi = SOME {x = 300.0, y = 300.0}, orientation = SOME 6,
        exif = SOME ex, icc = NONE, extraTags = []
      } rgbImg
      val cleared = Tiff.updateMetadata (fn m => {
        dpi = NONE, orientation = NONE,
        exif = #exif m, icc = #icc m, extraTags = #extraTags m
      }) metaTiff
      val clearedDoc = Tiff.decodeDocument cleared
      val clearedPg = Vector.sub (#pages clearedDoc, 0)
    in
      check ("TiffStream.readStrip on opaque Float32x4 matches Tiff.decode (alpha = 1.0)",
        streamedBytes = Image.toCompactBytes fullDec
        andalso streamedBytes = Image.toCompactBytes f32Img);
      check ("updateMetadata clearing orientation=NONE & dpi=NONE is not resurrected by Exif.Ifd0",
        #orientation (#info clearedPg) = NONE
        andalso not (Option.isSome (#dpi clearedPg))
        andalso (case #exif clearedPg of
                   SOME e => Exif.make e = SOME "ClearCam"
                 | NONE => false)
        andalso Image.toCompactBytes (#image clearedPg) = Image.toCompactBytes rgbImg)
    end

  val tests =
    Test.describe "tiff/bigtiff"
      [Test.it "bigtiff-headers-tiles-exif-long8-pred2-pred3" testBigTiffHeaderAndRoundTrips,
       Test.it "bigtiff-big-endian-8byte-inline-left-aligned" testBigTiffBigEndianInlineLeftAlignedExplicit,
       Test.it "multipage-bigtiff" testMultiPageBigTiff,
       Test.it "tiff-stream-and-update-metadata" testTiffStreamAndUpdateMetadata,
       Test.it "stream-float-alpha-and-clear-metadata" testStreamFloatAlphaAndClearMetadata]
end

structure TiffBigTiffTestsMain =
  Main (struct val name = "tiff/bigtiff" val tests = TiffBigTiffTests.tests end)
val () = TiffBigTiffTestsMain.main ()
