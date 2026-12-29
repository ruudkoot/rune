(* Color-managed PDF Image XObject embedding and extraction
   (ISO 32000-2 section 8.9). *)

(* Implements: PDF_IMAGE *)
structure PdfImage :> PDF_IMAGE =
struct
  fun failFilter msg = PdfLex.fail PdfCos.InvalidStreamFilter NONE msg
  fun failSyntax msg = PdfLex.fail PdfCos.SyntaxError NONE msg
  fun failMissing msg = PdfLex.fail PdfCos.MissingObject NONE msg

  (* ---- Byte-order helpers for 16-bit samples (Image LE <-> PDF BE) ---- *)

  fun swap16 (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n mod 2 = 0 then Binary.swap16 v
      else
        Word8Vector.tabulate (n, fn i =>
          if i mod 2 = 0 then
            if i + 1 < n then Word8Vector.sub (v, i + 1) else Word8Vector.sub (v, i)
          else
            Word8Vector.sub (v, i - 1))
    end

  (* ---- ICC profile stream embedding ---- *)

  fun embedIccProfile (st0 : PdfCos.store, prof : Icc.profile) : PdfCos.store * PdfCos.obj =
    let
      val (nComp, altName) =
        case Icc.dataSpace prof of
          Icc.Gray => (1, "DeviceGray")
        | Icc.Rgb => (3, "DeviceRGB")
        | Icc.Cmyk => (4, "DeviceCMYK")
        | _ => (3, "DeviceRGB")
      val raw = Icc.toBytes prof
      val comp = PdfFilter.flateEncode {level = Deflate.Default, predictor = NONE} raw
      val stm = PdfCos.Stream {
        dict = [
          ("N", PdfCos.Int nComp),
          ("Alternate", PdfCos.Name altName),
          ("Filter", PdfCos.Name "FlateDecode"),
          ("Length", PdfCos.Int (Word8Vector.length comp))
        ],
        rawData = comp
      }
      val (st1, r) = PdfCos.alloc (st0, stm)
    in
      (st1, PdfCos.Array (Vector.fromList [PdfCos.Name "ICCBased", PdfCos.Ref r]))
    end

  fun pdfColorSpaceFor (st0 : PdfCos.store, cs : Image.color_space, nComp : int)
      : PdfCos.store * PdfCos.obj =
    case cs of
      Image.SGray => (st0, PdfCos.Name "DeviceGray")
    | Image.LinearGray => (st0, PdfCos.Name "DeviceGray")
    | Image.SRgb => (st0, PdfCos.Name "DeviceRGB")
    | Image.LinearSRgb => embedIccProfile (st0, Icc.linearSrgbProfile ())
    | Image.DisplayP3 => embedIccProfile (st0, Icc.displayP3Profile ())
    | Image.AdobeRgb1998 => embedIccProfile (st0, Icc.adobeRgb1998Profile ())
    | Image.DeviceCmyk => (st0, PdfCos.Name "DeviceCMYK")
    | Image.IccProfile {profile, ...} =>
        let
          val profComps =
            case Icc.dataSpace profile of
              Icc.Gray => 1
            | Icc.Rgb => 3
            | Icc.Cmyk => 4
            | _ => ~1
        in
          if profComps = nComp then embedIccProfile (st0, profile)
          else if nComp = 1 then (st0, PdfCos.Name "DeviceGray")
          else if nComp = 4 then (st0, PdfCos.Name "DeviceCMYK")
          else (st0, PdfCos.Name "DeviceRGB")
        end
    | _ =>
        if nComp = 1 then (st0, PdfCos.Name "DeviceGray")
        else if nComp = 4 then (st0, PdfCos.Name "DeviceCMYK")
        else (st0, PdfCos.Name "DeviceRGB")

  fun isDirectPdfColorSpace (cs : Image.color_space) : bool =
    case cs of
      Image.SGray => true
    | Image.LinearGray => true
    | Image.SRgb => true
    | Image.LinearSRgb => true
    | Image.DisplayP3 => true
    | Image.AdobeRgb1998 => true
    | Image.DeviceCmyk => true
    | Image.IccProfile {profile, ...} =>
        (case Icc.dataSpace profile of
           Icc.Gray => true | Icc.Rgb => true | Icc.Cmyk => true | _ => false)
    | _ => false

  fun encodeFlateImageStream (w : int, h : int, c : int, bpc : int,
                              csObj : PdfCos.obj, smaskOpt : PdfCos.obj_ref option,
                              rawBeBytes : Word8Vector.vector) : PdfCos.obj =
    let
      val predParams : Predictor.params = {
        kind = Predictor.PngOptimum,
        columns = w,
        colors = c,
        bitsPerComponent = bpc
      }
      val comp = PdfFilter.flateEncode {level = Deflate.Default, predictor = SOME predParams} rawBeBytes
      val dp = PdfCos.Dict [
        ("Predictor", PdfCos.Int 15),
        ("Columns", PdfCos.Int w),
        ("Colors", PdfCos.Int c),
        ("BitsPerComponent", PdfCos.Int bpc)
      ]
      val baseDict = [
        ("Type", PdfCos.Name "XObject"),
        ("Subtype", PdfCos.Name "Image"),
        ("Width", PdfCos.Int w),
        ("Height", PdfCos.Int h),
        ("ColorSpace", csObj),
        ("BitsPerComponent", PdfCos.Int bpc),
        ("Filter", PdfCos.Name "FlateDecode"),
        ("DecodeParms", dp),
        ("Length", PdfCos.Int (Word8Vector.length comp))
      ]
      val finalDict =
        case smaskOpt of
          NONE => baseDict
        | SOME r => baseDict @ [("SMask", PdfCos.Ref r)]
    in
      PdfCos.Stream {dict = finalDict, rawData = comp}
    end

  fun paletteHasTransparency (pal : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length pal div 4
      fun lp i =
        if i >= n then false
        else if Word8Vector.sub (pal, i * 4 + 3) <> 0w255 then true
        else lp (i + 1)
    in
      lp 0
    end

  fun paletteToRgbBytes (pal : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length pal div 4
      val b = PdfLex.mkBuf (n * 3)
      fun lp i =
        if i >= n then ()
        else (
          PdfLex.bufPushByte (b, Word8Vector.sub (pal, i * 4));
          PdfLex.bufPushByte (b, Word8Vector.sub (pal, i * 4 + 1));
          PdfLex.bufPushByte (b, Word8Vector.sub (pal, i * 4 + 2));
          lp (i + 1)
        )
    in
      lp 0;
      PdfLex.bufToVector b
    end

  fun normalizeForPdf (img0 : Image.t) : Image.t =
    let
      val lay = Image.layout img0
      val cs = Image.colorSpace img0
      val am = Image.alphaMode img0
      (* Unpremultiply premultiplied alpha first *)
      val img1 =
        if am = Image.Premultiplied andalso Image.hasAlpha lay then
          ImageConvert.convertAlpha Image.Unassociated img0
        else img0
      val am1 = Image.alphaMode img1
      (* Normalize floating-point and non-PDF color spaces via ImageConvert *)
      val needsFloatConv = (lay = Image.Float32x4 orelse lay = Image.Float64x4)
      val needsCsConv = not (isDirectPdfColorSpace cs)
    in
      if needsFloatConv orelse needsCsConv then
        let
          val targetCs = if isDirectPdfColorSpace cs then cs else Image.SRgb
          val is16 =
            case lay of
              Image.Gray16 => true | Image.GrayAlpha16 => true
            | Image.Rgb16 => true | Image.Rgba16 => true
            | Image.Cmyk16 => true | Image.Float32x4 => true | Image.Float64x4 => true
            | _ => false
          val keepAlpha = (am1 <> Image.Opaque) andalso Image.hasAlpha lay
          val targetLay =
            case targetCs of
              Image.SGray =>
                if is16 then (if keepAlpha then Image.GrayAlpha16 else Image.Gray16)
                else (if keepAlpha then Image.GrayAlpha8 else Image.Gray8)
            | Image.LinearGray =>
                if is16 then (if keepAlpha then Image.GrayAlpha16 else Image.Gray16)
                else (if keepAlpha then Image.GrayAlpha8 else Image.Gray8)
            | Image.DeviceCmyk =>
                if is16 then Image.Cmyk16 else Image.Cmyk8
            | Image.IccProfile {profile, ...} =>
                (case Icc.dataSpace profile of
                   Icc.Gray =>
                     if is16 then (if keepAlpha then Image.GrayAlpha16 else Image.Gray16)
                     else (if keepAlpha then Image.GrayAlpha8 else Image.Gray8)
                 | Icc.Cmyk => if is16 then Image.Cmyk16 else Image.Cmyk8
                 | _ =>
                     if is16 then (if keepAlpha then Image.Rgba16 else Image.Rgb16)
                     else (if keepAlpha then Image.Rgba8 else Image.Rgb8))
            | _ =>
                if is16 then (if keepAlpha then Image.Rgba16 else Image.Rgb16)
                else (if keepAlpha then Image.Rgba8 else Image.Rgb8)
          val targetAlpha =
            if Image.hasAlpha targetLay andalso keepAlpha then Image.Unassociated
            else Image.Opaque
        in
          ImageConvert.convertWith {
            layout = targetLay,
            colorSpace = targetCs,
            alpha = targetAlpha,
            intent = Icc.RelativeColorimetric,
            dither = ImageConvert.RoundNearest
          } img1
        end
      else img1
    end

  fun embedImage (st0 : PdfCos.store, imgIn : Image.t) : PdfCos.store * PdfCos.obj_ref =
    let
      val img =
        normalizeForPdf imgIn
        handle Image.ImageError {message, ...} => failFilter ("image conversion failed: " ^ message)
             | Icc.IccError {message, ...} => failFilter ("ICC profile error: " ^ message)
      val w = Image.width img
      val h = Image.height img
      val lay = Image.layout img
      val cs = Image.colorSpace img
      val am = Image.alphaMode img
    in
      case lay of
        Image.Indexed8 pal =>
          if am <> Image.Opaque andalso paletteHasTransparency pal then
            let
              val rgba =
                ImageConvert.convertWith {
                  layout = Image.Rgba8,
                  colorSpace = cs,
                  alpha = Image.Unassociated,
                  intent = Icc.RelativeColorimetric,
                  dither = ImageConvert.RoundNearest
                } img
            in
              embedImage (st0, rgba)
            end
          else
            let
              val numColors = Word8Vector.length pal div 4
              val hival = Int.max (0, numColors - 1)
              val rgbPal = paletteToRgbBytes pal
              val (st1, baseCsObj) = pdfColorSpaceFor (st0, cs, 3)
              val csObj = PdfCos.Array (Vector.fromList [
                PdfCos.Name "Indexed",
                baseCsObj,
                PdfCos.Int hival,
                PdfCos.Str rgbPal
              ])
              val indices = Image.toCompactBytes img
              val stm = encodeFlateImageStream (w, h, 1, 8, csObj, NONE, indices)
            in
              PdfCos.alloc (st1, stm)
            end
      | _ =>
          let
            val hasAlphaChan =
              (am <> Image.Opaque) andalso Image.hasAlpha lay
            val (st1, smaskOpt) =
              if hasAlphaChan then
                let
                  val alphaChIdx = Image.channelCount lay - 1
                  val alphaImg = Image.extractChannel (img, alphaChIdx)
                  val aBpc =
                    case Image.layout alphaImg of
                      Image.Gray16 => 16
                    | _ => 8
                  val aRaw = Image.toCompactBytes alphaImg
                  val aBe = if aBpc = 16 then swap16 aRaw else aRaw
                  val aStm = encodeFlateImageStream (w, h, 1, aBpc, PdfCos.Name "DeviceGray", NONE, aBe)
                  val (s', r') = PdfCos.alloc (st0, aStm)
                in
                  (s', SOME r')
                end
              else (st0, NONE)

            val colorImg =
              case lay of
                Image.Gray8 => img
              | Image.Gray16 => img
              | Image.Rgb8 => img
              | Image.Rgb16 => img
              | Image.Cmyk8 => img
              | Image.Cmyk16 => img
              | _ => Image.stripAlpha img

            val (nComp, bpc) =
              case Image.layout colorImg of
                Image.Gray8 => (1, 8)
              | Image.Gray16 => (1, 16)
              | Image.Rgb8 => (3, 8)
              | Image.Rgb16 => (3, 16)
              | Image.Cmyk8 => (4, 8)
              | Image.Cmyk16 => (4, 16)
              | _ => failFilter "unsupported normalized pixel layout for PDF image"

            val (st2, csObj) = pdfColorSpaceFor (st1, Image.colorSpace colorImg, nComp)
            val raw = Image.toCompactBytes colorImg
            val rawBe = if bpc = 16 then swap16 raw else raw
            val stm = encodeFlateImageStream (w, h, nComp, bpc, csObj, smaskOpt, rawBe)
          in
            PdfCos.alloc (st2, stm)
          end
    end

  (* ---- Zero-recompression JPEG /DCTDecode embedding ---- *)

  fun embedJpegBytes (st0 : PdfCos.store, jpegBytes : Word8Vector.vector)
      : PdfCos.store * PdfCos.obj_ref =
    let
      val info =
        Jpeg.inspectHeader jpegBytes
        handle Jpeg.JpegError {offset, message, ...} =>
          PdfLex.fail PdfCos.InvalidStreamFilter offset ("invalid JPEG header: " ^ message)
      val comps = #components info
      val prec = #precision info
      val mode = #mode info
    in
      if prec <> 8 orelse mode = Jpeg.Lossless
         orelse (comps <> 1 andalso comps <> 3 andalso comps <> 4)
      then
        let
          val img =
            Jpeg.decode jpegBytes
            handle Jpeg.JpegError {offset, message, ...} =>
              PdfLex.fail PdfCos.InvalidStreamFilter offset ("JPEG decode failed: " ^ message)
        in
          embedImage (st0, img)
        end
      else
        let
          val meta = #metadata info
          val (st1, csObj) =
            case #icc meta of
              SOME prof =>
                let
                  val matches =
                    case (comps, Icc.dataSpace prof) of
                      (1, Icc.Gray) => true
                    | (3, Icc.Rgb) => true
                    | (4, Icc.Cmyk) => true
                    | _ => false
                in
                  if matches then embedIccProfile (st0, prof)
                  else if comps = 1 then (st0, PdfCos.Name "DeviceGray")
                  else if comps = 4 then (st0, PdfCos.Name "DeviceCMYK")
                  else (st0, PdfCos.Name "DeviceRGB")
                end
            | NONE =>
                if comps = 1 then (st0, PdfCos.Name "DeviceGray")
                else if comps = 4 then (st0, PdfCos.Name "DeviceCMYK")
                else (st0, PdfCos.Name "DeviceRGB")

          val adobeCmyk = (comps = 4) andalso Option.isSome (#adobe meta)
          val baseDict = [
            ("Type", PdfCos.Name "XObject"),
            ("Subtype", PdfCos.Name "Image"),
            ("Width", PdfCos.Int (#width info)),
            ("Height", PdfCos.Int (#height info)),
            ("ColorSpace", csObj),
            ("BitsPerComponent", PdfCos.Int 8),
            ("Filter", PdfCos.Name "DCTDecode"),
            ("Length", PdfCos.Int (Word8Vector.length jpegBytes))
          ]
          val dict =
            if adobeCmyk then
              baseDict @ [
                ("Decode", PdfCos.Array (Vector.fromList [
                  PdfCos.Int 1, PdfCos.Int 0, PdfCos.Int 1, PdfCos.Int 0,
                  PdfCos.Int 1, PdfCos.Int 0, PdfCos.Int 1, PdfCos.Int 0
                ]))
              ]
            else baseDict
        in
          PdfCos.alloc (st1, PdfCos.Stream {dict = dict, rawData = jpegBytes})
        end
    end

  (* ---- Zero-recompression TIFF CCITT Group 4 embedding ---- *)

  fun embedTiffBilevelG4 (st0 : PdfCos.store, tiffBytes : Word8Vector.vector)
      : PdfCos.store * PdfCos.obj_ref =
    let
      val rawG4Opt =
        Tiff.extractRawBilevelG4 tiffBytes
        handle Tiff.TiffError {offset, message, ...} =>
          PdfLex.fail PdfCos.InvalidStreamFilter offset ("TIFF inspect failed: " ^ message)
    in
      case rawG4Opt of
        SOME {width, height, blackIs1, data} =>
          let
            val dp = PdfCos.Dict [
              ("K", PdfCos.Int ~1),
              ("Columns", PdfCos.Int width),
              ("Rows", PdfCos.Int height),
              ("BlackIs1", PdfCos.Bool blackIs1)
            ]
            val dict = [
              ("Type", PdfCos.Name "XObject"),
              ("Subtype", PdfCos.Name "Image"),
              ("Width", PdfCos.Int width),
              ("Height", PdfCos.Int height),
              ("ColorSpace", PdfCos.Name "DeviceGray"),
              ("BitsPerComponent", PdfCos.Int 1),
              ("Filter", PdfCos.Name "CCITTFaxDecode"),
              ("DecodeParms", dp),
              ("Length", PdfCos.Int (Word8Vector.length data))
            ]
          in
            PdfCos.alloc (st0, PdfCos.Stream {dict = dict, rawData = data})
          end
      | NONE =>
          let
            val img =
              Tiff.decode tiffBytes
              handle Tiff.TiffError {offset, message, ...} =>
                PdfLex.fail PdfCos.InvalidStreamFilter offset ("TIFF decode failed: " ^ message)
          in
            embedImage (st0, img)
          end
    end

  (* ---- PDF Image XObject extraction back to Image.t ---- *)

  datatype cs_kind =
      CsGray of Image.color_space
    | CsRgb of Image.color_space
    | CsCmyk of Image.color_space
    | CsIndexed of {
        baseSpace : Image.color_space,
        paletteRgba : Word8Vector.vector
      }

  fun parseIccSpace (st : PdfCos.store, iccObj : PdfCos.obj) : cs_kind =
    case PdfCos.resolve (st, iccObj) of
      PdfCos.Stream {dict, rawData} =>
        let
          val n =
            case PdfCos.dictGet (dict, "N") of
              SOME v => (case PdfCos.resolve (st, v) of PdfCos.Int k => k | _ => 3)
            | NONE => 3
          val rawIcc = PdfFilter.decodeStream PdfFilter.defaultLimits (st, dict, rawData)
          val profOpt = (SOME (Icc.parse rawIcc)) handle Icc.IccError _ => NONE
        in
          case (n, profOpt) of
            (1, SOME p) =>
              CsGray (if Icc.dataSpace p = Icc.Gray then
                        Image.IccProfile {profile = p, intent = Icc.RelativeColorimetric}
                      else Image.SGray)
          | (1, NONE) => CsGray Image.SGray
          | (4, SOME p) =>
              CsCmyk (if Icc.dataSpace p = Icc.Cmyk then
                        Image.IccProfile {profile = p, intent = Icc.RelativeColorimetric}
                      else Image.DeviceCmyk)
          | (4, NONE) => CsCmyk Image.DeviceCmyk
          | (_, SOME p) =>
              CsRgb (if Icc.dataSpace p = Icc.Rgb then
                       Image.IccProfile {profile = p, intent = Icc.RelativeColorimetric}
                     else Image.SRgb)
          | (_, NONE) => CsRgb Image.SRgb
        end
    | _ => failSyntax "invalid /ICCBased profile stream"

  fun resolveColorSpace (allowIndexed : bool, st : PdfCos.store, csObj : PdfCos.obj) : cs_kind =
    case PdfCos.resolve (st, csObj) of
      PdfCos.Name "DeviceGray" => CsGray Image.SGray
    | PdfCos.Name "G" => CsGray Image.SGray
    | PdfCos.Name "DeviceRGB" => CsRgb Image.SRgb
    | PdfCos.Name "RGB" => CsRgb Image.SRgb
    | PdfCos.Name "DeviceCMYK" => CsCmyk Image.DeviceCmyk
    | PdfCos.Name "CMYK" => CsCmyk Image.DeviceCmyk
    | PdfCos.Array arr =>
        if Vector.length arr = 0 then failSyntax "empty /ColorSpace array"
        else
          (case PdfCos.resolve (st, Vector.sub (arr, 0)) of
             PdfCos.Name "ICCBased" =>
               if Vector.length arr >= 2 then parseIccSpace (st, Vector.sub (arr, 1))
               else failSyntax "truncated /ICCBased color space"
           | PdfCos.Name "CalGray" => CsGray Image.SGray
           | PdfCos.Name "CalRGB" => CsRgb Image.SRgb
           | PdfCos.Name "DeviceGray" => CsGray Image.SGray
           | PdfCos.Name "DeviceRGB" => CsRgb Image.SRgb
           | PdfCos.Name "DeviceCMYK" => CsCmyk Image.DeviceCmyk
           | PdfCos.Name "Indexed" =>
               if allowIndexed then parseIndexedSpace (st, arr)
               else failSyntax "nested /Indexed color space is invalid"
           | PdfCos.Name "I" =>
               if allowIndexed then parseIndexedSpace (st, arr)
               else failSyntax "nested /Indexed color space is invalid"
           | PdfCos.Name other =>
               failFilter ("unsupported image /ColorSpace /" ^ other)
           | _ => failSyntax "invalid /ColorSpace array tag")
    | _ => failSyntax "unsupported or missing image /ColorSpace"

  and parseIndexedSpace (st : PdfCos.store, arr : PdfCos.obj vector) : cs_kind =
    if Vector.length arr < 4 then failSyntax "truncated /Indexed color space"
    else
      let
        val baseKind = resolveColorSpace (false, st, Vector.sub (arr, 1))
        val hival =
          case PdfCos.resolve (st, Vector.sub (arr, 2)) of
            PdfCos.Int k =>
              if k < 0 orelse k > 255 then failSyntax "/Indexed hival out of range 0..255"
              else k
          | _ => failSyntax "/Indexed hival must be an integer"
        val lookupBytes =
          case PdfCos.resolve (st, Vector.sub (arr, 3)) of
            PdfCos.Str v => v
          | PdfCos.Stream {dict, rawData} =>
              PdfFilter.decodeStream PdfFilter.defaultLimits (st, dict, rawData)
          | _ => failSyntax "/Indexed lookup table must be string or stream"
        val nEntries = hival + 1
        fun bAt (v, i) =
          if i < Word8Vector.length v then Word8Vector.sub (v, i) else 0w0
        val (baseSpace, palBuf) =
          case baseKind of
            CsRgb sp =>
              let
                val b = PdfLex.mkBuf (nEntries * 4)
                fun lp i =
                  if i >= nEntries then ()
                  else (
                    PdfLex.bufPushByte (b, bAt (lookupBytes, i * 3));
                    PdfLex.bufPushByte (b, bAt (lookupBytes, i * 3 + 1));
                    PdfLex.bufPushByte (b, bAt (lookupBytes, i * 3 + 2));
                    PdfLex.bufPushByte (b, 0w255);
                    lp (i + 1)
                  )
                val () = lp 0
                val sp' = if Image.isCompatibleColorSpace (Image.Indexed8 (PdfLex.bufToVector b), sp)
                          then sp else Image.SRgb
              in
                (sp', PdfLex.bufToVector b)
              end
          | CsGray _ =>
              let
                val b = PdfLex.mkBuf (nEntries * 4)
                fun lp i =
                  if i >= nEntries then ()
                  else
                    let val g = bAt (lookupBytes, i)
                    in
                      PdfLex.bufPushByte (b, g);
                      PdfLex.bufPushByte (b, g);
                      PdfLex.bufPushByte (b, g);
                      PdfLex.bufPushByte (b, 0w255);
                      lp (i + 1)
                    end
              in
                lp 0;
                (Image.SRgb, PdfLex.bufToVector b)
              end
          | CsCmyk _ =>
              let
                val b = PdfLex.mkBuf (nEntries * 4)
                fun lp i =
                  if i >= nEntries then ()
                  else
                    let
                      val c = Word8.toInt (bAt (lookupBytes, i * 4))
                      val m = Word8.toInt (bAt (lookupBytes, i * 4 + 1))
                      val y = Word8.toInt (bAt (lookupBytes, i * 4 + 2))
                      val k = Word8.toInt (bAt (lookupBytes, i * 4 + 3))
                      val invK = 255 - k
                      val r = ((255 - c) * invK + 127) div 255
                      val g = ((255 - m) * invK + 127) div 255
                      val bl = ((255 - y) * invK + 127) div 255
                    in
                      PdfLex.bufPushIntByte (b, r);
                      PdfLex.bufPushIntByte (b, g);
                      PdfLex.bufPushIntByte (b, bl);
                      PdfLex.bufPushByte (b, 0w255);
                      lp (i + 1)
                    end
              in
                lp 0;
                (Image.SRgb, PdfLex.bufToVector b)
              end
          | CsIndexed _ => failSyntax "nested /Indexed color space is invalid"
      in
        CsIndexed {baseSpace = baseSpace, paletteRgba = palBuf}
      end

  fun isInvertedDecode (st : PdfCos.store, dict : (string * PdfCos.obj) list) : bool =
    case PdfCos.dictGet (dict, "Decode") of
      NONE => false
    | SOME raw =>
        (case PdfCos.resolve (st, raw) of
           PdfCos.Array arr =>
             if Vector.length arr >= 2 then
               (case (PdfCos.asReal (PdfCos.resolve (st, Vector.sub (arr, 0))),
                      PdfCos.asReal (PdfCos.resolve (st, Vector.sub (arr, 1)))) of
                  (SOME d0, SOME d1) => d0 > d1
                | _ => false)
             else false
         | _ => false)

  fun isDctStream (st : PdfCos.store, dict : (string * PdfCos.obj) list) : bool =
    case PdfCos.dictGet (dict, "Filter") of
      NONE => false
    | SOME raw =>
        (case PdfCos.resolve (st, raw) of
           PdfCos.Name "DCTDecode" => true
         | PdfCos.Name "DCT" => true
         | PdfCos.Array arr =>
             let val n = Vector.length arr
             in
               n > 0 andalso
               (case PdfCos.resolve (st, Vector.sub (arr, n - 1)) of
                  PdfCos.Name "DCTDecode" => true
                | PdfCos.Name "DCT" => true
                | _ => false)
             end
         | _ => false)

  val maxImageBytesInf : IntInf.int =
    IntInf.min (IntInf.fromInt (#maxOutputBytes PdfFilter.defaultLimits),
                IntInf.fromInt Word8Array.maxLen)

  fun checkedImageByteCount (w : int, h : int, nComp : int, bytesPerSample : int) : int =
    let
      val totalInf =
        IntInf.* (IntInf.* (IntInf.fromInt w, IntInf.fromInt h),
                  IntInf.* (IntInf.fromInt nComp, IntInf.fromInt bytesPerSample))
    in
      if IntInf.> (totalInf, maxImageBytesInf) then
        PdfLex.fail PdfCos.LimitExceeded NONE
          "decoded image dimensions exceed maximum allowed byte buffer size"
      else
        IntInf.toInt totalInf
    end

  (* Unpack sub-byte (1, 2, 4 bpc) MSB-first PDF image rows to 8-bit samples *)
  fun unpackSubByte (raw : Word8Vector.vector, w : int, h : int, nComp : int,
                     bpc : int, scaleTo255 : bool, invert : bool) : Word8Vector.vector =
    let
      val samplesPerRowInf = IntInf.* (IntInf.fromInt w, IntInf.fromInt nComp)
      val outLenInf = IntInf.* (samplesPerRowInf, IntInf.fromInt h)
      val () =
        if IntInf.> (outLenInf, maxImageBytesInf) then
          PdfLex.fail PdfCos.LimitExceeded NONE
            "unpacked sub-byte image exceeds maximum allowed byte buffer size"
        else ()
      val rowBytesInf =
        IntInf.div (IntInf.+ (IntInf.* (samplesPerRowInf, IntInf.fromInt bpc), IntInf.fromInt 7),
                    IntInf.fromInt 8)
      val neededInf = IntInf.* (rowBytesInf, IntInf.fromInt h)
      val () =
        if IntInf.< (IntInf.fromInt (Word8Vector.length raw), neededInf) then
          PdfLex.fail PdfCos.TruncatedData NONE "decoded image stream shorter than Width*Height*BPC"
        else ()
      val samplesPerRow = IntInf.toInt samplesPerRowInf
      val rowBytes = IntInf.toInt rowBytesInf
      val outLen = IntInf.toInt outLenInf
      val maxSample = (if bpc = 1 then 1 else if bpc = 2 then 3 else 15)
      val mult = if scaleTo255 then (if bpc = 1 then 255 else if bpc = 2 then 85 else 17) else 1
      val out = Word8Array.array (outLen, 0w0)
      val mask = Word.fromInt maxSample
      fun doRow y =
        if y >= h then ()
        else
          let
            val srcRow = y * rowBytes
            val dstRow = y * samplesPerRow
            fun doSample s =
              if s >= samplesPerRow then ()
              else
                let
                  val bitPos = s * bpc
                  val byteVal = Word.fromInt (Word8.toInt (Word8Vector.sub (raw, srcRow + bitPos div 8)))
                  val shift = Word.fromInt (8 - bpc - (bitPos mod 8))
                  val sample = Word.toInt (Word.andb (Word.>> (byteVal, shift), mask))
                  val v0 = if invert then maxSample - sample else sample
                in
                  Word8Array.update (out, dstRow + s, Word8.fromInt (v0 * mult));
                  doSample (s + 1)
                end
          in
            doSample 0;
            doRow (y + 1)
          end
    in
      doRow 0;
      Word8Array.vector out
    end

  fun invertBytes8 (v : Word8Vector.vector) : Word8Vector.vector =
    Word8Vector.tabulate (Word8Vector.length v, fn i =>
      Word8.fromInt (255 - Word8.toInt (Word8Vector.sub (v, i))))

  fun invertBytes16Le (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      Word8Vector.tabulate (n, fn i =>
        Word8.fromInt (255 - Word8.toInt (Word8Vector.sub (v, i))))
    end

  fun extractImageInner (allowSmask : bool, visited : IntSet.set,
                         st : PdfCos.store, imgRef : PdfCos.obj_ref) : Image.t =
    let
      val () =
        if IntSet.member (visited, #objNum imgRef) then
          PdfLex.fail PdfCos.CyclicReference NONE
            ("cyclic /SMask image reference at object " ^ PdfLex.formatInt (#objNum imgRef))
        else ()
      val visited' = IntSet.add (visited, #objNum imgRef)

      val (dict, rawData) =
        case PdfCos.resolve (st, PdfCos.Ref imgRef) of
          PdfCos.Stream {dict, rawData} => (dict, rawData)
        | PdfCos.Null => failMissing "image XObject reference not found"
        | _ => failSyntax "image XObject reference is not a stream"

      val () =
        case PdfCos.dictGet (dict, "Subtype") of
          SOME v =>
            (case PdfCos.resolve (st, v) of
               PdfCos.Name "Image" => ()
             | _ => failSyntax "XObject stream /Subtype is not /Image")
        | NONE => () (* Allow /SMask streams that omit /Subtype if Width/Height present *)

      val w =
        case PdfCos.dictGet (dict, "Width") of
          SOME v => (case PdfCos.resolve (st, v) of PdfCos.Int k => k | _ => failSyntax "invalid image /Width")
        | NONE => failSyntax "image XObject missing /Width"
      val h =
        case PdfCos.dictGet (dict, "Height") of
          SOME v => (case PdfCos.resolve (st, v) of PdfCos.Int k => k | _ => failSyntax "invalid image /Height")
        | NONE => failSyntax "image XObject missing /Height"
      val () =
        if w <= 0 orelse h <= 0 then failSyntax "non-positive image dimensions" else ()

      val baseImg =
        if isDctStream (st, dict) then
          let
            val jpegBytes = PdfFilter.decodeStream PdfFilter.defaultLimits (st, dict, rawData)
            val decoded =
              Jpeg.decode jpegBytes
              handle Jpeg.JpegError {offset, message, ...} =>
                PdfLex.fail PdfCos.InvalidStreamFilter offset ("DCTDecode JPEG failed: " ^ message)
          in
            decoded
          end
        else
          let
            val isMask =
              case PdfCos.dictGet (dict, "ImageMask") of
                SOME v => (case PdfCos.resolve (st, v) of PdfCos.Bool b => b | _ => false)
              | NONE => false
            val bpc =
              if isMask then 1
              else
                case PdfCos.dictGet (dict, "BitsPerComponent") of
                  SOME v => (case PdfCos.resolve (st, v) of PdfCos.Int k => k | _ => failSyntax "invalid /BitsPerComponent")
                | NONE => 8
            val csKind =
              if isMask then CsGray Image.SGray
              else
                case PdfCos.dictGet (dict, "ColorSpace") of
                  SOME v => resolveColorSpace (true, st, v)
                | NONE => CsGray Image.SGray
            val decoded = PdfFilter.decodeStream PdfFilter.defaultLimits (st, dict, rawData)
            val inv = isInvertedDecode (st, dict)
            val nComp =
              case csKind of
                CsGray _ => 1
              | CsRgb _ => 3
              | CsCmyk _ => 4
              | CsIndexed _ => 1
          in
            case csKind of
              CsIndexed {baseSpace, paletteRgba} =>
                let
                  val idxBytes =
                    if bpc = 8 then
                      let val need = checkedImageByteCount (w, h, 1, 1)
                      in
                        if Word8Vector.length decoded < need then
                          PdfLex.fail PdfCos.TruncatedData NONE "truncated 8-bit indexed image data"
                        else if Word8Vector.length decoded = need then decoded
                        else Word8VectorSlice.vector (Word8VectorSlice.slice (decoded, 0, SOME need))
                      end
                    else if bpc = 1 orelse bpc = 2 orelse bpc = 4 then
                      unpackSubByte (decoded, w, h, 1, bpc, false, false)
                    else
                      failFilter ("unsupported /Indexed BitsPerComponent " ^ PdfLex.formatInt bpc)
                in
                  Image.fromBytes {
                    width = w, height = h,
                    layout = Image.Indexed8 paletteRgba,
                    colorSpace = baseSpace,
                    alpha = Image.Opaque,
                    bytes = idxBytes
                  }
                end
            | _ =>
                let
                  val cs =
                    case csKind of
                      CsGray s => s
                    | CsRgb s => s
                    | CsCmyk s => s
                    | CsIndexed {baseSpace, ...} => baseSpace
                in
                  if bpc = 1 orelse bpc = 2 orelse bpc = 4 then
                    let
                      val bytes8 = unpackSubByte (decoded, w, h, nComp, bpc, true, inv)
                      val lay =
                        case nComp of
                          1 => Image.Gray8
                        | 4 => Image.Cmyk8
                        | _ => Image.Rgb8
                    in
                      Image.fromBytes {
                        width = w, height = h, layout = lay,
                        colorSpace = cs, alpha = Image.Opaque, bytes = bytes8
                      }
                    end
                  else if bpc = 8 then
                    let
                      val need = checkedImageByteCount (w, h, nComp, 1)
                      val () =
                        if Word8Vector.length decoded < need then
                          PdfLex.fail PdfCos.TruncatedData NONE "truncated 8-bit image stream"
                        else ()
                      val trimmed =
                        if Word8Vector.length decoded = need then decoded
                        else Word8VectorSlice.vector (Word8VectorSlice.slice (decoded, 0, SOME need))
                      val bytes8 = if inv then invertBytes8 trimmed else trimmed
                      val lay =
                        case nComp of
                          1 => Image.Gray8
                        | 4 => Image.Cmyk8
                        | _ => Image.Rgb8
                    in
                      Image.fromBytes {
                        width = w, height = h, layout = lay,
                        colorSpace = cs, alpha = Image.Opaque, bytes = bytes8
                      }
                    end
                  else if bpc = 16 then
                    let
                      val need = checkedImageByteCount (w, h, nComp, 2)
                      val () =
                        if Word8Vector.length decoded < need then
                          PdfLex.fail PdfCos.TruncatedData NONE "truncated 16-bit image stream"
                        else ()
                      val trimmed =
                        if Word8Vector.length decoded = need then decoded
                        else Word8VectorSlice.vector (Word8VectorSlice.slice (decoded, 0, SOME need))
                      val le = swap16 trimmed
                      val bytes16 = if inv then invertBytes16Le le else le
                      val lay =
                        case nComp of
                          1 => Image.Gray16
                        | 4 => Image.Cmyk16
                        | _ => Image.Rgb16
                    in
                      Image.fromBytes {
                        width = w, height = h, layout = lay,
                        colorSpace = cs, alpha = Image.Opaque, bytes = bytes16
                      }
                    end
                  else
                    failFilter ("unsupported image /BitsPerComponent " ^ PdfLex.formatInt bpc)
                end
          end

      (* Recombine /SMask alpha if present (ISO 32000-2 section 11.6.5.3:
         soft-mask images shall not themselves contain an /SMask). *)
      val smaskOpt =
        case PdfCos.dictGet (dict, "SMask") of
          SOME (PdfCos.Ref r) => SOME r
        | _ => NONE
    in
      case smaskOpt of
        NONE => baseImg
      | SOME sRef =>
          if IntSet.member (visited', #objNum sRef) then
            PdfLex.fail PdfCos.CyclicReference NONE
              ("cyclic /SMask image reference at object " ^ PdfLex.formatInt (#objNum sRef))
          else if not allowSmask then
            baseImg
          else
            let
              val maskRaw = extractImageInner (false, visited', st, sRef)
              val baseLay = Image.layout baseImg
            in
              if Image.width maskRaw = Image.width baseImg
                 andalso Image.height maskRaw = Image.height baseImg
                 andalso baseLay <> Image.Cmyk8 andalso baseLay <> Image.Cmyk16
              then
                let
                  val maskLay =
                    case baseLay of
                      Image.Gray16 => Image.Gray16
                    | Image.Rgb16 => Image.Gray16
                    | Image.Rgba16 => Image.Gray16
                    | Image.GrayAlpha16 => Image.Gray16
                    | _ => Image.Gray8
                  val maskImg =
                    if Image.layout maskRaw = maskLay then maskRaw
                    else ImageConvert.convert {layout = maskLay, colorSpace = Image.LinearGray} maskRaw
                in
                  Image.withAlpha (baseImg, maskImg)
                end
              else baseImg
            end
    end

  fun extractImage (st : PdfCos.store, imgRef : PdfCos.obj_ref) : Image.t =
    extractImageInner (true, IntSet.empty, st, imgRef)
    handle Image.ImageError {message, ...} => failFilter ("image decode failed: " ^ message)
         | Icc.IccError {message, ...} => failFilter ("ICC profile error: " ^ message)
end
