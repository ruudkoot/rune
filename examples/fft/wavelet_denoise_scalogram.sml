(* Standalone Rune-only example:
   Multi-level `Wavelet.wavedec` (`Db 4` and CDF 9/7 `Bior (4, 4)`) BayesShrink
   denoising of a noisy Doppler chirp + transient burst, combined with
   `Wavelet.cwt` (`ComplexMorlet`) scalogram and Cone-of-Influence rendered via
   `FftPlot.scalogramPlot` and `FftPlot.waveletSubbandsPlot` to SVG & PNG.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure WaveletDenoiseScalogramExample =
struct
  structure T = Tensor
  structure D = TensorDtype

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("wavelet_denoise_scalogram failed: " ^ msg)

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

  fun rmse (a : T.f64, b : T.f64) : real =
    let val d = T.sub (a, b)
    in Math.sqrt (T.item (T.mean {axes = NONE, keepdims = false} (T.mul (d, d)))) end

  fun runInDir (dir : string) : unit =
    let
      val n = 512
      val dt = 1.0 / Real.fromInt n
      val twoPi = 2.0 * Math.pi

      (* 1. Doppler chirp + transient burst signal *)
      val times = T.linspace {start = 0.0, stop = Real.fromInt (n - 1) * dt, num = n, endpoint = true}
      val clean = T.tabulate D.f64 ([n], fn [i] =>
        let
          val t = Real.fromInt i * dt
          val doppler =
            Math.sqrt (t * (1.0 - t) + 0.02)
            * Math.sin (twoPi * (1.05 / (t + 0.08)))
          val dBurst = (t - 0.65) / 0.02
          val burst = 1.4 * Math.exp (~0.5 * dBurst * dBurst) * Math.cos (twoPi * 90.0 * t)
        in
          doppler + burst
        end
        | _ => 0.0)

      val (noise, _) = T.randNormal {mean = 0.0, std = 0.22} [n] (Random.fromSeed 0w20261222)
      val noisy = T.add (clean, noise)
      val rmseNoisy = rmse (clean, noisy)

      (* 2. Exact wavedec/waverec round-trip & BayesShrink denoising with Db 4 and Bior (4,4) *)
      val decDb4 = Wavelet.wavedec {
        wavelet = Wavelet.Db 4,
        mode = Wavelet.Symmetric,
        level = SOME 4,
        limits = FftError.defaultLimits
      } noisy
      val recDb4 = Wavelet.waverec {
        wavelet = Wavelet.Db 4,
        mode = Wavelet.Symmetric,
        limits = FftError.defaultLimits
      } decDb4
      val errPrDb4 = T.item (T.max {axes = NONE, keepdims = false} (T.abs (T.sub (recDb4, noisy))))
      val () = need (errPrDb4 < 1.0e~12, "Db 4 wavedec/waverec mismatch: " ^ fmtSci errPrDb4)

      val decCdf = Wavelet.wavedec {
        wavelet = Wavelet.Bior (4, 4),
        mode = Wavelet.Symmetric,
        level = SOME 4,
        limits = FftError.defaultLimits
      } noisy
      val recCdf = Wavelet.waverec {
        wavelet = Wavelet.Bior (4, 4),
        mode = Wavelet.Symmetric,
        limits = FftError.defaultLimits
      } decCdf
      val errPrCdf = T.item (T.max {axes = NONE, keepdims = false} (T.abs (T.sub (recCdf, noisy))))
      val () = need (errPrCdf < 1.0e~10, "CDF 9/7 wavedec/waverec mismatch: " ^ fmtSci errPrCdf)

      val denDb4 = Wavelet.denoise1d {
        wavelet = Wavelet.Db 4,
        mode = Wavelet.Symmetric,
        level = SOME 4,
        rule = Wavelet.BayesShrink,
        threshMode = Wavelet.Soft,
        limits = FftError.defaultLimits
      } noisy
      val denCdf = Wavelet.denoise1d {
        wavelet = Wavelet.Bior (4, 4),
        mode = Wavelet.Symmetric,
        level = SOME 4,
        rule = Wavelet.BayesShrink,
        threshMode = Wavelet.Soft,
        limits = FftError.defaultLimits
      } noisy
      val rmseDb4 = rmse (clean, denDb4)
      val rmseCdf = rmse (clean, denCdf)
      val () = need (rmseDb4 < 0.7 * rmseNoisy andalso rmseCdf < 0.7 * rmseNoisy,
                     "BayesShrink failed to improve SNR: noisy=" ^ fmtFix (4, rmseNoisy)
                     ^ " db4=" ^ fmtFix (4, rmseDb4) ^ " cdf97=" ^ fmtFix (4, rmseCdf))

      (* 3. FFT-accelerated CWT (ComplexMorlet) scalogram + Torrence-Compo COI *)
      val nScales = 48
      val scales = T.logspace {start = 0.35, stop = 1.85, num = nScales, base = 10.0, endpoint = true}
      val cwtRes = Wavelet.cwt {
        wavelet = Wavelet.ComplexMorlet {bw = 1.5, centerFreq = 1.0},
        scales = scales,
        dt = dt,
        limits = FftError.defaultLimits
      } denCdf
      val () = need (T.shape (#coeffs cwtRes) = [nScales, n] andalso
                     T.shape (#frequencies cwtRes) = [nScales] andalso
                     T.shape (#coi cwtRes) = [n],
                     "CWT output shape mismatch")

      (* 4. Render Scalogram + COI and DWT Subbands -> SVG & PNG *)
      val scOpts : FftPlot.plot_opts = {
        title = SOME "Complex Morlet CWT Scalogram + Cone of Influence",
        xLabel = SOME "Time (s)",
        yLabel = SOME "Pseudo-Frequency (Hz)",
        widthPt = 480.0,
        heightPt = 240.0,
        theme = FftPlotTheme.publication
      }
      val subOpts : FftPlot.plot_opts = {
        title = SOME "CDF 9/7 (Bior 4.4) 4-Level Wavelet Subbands",
        xLabel = SOME "Coefficient index",
        yLabel = NONE,
        widthPt = 480.0,
        heightPt = 260.0,
        theme = FftPlotTheme.publication
      }
      val figScal = FftPlot.scalogramPlot scOpts {
        times = times,
        frequencies = #frequencies cwtRes,
        coeffs = #coeffs cwtRes,
        coi = SOME (#coi cwtRes),
        logY = true,
        power = false,
        unitLabel = SOME "|W|"
      }
      val figSub = FftPlot.waveletSubbandsPlot subOpts {
        coeffs = decCdf,
        labels = SOME ["cA4", "cD4", "cD3", "cD2", "cD1"]
      }
      val fig = VizFigure.col 10.0 [figScal, figSub]

      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val hdr = Png.inspectHeader pngBytes
      val () = need (String.isSubstring "<svg" svgStr andalso String.size svgStr > 500, "invalid SVG")
      val () = need (#width hdr > 100 andalso #height hdr > 100 andalso Word8Vector.length pngBytes > 100,
                     "invalid PNG")

      val () = writeText (OS.Path.concat (dir, "wavelet_scalogram.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "wavelet_scalogram.png"), pngBytes)
    in
      print ("wavelet_denoise_scalogram PASS: n=" ^ Int.toString n
             ^ " prErr=" ^ fmtSci (Real.max (errPrDb4, errPrCdf))
             ^ " rmseNoisy=" ^ fmtFix (4, rmseNoisy)
             ^ " rmseDb4=" ^ fmtFix (4, rmseDb4)
             ^ " rmseBior44=" ^ fmtFix (4, rmseCdf)
             ^ " cwt=[" ^ Int.toString nScales ^ "," ^ Int.toString n ^ "]"
             ^ " svg=" ^ Int.toString (String.size svgStr) ^ "B"
             ^ " png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: wavelet_denoise_scalogram [--out DIR] [-h|--help]\n"
    | Run NONE => withTempDir runInDir
    | Run (SOME d) => (ensureDir d; runInDir d)
end

val () = WaveletDenoiseScalogramExample.main ()
