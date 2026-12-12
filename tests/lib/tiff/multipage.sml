(* libraries: test/unit unicode compress color icc exif image jpeg *)
(* Heterogeneous multi-page TIFF archive, O(1) header inspection across pages,
   tag-preserving page modification workflow, and decode vs decodeDocument. *)
structure TiffMultipageTests =
struct
  val check = Expect.that

  fun testHeterogeneousArchiveAndModify () =
    let
      (* Page 0: bilevel CCITT Group 4 *)
      val p0Img = Image.fromBytes {
        width = 16, height = 8, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (128, fn i => if ((i mod 16) + (i div 16)) mod 3 = 0 then 0w0 else 0w255)
      }
      val p0Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.CcittGroup4, predictor = Tiff.PredNone,
        storage = Tiff.Strips 8, jpegQuality = 85,
        dpi = SOME {x = 300.0, y = 300.0}, orientation = SOME 1,
        exif = NONE, icc = NONE, extraTags = []
      }

      (* Page 1: 16-bit tiled AdobeRgb1998 LZW + PredHorizontal + Exif *)
      val p1Img = Image.fromBytes {
        width = 19, height = 13, layout = Image.Rgb16,
        colorSpace = Image.AdobeRgb1998, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (19 * 13 * 6, fn i => Word8.fromInt ((i * 31 + 5) mod 256))
      }
      val ex1 = Exif.set (Exif.empty, {ifd = Exif.Ifd0, tag = 0x0131, value = Exif.Ascii "RuneTiff 1.0"})
      val p1Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Lzw, predictor = Tiff.PredHorizontal,
        storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16}, jpegQuality = 85,
        dpi = SOME {x = 600.0, y = 600.0}, orientation = SOME 6,
        exif = SOME ex1, icc = NONE, extraTags = []
      }

      (* Page 2: 32-bit float Deflate + PredFloatingPoint *)
      val p2Img = Image.tabulate {
        width = 7, height = 5, layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb, alpha = Image.Opaque
      } (fn (x, y) => (Real.fromInt x * 0.25, Real.fromInt y * 0.5, 1.25, 1.0))
      val p2Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
        storage = Tiff.Strips 3, jpegQuality = 85,
        dpi = NONE, orientation = NONE,
        exif = NONE, icc = NONE, extraTags = []
      }

      (* Page 3: PaletteColor PackBits + custom tag 65123 *)
      val pal = Word8Vector.fromList [
        0w255,0w0,0w0,0w255, 0w0,0w255,0w0,0w255,
        0w0,0w0,0w255,0w255, 0w255,0w255,0w0,0w255
      ]
      val p3Img = Image.fromBytes {
        width = 6, height = 4, layout = Image.Indexed8 pal,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (24, fn i => Word8.fromInt (i mod 4))
      }
      val customPayload = Byte.stringToBytes "PreservedTag\000"
      val customTag : Tiff.raw_tag = {
        tag = 65123, fieldType = 2, count = Word8Vector.length customPayload, bytes = customPayload
      }
      val p3Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.PackBits, predictor = Tiff.PredNone,
        storage = Tiff.Strips 4, jpegQuality = 85,
        dpi = NONE, orientation = NONE,
        exif = NONE, icc = NONE, extraTags = [customTag]
      }

      val archive = Tiff.encodeDocument [
        (p0Opts, p0Img), (p1Opts, p1Img), (p2Opts, p2Img), (p3Opts, p3Img)
      ]

      val hdrs = Tiff.inspectHeaders archive
      val firstOnly = Tiff.decode archive
      val doc = Tiff.decodeDocument archive
      val pg0 = Vector.sub (#pages doc, 0)
      val pg1 = Vector.sub (#pages doc, 1)
      val pg2 = Vector.sub (#pages doc, 2)
      val pg3 = Vector.sub (#pages doc, 3)

      (* Tag-preserving round-trip modify: change Page 1 orientation to 3, keep all rawTags *)
      val p1ModOpts : Tiff.encode_options = {
        byteOrder = #byteOrder doc, bigTiff = #bigTiff doc,
        compression = #compression (#info pg1), predictor = Tiff.PredHorizontal,
        storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16}, jpegQuality = 85,
        dpi = #dpi pg1, orientation = SOME 3,
        exif = #exif pg1, icc = #icc pg1, extraTags = #rawTags pg1
      }
      val p3KeepOpts : Tiff.encode_options = {
        byteOrder = #byteOrder doc, bigTiff = #bigTiff doc,
        compression = #compression (#info pg3), predictor = Tiff.PredNone,
        storage = Tiff.Strips 4, jpegQuality = 85,
        dpi = #dpi pg3, orientation = #orientation (#info pg3),
        exif = #exif pg3, icc = #icc pg3, extraTags = #rawTags pg3
      }
      val modified = Tiff.encodeDocument [
        (p0Opts, #image pg0), (p1ModOpts, #image pg1), (p2Opts, #image pg2), (p3KeepOpts, #image pg3)
      ]
      val docMod = Tiff.decodeDocument modified
      val pg1Mod = Vector.sub (#pages docMod, 1)
      val pg3Mod = Vector.sub (#pages docMod, 3)
    in
      check ("inspectHeaders sees all 4 pages", Vector.length hdrs = 4);
      check ("inspectHeaders compressions match",
             #compression (Vector.sub (hdrs, 0)) = Tiff.CcittGroup4
             andalso #compression (Vector.sub (hdrs, 1)) = Tiff.Lzw
             andalso #compression (Vector.sub (hdrs, 2)) = Tiff.Deflate
             andalso #compression (Vector.sub (hdrs, 3)) = Tiff.PackBits);
      check ("extractRawBilevelG4 works on multi-page when IFD0 is single-strip G4",
             Option.isSome (Tiff.extractRawBilevelG4 archive));
      check ("decode returns page 0 exact", Image.toCompactBytes firstOnly = Image.toCompactBytes p0Img);
      check ("page 1 tiled 16-bit exact + AdobeRGB ICC",
             Image.toCompactBytes (#image pg1) = Image.toCompactBytes p1Img
             andalso (case #icc pg1 of SOME pr => Icc.description pr = SOME "Adobe RGB (1998)" | NONE => false));
      check ("page 2 float32 Pred3 exact",
             Image.toCompactBytes (#image pg2) = Image.toCompactBytes p2Img);
      check ("page 3 indexed pixels + custom tag 65123 preserved",
             Image.getRgba8 (#image pg3, 3, 0) = (0w255, 0w255, 0w0, 0w255)
             andalso List.exists (fn (t : Tiff.raw_tag) => #tag t = 65123 andalso #bytes t = customPayload) (#rawTags pg3));
      check ("modified archive updates page 1 orientation=3 while keeping pixels & tag 65123",
             #orientation (#info pg1Mod) = SOME 3
             andalso Image.toCompactBytes (#image pg1Mod) = Image.toCompactBytes p1Img
             andalso List.exists (fn (t : Tiff.raw_tag) => #tag t = 65123 andalso #bytes t = customPayload) (#rawTags pg3Mod))
    end

  val tests =
    Test.describe "tiff/multipage"
      [Test.it "heterogeneous-archive-and-tag-preserving-modify" testHeterogeneousArchiveAndModify]
end

structure TiffMultipageTestsMain =
  Main (struct val name = "tiff/multipage" val tests = TiffMultipageTests.tests end)
val () = TiffMultipageTestsMain.main ()
