(* Standalone example: 3-page archival TIFF 6.0 and 64-bit BigTIFF workflow
   covering CCITT Group 4 bilevel scans with O(1) raw G4 extraction, 16-bit
   tiled Adobe RGB (1998) with LZW/Horizontal predictor, ICC v4.4, Exif, and
   preserved custom raw tags, plus 32-bit IEEE float scientific data with
   Deflate/FloatingPoint predictor. *)
structure TiffMultipageArchiveExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("multipage_archive failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun vecEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun loop i =
        if i >= n then true
        else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
        else loop (i + 1)
    in
      n = Word8Vector.length b andalso loop 0
    end

  fun compressionName (c : Tiff.compression) : string =
    case c of
      Tiff.Uncompressed => "Uncompressed"
    | Tiff.Ccitt1D => "Ccitt1D"
    | Tiff.CcittGroup3 => "CcittGroup3"
    | Tiff.CcittGroup4 => "CcittGroup4"
    | Tiff.Lzw => "Lzw"
    | Tiff.Jpeg => "Jpeg"
    | Tiff.Deflate => "Deflate"
    | Tiff.PackBits => "PackBits"

  fun orderName (o' : Tiff.byte_order) : string =
    case o' of
      Tiff.LittleEndian => "II/LE"
    | Tiff.BigEndian => "MM/BE"

  fun findRawTag (tags : Tiff.raw_tag list, tagId : int) : Tiff.raw_tag option =
    List.find (fn (t : Tiff.raw_tag) => #tag t = tagId) tags

  (* Page 1: 64x48 pure bilevel scan (0w0 black / 0w255 white) with crisp
     document frame, crosshairs, and barcode bars for CCITT Group 4. *)
  fun buildBilevelScan () : Image.t =
    let
      val w = 64
      val h = 48
      val bytes = Word8Vector.tabulate (w * h, fn idx =>
        let
          val x = idx mod w
          val y = idx div w
          val border = x < 3 orelse x >= w - 3 orelse y < 3 orelse y >= h - 3
          val headerBar = y >= 7 andalso y <= 11 andalso x >= 8 andalso x < w - 8
          val stripe = y >= 16 andalso y <= 30 andalso x >= 8 andalso x < 40
                       andalso ((x div 3 + y div 5) mod 2 = 0)
          val fiducial = x >= 46 andalso x <= 56 andalso y >= 18 andalso y <= 28
                         andalso (x = 51 orelse y = 23)
          val ruleLine = y = 38 andalso x >= 8 andalso x < w - 8
          val isBlack = border orelse headerBar orelse stripe orelse fiducial orelse ruleLine
        in
          if isBlack then 0w0 else 0w255
        end)
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Gray8,
        colorSpace = Image.SGray,
        alpha = Image.Opaque,
        bytes = bytes
      }
    end

  (* Page 2: 32x24 16-bit AdobeRGB1998 archival color plate with smooth ramps
     and distinct corner patches to exercise LZW + Horizontal predictor tiles. *)
  fun buildAdobe16Plate () : Image.t =
    let
      val w = 32
      val h = 24
    in
      Image.tabulate {
        width = w,
        height = h,
        layout = Image.Rgb16,
        colorSpace = Image.AdobeRgb1998,
        alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val u = Real.fromInt x / Real.fromInt (w - 1)
          val v = Real.fromInt y / Real.fromInt (h - 1)
        in
          if x < 6 andalso y < 6 then (0.05, 0.94, 0.12, 1.0)
          else if x >= w - 6 andalso y >= h - 6 then (0.91, 0.14, 0.22, 1.0)
          else (0.10 + 0.80 * u, 0.12 + 0.78 * (1.0 - v), 0.15 + 0.70 * (0.4 * u + 0.6 * v), 1.0)
        end)
    end

  (* Page 3: 24x16 32-bit IEEE float scientific grid in LinearSRgb with
     signed and extended-range values for Deflate + FloatingPoint predictor. *)
  fun buildFloat32Grid () : Image.t =
    let
      val w = 24
      val h = 16
    in
      Image.tabulate {
        width = w,
        height = h,
        layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb,
        alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val fx = Real.fromInt x
          val fy = Real.fromInt y
          val r = fx * 0.125 - 0.75
          val g = fy * 0.25 + 0.0625
          val b = (fx + fy) * 0.03125
        in
          (r, g, b, 1.0)
        end)
    end

  fun verifyFloatChannelsExact (a : Image.t, b : Image.t) : bool =
    let
      val w = Image.width a
      val h = Image.height a
      fun sameF (u : real, v : real) : bool =
        Real.== (u, v)
      fun loop (x, y) =
        if y >= h then true
        else if x >= w then loop (0, y + 1)
        else
          let
            val (a0, a1, a2, a3) = Image.getChannelsF64 (a, x, y)
            val (b0, b1, b2, b3) = Image.getChannelsF64 (b, x, y)
          in
            if sameF (a0, b0) andalso sameF (a1, b1)
               andalso sameF (a2, b2) andalso sameF (a3, b3)
            then loop (x + 1, y)
            else false
          end
    in
      w = Image.width b andalso h = Image.height b andalso loop (0, 0)
    end

  fun main () =
    let
      val page1Src = buildBilevelScan ()
      val page2Src = buildAdobe16Plate ()
      val page3Src = buildFloat32Grid ()
      val adobeProf = Icc.adobeRgb1998Profile ()

      (* Build Page 2 Exif metadata + custom private raw_tag (65000). *)
      val ex0 = Exif.empty
      val ex1 = Exif.set (ex0, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneArchive"})
      val ex2 = Exif.set (ex1, {ifd = Exif.Ifd0, tag = 0x0110, value = Exif.Ascii "RA-16T"})
      val ex3 = Exif.set (ex2, {ifd = Exif.Ifd0, tag = 0x0131, value = Exif.Ascii "Rune TIFF 6.0"})
      val ex4 = Exif.set (ex3, {ifd = Exif.ExifIfd, tag = 0x9003, value = Exif.Ascii "2026:12:07 12:00:00"})
      val ex5 = Exif.setDpi (ex4, {x = 300.0, y = 300.0})
      val exifInit = Exif.setOrientation (ex5, 6)

      val customTagId = 65000
      val customPayload = Byte.stringToBytes "RUNE-ARCHIVE-BATCH-01"
      val customTag : Tiff.raw_tag = {
        tag = customTagId,
        fieldType = 7, (* UNDEFINED: byte-order independent *)
        count = Word8Vector.length customPayload,
        bytes = customPayload
      }

      val p1Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian,
        bigTiff = false,
        compression = Tiff.CcittGroup4,
        predictor = Tiff.PredNone,
        storage = Tiff.Strips 48,
        jpegQuality = 85,
        dpi = SOME {x = 400.0, y = 400.0},
        orientation = SOME 1,
        exif = NONE,
        icc = NONE,
        extraTags = []
      }
      val p2Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian,
        bigTiff = false,
        compression = Tiff.Lzw,
        predictor = Tiff.PredHorizontal,
        storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16},
        jpegQuality = 85,
        dpi = SOME {x = 300.0, y = 300.0},
        orientation = SOME 6,
        exif = SOME exifInit,
        icc = SOME adobeProf,
        extraTags = [customTag]
      }
      val p3Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian,
        bigTiff = false,
        compression = Tiff.Deflate,
        predictor = Tiff.PredFloatingPoint,
        storage = Tiff.Strips 16,
        jpegQuality = 85,
        dpi = NONE,
        orientation = NONE,
        exif = NONE,
        icc = NONE,
        extraTags = []
      }

      (* 1. Encode 3-page Classic TIFF 6.0 document. *)
      val tiffV1 = Tiff.encodeDocument [
        (p1Opts, page1Src),
        (p2Opts, page2Src),
        (p3Opts, page3Src)
      ]

      (* 2. O(1) header inspection and O(1) raw CCITT Group 4 extraction on Page 1. *)
      val hdrsV1 = Tiff.inspectHeaders tiffV1
      val () = need (Vector.length hdrsV1 = 3, "expected 3 IFDs in initial TIFF")
      val h0 = Vector.sub (hdrsV1, 0)
      val h1 = Vector.sub (hdrsV1, 1)
      val h2 = Vector.sub (hdrsV1, 2)
      val () = need (#width h0 = 64 andalso #height h0 = 48
                     andalso #compression h0 = Tiff.CcittGroup4 andalso not (#tiled h0)
                     andalso Vector.sub (#bitsPerSample h0, 0) = 1,
                     "page 1 header mismatch")
      val () = need (#width h1 = 32 andalso #height h1 = 24
                     andalso #compression h1 = Tiff.Lzw andalso #tiled h1
                     andalso #samplesPerPixel h1 = 3 andalso Vector.sub (#bitsPerSample h1, 0) = 16
                     andalso #orientation h1 = SOME 6,
                     "page 2 header mismatch")
      val () = need (#width h2 = 24 andalso #height h2 = 16
                     andalso #compression h2 = Tiff.Deflate andalso not (#tiled h2)
                     andalso #sampleFormat h2 = 3 andalso Vector.sub (#bitsPerSample h2, 0) = 32,
                     "page 3 header mismatch")

      val rawG4 =
        case Tiff.extractRawBilevelG4 tiffV1 of
          SOME r => r
        | NONE => raise Fail "extractRawBilevelG4 returned NONE for Page 1"
      val () = need (#width rawG4 = 64 andalso #height rawG4 = 48
                     andalso not (#blackIs1 rawG4)
                     andalso Word8Vector.length (#data rawG4) > 0,
                     "extractRawBilevelG4 metadata mismatch")

      (* 3. Full multi-page decode and bit-exact parity verification. *)
      val docV1 = Tiff.decodeDocument tiffV1
      val () = need (not (#bigTiff docV1) andalso #byteOrder docV1 = Tiff.LittleEndian,
                     "initial container should be LittleEndian Classic TIFF")
      val () = need (Vector.length (#pages docV1) = 3, "decoded page count <> 3")

      val decP1 = Vector.sub (#pages docV1, 0)
      val decP2 = Vector.sub (#pages docV1, 1)
      val decP3 = Vector.sub (#pages docV1, 2)

      val () = need (vecEqual (Image.toCompactBytes page1Src, Image.toCompactBytes (#image decP1)),
                     "page 1 bilevel pixels drifted")
      val () = need (vecEqual (Image.toCompactBytes page2Src, Image.toCompactBytes (#image decP2)),
                     "page 2 16-bit pixels drifted")
      val () = need (vecEqual (Image.toCompactBytes page3Src, Image.toCompactBytes (#image decP3)),
                     "page 3 float32 bytes drifted")
      val () = need (verifyFloatChannelsExact (page3Src, #image decP3),
                     "page 3 float32 channel parity failed")

      val decIcc2 =
        case #icc decP2 of
          SOME p => p
        | NONE => raise Fail "missing ICC profile on decoded Page 2"
      val () = need (Icc.description decIcc2 = SOME "Adobe RGB (1998)"
                     andalso vecEqual (Icc.profileId decIcc2, Icc.computedProfileId decIcc2)
                     andalso vecEqual (Icc.toBytes adobeProf, Icc.toBytes decIcc2),
                     "page 2 ICC profile mismatch")

      val decExif2 =
        case #exif decP2 of
          SOME ex => ex
        | NONE => raise Fail "missing Exif on decoded Page 2"
      val () = need (Exif.make decExif2 = SOME "RuneArchive"
                     andalso Exif.model decExif2 = SOME "RA-16T"
                     andalso Exif.software decExif2 = SOME "Rune TIFF 6.0"
                     andalso Exif.dateTimeOriginal decExif2 = SOME "2026:12:07 12:00:00"
                     andalso Exif.orientation decExif2 = SOME 6,
                     "page 2 Exif metadata mismatch")
      val dpiInit =
        case #dpi decP2 of
          SOME d => d
        | NONE => raise Fail "missing DPI on decoded Page 2"
      val () = need (Real.abs (#x dpiInit - 300.0) < 1.0e~3
                     andalso Real.abs (#y dpiInit - 300.0) < 1.0e~3,
                     "page 2 initial DPI mismatch")

      val preservedTag =
        case findRawTag (#rawTags decP2, customTagId) of
          SOME rt => rt
        | NONE => raise Fail "missing custom raw_tag 65000 on decoded Page 2"
      val () = need (#fieldType preservedTag = 7
                     andalso #count preservedTag = Word8Vector.length customPayload
                     andalso vecEqual (#bytes preservedTag, customPayload),
                     "page 2 custom raw_tag bytes mismatch")

      (* 4. Modify Page 2 Exif orientation (6 -> 1) and DPI (300 -> 600), then
            re-encode as BigEndian BigTIFF and LittleEndian Classic TIFF. *)
      val updatedExif2 =
        Exif.setOrientation (Exif.setDpi (decExif2, {x = 600.0, y = 600.0}), 1)

      fun mkReencodePages (order : Tiff.byte_order, isBig : bool) =
        let
          val o1 : Tiff.encode_options = {
            byteOrder = order,
            bigTiff = isBig,
            compression = Tiff.CcittGroup4,
            predictor = Tiff.PredNone,
            storage = Tiff.Strips 48,
            jpegQuality = 85,
            dpi = #dpi decP1,
            orientation = #orientation (#info decP1),
            exif = NONE,
            icc = NONE,
            extraTags = []
          }
          val o2 : Tiff.encode_options = {
            byteOrder = order,
            bigTiff = isBig,
            compression = Tiff.Lzw,
            predictor = Tiff.PredHorizontal,
            storage = Tiff.Tiles {tileWidth = 16, tileHeight = 16},
            jpegQuality = 85,
            dpi = SOME {x = 600.0, y = 600.0},
            orientation = SOME 1,
            exif = SOME updatedExif2,
            icc = SOME decIcc2,
            extraTags = [preservedTag]
          }
          val o3 : Tiff.encode_options = {
            byteOrder = order,
            bigTiff = isBig,
            compression = Tiff.Deflate,
            predictor = Tiff.PredFloatingPoint,
            storage = Tiff.Strips 16,
            jpegQuality = 85,
            dpi = NONE,
            orientation = NONE,
            exif = NONE,
            icc = NONE,
            extraTags = []
          }
        in
          [(o1, #image decP1), (o2, #image decP2), (o3, #image decP3)]
        end

      val bigTiffBytes = Tiff.encodeDocument (mkReencodePages (Tiff.BigEndian, true))
      val classicBytes = Tiff.encodeDocument (mkReencodePages (Tiff.LittleEndian, false))

      fun verifyReencoded (label : string, bytes : Word8Vector.vector,
                           expOrder : Tiff.byte_order, expBig : bool) : Tiff.document =
        let
          val hs = Tiff.inspectHeaders bytes
          val () = need (Vector.length hs = 3, label ^ ": expected 3 headers")
          val () = need (#orientation (Vector.sub (hs, 1)) = SOME 1,
                         label ^ ": page 2 header orientation <> 1")
          val () =
            case Tiff.extractRawBilevelG4 bytes of
              SOME r => need (#width r = 64 andalso #height r = 48
                              andalso vecEqual (#data r, #data rawG4),
                              label ^ ": page 1 raw G4 bitstream mismatch")
            | NONE => raise Fail (label ^ ": extractRawBilevelG4 failed")
          val doc = Tiff.decodeDocument bytes
          val () = need (#bigTiff doc = expBig andalso #byteOrder doc = expOrder,
                         label ^ ": container format mismatch")
          val q1 = Vector.sub (#pages doc, 0)
          val q2 = Vector.sub (#pages doc, 1)
          val q3 = Vector.sub (#pages doc, 2)
          val () = need (vecEqual (Image.toCompactBytes page1Src, Image.toCompactBytes (#image q1)),
                         label ^ ": page 1 pixel mismatch")
          val () = need (vecEqual (Image.toCompactBytes page2Src, Image.toCompactBytes (#image q2)),
                         label ^ ": page 2 16-bit pixel mismatch")
          val () = need (vecEqual (Image.toCompactBytes page3Src, Image.toCompactBytes (#image q3))
                         andalso verifyFloatChannelsExact (page3Src, #image q3),
                         label ^ ": page 3 float32 mismatch")
          val () =
            case #icc q2 of
              SOME p => need (vecEqual (Icc.toBytes adobeProf, Icc.toBytes p)
                              andalso vecEqual (Icc.profileId p, Icc.computedProfileId p),
                              label ^ ": page 2 ICC mismatch")
            | NONE => need (false, label ^ ": page 2 ICC missing")
          val () =
            case #exif q2 of
              SOME ex =>
                need (Exif.make ex = SOME "RuneArchive"
                      andalso Exif.model ex = SOME "RA-16T"
                      andalso Exif.dateTimeOriginal ex = SOME "2026:12:07 12:00:00"
                      andalso Exif.orientation ex = SOME 1
                      andalso (case Exif.dpi ex of
                                 SOME d => Real.abs (#x d - 600.0) < 1.0e~3
                                           andalso Real.abs (#y d - 600.0) < 1.0e~3
                               | NONE => false),
                      label ^ ": page 2 updated Exif mismatch")
            | NONE => need (false, label ^ ": page 2 Exif missing")
          val () =
            case #dpi q2 of
              SOME d => need (Real.abs (#x d - 600.0) < 1.0e~3
                              andalso Real.abs (#y d - 600.0) < 1.0e~3,
                              label ^ ": page 2 updated DPI mismatch")
            | NONE => need (false, label ^ ": page 2 DPI missing")
          val () =
            case findRawTag (#rawTags q2, customTagId) of
              SOME rt => need (#fieldType rt = 7 andalso vecEqual (#bytes rt, customPayload),
                               label ^ ": page 2 custom raw_tag mismatch")
            | NONE => need (false, label ^ ": page 2 custom raw_tag missing")
        in
          doc
        end

      val bigDoc = verifyReencoded ("BigTIFF", bigTiffBytes, Tiff.BigEndian, true)
      val classicDoc = verifyReencoded ("ClassicTIFF", classicBytes, Tiff.LittleEndian, false)
      val iccVer = Icc.version decIcc2
      val iccDesc = Option.getOpt (Icc.description decIcc2, "unknown")
    in
      print "TIFF Multi-Page Archive Example\n";
      print ("  initial: Classic TIFF (" ^ orderName (#byteOrder docV1) ^
             ", pages=3, bytes=" ^ Int.toString (Word8Vector.length tiffV1) ^ ")\n");
      print ("  page-1: " ^ Int.toString (#width h0) ^ "x" ^ Int.toString (#height h0) ^
             " 1-bit " ^ compressionName (#compression h0) ^
             " rawG4Bytes=" ^ Int.toString (Word8Vector.length (#data rawG4)) ^ "\n");
      print ("  page-2: " ^ Int.toString (#width h1) ^ "x" ^ Int.toString (#height h1) ^
             " Rgb16 tiled=true " ^ compressionName (#compression h1) ^ "+Pred2" ^
             " icc=\"" ^ iccDesc ^ "\" v" ^ Int.toString (#major iccVer) ^ "." ^
             Int.toString (#minor iccVer) ^ " rawTag=" ^ Int.toString customTagId ^ "\n");
      print ("  page-3: " ^ Int.toString (#width h2) ^ "x" ^ Int.toString (#height h2) ^
             " Float32x4 " ^ compressionName (#compression h2) ^ "+Pred3" ^
             " sampleFormat=" ^ Int.toString (#sampleFormat h2) ^ "\n");
      print ("  metadata-update: orientation 6->1, dpi " ^
             fmt2 (#x dpiInit) ^ "->" ^ fmt2 600.0 ^
             " make=" ^ Option.getOpt (Exif.make decExif2, "") ^ "\n");
      print ("  reencode-bigtiff: bigTiff=" ^ Bool.toString (#bigTiff bigDoc) ^
             " order=" ^ orderName (#byteOrder bigDoc) ^
             " bytes=" ^ Int.toString (Word8Vector.length bigTiffBytes) ^
             " parity=bit-exact\n");
      print ("  reencode-classic: bigTiff=" ^ Bool.toString (#bigTiff classicDoc) ^
             " order=" ^ orderName (#byteOrder classicDoc) ^
             " bytes=" ^ Int.toString (Word8Vector.length classicBytes) ^
             " parity=bit-exact\n")
    end
end

val () = TiffMultipageArchiveExample.main ()
