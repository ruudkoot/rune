(* Standalone example: Wide-gamut Display P3 and HDR Rec2100Pq Float32x4
   color pipeline with PNG-3 cICP/mDCV/cLLI + ICC v4.4 profiles, full
   DisplayP3 -> CieXyzD50 -> CieLabD50 -> Oklab -> SRgb transform verification
   against lib/color, and 32-color Floyd-Steinberg Indexed8 quantization. *)
structure ImageColorPipelineExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("color_pipeline failed: " ^ msg)

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun maxFloatDiff (a : Image.t, b : Image.t) : real =
    let
      val w = Image.width a
      val h = Image.height a
      fun row (y, acc) =
        if y >= h then acc
        else
          let
            fun col (x, m) =
              if x >= w then m
              else
                let
                  val (a0, a1, a2, a3) = Image.getChannelsF64 (a, x, y)
                  val (b0, b1, b2, b3) = Image.getChannelsF64 (b, x, y)
                  val d =
                    Real.max (Real.max (Real.abs (a0 - b0), Real.abs (a1 - b1)),
                              Real.max (Real.abs (a2 - b2), Real.abs (a3 - b3)))
                in
                  col (x + 1, Real.max (m, d))
                end
          in
            row (y + 1, col (0, acc))
          end
    in
      row (0, 0.0)
    end

  (* 64x32 wide-gamut Display P3 Float32x4 patch chart (top) + gradient (bottom). *)
  fun buildDisplayP3Chart () : Image.t =
    let
      val w = 64
      val h = 32
      val patches : (real * real * real) vector = Vector.fromList [
        (0.95, 0.05, 0.05), (* vivid Display P3 red *)
        (0.05, 0.95, 0.05), (* vivid Display P3 green *)
        (0.05, 0.08, 0.95), (* vivid Display P3 blue *)
        (0.08, 0.88, 0.88), (* cyan *)
        (0.88, 0.12, 0.85), (* magenta *)
        (0.92, 0.88, 0.10), (* yellow *)
        (0.50, 0.50, 0.50), (* neutral mid-gray *)
        (0.85, 0.65, 0.45)  (* warm skin/sand tone *)
      ]
    in
      Image.tabulate {
        width = w,
        height = h,
        layout = Image.Float32x4,
        colorSpace = Image.DisplayP3,
        alpha = Image.Unassociated
      } (fn (x, y) =>
        if y < 16 then
          let
            val idx = x div 8
            val (r, g, b) = Vector.sub (patches, idx)
          in
            (r, g, b, 1.0)
          end
        else
          let
            val u = Real.fromInt x / Real.fromInt (w - 1)
            val v = Real.fromInt (y - 16) / 15.0
            val r = 0.10 + 0.80 * u
            val g = 0.10 + 0.75 * v
            val b = 0.15 + 0.70 * (1.0 - u) * (0.4 + 0.6 * v)
          in
            (r, g, b, 1.0)
          end)
    end

  (* 64x32 Rec2100Pq HDR Float32x4 ramp spanning 0..~1000 cd/m^2 PQ code values. *)
  fun buildHdrPqRamp () : Image.t =
    let
      val w = 64
      val h = 32
    in
      Image.tabulate {
        width = w,
        height = h,
        layout = Image.Float32x4,
        colorSpace = Image.Rec2100Pq,
        alpha = Image.Unassociated
      } (fn (x, y) =>
        let
          val u = Real.fromInt x / Real.fromInt (w - 1)
          val pq = 0.05 + 0.70 * u
          val band = y div 8
        in
          case band of
            0 => (pq, pq, pq, 1.0)
          | 1 => (pq, pq * 0.65, pq * 0.40, 1.0)
          | 2 => (pq * 0.45, pq, pq * 0.55, 1.0)
          | _ => (pq * 0.40, pq * 0.60, pq, 1.0)
        end)
    end

  fun main () =
    let
      val p3Chart = buildDisplayP3Chart ()
      val hdrRamp = buildHdrPqRamp ()
      val p3Prof = Icc.displayP3Profile ()

      (* 1. Encode Display P3 chart with PNG-3 cICP + iCCP + mDCV + cLLI. *)
      val p3Meta : Png.metadata = {
        cicp = SOME {primaries = 12, transfer = 13, matrix = 0, fullRange = true},
        iccp = SOME {name = "Display P3", profile = p3Prof},
        srgbIntent = NONE,
        chrm = NONE,
        gamma = NONE,
        mdcv = SOME {
          rx = 0.680, ry = 0.320,
          gx = 0.265, gy = 0.690,
          bx = 0.150, by = 0.060,
          wx = 0.3127, wy = 0.3290,
          maxLuminance = 1000.0, minLuminance = 0.0001
        },
        clli = SOME {maxCll = 400.0, maxFall = 180.0},
        exif = NONE,
        phys = NONE,
        time = NONE,
        sbit = NONE,
        background = NONE,
        trnsKey = NONE,
        texts = [],
        rawChunks = []
      }
      val p3PngOpts : Png.encode_options = {
        compression = #compression Png.defaultEncodeOptions,
        filter = Png.Adaptive,
        interlace = false,
        metadata = p3Meta
      }
      val p3PngBytes = Png.encodeWith p3PngOpts p3Chart
      val p3Doc = Png.decodeDocument p3PngBytes
      val () = need (#bitDepth (#header p3Doc) = 16, "Float32x4 DisplayP3 PNG should encode as 16-bit")
      val () =
        case Image.colorSpace (#image p3Doc) of
          Image.DisplayP3 => ()
        | _ => need (false, "PNG-3 cICP precedence did not resolve DisplayP3")
      val () = need (Option.isSome (#iccp (#metadata p3Doc)), "DisplayP3 PNG missing iCCP")
      val () = need (Option.isSome (#mdcv (#metadata p3Doc)), "DisplayP3 PNG missing mDCV")
      val () = need (Option.isSome (#clli (#metadata p3Doc)), "DisplayP3 PNG missing cLLI")

      (* 2. Encode Rec2100Pq HDR ramp with PNG-3 cICP(9,16,0,full) + BT.2020 mDCV + cLLI. *)
      val hdrMeta : Png.metadata = {
        cicp = SOME {primaries = 9, transfer = 16, matrix = 0, fullRange = true},
        iccp = NONE,
        srgbIntent = NONE,
        chrm = NONE,
        gamma = NONE,
        mdcv = SOME {
          rx = 0.708, ry = 0.292,
          gx = 0.170, gy = 0.797,
          bx = 0.131, by = 0.046,
          wx = 0.3127, wy = 0.3290,
          maxLuminance = 4000.0, minLuminance = 0.005
        },
        clli = SOME {maxCll = 1000.0, maxFall = 250.0},
        exif = NONE,
        phys = NONE,
        time = NONE,
        sbit = NONE,
        background = NONE,
        trnsKey = NONE,
        texts = [],
        rawChunks = []
      }
      val hdrPngOpts : Png.encode_options = {
        compression = #compression Png.defaultEncodeOptions,
        filter = Png.Adaptive,
        interlace = false,
        metadata = hdrMeta
      }
      val hdrPngBytes = Png.encodeWith hdrPngOpts hdrRamp
      val hdrDoc = Png.decodeDocument hdrPngBytes
      val () = need (#bitDepth (#header hdrDoc) = 16, "HDR PQ PNG should encode as 16-bit")
      val () =
        case Image.colorSpace (#image hdrDoc) of
          Image.Rec2100Pq => ()
        | _ => need (false, "HDR PNG cICP did not resolve Rec2100Pq")
      val hdrClli =
        case #clli (#metadata hdrDoc) of
          SOME c => c
        | NONE => raise Fail "HDR PNG missing cLLI"
      val () = need (Real.abs (#maxCll hdrClli - 1000.0) < 0.1, "HDR cLLI maxCll mismatch")

      (* 3. Full colorimetric chain:
            DisplayP3 -> CieXyzD50 -> CieLabD50 -> Oklab -> SRgb *)
      val xyzImg = ImageConvert.convert {layout = Image.Float32x4, colorSpace = Image.CieXyzD50} p3Chart
      val labImg = ImageConvert.convert {layout = Image.Float32x4, colorSpace = Image.CieLabD50} xyzImg
      val oklabImg = ImageConvert.convert {layout = Image.Float32x4, colorSpace = Image.Oklab} labImg
      val srgbChain = ImageConvert.convert {layout = Image.Float32x4, colorSpace = Image.SRgb} oklabImg
      val srgbDirect = ImageConvert.convert {layout = Image.Float32x4, colorSpace = Image.SRgb} p3Chart

      val chainVsDirectErr = maxFloatDiff (srgbChain, srgbDirect)
      val () = need (chainVsDirectErr < 2.0e~3, "DisplayP3->XYZ->Lab->Oklab->SRgb drift exceeded 2e-3")

      (* Verify ImageConvert.toColor agreement against lib/color on both a wide-gamut
         P3 patch (x=4, y=4) and an in-gamut warm patch (x=60, y=4). *)
      val p3RedColor = ImageConvert.toColor (p3Chart, 4, 4)
      val p3RedSrgb = Color.toSrgb p3RedColor
      val warmP3Color = ImageConvert.toColor (p3Chart, 60, 4)
      val warmLabColor = ImageConvert.toColor (labImg, 60, 4)
      val warmOkColor = ImageConvert.toColor (oklabImg, 60, 4)
      val warmSrgbColor = ImageConvert.toColor (srgbChain, 60, 4)
      val () = need (Color.approxEqual 2.0e~3 (warmP3Color, warmLabColor),
                     "toColor DisplayP3 vs CieLabD50 mismatch")
      val () = need (Color.approxEqual 2.0e~3 (warmP3Color, warmOkColor),
                     "toColor DisplayP3 vs Oklab mismatch")
      val () = need (Color.approxEqual 2.0e~3 (warmP3Color, warmSrgbColor),
                     "toColor DisplayP3 vs SRgb chain mismatch")

      val (okL, okA, okB, _) = Image.getChannelsF64 (oklabImg, 60, 4)
      val libColorOk = Color.toOklab warmSrgbColor
      val okErr =
        Real.max (Real.abs (okL - #l libColorOk),
                  Real.max (Real.abs (okA - #a libColorOk), Real.abs (okB - #b libColorOk)))
      val () = need (okErr < 2.0e~3, "Oklab image channels disagree with Color.toOklab")

      val (labL, labA, labB, _) = Image.getChannelsF64 (labImg, 60, 4)
      val libColorLab = Color.toLab warmSrgbColor
      val labErr =
        Real.max (Real.abs (labL - #l libColorLab),
                  Real.max (Real.abs (labA - #a libColorLab), Real.abs (labB - #b libColorLab)))
      val () = need (labErr < 0.15, "CieLabD50 image channels disagree with Color.toLab")

      (* 4. Quantize sRGB output to a 32-color Floyd-Steinberg dithered Indexed8 PNG. *)
      val srgb8 = ImageConvert.convertWith {
        layout = Image.Rgb8,
        colorSpace = Image.SRgb,
        alpha = Image.Opaque,
        intent = Icc.RelativeColorimetric,
        dither = ImageConvert.RoundNearest
      } srgbChain
      val indexed = ImageConvert.quantizeToIndexed8 {
        maxColors = 32,
        dither = ImageConvert.FloydSteinberg
      } srgb8
      val palEntries =
        case Image.layout indexed of
          Image.Indexed8 pal => Word8Vector.length pal div 4
        | _ => raise Fail "quantizeToIndexed8 did not return Indexed8"
      val () = need (palEntries >= 1 andalso palEntries <= 32, "palette entry count out of 1..32")

      val indexedPngBytes = Png.encode indexed
      val indexedDoc = Png.decodeDocument indexedPngBytes
      val () = need (#colorType (#header indexedDoc) = 3, "Indexed8 PNG colorType <> 3")
      val indexedRtDiff = ImageConvert.maxChannelDiff (indexed, #image indexedDoc)
      val () = need (indexedRtDiff = 0, "Indexed8 PNG round-trip not lossless")
      val quantPsnr = ImageConvert.psnr (srgb8, #image indexedDoc)
      val () = need (quantPsnr >= 20.0, "32-color Floyd-Steinberg PSNR unexpectedly low")

      val (hdrMidR, _, _, _) = Image.getChannelsF64 (#image hdrDoc, 32, 0)
    in
      print "Image Color Pipeline Example\n";
      print ("  display-p3-png: 64x32 16-bit cICP+iCCP+mDCV+cLLI bytes=" ^
             Int.toString (Word8Vector.length p3PngBytes) ^ "\n");
      print ("  hdr-pq-png: 64x32 16-bit Rec2100Pq cICP(9,16)+mDCV(4000)+cLLI(" ^
             fmt 0 (#maxCll hdrClli) ^ "/" ^ fmt 0 (#maxFall hdrClli) ^ ") bytes=" ^
             Int.toString (Word8Vector.length hdrPngBytes) ^ " midPQ=" ^ fmt 4 hdrMidR ^ "\n");
      print ("  p3-red-extended-srgb: r=" ^ fmt 4 (#r p3RedSrgb) ^
             " g=" ^ fmt 4 (#g p3RedSrgb) ^ " b=" ^ fmt 4 (#b p3RedSrgb) ^ "\n");
      print ("  chain-check (DisplayP3->XYZ->Lab->Oklab->SRgb): maxFloatDiff=" ^
             fmt 6 chainVsDirectErr ^ "\n");
      print ("  lib-color-parity: warmHex=" ^ Color.toHex warmSrgbColor ^
             " oklabErr=" ^ fmt 6 okErr ^ " labErr=" ^ fmt 4 labErr ^ "\n");
      print ("  indexed8-png: colors=" ^ Int.toString palEntries ^
             " dither=FloydSteinberg bytes=" ^ Int.toString (Word8Vector.length indexedPngBytes) ^
             " rtDiff=" ^ Int.toString indexedRtDiff ^
             " psnr=" ^ fmt 2 quantPsnr ^ " dB\n")
    end
end

val () = ImageColorPipelineExample.main ()
