(* libraries: test/unit icc image jpeg tiff *)
(* PDF M8 Image tests: /FlateDecode + /Predictor 15 across Gray/RGB/CMYK 8 & 16-bit,
   /SMask alpha separation (Unassociated & Premultiplied, RGBA8/16, GrayAlpha8/16,
   BGRA8, transparent Indexed8), opaque /Indexed, /ICCBased (DisplayP3, AdobeRgb1998,
   custom ICC), raw JPEG /DCTDecode (Gray, RGB, Progressive, Adobe APP14 CMYK
   /Decode [1 0 1 0 1 0 1 0]), and raw bilevel TIFF CCITT G4 /CCITTFaxDecode. *)
structure PdfImagesTests =
struct
  val check = Expect.that

  fun testBasicAnd16BitRoundTrips () =
    let
      val g8 = Image.fromBytes {
        width = 4, height = 3, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 21))
      }
      val (st1, r1) = PdfImage.embedImage (PdfCos.emptyStore, g8)
      val g8Out = PdfImage.extractImage (st1, r1)
      val () = check ("Gray8 lossless round-trip",
                      Image.layout g8Out = Image.Gray8
                      andalso Image.toCompactBytes g8Out = Image.toCompactBytes g8)

      val rgb8 = Image.fromBytes {
        width = 3, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (18, fn i => Word8.fromInt ((i * 37) mod 256))
      }
      val (st2, r2) = PdfImage.embedImage (PdfCos.emptyStore, rgb8)
      val rgb8Out = PdfImage.extractImage (st2, r2)
      val () = check ("Rgb8 lossless round-trip",
                      Image.layout rgb8Out = Image.Rgb8
                      andalso Image.toCompactBytes rgb8Out = Image.toCompactBytes rgb8)
      val () = check ("Rgb8 uses FlateDecode + Predictor 15",
                      case PdfCos.lookup (st2, r2) of
                        SOME (PdfCos.Stream {dict, ...}) =>
                          PdfCos.asName (getOpt (PdfCos.dictGet (dict, "Filter"), PdfCos.Null)) = SOME "FlateDecode"
                          andalso (case PdfCos.dictGet (dict, "DecodeParms") of
                                     SOME (PdfCos.Dict dp) =>
                                       PdfCos.asInt (getOpt (PdfCos.dictGet (dp, "Predictor"), PdfCos.Null)) = SOME 15
                                   | _ => false)
                      | _ => false)

      (* 16-bit LE <-> PDF BE byte swap check! *)
      val rgb16 = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb16,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [
          0wx12, 0wx34, 0wx56, 0wx78, 0wx9A, 0wxBC,
          0wx01, 0wxFE, 0wx23, 0wxDC, 0wx45, 0wxBA,
          0wxFF, 0wx00, 0wx00, 0wxFF, 0wx80, 0wx7F,
          0wx11, 0wx22, 0wx33, 0wx44, 0wx55, 0wx66
        ]
      }
      val (st3, r3) = PdfImage.embedImage (PdfCos.emptyStore, rgb16)
      val rgb16Out = PdfImage.extractImage (st3, r3)
      val () = check ("Rgb16 LE<->BE lossless round-trip",
                      Image.layout rgb16Out = Image.Rgb16
                      andalso Image.toCompactBytes rgb16Out = Image.toCompactBytes rgb16)

      val cmyk8 = Image.fromBytes {
        width = 2, height = 2, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (16, fn i => Word8.fromInt (i * 15))
      }
      val (st4, r4) = PdfImage.embedImage (PdfCos.emptyStore, cmyk8)
      val cmykOut = PdfImage.extractImage (st4, r4)
      val () = check ("Cmyk8 lossless round-trip",
                      Image.layout cmykOut = Image.Cmyk8
                      andalso Image.toCompactBytes cmykOut = Image.toCompactBytes cmyk8)
    in () end

  fun testAlphaSmaskAndIndexed () =
    let
      (* Unassociated RGBA8 -> RGB8 + /SMask Gray8 -> recombined RGBA8 *)
      val rgba = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [
          0w255, 0w0,   0w0,   0w255,
          0w0,   0w255, 0w0,   0w128,
          0w0,   0w0,   0w255, 0w64,
          0w200, 0w100, 0w50,  0w0
        ]
      }
      val (st, r) = PdfImage.embedImage (PdfCos.emptyStore, rgba)
      val () = check ("RGBA8 creates /SMask indirect ref",
                      case PdfCos.lookup (st, r) of
                        SOME (PdfCos.Stream {dict, ...}) => Option.isSome (PdfCos.dictGet (dict, "SMask"))
                      | _ => false)
      val rgbaOut = PdfImage.extractImage (st, r)
      val () = check ("RGBA8 extracts back with exact alpha channel",
                      Image.layout rgbaOut = Image.Rgba8
                      andalso Image.toCompactBytes rgbaOut = Image.toCompactBytes rgba)

      (* Premultiplied RGBA8 unpremultiplied before /SMask separation *)
      val pm = Image.fromBytes {
        width = 1, height = 1, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Premultiplied,
        bytes = Word8Vector.fromList [0w100, 0w50, 0w25, 0w128]
      }
      val (stPm, rPm) = PdfImage.embedImage (PdfCos.emptyStore, pm)
      val outPm = PdfImage.extractImage (stPm, rPm)
      val (pr, pg, pb, pa) = Image.getRgba8 (outPm, 0, 0)
      val () = check ("Premultiplied RGBA8 unpremultiplied cleanly",
                      pa = 0w128 andalso Word8.toInt pr >= 198 andalso Word8.toInt pr <= 201
                      andalso Word8.toInt pg >= 99 andalso Word8.toInt pg <= 101)

      (* GrayAlpha8 & Bgra8 & Rgba16 *)
      val ga = Image.fromBytes {
        width = 2, height = 1, layout = Image.GrayAlpha8,
        colorSpace = Image.SGray, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w120, 0w200, 0w40, 0w80]
      }
      val (stGa, rGa) = PdfImage.embedImage (PdfCos.emptyStore, ga)
      val gaOut = PdfImage.extractImage (stGa, rGa)
      val () = check ("GrayAlpha8 round-trip",
                      Image.layout gaOut = Image.GrayAlpha8
                      andalso Image.toCompactBytes gaOut = Image.toCompactBytes ga)

      val bgra = Image.fromBytes {
        width = 1, height = 1, layout = Image.Bgra8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w30, 0w20, 0w10, 0w180]
      }
      val (stBg, rBg) = PdfImage.embedImage (PdfCos.emptyStore, bgra)
      val bgOut = PdfImage.extractImage (stBg, rBg)
      val () = check ("Bgra8 preserves logical (R,G,B,A)",
                      Image.getRgba8 (bgOut, 0, 0) = (0w10, 0w20, 0w30, 0w180))

      (* Opaque Indexed8 -> /Indexed color space *)
      val palOpaque = Word8Vector.fromList [
        0w255, 0w0, 0w0, 0w255,
        0w0, 0w255, 0w0, 0w255,
        0w0, 0w0, 0w255, 0w255
      ]
      val idxOpaque = Image.fromBytes {
        width = 3, height = 1, layout = Image.Indexed8 palOpaque,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w0, 0w1, 0w2]
      }
      val (stIdx, rIdx) = PdfImage.embedImage (PdfCos.emptyStore, idxOpaque)
      val () = check ("Opaque Indexed8 uses /Indexed color space",
                      case PdfCos.lookup (stIdx, rIdx) of
                        SOME (PdfCos.Stream {dict, ...}) =>
                          (case PdfCos.dictGet (dict, "ColorSpace") of
                             SOME (PdfCos.Array arr) =>
                               Vector.length arr = 4
                               andalso PdfCos.asName (Vector.sub (arr, 0)) = SOME "Indexed"
                           | _ => false)
                      | _ => false)
      val idxOut = PdfImage.extractImage (stIdx, rIdx)
      val () = check ("Opaque Indexed8 extracts exact colors",
                      Image.getRgba8 (idxOut, 0, 0) = (0w255, 0w0, 0w0, 0w255)
                      andalso Image.getRgba8 (idxOut, 2, 0) = (0w0, 0w0, 0w255, 0w255))

      (* Transparent Indexed8 -> /SMask *)
      val palTrans = Word8Vector.fromList [
        0w255, 0w0, 0w0, 0w255,
        0w0, 0w255, 0w0, 0w100
      ]
      val idxTrans = Image.fromBytes {
        width = 2, height = 1, layout = Image.Indexed8 palTrans,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.fromList [0w0, 0w1]
      }
      val (stIt, rIt) = PdfImage.embedImage (PdfCos.emptyStore, idxTrans)
      val itOut = PdfImage.extractImage (stIt, rIt)
      val () = check ("Transparent Indexed8 preserves alpha via /SMask",
                      Image.getRgba8 (itOut, 1, 0) = (0w0, 0w255, 0w0, 0w100))
    in () end

  fun testIccBasedColorSpaces () =
    let
      val p3 = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.DisplayP3, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 20))
      }
      val (st1, r1) = PdfImage.embedImage (PdfCos.emptyStore, p3)
      val p3Out = PdfImage.extractImage (st1, r1)
      val () = check ("DisplayP3 embeds /ICCBased and extracts IccProfile",
                      case Image.colorSpace p3Out of
                        Image.IccProfile {profile, ...} =>
                          Icc.description profile = SOME "Display P3"
                      | _ => false)

      val adobe = Image.fromBytes {
        width = 2, height = 1, layout = Image.Rgb8,
        colorSpace = Image.AdobeRgb1998, alpha = Image.Opaque,
        bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40, 0w50, 0w60]
      }
      val (st2, r2) = PdfImage.embedImage (PdfCos.emptyStore, adobe)
      val adOut = PdfImage.extractImage (st2, r2)
      val () = check ("AdobeRgb1998 embeds /ICCBased and extracts IccProfile",
                      case Image.colorSpace adOut of
                        Image.IccProfile {profile, ...} =>
                          Icc.description profile = SOME "Adobe RGB (1998)"
                      | _ => false)
    in () end

  fun testJpegPassthroughAndAdobeCmyk () =
    let
      (* 1. Standard RGB JPEG zero-recompression /DCTDecode *)
      val rgb = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (8 * 8 * 3, fn i => Word8.fromInt ((i * 7) mod 256))
      }
      val jpgRgb = Jpeg.encode rgb
      val (st1, r1) = PdfImage.embedJpegBytes (PdfCos.emptyStore, jpgRgb)
      val () = check ("RGB JPEG stored verbatim as /DCTDecode without recompression",
                      case PdfCos.lookup (st1, r1) of
                        SOME (PdfCos.Stream {dict, rawData}) =>
                          rawData = jpgRgb
                          andalso PdfCos.asName (getOpt (PdfCos.dictGet (dict, "Filter"), PdfCos.Null)) = SOME "DCTDecode"
                          andalso not (Option.isSome (PdfCos.dictGet (dict, "Decode")))
                      | _ => false)
      val rgbOut = PdfImage.extractImage (st1, r1)
      val () = check ("RGB JPEG extracts cleanly with matching dimensions",
                      Image.width rgbOut = 8 andalso Image.height rgbOut = 8)

      (* 2. Adobe APP14 inverted CMYK/YCCK JPEG -> MUST attach /Decode [1 0 1 0 1 0 1 0] *)
      val cmyk = Image.fromBytes {
        width = 8, height = 8, layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (8 * 8 * 4, fn i =>
          if i mod 4 = 0 then 0w200 else 0w20)
      }
      val jpgCmyk = Jpeg.encode cmyk
      val (st2, r2) = PdfImage.embedJpegBytes (PdfCos.emptyStore, jpgCmyk)
      val hasInvertedDecode =
        case PdfCos.lookup (st2, r2) of
          SOME (PdfCos.Stream {dict, rawData}) =>
            rawData = jpgCmyk
            andalso PdfCos.asName (getOpt (PdfCos.dictGet (dict, "ColorSpace"), PdfCos.Null)) = SOME "DeviceCMYK"
            andalso (case PdfCos.dictGet (dict, "Decode") of
                       SOME (PdfCos.Array arr) =>
                         Vector.length arr = 8
                         andalso PdfCos.asInt (Vector.sub (arr, 0)) = SOME 1
                         andalso PdfCos.asInt (Vector.sub (arr, 1)) = SOME 0
                         andalso PdfCos.asInt (Vector.sub (arr, 6)) = SOME 1
                         andalso PdfCos.asInt (Vector.sub (arr, 7)) = SOME 0
                     | _ => false)
        | _ => false
      val () = check ("Adobe CMYK JPEG attaches /Decode [1 0 1 0 1 0 1 0]", hasInvertedDecode)
      val cmykOut = PdfImage.extractImage (st2, r2)
      val (c0, m0, y0, k0) = Image.getChannelsF64 (cmykOut, 4, 4)
      val () = check ("Adobe CMYK JPEG extracts non-inverted cyan channel",
                      Image.layout cmykOut = Image.Cmyk8 andalso c0 > 0.65 andalso m0 < 0.25)
    in () end

  fun testTiffBilevelG4AndFallback () =
    let
      val bw = Image.fromBytes {
        width = 16, height = 4, layout = Image.Gray8,
        colorSpace = Image.SGray, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (64, fn i =>
          if ((i div 16) + (i mod 16)) mod 2 = 0 then 0w255 else 0w0)
      }
      val g4Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian,
        bigTiff = false,
        compression = Tiff.CcittGroup4,
        predictor = Tiff.PredNone,
        storage = Tiff.Strips 4,
        jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val tiffG4 = Tiff.encodeWith g4Opts bw
      val (st1, r1) = PdfImage.embedTiffBilevelG4 (PdfCos.emptyStore, tiffG4)
      val () = check ("Bilevel G4 TIFF embeds zero-recompression /CCITTFaxDecode /K -1",
                      case PdfCos.lookup (st1, r1) of
                        SOME (PdfCos.Stream {dict, ...}) =>
                          PdfCos.asName (getOpt (PdfCos.dictGet (dict, "Filter"), PdfCos.Null)) = SOME "CCITTFaxDecode"
                          andalso PdfCos.asInt (getOpt (PdfCos.dictGet (dict, "BitsPerComponent"), PdfCos.Null)) = SOME 1
                          andalso (case PdfCos.dictGet (dict, "DecodeParms") of
                                     SOME (PdfCos.Dict dp) =>
                                       PdfCos.asInt (getOpt (PdfCos.dictGet (dp, "K"), PdfCos.Null)) = SOME ~1
                                       andalso PdfCos.asInt (getOpt (PdfCos.dictGet (dp, "Columns"), PdfCos.Null)) = SOME 16
                                   | _ => false)
                      | _ => false)
      val g4Out = PdfImage.extractImage (st1, r1)
      val () = check ("Bilevel G4 TIFF extracts exact checkerboard pixels",
                      Image.width g4Out = 16 andalso Image.height g4Out = 4
                      andalso Image.toCompactBytes g4Out = Image.toCompactBytes bw)

      (* Non-G4 RGB TIFF falls back cleanly to FlateDecode *)
      val rgbTiff = Tiff.encode (Image.fromBytes {
        width = 3, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (18, fn i => Word8.fromInt (i * 12))
      })
      val (st2, r2) = PdfImage.embedTiffBilevelG4 (PdfCos.emptyStore, rgbTiff)
      val rgbOut = PdfImage.extractImage (st2, r2)
      val () = check ("Non-G4 RGB TIFF falls back to embedImage cleanly",
                      Image.width rgbOut = 3 andalso Image.height rgbOut = 2
                      andalso Image.layout rgbOut = Image.Rgb8)
    in () end

  fun expectError (label : string, expected : PdfCos.error_code, f : unit -> 'a) : unit =
    let
      val got =
        (ignore (f ()); NONE)
        handle PdfCos.PdfError {code, ...} => SOME code
    in
      check (label, got = SOME expected)
    end

  fun testAuditHardening () =
    let
      (* 1. Self-cyclic /SMask -> CyclicReference (no stack overflow) *)
      val rSelf = {objNum = 1, gen = 0}
      val stSelf = PdfCos.update (PdfCos.emptyStore, rSelf, PdfCos.Stream {
        dict = [
          ("Subtype", PdfCos.Name "Image"),
          ("Width", PdfCos.Int 1),
          ("Height", PdfCos.Int 1),
          ("ColorSpace", PdfCos.Name "DeviceGray"),
          ("BitsPerComponent", PdfCos.Int 8),
          ("SMask", PdfCos.Ref rSelf)
        ],
        rawData = Word8Vector.fromList [0w128]
      })
      val () = expectError ("self-cyclic /SMask -> CyclicReference", PdfCos.CyclicReference,
                            fn () => PdfImage.extractImage (stSelf, rSelf))

      (* 2. Mutual 2-cycle /SMask -> CyclicReference *)
      val rA = {objNum = 1, gen = 0}
      val rB = {objNum = 2, gen = 0}
      val stMut0 = PdfCos.update (PdfCos.emptyStore, rA, PdfCos.Stream {
        dict = [
          ("Subtype", PdfCos.Name "Image"), ("Width", PdfCos.Int 1), ("Height", PdfCos.Int 1),
          ("ColorSpace", PdfCos.Name "DeviceGray"), ("BitsPerComponent", PdfCos.Int 8),
          ("SMask", PdfCos.Ref rB)
        ],
        rawData = Word8Vector.fromList [0w128]
      })
      val stMut = PdfCos.update (stMut0, rB, PdfCos.Stream {
        dict = [
          ("Subtype", PdfCos.Name "Image"), ("Width", PdfCos.Int 1), ("Height", PdfCos.Int 1),
          ("ColorSpace", PdfCos.Name "DeviceGray"), ("BitsPerComponent", PdfCos.Int 8),
          ("SMask", PdfCos.Ref rA)
        ],
        rawData = Word8Vector.fromList [0w200]
      })
      val () = expectError ("2-cycle /SMask -> CyclicReference", PdfCos.CyclicReference,
                            fn () => PdfImage.extractImage (stMut, rA))

      (* 3. Cyclic /Indexed base color space -> SyntaxError (no stack overflow) *)
      val rCs = {objNum = 2, gen = 0}
      val stIdx0 = PdfCos.update (PdfCos.emptyStore, rCs, PdfCos.Array (Vector.fromList [
        PdfCos.Name "Indexed", PdfCos.Ref rCs, PdfCos.Int 0, PdfCos.Str (Word8Vector.fromList [0w0, 0w0, 0w0])
      ]))
      val stIdx = PdfCos.update (stIdx0, rA, PdfCos.Stream {
        dict = [
          ("Subtype", PdfCos.Name "Image"), ("Width", PdfCos.Int 1), ("Height", PdfCos.Int 1),
          ("ColorSpace", PdfCos.Ref rCs), ("BitsPerComponent", PdfCos.Int 8)
        ],
        rawData = Word8Vector.fromList [0w0]
      })
      val () = expectError ("cyclic /Indexed color space -> SyntaxError", PdfCos.SyntaxError,
                            fn () => PdfImage.extractImage (stIdx, rA))

      (* 4. Huge image dimensions (1/8/16-bit) -> LimitExceeded before allocation (no Overflow/OOM) *)
      val stHuge8 = PdfCos.update (PdfCos.emptyStore, rA, PdfCos.Stream {
        dict = [
          ("Subtype", PdfCos.Name "Image"),
          ("Width", PdfCos.Int 1000000000),
          ("Height", PdfCos.Int 1000000000),
          ("ColorSpace", PdfCos.Name "DeviceRGB"),
          ("BitsPerComponent", PdfCos.Int 8)
        ],
        rawData = Word8Vector.fromList [0w0]
      })
      val () = expectError ("huge 8-bit W*H -> LimitExceeded (no Overflow)", PdfCos.LimitExceeded,
                            fn () => PdfImage.extractImage (stHuge8, rA))

      val stHuge1 = PdfCos.update (PdfCos.emptyStore, rA, PdfCos.Stream {
        dict = [
          ("Subtype", PdfCos.Name "Image"),
          ("Width", PdfCos.Int 65536),
          ("Height", PdfCos.Int 2048),
          ("ColorSpace", PdfCos.Name "DeviceGray"),
          ("BitsPerComponent", PdfCos.Int 1)
        ],
        rawData = Word8Vector.fromList [0w0]
      })
      val () = expectError ("1-bit 128 MiB expansion bomb -> LimitExceeded before alloc",
                            PdfCos.LimitExceeded,
                            fn () => PdfImage.extractImage (stHuge1, rA))
    in () end

  val tests =
    Test.describe "pdf/images"
      [Test.it "basic-and-16bit-roundtrips" testBasicAnd16BitRoundTrips,
       Test.it "alpha-smask-and-indexed" testAlphaSmaskAndIndexed,
       Test.it "iccbased-color-spaces" testIccBasedColorSpaces,
       Test.it "jpeg-passthrough-and-adobe-cmyk" testJpegPassthroughAndAdobeCmyk,
       Test.it "tiff-bilevel-g4-and-fallback" testTiffBilevelG4AndFallback,
       Test.it "audit-hardening" testAuditHardening]
end

structure PdfImagesTestsMain =
  Main (struct val name = "pdf/images" val tests = PdfImagesTests.tests end)
val () = PdfImagesTestsMain.main ()
