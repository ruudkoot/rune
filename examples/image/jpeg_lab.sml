(* Standalone example: JPEG rate-distortion laboratory encoding a 96x64
   photographic color ramp + frequency-sweep test image across quality
   Q in {30, 60, 85, 95}, chroma subsampling {4:4:4, 4:2:2, 4:2:0}, and
   Baseline SOF0 vs Progressive SOF2 with 2-pass optimal Huffman coding,
   Exif APP1 metadata, and ICC v4.4 sRGB profile. *)
structure ImageJpegLabExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("jpeg_lab failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun subLabel (s : Jpeg.subsampling) : string =
    case s of
      Jpeg.Sub444 => "4:4:4"
    | Jpeg.Sub422 => "4:2:2"
    | Jpeg.Sub420 => "4:2:0"
    | Jpeg.Sub440 => "4:4:0"
    | Jpeg.Grayscale => "Gray"

  (* Synthesize a 96x64 smooth photographic color ramp + horizontal frequency sweep. *)
  fun buildTargetImage () : Image.t =
    let
      val w = 96
      val h = 64
    in
      Image.tabulate {
        width = w,
        height = h,
        layout = Image.Rgb8,
        colorSpace = Image.SRgb,
        alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val u = Real.fromInt x / Real.fromInt (w - 1)
          val v = Real.fromInt y / Real.fromInt (h - 1)
          val dx = u - 0.5
          val dy = v - 0.5
          val vignette = 1.0 - 0.45 * (dx * dx + dy * dy)
          (* Smooth chirp frequency sweep in lower band *)
          val sweep =
            if y >= 40 then
              0.14 * Math.sin (3.141592653589793 * 18.0 * u * u)
            else
              0.08 * Math.sin (6.283185307179586 * (2.0 * u + v))
          val r = (0.18 + 0.68 * u) * vignette + sweep
          val g = (0.22 + 0.58 * (1.0 - v)) * vignette + 0.7 * sweep
          val b = (0.25 + 0.55 * v * (1.0 - 0.3 * u)) * vignette - 0.5 * sweep
        in
          (r, g, b, 1.0)
        end)
    end

  fun main () =
    let
      val src = buildTargetImage ()
      val w = Image.width src
      val h = Image.height src
      val totalPixels = Real.fromInt (w * h)

      val srgbProf = Icc.srgbProfile ()
      val ex0 = Exif.empty
      val ex1 = Exif.set (ex0, {ifd = Exif.Ifd0, tag = 0x010F, value = Exif.Ascii "RuneLab"})
      val ex2 = Exif.set (ex1, {ifd = Exif.Ifd0, tag = 0x0110, value = Exif.Ascii "RD-Bench"})
      val ex3 = Exif.setDpi (ex2, {x = 72.0, y = 72.0})
      val exifMeta = Exif.setOrientation (ex3, 1)

      val meta : Jpeg.metadata = {
        jfif = #jfif Jpeg.defaultMetadata,
        exif = SOME exifMeta,
        icc = SOME srgbProf,
        adobe = NONE,
        comments = ["Rune JPEG rate-distortion lab"],
        rawAppMarkers = []
      }

      val qualities = [30, 60, 85, 95]
      val subsamplings = [Jpeg.Sub444, Jpeg.Sub422, Jpeg.Sub420]

      fun runOne (progressive : bool, sub : Jpeg.subsampling, q : int) =
        let
          val opts : Jpeg.encode_options = {
            quality = q,
            subsampling = sub,
            progressive = progressive,
            optimizeHuffman = true,
            restartInterval = 0,
            dct = Jpeg.FastIntLlm,
            customQuantTables = NONE,
            metadata = meta
          }
          val encoded = Jpeg.encodeWith opts src
          val hdr = Jpeg.inspectHeader encoded
          val expectedMode = if progressive then Jpeg.Progressive else Jpeg.Baseline
          val () = need (#width hdr = w andalso #height hdr = h, "JPEG header dimensions mismatch")
          val () = need (#mode hdr = expectedMode, "JPEG header coding mode mismatch")
          val () = need (#subsampling hdr = SOME sub, "JPEG header subsampling mismatch")
          val () = need (Option.isSome (#exif (#metadata hdr)), "JPEG header missing Exif")
          val () = need (Option.isSome (#icc (#metadata hdr)), "JPEG header missing ICC")

          val doc = Jpeg.decodeDocument Jpeg.defaultDecodeOptions encoded
          val bytes = Word8Vector.length encoded
          val bpp = Real.fromInt (bytes * 8) / totalPixels
          val psnr = ImageConvert.psnr (src, #image doc)
        in
          {bytes = bytes, bpp = bpp, psnr = psnr, image = #image doc}
        end

      val maxSof0VsSof2Diff = ref 0
      val rows = ref ([] : string list)

      val () = List.app (fn sub =>
        let
          val prevPsnr = ref 0.0
          val prevBytes = ref 0
        in
          List.app (fn q =>
            let
              val rBase = runOne (false, sub, q)
              val rProg = runOne (true, sub, q)
              val modeDiff = ImageConvert.maxChannelDiff (#image rBase, #image rProg)
              val () =
                if modeDiff > !maxSof0VsSof2Diff then maxSof0VsSof2Diff := modeDiff else ()
              val () = need (modeDiff = 0,
                             "SOF0 vs SOF2 decoded output differed for " ^ subLabel sub ^ " Q=" ^ Int.toString q)
              val () =
                if !prevBytes > 0 then (
                  need (#psnr rBase > !prevPsnr, "PSNR did not increase with quality");
                  need (#bytes rBase > !prevBytes, "encoded size did not increase with quality")
                ) else ()
              val () = prevPsnr := #psnr rBase
              val () = prevBytes := #bytes rBase
              fun fmtRow (modeStr, r : {bytes : int, bpp : real, psnr : real, image : Image.t}) =
                "  " ^ padR (12, modeStr) ^ " " ^ padR (6, subLabel sub) ^ " " ^
                padL (3, Int.toString q) ^ " " ^
                padL (6, Int.toString (#bytes r)) ^ " " ^
                padL (6, fmt2 (#bpp r)) ^ " " ^
                padL (8, fmt2 (#psnr r))
            in
              rows := fmtRow ("SOF0/Base", rBase) :: !rows;
              rows := fmtRow ("SOF2/Prog", rProg) :: !rows
            end) qualities
        end) subsamplings
    in
      print "JPEG Rate-Distortion Lab Example\n";
      print ("  target: " ^ Int.toString w ^ "x" ^ Int.toString h ^
             " Rgb8 (Exif+sRGB-ICC embedded, optimizeHuffman=true)\n");
      print ("  " ^ padR (12, "mode") ^ " " ^ padR (6, "sub") ^ " " ^
             padL (3, "Q") ^ " " ^ padL (6, "bytes") ^ " " ^
             padL (6, "bpp") ^ " " ^ padL (8, "PSNR(dB)") ^ "\n");
      List.app (fn line => print (line ^ "\n")) (List.rev (!rows));
      print ("  sof0-vs-sof2-max-diff: " ^ Int.toString (!maxSof0VsSof2Diff) ^ "\n")
    end
end

val () = ImageJpegLabExample.main ()
