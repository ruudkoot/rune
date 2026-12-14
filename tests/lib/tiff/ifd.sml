(* libraries: test/unit unicode compress color icc exif image jpeg *)
(* TIFF 6.0 IFD container, 'II'/'MM' byte orders, Big-Endian left-aligned inline
   values, inspectHeaders O(1), DPI (inch/cm), Orientation, ICC auto-embed,
   Exif/GPS/Interop sub-IFDs, and lossless rawTags / GeoTIFF round-trips. *)
structure TiffIfdTests =
struct
  val check = Expect.that

  fun testByteOrdersAndBigEndianInline () =
    let
      val img = Image.fromBytes {
        width = 3, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (18, fn i => Word8.fromInt ((i * 19 + 7) mod 256))
      }
      val optsLE : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Uncompressed, predictor = Tiff.PredNone,
        storage = Tiff.Strips 2, jpegQuality = 85,
        dpi = SOME {x = 300.0, y = 150.0}, orientation = SOME 6,
        exif = NONE, icc = NONE, extraTags = []
      }
      val optsBE : Tiff.encode_options = {
        byteOrder = Tiff.BigEndian, bigTiff = false,
        compression = Tiff.Uncompressed, predictor = Tiff.PredNone,
        storage = Tiff.Strips 2, jpegQuality = 85,
        dpi = SOME {x = 300.0, y = 150.0}, orientation = SOME 6,
        exif = NONE, icc = NONE, extraTags = []
      }
      val bsLE = Tiff.encodeWith optsLE img
      val bsBE = Tiff.encodeWith optsBE img
      val () = check ("LE starts with II 0x002A",
                      Word8Vector.sub (bsLE, 0) = 0wx49 andalso Word8Vector.sub (bsLE, 1) = 0wx49
                      andalso Word8Vector.sub (bsLE, 2) = 0wx2A andalso Word8Vector.sub (bsLE, 3) = 0wx00)
      val () = check ("BE starts with MM 0x002A",
                      Word8Vector.sub (bsBE, 0) = 0wx4D andalso Word8Vector.sub (bsBE, 1) = 0wx4D
                      andalso Word8Vector.sub (bsBE, 2) = 0wx00 andalso Word8Vector.sub (bsBE, 3) = 0wx2A)
      val docLE = Tiff.decodeDocument bsLE
      val docBE = Tiff.decodeDocument bsBE
      val pLE = Vector.sub (#pages docLE, 0)
      val pBE = Vector.sub (#pages docBE, 0)
    in
      check ("LE byteOrder recorded", #byteOrder docLE = Tiff.LittleEndian);
      check ("BE byteOrder recorded", #byteOrder docBE = Tiff.BigEndian);
      check ("LE pixels exact", Image.toCompactBytes (#image pLE) = Image.toCompactBytes img);
      check ("BE pixels exact", Image.toCompactBytes (#image pBE) = Image.toCompactBytes img);
      check ("BE inline SHORT orientation=6 decoded via left-aligned bytes 8..9",
             #orientation (#info pBE) = SOME 6);
      check ("BE inline SHORT compression=1 decoded",
             #compression (#info pBE) = Tiff.Uncompressed);
      check ("BE inline SHORT photometric=2 decoded",
             #photometric (#info pBE) = 2);
      check ("BE inline SHORT samplesPerPixel=3 decoded",
             #samplesPerPixel (#info pBE) = 3);
      check ("BE DPI exact",
             case #dpi pBE of
               SOME {x, y} => Real.abs (x - 300.0) < 1e~3 andalso Real.abs (y - 150.0) < 1e~3
             | NONE => false)
    end

  fun testBigEndianInlineByteAndShortExplicit () =
    let
      (* Hand-craft a minimal Big-Endian 'MM' Classic TIFF where BYTE (1B),
         SHORT (2B), and LONG (4B) inline tags are explicitly left-aligned in
         bytes 8..11 of each 12-byte IFD entry, plus ResolutionUnit = 3 (cm)! *)
      val px = Word8Vector.fromList [0w11, 0w22, 0w33, 0w44]
      val tagBytes : int list = [
        (* Header: 'MM', 0x002A, firstIfd = 8 *)
        0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08,
        (* Entry count = 11 *)
        0x00, 0x0B,
        (* 256 ImageWidth = 2 (SHORT, left-aligned: 00 02 00 00) *)
        0x01, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x02, 0x00, 0x00,
        (* 257 ImageLength = 2 (SHORT, left-aligned: 00 02 00 00) *)
        0x01, 0x01, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x02, 0x00, 0x00,
        (* 258 BitsPerSample = 8 (SHORT, left-aligned: 00 08 00 00) *)
        0x01, 0x02, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x08, 0x00, 0x00,
        (* 259 Compression = 1 (SHORT, left-aligned: 00 01 00 00) *)
        0x01, 0x03, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
        (* 262 Photometric = 1 (SHORT, left-aligned: 00 01 00 00) *)
        0x01, 0x06, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
        (* 273 StripOffsets = 162 (LONG: 00 00 00 A2) *)
        0x01, 0x11, 0x00, 0x04, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0xA2,
        (* 274 Orientation = 5 (BYTE type 1, count 1, left-aligned: 05 00 00 00!) *)
        0x01, 0x12, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x05, 0x00, 0x00, 0x00,
        (* 279 StripByteCounts = 4 (SHORT, left-aligned: 00 04 00 00) *)
        0x01, 0x17, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x04, 0x00, 0x00,
        (* 282 XResolution = 100/1 at offset 146 (0x92) *)
        0x01, 0x1A, 0x00, 0x05, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x92,
        (* 283 YResolution = 50/1 at offset 154 (0x9A) *)
        0x01, 0x1B, 0x00, 0x05, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x9A,
        (* 296 ResolutionUnit = 3 (cm, SHORT, left-aligned: 00 03 00 00) *)
        0x01, 0x28, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, 0x03, 0x00, 0x00,
        (* Next IFD = 0 *)
        0x00, 0x00, 0x00, 0x00,
        (* offset 146 (0x92): XRes 100/1 *)
        0x00, 0x00, 0x00, 0x64, 0x00, 0x00, 0x00, 0x01,
        (* offset 154 (0x9A): YRes 50/1 *)
        0x00, 0x00, 0x00, 0x32, 0x00, 0x00, 0x00, 0x01,
        (* offset 162 (0xA2): 4 pixel bytes *)
        11, 22, 33, 44
      ]
      val v = Word8Vector.fromList (List.map Word8.fromInt tagBytes)
      val doc = Tiff.decodeDocument v
      val p = Vector.sub (#pages doc, 0)
    in
      check ("hand-crafted MM decoded pixels exact", Image.toCompactBytes (#image p) = px);
      check ("hand-crafted MM 1-byte inline orientation=5", #orientation (#info p) = SOME 5);
      check ("hand-crafted MM cm DPI scaled by 2.54",
             case #dpi p of
               SOME {x, y} => Real.abs (x - 254.0) < 1e~3 andalso Real.abs (y - 127.0) < 1e~3
             | NONE => false)
    end

  fun testInspectHeadersDoesNotDecompress () =
    let
      (* Craft a valid Classic TIFF header + IFD whose strip payload is garbage
         LZW data; inspectHeaders must succeed without touching strip bytes! *)
      val img = Image.fromBytes {
        width = 4, height = 3, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, Word8.fromInt)
      }
      val opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Lzw, predictor = Tiff.PredNone,
        storage = Tiff.Strips 3, jpegQuality = 85,
        dpi = NONE, orientation = SOME 3,
        exif = NONE, icc = NONE, extraTags = []
      }
      val valid = Tiff.encodeWith opts img
      val n = Word8Vector.length valid
      (* Corrupt the last 4 bytes (inside the LZW strip payload) *)
      val corrupted = Word8Vector.tabulate (n, fn i =>
        if i >= n - 4 then 0wxFF else Word8Vector.sub (valid, i))
      val hs = Tiff.inspectHeaders corrupted
      val h0 = Vector.sub (hs, 0)
    in
      check ("inspectHeaders succeeds despite corrupt strip payload", Vector.length hs = 1);
      check ("inspectHeaders width=4 height=3 Lzw orientation=3",
             #width h0 = 4 andalso #height h0 = 3
             andalso #compression h0 = Tiff.Lzw
             andalso #orientation h0 = SOME 3)
    end

  fun testIccExifAndGeoTiffRawTags () =
    let
      val imgP3 = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.DisplayP3, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w255,0w0,0w0, 0w0,0w255,0w0, 0w0,0w0,0w255, 0w128,0w128,0w128]
      }
      val ex0 = Exif.empty
      val ex1 = Exif.set (ex0, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneOptical"})
      val ex2 = Exif.set (ex1, {ifd = Exif.Ifd0, tag = 0x0110, value = Exif.Ascii "RT-2026"})
      val ex3 = Exif.set (ex2, {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 21:00:00"})
      val ex4 = Exif.set (ex3, {ifd = Exif.InteropIfd, tag = 0x0001, value = Exif.Ascii "R98"})
      val ex5 = Exif.set (ex4, {ifd = Exif.GpsIfd, tag = 0x0001, value = Exif.Ascii "N"})

      (* GeoTIFF tags: 33550 ModelPixelScaleTag (3 DOUBLEs = 24B), 34735 GeoKeyDirectoryTag (4 SHORTs = 8B) *)
      val geoScaleBytes = Word8Vector.concat [
        PackReal64Little.toBytes 10.0,
        PackReal64Little.toBytes 10.0,
        PackReal64Little.toBytes 0.0
      ]
      val geoKeyBytes = Word8Vector.fromList [0w1,0w0, 0w1,0w0, 0w0,0w0, 0w0,0w0]
      val customAscii = Byte.stringToBytes "GeoTIFF-Fixture\000"
      val extra : Tiff.raw_tag list = [
        {tag = 270, fieldType = 2, count = Word8Vector.length customAscii, bytes = customAscii},
        {tag = 33550, fieldType = 12, count = 3, bytes = geoScaleBytes},
        {tag = 34735, fieldType = 3, count = 4, bytes = geoKeyBytes}
      ]

      val opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredNone,
        storage = Tiff.Strips 2, jpegQuality = 85,
        dpi = SOME {x = 72.0, y = 72.0}, orientation = SOME 1,
        exif = SOME ex5, icc = NONE, extraTags = extra
      }
      val encoded = Tiff.encodeWith opts imgP3
      val doc = Tiff.decodeDocument encoded
      val p = Vector.sub (#pages doc, 0)
      fun findRaw tid = List.find (fn (t : Tiff.raw_tag) => #tag t = tid) (#rawTags p)
    in
      check ("DisplayP3 auto-embedded ICC profile",
             case #icc p of
               SOME prof => Icc.description prof = SOME "Display P3"
             | NONE => false);
      check ("decoded image tagged with IccProfile color space",
             case Image.colorSpace (#image p) of
               Image.IccProfile {profile, ...} => Icc.description profile = SOME "Display P3"
             | _ => false);
      check ("Exif Ifd0/ExifIfd/InteropIfd/GpsIfd round-tripped",
             case #exif p of
               SOME ex =>
                 Exif.make ex = SOME "RuneOptical"
                 andalso Exif.model ex = SOME "RT-2026"
                 andalso Exif.dateTimeOriginal ex = SOME "2026:12:07 21:00:00"
                 andalso Exif.lookup (ex, Exif.InteropIfd, 0x0001) = SOME (Exif.Ascii "R98")
                 andalso Exif.lookup (ex, Exif.GpsIfd, 0x0001) = SOME (Exif.Ascii "N")
             | NONE => false);
      check ("GeoTIFF tag 33550 preserved verbatim",
             case findRaw 33550 of
               SOME t => #fieldType t = 12 andalso #count t = 3 andalso #bytes t = geoScaleBytes
             | NONE => false);
      check ("GeoTIFF tag 34735 preserved verbatim",
             case findRaw 34735 of
               SOME t => #fieldType t = 3 andalso #count t = 4 andalso #bytes t = geoKeyBytes
             | NONE => false);
      check ("ImageDescription tag 270 preserved verbatim",
             case findRaw 270 of
               SOME t => #bytes t = customAscii
             | NONE => false)
    end

  val tests =
    Test.describe "tiff/ifd"
      [Test.it "byte-orders-and-big-endian-inline" testByteOrdersAndBigEndianInline,
       Test.it "big-endian-inline-byte-short-cm-dpi" testBigEndianInlineByteAndShortExplicit,
       Test.it "inspect-headers-no-decompress" testInspectHeadersDoesNotDecompress,
       Test.it "icc-exif-subifds-geotiff-rawtags" testIccExifAndGeoTiffRawTags]
end

structure TiffIfdTestsMain =
  Main (struct val name = "tiff/ifd" val tests = TiffIfdTests.tests end)
val () = TiffIfdTestsMain.main ()
