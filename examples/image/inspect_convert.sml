(* Standalone example: O(1) header/Exif/ICC inspection, lossless Exif
   orientation normalization, color-managed 16-bit AdobeRGB PNG to 8-bit
   sRGB Progressive SOF2 JPEG conversion, and CMYK8 Adobe YCCK / sRGB ICC
   round-trip. *)
structure ImageInspectConvertExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("inspect_convert failed: " ^ msg)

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

  fun modeName (m : Jpeg.mode) : string =
    case m of
      Jpeg.Baseline => "SOF0/Baseline"
    | Jpeg.ExtendedSequential => "SOF1/Extended"
    | Jpeg.Progressive => "SOF2/Progressive"
    | Jpeg.Lossless => "SOF3/Lossless"

  fun subName (s : Jpeg.subsampling option) : string =
    case s of
      SOME Jpeg.Sub444 => "4:4:4"
    | SOME Jpeg.Sub422 => "4:2:2"
    | SOME Jpeg.Sub420 => "4:2:0"
    | SOME Jpeg.Sub440 => "4:4:0"
    | SOME Jpeg.Grayscale => "Gray"
    | NONE => "Custom"

  fun orientName (ori : Image.orientation) : string =
    case ori of
      Image.TopLeft => "TopLeft(1)"
    | Image.TopRight => "TopRight(2)"
    | Image.BottomRight => "BottomRight(3)"
    | Image.BottomLeft => "BottomLeft(4)"
    | Image.LeftTop => "LeftTop(5)"
    | Image.RightTop => "RightTop(6)"
    | Image.RightBottom => "RightBottom(7)"
    | Image.LeftBottom => "LeftBottom(8)"

  (* Synthesize a 64x48 16-bit AdobeRGB1998 test image with asymmetric
     quadrant accents so 90-degree rotation is unmistakably verifiable. *)
  fun buildAdobe16Source () : Image.t =
    let
      val w = 64
      val h = 48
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
          if x < 10 andalso y < 10 then
            (* Top-left vivid AdobeRGB green marker *)
            (0.08, 0.92, 0.14, 1.0)
          else if x >= w - 10 andalso y < 10 then
            (* Top-right crimson marker *)
            (0.90, 0.12, 0.16, 1.0)
          else
            let
              val r = 0.12 + 0.76 * u
              val g = 0.15 + 0.72 * (1.0 - v)
              val b = 0.18 + 0.65 * (0.5 * u + 0.5 * v)
            in
              (r, g, b, 1.0)
            end
        end)
    end

  (* Synthesize a 32x24 DeviceCmyk Cmyk8 print-style gradient using canonical
     gray-component replacement so DeviceCmyk -> sRGB -> DeviceCmyk is clean. *)
  fun buildCmykSource () : Image.t =
    let
      val w = 32
      val h = 24
    in
      Image.tabulate {
        width = w,
        height = h,
        layout = Image.Cmyk8,
        colorSpace = Image.DeviceCmyk,
        alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val u = Real.fromInt x / Real.fromInt (w - 1)
          val v = Real.fromInt y / Real.fromInt (h - 1)
          val r = 0.15 + 0.75 * u
          val g = 0.20 + 0.65 * (1.0 - v)
          val b = 0.25 + 0.60 * v
          val k = 1.0 - Real.max (r, Real.max (g, b))
          val denom = 1.0 - k
          val c = if denom > 1.0e~6 then (1.0 - r - k) / denom else 0.0
          val m = if denom > 1.0e~6 then (1.0 - g - k) / denom else 0.0
          val yy = if denom > 1.0e~6 then (1.0 - b - k) / denom else 0.0
        in
          (c, m, yy, k)
        end)
    end

  fun main () =
    let
      val srcAdobe16 = buildAdobe16Source ()
      val adobeProf = Icc.adobeRgb1998Profile ()
      val srgbProf = Icc.srgbProfile ()

      (* Build Exif metadata: Make, Model, Software, DPI=300, Orientation=6 (RightTop). *)
      val ex0 = Exif.empty
      val ex1 = Exif.set (ex0, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneCam"})
      val ex2 = Exif.set (ex1, {ifd = Exif.Ifd0, tag = 0x0110, value = Exif.Ascii "RC-64"})
      val ex3 = Exif.set (ex2, {ifd = Exif.Ifd0, tag = 0x0131, value = Exif.Ascii "Rune Image Pipeline"})
      val ex4 = Exif.setDpi (ex3, {x = 300.0, y = 300.0})
      val exifMeta = Exif.setOrientation (ex4, 6)

      (* Encode as PNG-3 with embedded ICC v4.4 Adobe RGB (1998) + eXIf. *)
      val pngMeta : Png.metadata = {
        cicp = NONE,
        iccp = SOME {name = "Adobe RGB (1998)", profile = adobeProf},
        srgbIntent = NONE,
        chrm = NONE,
        gamma = NONE,
        mdcv = NONE,
        clli = NONE,
        exif = SOME exifMeta,
        phys = SOME {xPerUnit = 11811, yPerUnit = 11811, meterUnit = true},
        time = NONE,
        sbit = NONE,
        background = NONE,
        trnsKey = NONE,
        texts = [],
        rawChunks = []
      }
      val pngOpts : Png.encode_options = {
        compression = #compression Png.defaultEncodeOptions,
        filter = Png.Adaptive,
        interlace = false,
        metadata = pngMeta
      }
      val pngBytes = Png.encodeWith pngOpts srcAdobe16

      (* 1. O(1) PNG header inspection. *)
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = 64 andalso #height pngHdr = 48, "PNG header dimensions mismatch")
      val () = need (#bitDepth pngHdr = 16 andalso #colorType pngHdr = 2 andalso not (#interlaced pngHdr),
                     "PNG header format mismatch")

      (* 2. Full PNG-3 document decode & metadata verification. *)
      val pngDoc = Png.decodeDocument pngBytes
      val decMeta = #metadata pngDoc
      val decExif =
        case #exif decMeta of
          SOME ex => ex
        | NONE => raise Fail "missing eXIf in decoded PNG"
      val decIcc =
        case #iccp decMeta of
          SOME {profile, ...} => profile
        | NONE => raise Fail "missing iCCP in decoded PNG"

      val makeStr = Option.getOpt (Exif.make decExif, "")
      val modelStr = Option.getOpt (Exif.model decExif, "")
      val dpiRec =
        case Exif.dpi decExif of
          SOME d => d
        | NONE => raise Fail "missing DPI in decoded Exif"
      val oriTag =
        case Exif.orientation decExif of
          SOME n => n
        | NONE => raise Fail "missing Orientation in decoded Exif"
      val ori =
        case Image.orientationFromExif oriTag of
          SOME o' => o'
        | NONE => raise Fail "invalid Exif orientation tag"
      val () = need (makeStr = "RuneCam" andalso modelStr = "RC-64", "Exif make/model mismatch")
      val () = need (Real.abs (#x dpiRec - 300.0) < 1.0e~3 andalso Real.abs (#y dpiRec - 300.0) < 1.0e~3,
                     "Exif DPI mismatch")
      val () = need (ori = Image.RightTop, "expected Orientation=6 (RightTop)")
      val () = need (vecEqual (Icc.profileId decIcc, Icc.computedProfileId decIcc),
                     "ICC MD5 Profile ID mismatch")
      val iccVer = Icc.version decIcc
      val iccDesc = Option.getOpt (Icc.description decIcc, "unknown")

      (* 3. Lossless Exif orientation normalization (64x48 -> 48x64, still Rgb16). *)
      val oriented16 = Image.applyOrientation (ori, #image pngDoc)
      val () = need (Image.width oriented16 = 48 andalso Image.height oriented16 = 64,
                     "applyOrientation dimensions mismatch")
      val () = need (Image.layout oriented16 = Image.Rgb16, "applyOrientation altered 16-bit layout")
      (* Top-left corner (0,0) rotated 90 degrees CW lands at (47,0). *)
      val () = need (Image.getRgba8 (#image pngDoc, 0, 0) = Image.getRgba8 (oriented16, 47, 0),
                     "RightTop rotation did not move (0,0) to (47,0)")

      (* 4. Color-managed conversion: AdobeRGB1998 Rgb16 -> SRgb Rgb8. *)
      val srgb8 = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} oriented16
      val refOriented = Image.applyOrientation (ori, srcAdobe16)
      val refSrgb8 = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} refOriented
      val iccVsBuiltinDiff = ImageConvert.maxChannelDiff (srgb8, refSrgb8)
      val () = need (iccVsBuiltinDiff <= 1, "ICC AdobeRGB vs builtin AdobeRgb1998 diff > 1")

      (* 5. Encode Progressive SOF2 JPEG with normalized Exif (Orientation=1) + sRGB ICC. *)
      val normExif = Exif.setOrientation (decExif, 1)
      val jpgMeta : Jpeg.metadata = {
        jfif = #jfif Jpeg.defaultMetadata,
        exif = SOME normExif,
        icc = SOME srgbProf,
        adobe = NONE,
        comments = ["Rune inspect_convert progressive output"],
        rawAppMarkers = []
      }
      val jpgOpts : Jpeg.encode_options = {
        quality = 90,
        subsampling = Jpeg.Sub444,
        progressive = true,
        optimizeHuffman = true,
        restartInterval = 0,
        dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = jpgMeta
      }
      val jpgBytes = Jpeg.encodeWith jpgOpts srgb8

      val jpgHdr = Jpeg.inspectHeader jpgBytes
      val () = need (#width jpgHdr = 48 andalso #height jpgHdr = 64, "JPEG header dimensions mismatch")
      val () = need (#mode jpgHdr = Jpeg.Progressive, "expected Progressive SOF2 JPEG")
      val () = need (#subsampling jpgHdr = SOME Jpeg.Sub444, "expected 4:4:4 subsampling")

      val jpgDoc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions jpgBytes
      val jpgPsnr = ImageConvert.psnr (srgb8, #image jpgDoc)
      val jpgMaxDiff = ImageConvert.maxChannelDiff (srgb8, #image jpgDoc)
      val () = need (jpgPsnr >= 35.0, "Progressive JPEG PSNR unexpectedly low")
      val () =
        case #exif (#metadata (#info jpgDoc)) of
          SOME ex => need (Exif.orientation ex = SOME 1, "normalized JPEG Exif orientation <> 1")
        | NONE => need (false, "JPEG missing Exif metadata")
      val () =
        case #icc (#metadata (#info jpgDoc)) of
          SOME p => need (Icc.description p = SOME "sRGB IEC61966-2-1", "JPEG ICC profile mismatch")
        | NONE => need (false, "JPEG missing ICC profile")

      (* 6. Synthetic Cmyk8 (DeviceCmyk) Adobe YCCK JPEG + sRGB ICC PNG round-trip. *)
      val srcCmyk = buildCmykSource ()
      val cmykJpgOpts : Jpeg.encode_options = {
        quality = 95,
        subsampling = Jpeg.Sub444,
        progressive = false,
        optimizeHuffman = true,
        restartInterval = 0,
        dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = Jpeg.defaultMetadata
      }
      val cmykJpgBytes = Jpeg.encodeWith cmykJpgOpts srcCmyk
      val cmykHdr = Jpeg.inspectHeader cmykJpgBytes
      val () = need (#components cmykHdr = 4, "CMYK JPEG must have 4 components")
      val adobeXf =
        case #adobe (#metadata cmykHdr) of
          SOME a => #transform a
        | NONE => raise Fail "CMYK JPEG missing Adobe APP14 marker"
      val () = need (adobeXf = 2, "expected Adobe APP14 transform=2 (inverted YCCK)")

      val decCmyk = Jpeg.decode cmykJpgBytes
      val () = need (Image.layout decCmyk = Image.Cmyk8, "decoded CMYK JPEG layout <> Cmyk8")
      val cmykJpgPsnr = ImageConvert.psnr (srcCmyk, decCmyk)
      val () = need (cmykJpgPsnr >= 35.0, "CMYK JPEG round-trip PSNR unexpectedly low")

      (* Convert decoded CMYK -> sRGB ICC profile -> PNG -> decode -> DeviceCmyk,
         and verify both visual sRGB equivalence and canonical-GCR DeviceCmyk round-trip. *)
      val srgbIccCs = Image.IccProfile {profile = srgbProf, intent = Icc.RelativeColorimetric}
      val cmykToSrgb = ImageConvert.convert {layout = Image.Rgb8, colorSpace = srgbIccCs} decCmyk
      val cmykSrgbPng = Png.encode cmykToSrgb
      val cmykSrgbPngDoc = Png.decodeDocument cmykSrgbPng
      val backCmyk = ImageConvert.convert {layout = Image.Cmyk8, colorSpace = Image.DeviceCmyk} (#image cmykSrgbPngDoc)
      val backSrgb = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} backCmyk
      val decCmykAsSrgb = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} decCmyk
      val cmykVisualPsnr = ImageConvert.psnr (decCmykAsSrgb, backSrgb)
      val cmykVisualDiff = ImageConvert.maxChannelDiff (decCmykAsSrgb, backSrgb)
      val () = need (cmykVisualPsnr >= 45.0 andalso cmykVisualDiff <= 2,
                     "DeviceCmyk -> sRGB ICC PNG -> DeviceCmyk visual sRGB drift")

      val srcViaSrgbIcc = ImageConvert.convert {layout = Image.Rgb8, colorSpace = srgbIccCs} srcCmyk
      val srcBackCmyk = ImageConvert.convert {layout = Image.Cmyk8, colorSpace = Image.DeviceCmyk} srcViaSrgbIcc
      val cmykInkPsnr = ImageConvert.psnr (srcCmyk, srcBackCmyk)
      val cmykInkDiff = ImageConvert.maxChannelDiff (srcCmyk, srcBackCmyk)
      val () = need (cmykInkPsnr >= 40.0 andalso cmykInkDiff <= 3,
                     "canonical DeviceCmyk <-> sRGB ICC ink round-trip drift")
    in
      print "Image Inspect & Convert Example\n";
      print ("  png-in: " ^ Int.toString (#width pngHdr) ^ "x" ^ Int.toString (#height pngHdr) ^
             " Rgb16 (bitDepth=" ^ Int.toString (#bitDepth pngHdr) ^
             ", colorType=" ^ Int.toString (#colorType pngHdr) ^
             ", bytes=" ^ Int.toString (Word8Vector.length pngBytes) ^ ")\n");
      print ("  exif: make=" ^ makeStr ^ " model=" ^ modelStr ^
             " dpi=" ^ fmt2 (#x dpiRec) ^ "x" ^ fmt2 (#y dpiRec) ^
             " orientation=" ^ orientName ori ^ "\n");
      print ("  icc: desc=\"" ^ iccDesc ^ "\" v" ^
             Int.toString (#major iccVer) ^ "." ^ Int.toString (#minor iccVer) ^ "." ^
             Int.toString (#bugfix iccVer) ^ " md5-ok=true\n");
      print ("  oriented: " ^ Int.toString (Image.width oriented16) ^ "x" ^
             Int.toString (Image.height oriented16) ^ " Rgb16 -> SRgb Rgb8 (icc-vs-builtin-diff=" ^
             Int.toString iccVsBuiltinDiff ^ ")\n");
      print ("  jpeg-out: " ^ modeName (#mode jpgHdr) ^ " " ^ subName (#subsampling jpgHdr) ^
             " Q=90 bytes=" ^ Int.toString (Word8Vector.length jpgBytes) ^
             " psnr=" ^ fmt2 jpgPsnr ^ " dB maxDiff=" ^ Int.toString jpgMaxDiff ^ "\n");
      print ("  cmyk-ycck-jpeg: 32x24 comps=" ^ Int.toString (#components cmykHdr) ^
             " adobeTransform=" ^ Int.toString adobeXf ^
             " bytes=" ^ Int.toString (Word8Vector.length cmykJpgBytes) ^
             " psnr=" ^ fmt2 cmykJpgPsnr ^ " dB\n");
      print ("  cmyk-srgb-icc-roundtrip: pngBytes=" ^ Int.toString (Word8Vector.length cmykSrgbPng) ^
             " visualPsnr=" ^ fmt2 cmykVisualPsnr ^ " dB (maxDiff=" ^ Int.toString cmykVisualDiff ^
             ") inkPsnr=" ^ fmt2 cmykInkPsnr ^ " dB (maxDiff=" ^ Int.toString cmykInkDiff ^ ")\n")
    end
end

val () = ImageInspectConvertExample.main ()
