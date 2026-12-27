(* Standalone Rune-only example:
   Generate a crisp 64x64 `lib/image` test pattern, blur with a 2-D Gaussian
   PSF via `FftConv.convolve2d`, add noise, recover via `FftConv.wienerDeconvolve2d`,
   and render the 2-D log-magnitude FFT spectrum via `FftPlot.spectrum2dPlot` to
   SVG & PNG alongside the recovered PNG image.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure ImageFftWienerDeconvExample =
struct
  structure T = Tensor
  structure D = TensorDtype

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("image_fft_wiener_deconv failed: " ^ msg)

  fun fmtFix (n : int, x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME n)) x)

  fun fmtSci (x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.SCI (SOME 3)) x)

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun mse (a : T.f64, b : T.f64) : real =
    let val d = T.sub (a, b)
    in T.item (T.mean {axes = NONE, keepdims = false} (T.mul (d, d))) end

  fun runInDir (dir : string) : unit =
    let
      val h = 64
      val w = 64

      (* 1. Build synthetic 64x64 lib/image test pattern (rings + stripes + square) *)
      val srcImg = Image.tabulate {
        width = w,
        height = h,
        layout = Image.Gray8,
        colorSpace = Image.SGray,
        alpha = Image.Opaque
      } (fn (x, y) =>
        let
          val dx = Real.fromInt x - 31.5
          val dy = Real.fromInt y - 31.5
          val r = Math.sqrt (dx * dx + dy * dy)
          val ring = 0.35 * (1.0 + Math.cos (0.65 * r))
          val box = if x >= 12 andalso x <= 26 andalso y >= 12 andalso y <= 26 then 0.25 else 0.0
          val bar = if (x div 4) mod 2 = 0 andalso y >= 42 andalso y <= 54 then 0.25 else 0.0
          val g = Real.max (0.0, Real.min (1.0, 0.1 + ring + box + bar))
        in
          (g, g, g, 1.0)
        end)

      val clean = T.tabulate D.f64 ([h, w], fn [y, x] =>
        let val (g, _, _, _) = Image.getChannelsF64 (srcImg, x, y)
        in g end
        | _ => 0.0)

      (* 2. Normalized 9x9 2-D Gaussian PSF (sigma = 1.6) *)
      val kSize = 9
      val kHalf = 4
      val sigma = 1.6
      val psfRaw = T.tabulate D.f64 ([kSize, kSize], fn [y, x] =>
        let
          val dy = Real.fromInt (y - kHalf)
          val dx = Real.fromInt (x - kHalf)
        in
          Math.exp (~(dx * dx + dy * dy) / (2.0 * sigma * sigma))
        end
        | _ => 0.0)
      val psfSum = T.item (T.sum {axes = NONE, keepdims = false} psfRaw)
      val psf = T.div (psfRaw, T.scalar D.f64 psfSum)

      (* 3. Blur via FftConv.convolve2d and add deterministic noise *)
      val blurred = FftConv.convolve2d FftConv.Same (clean, psf)
      val (noise, _) = T.randNormal {mean = 0.0, std = 0.004} [h, w] (Random.fromSeed 0w20261222)
      val noisyBlurred = T.add (blurred, noise)

      (* 4. Recover via FftConv.wienerDeconvolve2d *)
      val recovered = FftConv.wienerDeconvolve2d {
        image = noisyBlurred,
        psf = psf,
        nsr = 0.0025
      }

      (* Measure interior MSE (ignoring 4-px boundary of linear vs circular) *)
      val interior = [T.Range {start = SOME 6, stop = SOME (h - 6), step = NONE},
                      T.Range {start = SOME 6, stop = SOME (w - 6), step = NONE}]
      val mseBlur = mse (T.slice (clean, interior), T.slice (noisyBlurred, interior))
      val mseDeconv = mse (T.slice (clean, interior), T.slice (recovered, interior))
      val () = need (Real.isFinite mseDeconv andalso mseDeconv < 0.35 * mseBlur,
                     "Wiener deconvolution did not sufficiently reduce MSE: blur="
                     ^ fmtSci mseBlur ^ " deconv=" ^ fmtSci mseDeconv)

      (* Encode recovered image to PNG via lib/image + lib/png *)
      val recImg = Image.tabulate {
        width = w,
        height = h,
        layout = Image.Gray8,
        colorSpace = Image.SGray,
        alpha = Image.Opaque
      } (fn (x, y) =>
        let val g = Real.max (0.0, Real.min (1.0, T.get (recovered, [y, x])))
        in (g, g, g, 1.0) end)
      val recPng = Png.encode recImg
      val recHdr = Png.inspectHeader recPng
      val () = need (#width recHdr = w andalso #height recHdr = h andalso Word8Vector.length recPng > 100,
                     "invalid recovered PNG")

      (* 5. 2-D FFT log-magnitude spectrum via FftPlot.spectrum2dPlot -> SVG & PNG *)
      val spec2d = Fft.fft2 (T.cast D.c128 recovered)
      val plotOpts : FftPlot.plot_opts = {
        title = SOME "2-D Log-Magnitude Spectrum (Wiener-Deconvolved Pattern)",
        xLabel = SOME "k_x (bins)",
        yLabel = SOME "k_y (bins)",
        widthPt = 420.0,
        heightPt = 340.0,
        theme = FftPlotTheme.scientific
      }
      val fig = FftPlot.spectrum2dPlot plotOpts {
        spectrum = spec2d,
        shifted = false,
        logMagnitude = true,
        unitLabel = SOME "log10(1+|F|)"
      }
      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val plotPng = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val () = need (String.isSubstring "<svg" svgStr andalso String.size svgStr > 500, "invalid SVG")
      val () = need (Word8Vector.length plotPng > 100, "invalid plot PNG")

      val () = writeBytes (OS.Path.concat (dir, "recovered.png"), recPng)
      val () = writeText (OS.Path.concat (dir, "spectrum2d.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "spectrum2d.png"), plotPng)
    in
      print ("image_fft_wiener_deconv PASS: shape=" ^ Int.toString h ^ "x" ^ Int.toString w
             ^ " mseBlur=" ^ fmtSci mseBlur
             ^ " mseDeconv=" ^ fmtSci mseDeconv
             ^ " improvement=" ^ fmtFix (2, mseBlur / mseDeconv) ^ "x"
             ^ " recPng=" ^ Int.toString (Word8Vector.length recPng) ^ "B"
             ^ " svg=" ^ Int.toString (String.size svgStr) ^ "B\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: image_fft_wiener_deconv [--out DIR] [-h|--help]\n"
    | Run NONE => withTempDir runInDir
    | Run (SOME d) => (ensureDir d; runInDir d)
end

val () = ImageFftWienerDeconvExample.main ()
