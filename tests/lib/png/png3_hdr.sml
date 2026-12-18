(* libraries: test/unit unicode checksum compress color icc exif image *)
(* PNG-3 HDR/WCG, ICC, Exif, and normative color-space precedence tests:
   cICP > iCCP > sRGB > (cHRM + gAMA) > untagged, all H.273 cICP mappings,
   unknown cICP fallback, mismatched iCCP family fallback, mDCV (R/G/B/W order),
   cLLI, eXIf (LE and BE), and encoder automatic color-space chunk emission. *)
structure Png3HdrTests =
struct
  val check = Expect.that

  fun near (eps : real) (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  val pngSig = Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]

  fun be32w w =
    let
      fun b sh = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, sh), 0wxFF)))
    in
      Word8Vector.fromList [b 0w24, b 0w16, b 0w8, b 0w0]
    end

  fun be32 n = be32w (Word32.fromInt n)

  fun mkChunk (tag : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val tagB = Byte.stringToBytes tag
      val crc = Crc32.finish (Crc32.update (Crc32.update (Crc32.init, tagB), payload))
    in
      Word8Vector.concat [be32 (Word8Vector.length payload), tagB, payload, be32w crc]
    end

  fun mkIhdr (w, h, bd, ct) =
    mkChunk ("IHDR", Word8Vector.concat [
      be32 w, be32 h,
      Word8Vector.fromList [Word8.fromInt bd, Word8.fromInt ct, 0w0, 0w0, 0w0]
    ])

  fun mkIend () = mkChunk ("IEND", Word8Vector.fromList [])

  val rgb1x1 = Image.fromBytes {
    width = 1, height = 1, layout = Image.Rgb8,
    colorSpace = Image.SRgb, alpha = Image.Opaque,
    bytes = Word8Vector.fromList [0w120, 0w180, 0w240]
  }

  val gray1x1 = Image.fromBytes {
    width = 1, height = 1, layout = Image.Gray8,
    colorSpace = Image.SGray, alpha = Image.Opaque,
    bytes = Word8Vector.fromList [0w128]
  }

  fun metaWith (f : Png.metadata -> Png.metadata) : Png.encode_options = {
    compression = Deflate.Fast,
    filter = Png.FilterNone,
    interlace = false,
    metadata = f Png.defaultMetadata
  }

  fun setColorMeta {cicp, iccp, srgbIntent, chrm, gamma} : Png.metadata = {
    cicp = cicp,
    iccp = iccp,
    srgbIntent = srgbIntent,
    chrm = chrm,
    gamma = gamma,
    mdcv = NONE,
    clli = NONE,
    exif = NONE,
    phys = NONE,
    time = NONE,
    sbit = NONE,
    background = NONE,
    trnsKey = NONE,
    texts = [],
    rawChunks = []
  }

  fun testAllCicpMappingsAndFallback () =
    let
      val cases = [
        ("SRgb", {primaries = 1, transfer = 13, matrix = 0, fullRange = true},
         fn Image.SRgb => true | _ => false),
        ("LinearSRgb", {primaries = 1, transfer = 8, matrix = 0, fullRange = true},
         fn Image.LinearSRgb => true | _ => false),
        ("DisplayP3", {primaries = 12, transfer = 13, matrix = 0, fullRange = true},
         fn Image.DisplayP3 => true | _ => false),
        ("LinearDisplayP3", {primaries = 12, transfer = 8, matrix = 0, fullRange = true},
         fn Image.LinearDisplayP3 => true | _ => false),
        ("Rec709", {primaries = 1, transfer = 1, matrix = 0, fullRange = true},
         fn Image.Rec709 => true | _ => false),
        ("Rec2020-14", {primaries = 9, transfer = 14, matrix = 0, fullRange = true},
         fn Image.Rec2020 => true | _ => false),
        ("Rec2020-15", {primaries = 9, transfer = 15, matrix = 0, fullRange = true},
         fn Image.Rec2020 => true | _ => false),
        ("Rec2100Pq", {primaries = 9, transfer = 16, matrix = 0, fullRange = true},
         fn Image.Rec2100Pq => true | _ => false),
        ("Rec2100Hlg", {primaries = 9, transfer = 18, matrix = 0, fullRange = true},
         fn Image.Rec2100Hlg => true | _ => false),
        ("Unknown-fallback-SRgb", {primaries = 2, transfer = 2, matrix = 0, fullRange = true},
         fn Image.SRgb => true | _ => false),
        ("Narrow-fallback-SRgb", {primaries = 12, transfer = 13, matrix = 0, fullRange = false},
         fn Image.SRgb => true | _ => false)
      ]
      val () = List.app (fn (name, c, pred) =>
        let
          val opts = metaWith (fn _ => setColorMeta {
            cicp = SOME c, iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = NONE
          })
          val doc = Png.decodeDocument (Png.encodeWith opts rgb1x1)
        in
          check ("cICP " ^ name ^ " colorSpace", pred (Image.colorSpace (#image doc)));
          check ("cICP " ^ name ^ " metadata preserved", #cicp (#metadata doc) = SOME c)
        end) cases

      (* cICP with matrix <> 0 must be rejected per PNG-3 section 11.3.2.2 *)
      val badCicpPng = Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 2),
        mkChunk ("cICP", Word8Vector.fromList [0w1, 0w13, 0w1, 0w1]),
        mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w0, 0w0, 0w0])),
        mkIend ()
      ]
      val gotErr =
        (ignore (Png.decode badCicpPng); NONE)
        handle Png.PngError {code, ...} => SOME code
    in
      check ("cICP matrix<>0 rejected", gotErr = SOME Png.InvalidChunk)
    end

  fun testColorSpacePrecedence () =
    let
      val p3Prof = Icc.displayP3Profile ()
      val grayProf = Icc.sgrayProfile ()
      val customChrm : Image.chromaticities = {
        wx = 0.3127, wy = 0.3290,
        rx = 0.6400, ry = 0.3300,
        gx = 0.2100, gy = 0.7100,
        bx = 0.1500, by = 0.0600
      }

      (* 1. All 5 present: cICP (Rec2100Pq) MUST win over iCCP, sRGB, cHRM+gAMA! *)
      val all5 = Png.decodeDocument (Png.encodeWith (metaWith (fn _ => setColorMeta {
        cicp = SOME {primaries = 9, transfer = 16, matrix = 0, fullRange = true},
        iccp = SOME {name = "Display P3", profile = p3Prof},
        srgbIntent = SOME Icc.Perceptual,
        chrm = SOME customChrm,
        gamma = SOME 0.45455
      })) rgb1x1)
      val () = check ("precedence 1: cICP beats iCCP/sRGB/cHRM+gAMA",
                      case Image.colorSpace (#image all5) of Image.Rec2100Pq => true | _ => false)
      val () = check ("precedence 1: metadata retains all chunks",
                      Option.isSome (#cicp (#metadata all5))
                      andalso Option.isSome (#iccp (#metadata all5))
                      andalso Option.isSome (#srgbIntent (#metadata all5))
                      andalso Option.isSome (#chrm (#metadata all5))
                      andalso Option.isSome (#gamma (#metadata all5)))

      (* 2. iCCP + sRGB + cHRM + gAMA: matching RGB iCCP MUST win over sRGB and cHRM+gAMA! *)
      val hasIccp = Png.decodeDocument (Png.encodeWith (metaWith (fn _ => setColorMeta {
        cicp = NONE,
        iccp = SOME {name = "Display P3", profile = p3Prof},
        srgbIntent = SOME Icc.Perceptual,
        chrm = SOME customChrm,
        gamma = SOME 0.45455
      })) rgb1x1)
      val () = check ("precedence 2: matching RGB iCCP beats sRGB/cHRM+gAMA",
                      case Image.colorSpace (#image hasIccp) of
                        Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Rgb
                      | _ => false)

      (* 2b. Mismatched iCCP family (Gray ICC on RGB PNG) -> preserve metadata.iccp, fall back to sRGB! *)
      val mismatchOnRgb = Png.decodeDocument (Png.encodeWith (metaWith (fn _ => setColorMeta {
        cicp = NONE,
        iccp = SOME {name = "sGray", profile = grayProf},
        srgbIntent = NONE,
        chrm = SOME customChrm,
        gamma = SOME 0.5
      })) rgb1x1)
      val () = check ("mismatched Gray ICC on RGB falls back to cHRM+gAMA",
                      case Image.colorSpace (#image mismatchOnRgb) of
                        Image.CustomRgbChromaticities {gamma, ...} => near 1e~3 (gamma, 2.0)
                      | _ => false)
      val () = check ("mismatched Gray ICC metadata still preserved",
                      Option.isSome (#iccp (#metadata mismatchOnRgb)))

      (* 2c. Mismatched RGB ICC on Gray PNG -> preserve metadata.iccp, fall back to GrayGamma! *)
      val mismatchOnGray = Png.decodeDocument (Png.encodeWith (metaWith (fn _ => setColorMeta {
        cicp = NONE,
        iccp = SOME {name = "P3", profile = p3Prof},
        srgbIntent = NONE,
        chrm = NONE,
        gamma = SOME 0.5
      })) gray1x1)
      val () = check ("mismatched RGB ICC on Gray falls back to GrayGamma(2.0)",
                      case Image.colorSpace (#image mismatchOnGray) of
                        Image.GrayGamma g => near 1e~3 (g, 2.0)
                      | _ => false)
      val () = check ("mismatched RGB ICC on Gray metadata preserved",
                      Option.isSome (#iccp (#metadata mismatchOnGray)))

      (* 2d. Matching Gray ICC on Gray PNG -> tags Image.IccProfile! *)
      val matchOnGray = Png.decodeDocument (Png.encodeWith (metaWith (fn _ => setColorMeta {
        cicp = NONE,
        iccp = SOME {name = "sGray", profile = grayProf},
        srgbIntent = SOME Icc.Perceptual,
        chrm = NONE,
        gamma = SOME 0.5
      })) gray1x1)
      val () = check ("matching Gray ICC tags Gray PNG",
                      case Image.colorSpace (#image matchOnGray) of
                        Image.IccProfile {profile, ...} => Icc.dataSpace profile = Icc.Gray
                      | _ => false)

      (* 3. sRGB + cHRM + gAMA: sRGB MUST win over cHRM+gAMA! *)
      val hasSrgb = Png.decodeDocument (Png.encodeWith (metaWith (fn _ => setColorMeta {
        cicp = NONE,
        iccp = NONE,
        srgbIntent = SOME Icc.RelativeColorimetric,
        chrm = SOME customChrm,
        gamma = SOME 0.5
      })) rgb1x1)
      val () = check ("precedence 3: sRGB beats cHRM+gAMA",
                      case Image.colorSpace (#image hasSrgb) of Image.SRgb => true | _ => false)

      (* 4. cHRM + gAMA alone -> CustomRgbChromaticities (1.0 / gamma) *)
      val hasChrmGama = Png.decodeDocument (Png.encodeWith (metaWith (fn _ => setColorMeta {
        cicp = NONE, iccp = NONE, srgbIntent = NONE,
        chrm = SOME customChrm, gamma = SOME 0.45455
      })) rgb1x1)
      val () = check ("precedence 4: cHRM+gAMA -> CustomRgbChromaticities",
                      case Image.colorSpace (#image hasChrmGama) of
                        Image.CustomRgbChromaticities {chromaticities, gamma} =>
                          near 1e~4 (#rx chromaticities, 0.64)
                          andalso near 1e~4 (#gy chromaticities, 0.71)
                          andalso near 1e~3 (gamma, 1.0 / 0.45455)
                      | _ => false)

      (* 5. Untagged RGB -> SRgb, untagged Gray -> SGray *)
      val untaggedRgb = Png.decode (Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 2),
        mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w1, 0w2, 0w3])),
        mkIend ()
      ])
      val untaggedGray = Png.decode (Word8Vector.concat [
        pngSig, mkIhdr (1, 1, 8, 0),
        mkChunk ("IDAT", Zlib.compress Deflate.Default (Word8Vector.fromList [0w0, 0w55])),
        mkIend ()
      ])
    in
      check ("precedence 5: untagged RGB -> SRgb",
             case Image.colorSpace untaggedRgb of Image.SRgb => true | _ => false);
      check ("precedence 5: untagged Gray -> SGray",
             case Image.colorSpace untaggedGray of Image.SGray => true | _ => false)
    end

  fun testMdcvClliExifRoundTrip () =
    let
      val mdcv : Png.mdcv = {
        rx = 0.68000, ry = 0.32000,
        gx = 0.26500, gy = 0.69000,
        bx = 0.15000, by = 0.06000,
        wx = 0.31270, wy = 0.32900,
        maxLuminance = 1000.0,
        minLuminance = 0.0050
      }
      val clli : Png.clli = {maxCll = 1000.5, maxFall = 400.25}
      val exLe = Exif.set (
        Exif.setDpi (Exif.setOrientation (Exif.empty, 6), {x = 300.0, y = 300.0}),
        {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneHDR"})
      val exBe = Exif.parse (Exif.toBytes Exif.BigEndian exLe)

      val meta : Png.metadata = {
        cicp = SOME {primaries = 9, transfer = 16, matrix = 0, fullRange = true},
        iccp = NONE, srgbIntent = NONE, chrm = NONE, gamma = NONE,
        mdcv = SOME mdcv,
        clli = SOME clli,
        exif = SOME exBe,
        phys = NONE, time = NONE, sbit = NONE, background = NONE,
        trnsKey = NONE, texts = [], rawChunks = []
      }
      val encoded = Png.encodeWith {
        compression = Deflate.Default, filter = Png.Adaptive,
        interlace = false, metadata = meta
      } rgb1x1
      val doc = Png.decodeDocument encoded
      val dm = #metadata doc
    in
      check ("mDCV round-trip R/G/B/W and luminance",
             case #mdcv dm of
               SOME m =>
                 near 1e~5 (#rx m, 0.68) andalso near 1e~5 (#ry m, 0.32)
                 andalso near 1e~5 (#gx m, 0.265) andalso near 1e~5 (#gy m, 0.69)
                 andalso near 1e~5 (#bx m, 0.15) andalso near 1e~5 (#by m, 0.06)
                 andalso near 1e~5 (#wx m, 0.3127) andalso near 1e~5 (#wy m, 0.3290)
                 andalso near 1e~4 (#maxLuminance m, 1000.0)
                 andalso near 1e~4 (#minLuminance m, 0.0050)
             | NONE => false);
      check ("cLLI round-trip",
             case #clli dm of
               SOME c => near 1e~4 (#maxCll c, 1000.5) andalso near 1e~4 (#maxFall c, 400.25)
             | NONE => false);
      check ("eXIf BigEndian round-trip",
             case #exif dm of
               SOME ex =>
                 Exif.byteOrder ex = Exif.BigEndian
                 andalso Exif.orientation ex = SOME 6
                 andalso Exif.make ex = SOME "RuneHDR"
             | NONE => false)
    end

  fun testAutoEmitColorChunks () =
    let
      fun rtSpace (name, cs, lay, bytes, pred) =
        let
          val img = Image.fromBytes {
            width = 1, height = 1, layout = lay,
            colorSpace = cs, alpha = Image.Opaque, bytes = bytes
          }
          val doc = Png.decodeDocument (Png.encode img)
        in
          check ("auto-emit " ^ name, pred (Image.colorSpace (#image doc)))
        end
      val rgb3 = Word8Vector.fromList [0w10, 0w20, 0w30]
      val g1 = Word8Vector.fromList [0w128]
      val customC : Image.chromaticities = {
        wx = 0.3127, wy = 0.3290, rx = 0.64, ry = 0.33,
        gx = 0.30, gy = 0.60, bx = 0.15, by = 0.06
      }
    in
      rtSpace ("DisplayP3 -> cICP", Image.DisplayP3, Image.Rgb8, rgb3,
               fn Image.DisplayP3 => true | _ => false);
      rtSpace ("LinearSRgb -> cICP", Image.LinearSRgb, Image.Rgb8, rgb3,
               fn Image.LinearSRgb => true | _ => false);
      rtSpace ("Rec2020 -> cICP", Image.Rec2020, Image.Rgb8, rgb3,
               fn Image.Rec2020 => true | _ => false);
      rtSpace ("Rec2100Pq -> cICP", Image.Rec2100Pq, Image.Rgb8, rgb3,
               fn Image.Rec2100Pq => true | _ => false);
      rtSpace ("Rec2100Hlg -> cICP", Image.Rec2100Hlg, Image.Rgb8, rgb3,
               fn Image.Rec2100Hlg => true | _ => false);
      rtSpace ("AdobeRgb1998 -> iCCP", Image.AdobeRgb1998, Image.Rgb8, rgb3,
               fn Image.IccProfile {profile, ...} => Icc.description profile = SOME "Adobe RGB (1998)" | _ => false);
      rtSpace ("IccProfile -> iCCP",
               Image.IccProfile {profile = Icc.displayP3Profile (), intent = Icc.Perceptual},
               Image.Rgb8, rgb3,
               fn Image.IccProfile {profile, ...} => Icc.description profile = SOME "Display P3" | _ => false);
      rtSpace ("CustomRgbChromaticities -> cHRM+gAMA",
               Image.CustomRgbChromaticities {chromaticities = customC, gamma = 2.4},
               Image.Rgb8, rgb3,
               fn Image.CustomRgbChromaticities {gamma, ...} => near 1e~3 (gamma, 2.4) | _ => false);
      rtSpace ("GrayGamma -> gAMA", Image.GrayGamma 2.2, Image.Gray8, g1,
               fn Image.GrayGamma g => near 1e~3 (g, 2.2) | _ => false);
      rtSpace ("LinearGray -> gAMA(1.0)", Image.LinearGray, Image.Gray8, g1,
               fn Image.GrayGamma g => near 1e~4 (g, 1.0) | _ => false)
    end

  val tests =
    Test.describe "png/png3_hdr"
      [Test.it "cicp-h273-mappings-and-fallback" testAllCicpMappingsAndFallback,
       Test.it "png3-color-space-precedence" testColorSpacePrecedence,
       Test.it "mdcv-clli-exif-roundtrip" testMdcvClliExifRoundTrip,
       Test.it "auto-emit-color-chunks" testAutoEmitColorChunks]
end

structure Png3HdrTestsMain =
  Main (struct val name = "png/png3_hdr" val tests = Png3HdrTests.tests end)
val () = Png3HdrTestsMain.main ()
