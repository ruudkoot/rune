(* libraries: test/unit unicode compress color icc exif png jpeg *)
(* M11 performance and allocation benchmark suite for lib/image, lib/png,
   lib/jpeg, and lib/icc.

   Default invocation (no --bench / 1080p / 4k arguments) runs a fast unit-test
   suite under Suite/Main (~1-2 seconds) so `make test-lib` stays fast.
   Passing `--bench` runs full 1024x1024 and 1920x1080 benchmarks (PNG,
   JPEG SOF0/SOF2, LUT color/layout blits, and ICC v4.4 DisplayP3 -> SRgb)
   suitable for `bin/runevm --count`. Pass `1080p` or `4k` to target those
   specific resolutions. *)
structure ImageBench =
struct
  val check = Expect.that

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  (* Fast integer-only photographic-style synthetic image generators so
     benchmark setup stays negligible even at 1920x1080 and 3840x2160. *)
  fun makeRgb8 (w : int, h : int, cs : Image.color_space) : Image.t =
    let
      val arr = Word8Array.array (w * h * 3, 0w0)
      fun clamp255 x = if x < 0 then 0 else if x > 255 then 255 else x
      fun row (y, pos) =
        if y >= h then ()
        else
          let
            val gy = (y * 220) div h
            val band = ((y div 32) mod 2) * 18
            fun col (x, p) =
              if x >= w then p
              else
                let
                  val gx = (x * 220) div w
                  val wave = ((x * 7 + y * 5) mod 64) - 32
                  val r = clamp255 (18 + gx + (wave div 4))
                  val g = clamp255 (20 + (220 - gy) + band - (wave div 4))
                  val b = clamp255 (24 + ((gx + gy) div 2) + (wave div 3))
                in
                  Word8Array.update (arr, p, Word8.fromInt r);
                  Word8Array.update (arr, p + 1, Word8.fromInt g);
                  Word8Array.update (arr, p + 2, Word8.fromInt b);
                  col (x + 1, p + 3)
                end
          in
            row (y + 1, col (0, pos))
          end
      val () = row (0, 0)
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Rgb8,
        colorSpace = cs,
        alpha = Image.Opaque,
        bytes = Word8Array.vector arr
      }
    end

  fun makeRgba8 (w : int, h : int, cs : Image.color_space) : Image.t =
    let
      val arr = Word8Array.array (w * h * 4, 0w0)
      fun clamp255 x = if x < 0 then 0 else if x > 255 then 255 else x
      fun row (y, pos) =
        if y >= h then ()
        else
          let
            val gy = (y * 220) div h
            val band = ((y div 32) mod 2) * 18
            fun col (x, p) =
              if x >= w then p
              else
                let
                  val gx = (x * 220) div w
                  val wave = ((x * 7 + y * 5) mod 64) - 32
                  val r = clamp255 (18 + gx + (wave div 4))
                  val g = clamp255 (20 + (220 - gy) + band - (wave div 4))
                  val b = clamp255 (24 + ((gx + gy) div 2) + (wave div 3))
                  val a = 200 + ((x + y) mod 56)
                in
                  Word8Array.update (arr, p, Word8.fromInt r);
                  Word8Array.update (arr, p + 1, Word8.fromInt g);
                  Word8Array.update (arr, p + 2, Word8.fromInt b);
                  Word8Array.update (arr, p + 3, Word8.fromInt a);
                  col (x + 1, p + 4)
                end
          in
            row (y + 1, col (0, pos))
          end
      val () = row (0, 0)
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Rgba8,
        colorSpace = cs,
        alpha = Image.Unassociated,
        bytes = Word8Array.vector arr
      }
    end

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun printRow (name : string, w : int, h : int, ms : real, extra : string) : unit =
    let
      val mp = Real.fromInt (w * h) / 1000000.0
      val mpPerSec = if ms > 0.001 then mp / (ms / 1000.0) else 0.0
      val dims = Int.toString w ^ "x" ^ Int.toString h
    in
      print ("  " ^ padR (34, name) ^ " " ^ padR (10, dims) ^ " " ^
             padL (9, fmt 1 ms) ^ " ms " ^
             padL (7, fmt 2 mpPerSec) ^ " MP/s  " ^ extra ^ "\n")
    end

  (* ---- Fast unit tests for `make test-lib` ---- *)

  fun testPngRoundTripFast () =
    let
      val img = makeRgb8 (256, 256, Image.SRgb)
      val opts : Png.encode_options = {
        compression = Deflate.Fast,
        filter = Png.Adaptive,
        interlace = false,
        metadata = Png.defaultMetadata
      }
      val encoded = Png.encodeWith opts img
      val decoded = Png.decode encoded
    in
      check ("256x256 PNG Adaptive+Fast non-empty", Word8Vector.length encoded > 100);
      check ("256x256 PNG round-trip lossless", ImageConvert.maxChannelDiff (img, decoded) = 0)
    end

  fun testJpegSof0Sof2Fast () =
    let
      val img = makeRgb8 (256, 256, Image.SRgb)
      val baseOpts : Jpeg.encode_options = {
        quality = 85,
        subsampling = Jpeg.Sub420,
        progressive = false,
        optimizeHuffman = true,
        restartInterval = 0,
        dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = Jpeg.defaultMetadata
      }
      val progOpts : Jpeg.encode_options = {
        quality = 85,
        subsampling = Jpeg.Sub420,
        progressive = true,
        optimizeHuffman = true,
        restartInterval = 0,
        dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = Jpeg.defaultMetadata
      }
      val baseBytes = Jpeg.encodeWith baseOpts img
      val progBytes = Jpeg.encodeWith progOpts img
      val baseDec = Jpeg.decode baseBytes
      val progDec = Jpeg.decode progBytes
      val psnr = ImageConvert.psnr (img, baseDec)
    in
      check ("256x256 JPEG SOF0 PSNR >= 30 dB", psnr >= 30.0);
      check ("256x256 JPEG SOF0 vs SOF2 exact parity",
             ImageConvert.maxChannelDiff (baseDec, progDec) = 0)
    end

  fun testLutAndBlitsFast () =
    let
      val img = makeRgba8 (512, 512, Image.SRgb)
      val lin = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.LinearSRgb} img
      val back = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} lin
      val bgra = ImageConvert.convert {layout = Image.Bgra8, colorSpace = Image.SRgb} img
      val rgba = ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} bgra
    in
      check ("512x512 SRgb <-> LinearSRgb LUT round-trip diff <= 8",
             ImageConvert.maxChannelDiff (img, back) <= 8);
      check ("512x512 Rgba8 <-> Bgra8 blit exact",
             ImageConvert.maxChannelDiff (img, rgba) = 0)
    end

  fun testIccDisplayP3ToSrgbFast () =
    let
      val p3Prof = Icc.displayP3Profile ()
      val srgbProf = Icc.srgbProfile ()
      val srcIccCs = Image.IccProfile {profile = p3Prof, intent = Icc.RelativeColorimetric}
      val dstIccCs = Image.IccProfile {profile = srgbProf, intent = Icc.RelativeColorimetric}
      val img = makeRgb8 (128, 128, srcIccCs)
      val outIcc = ImageConvert.convert {layout = Image.Rgb8, colorSpace = dstIccCs} img
      val imgBuiltin = Image.retagColorSpace Image.DisplayP3 img
      val outBuiltin = ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} imgBuiltin
    in
      check ("128x128 ICC DisplayP3 -> SRgb dims",
             Image.width outIcc = 128 andalso Image.height outIcc = 128);
      check ("128x128 ICC DisplayP3 -> SRgb agrees with builtin within 1 LSB",
             ImageConvert.maxChannelDiff (outIcc, outBuiltin) <= 1)
    end

  val tests =
    Test.describe "image/bench"
      [Test.it "png-encode-decode" testPngRoundTripFast,
       Test.it "jpeg-sof0-sof2" testJpegSof0Sof2Fast,
       Test.it "lut-color-and-layout-blits" testLutAndBlitsFast,
       Test.it "icc-displayp3-to-srgb" testIccDisplayP3ToSrgbFast]

  (* ---- Standalone full-resolution benchmark mode (--bench / 1080p / 4k) ---- *)

  fun benchPng (w : int, h : int) : unit =
    let
      val img = makeRgb8 (w, h, Image.SRgb)
      val fastOpts : Png.encode_options = {
        compression = Deflate.Fast,
        filter = Png.Adaptive,
        interlace = false,
        metadata = Png.defaultMetadata
      }
      val defOpts : Png.encode_options = {
        compression = Deflate.Default,
        filter = Png.Adaptive,
        interlace = false,
        metadata = Png.defaultMetadata
      }
      val (fastBytes, encFastMs) = timeMs (fn () => Png.encodeWith fastOpts img)
      val (defBytes, encDefMs) = timeMs (fn () => Png.encodeWith defOpts img)
      val (decImg, decMs) = timeMs (fn () => Png.decode defBytes)
      val diff = ImageConvert.maxChannelDiff (img, decImg)
      val () = if diff = 0 then () else raise Fail "PNG bench decode mismatch"
    in
      printRow ("PNG encode (Adaptive+Fast)", w, h, encFastMs,
                "bytes=" ^ Int.toString (Word8Vector.length fastBytes));
      printRow ("PNG encode (Adaptive+Default)", w, h, encDefMs,
                "bytes=" ^ Int.toString (Word8Vector.length defBytes));
      printRow ("PNG decode", w, h, decMs, "maxDiff=" ^ Int.toString diff)
    end

  fun benchJpeg (w : int, h : int) : unit =
    let
      val img = makeRgb8 (w, h, Image.SRgb)
      val sof0Opts : Jpeg.encode_options = {
        quality = 85,
        subsampling = Jpeg.Sub420,
        progressive = false,
        optimizeHuffman = true,
        restartInterval = 0,
        dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = Jpeg.defaultMetadata
      }
      val sof2Opts : Jpeg.encode_options = {
        quality = 85,
        subsampling = Jpeg.Sub420,
        progressive = true,
        optimizeHuffman = true,
        restartInterval = 0,
        dct = Jpeg.FastIntLlm,
        customQuantTables = NONE,
        metadata = Jpeg.defaultMetadata
      }
      val (sof0Bytes, enc0Ms) = timeMs (fn () => Jpeg.encodeWith sof0Opts img)
      val (sof0Img, dec0Ms) = timeMs (fn () => Jpeg.decode sof0Bytes)
      val (sof2Bytes, enc2Ms) = timeMs (fn () => Jpeg.encodeWith sof2Opts img)
      val (sof2Img, dec2Ms) = timeMs (fn () => Jpeg.decode sof2Bytes)
      val psnr0 = ImageConvert.psnr (img, sof0Img)
      val diff02 = ImageConvert.maxChannelDiff (sof0Img, sof2Img)
      val () = if diff02 = 0 then () else raise Fail "JPEG SOF0 vs SOF2 mismatch"
    in
      printRow ("JPEG SOF0 encode (4:2:0 Q85)", w, h, enc0Ms,
                "bytes=" ^ Int.toString (Word8Vector.length sof0Bytes));
      printRow ("JPEG SOF0 decode", w, h, dec0Ms,
                "psnr=" ^ fmt 2 psnr0 ^ " dB");
      printRow ("JPEG SOF2 prog encode (4:2:0 Q85)", w, h, enc2Ms,
                "bytes=" ^ Int.toString (Word8Vector.length sof2Bytes));
      printRow ("JPEG SOF2 prog decode", w, h, dec2Ms,
                "sof0Diff=" ^ Int.toString diff02)
    end

  fun benchLutBlits (w : int, h : int) : unit =
    let
      val rgba = makeRgba8 (w, h, Image.SRgb)
      val (lin, toLinMs) = timeMs (fn () =>
        ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.LinearSRgb} rgba)
      val (back, toSrgbMs) = timeMs (fn () =>
        ImageConvert.convert {layout = Image.Rgba8, colorSpace = Image.SRgb} lin)
      val (bgra, blitMs) = timeMs (fn () =>
        ImageConvert.convert {layout = Image.Bgra8, colorSpace = Image.SRgb} rgba)
      val () =
        if Image.width back = w andalso Image.width bgra = w then ()
        else raise Fail "LUT/blit dimension mismatch"
    in
      printRow ("LUT SRgb Rgba8 -> LinearSRgb", w, h, toLinMs, "ok");
      printRow ("LUT LinearSRgb Rgba8 -> SRgb", w, h, toSrgbMs, "ok");
      printRow ("Blit Rgba8 -> Bgra8", w, h, blitMs, "ok")
    end

  fun benchIcc (w : int, h : int) : unit =
    let
      val p3Prof = Icc.displayP3Profile ()
      val srgbProf = Icc.srgbProfile ()
      val srcCs = Image.IccProfile {profile = p3Prof, intent = Icc.RelativeColorimetric}
      val dstCs = Image.IccProfile {profile = srgbProf, intent = Icc.RelativeColorimetric}
      val img = makeRgb8 (w, h, srcCs)
      val (out, iccMs) = timeMs (fn () =>
        ImageConvert.convert {layout = Image.Rgb8, colorSpace = dstCs} img)
      val () =
        if Image.width out = w andalso Image.height out = h then ()
        else raise Fail "ICC bench output dimension mismatch"
    in
      printRow ("ICC v4.4 DisplayP3 -> SRgb", w, h, iccMs, "Rgb8")
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val only4k = has "4k" andalso not (has "--bench") andalso not (has "1080p")
      val only1080 = has "1080p" andalso not (has "--bench") andalso not (has "4k")
      val wantCat = has "png" orelse has "jpeg" orelse has "lut" orelse has "icc"
      fun doCat c = not wantCat orelse has c
    in
      print "Image Library M11 Benchmark Suite\n";
      print ("  " ^ padR (34, "workload") ^ " " ^ padR (10, "size") ^ " " ^
             padL (12, "time") ^ " " ^ padL (12, "rate") ^ "  details\n");
      if only4k then (
        if doCat "png" then benchPng (3840, 2160) else ();
        if doCat "jpeg" then benchJpeg (3840, 2160) else ();
        if doCat "lut" then benchLutBlits (3840, 2160) else ();
        if doCat "icc" then benchIcc (3840, 2160) else ()
      ) else if only1080 then (
        if doCat "png" then benchPng (1920, 1080) else ();
        if doCat "jpeg" then benchJpeg (1920, 1080) else ();
        if doCat "lut" then benchLutBlits (1920, 1080) else ();
        if doCat "icc" then benchIcc (1920, 1080) else ()
      ) else (
        if doCat "png" then (benchPng (1024, 1024); benchPng (1920, 1080)) else ();
        if doCat "jpeg" then (benchJpeg (1024, 1024); benchJpeg (1920, 1080)) else ();
        if doCat "lut" then benchLutBlits (1920, 1080) else ();
        if doCat "icc" then benchIcc (1024, 1024) else ();
        if has "4k" then (
          if doCat "png" then benchPng (3840, 2160) else ();
          if doCat "jpeg" then benchJpeg (3840, 2160) else ();
          if doCat "lut" then benchLutBlits (3840, 2160) else ()
        ) else ()
      )
    end
end

structure ImageBenchMain =
  Main (struct val name = "image/bench" val tests = ImageBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench =
      List.exists (fn a => a = "--bench" orelse a = "1080p" orelse a = "4k") args
  in
    if isBench then ImageBench.runBench args
    else ImageBenchMain.main ()
  end
