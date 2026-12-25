(* Standalone Rune-only example:
   Detect buried sinusoids in colored noise across both uniformly sampled
   and unevenly gapped time series using `Spectral.welch` (with 95% chi-square
   confidence intervals), `Spectral.multitaperPsd` (DPSS tapers + harmonic F-test),
   and fast Press-Rybicki `Spectral.lombScargleFast` (+ Baluev FAP), plotting
   comparative PSD curves via `FftPlot.psdPlot` to SVG & PNG.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure WelchMultitaperLombScargleExample =
struct
  structure T = Tensor
  structure D = TensorDtype

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("welch_multitaper_lombscargle failed: " ^ msg)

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

  fun argmaxIdx (t : T.f64) : int =
    Int64.toInt (T.item (T.argmax {axis = NONE, keepdims = false} t))

  fun runInDir (dir : string) : unit =
    let
      val twoPi = 2.0 * Math.pi
      val fs = 256.0
      val nUniform = 512

      (* 1. Uniform series: 24 Hz & 68 Hz sinusoids buried in AR(1) colored noise *)
      val (whiteT, rng1) = T.randNormal {mean = 0.0, std = 1.0} [nUniform] (Random.fromSeed 0w20261222)
      val whiteRv = T.toRealVector whiteT
      val xArr = RealArray.array (nUniform, 0.0)
      val () =
        let
          fun lp (i, prevNoise) =
            if i >= nUniform then ()
            else
              let
                val t = Real.fromInt i / fs
                val arNoise = 0.72 * prevNoise + 0.55 * RealVector.sub (whiteRv, i)
                val sigVal =
                  1.80 * Math.sin (twoPi * 24.0 * t)
                  + 1.05 * Math.cos (twoPi * 68.0 * t)
                  + arNoise
              in
                RealArray.update (xArr, i, sigVal);
                lp (i + 1, arNoise)
              end
        in
          lp (0, 0.0)
        end
      val xUniform = T.fromRealVector ([nUniform], RealArray.vector xArr)

      (* 2. Welch PSD with 95% chi-square CIs *)
      val welchRes = Spectral.welch {
        fs = fs,
        window = SpectralWindow.Hann,
        windowSym = SpectralWindow.Periodic,
        nperseg = SOME 128,
        noverlap = SOME 64,
        nfft = SOME 256,
        detrend = Spectral.DetrendConstant,
        onesided = true,
        scaling = Spectral.Density,
        average = Spectral.AvgMean,
        ciAlpha = SOME 0.05,
        axis = ~1,
        limits = FftError.defaultLimits
      } xUniform
      val wFreqs = #freqs welchRes
      val wPsd = #psd welchRes
      val wLo = Option.valOf (#ciLow welchRes)
      val wHi = Option.valOf (#ciHigh welchRes)
      val () = need (T.item (T.all {axes = NONE, keepdims = false} (T.le (wLo, wPsd))) andalso
                     T.item (T.all {axes = NONE, keepdims = false} (T.le (wPsd, wHi))),
                     "Welch CI ordering violated")
      val wPeakIdx = argmaxIdx wPsd
      val wPeakHz = T.get (wFreqs, [wPeakIdx])
      val () = need (Real.abs (wPeakHz - 24.0) <= 1.5,
                     "Welch missed 24 Hz peak, got " ^ fmtFix (2, wPeakHz))

      (* 3. Thomson Multitaper PSD with DPSS tapers & harmonic F-test *)
      val xMt = T.slice (xUniform, [T.Range {start = SOME 0, stop = SOME 256, step = NONE}])
      val mtRes = Spectral.multitaperPsd {
        fs = fs,
        nw = 2.5,
        kmax = SOME 4,
        nfft = SOME 512,
        detrend = Spectral.DetrendConstant,
        onesided = true,
        scaling = Spectral.Density,
        weighting = Spectral.MtAdaptive,
        computeFTest = true,
        axis = ~1,
        limits = FftError.defaultLimits
      } xMt
      val mtFreqs = #freqs mtRes
      val mtPsd = #psd mtRes
      val mtFTest = Option.valOf (#fTest mtRes)
      val mtPeakIdx = argmaxIdx mtPsd
      val mtPeakHz = T.get (mtFreqs, [mtPeakIdx])
      val mtFPeakIdx = argmaxIdx mtFTest
      val mtFPeakHz = T.get (mtFreqs, [mtFPeakIdx])
      val () = need (Real.abs (mtPeakHz - 24.0) <= 2.5,
                     "Multitaper PSD missed 24 Hz band, got " ^ fmtFix (2, mtPeakHz))
      val () = need (Real.abs (mtFPeakHz - 24.0) <= 0.6 orelse Real.abs (mtFPeakHz - 68.0) <= 0.6,
                     "Multitaper F-test missed sinusoidal line, got " ^ fmtFix (2, mtFPeakHz))
      val fTestMax = T.item (T.max {axes = NONE, keepdims = false} mtFTest)
      val () = need (fTestMax > 10.0, "Multitaper F-test did not detect sinusoidal line")

      (* 4. Unevenly gapped series + Press-Rybicki fast Lomb-Scargle *)
      val (jitT, rng2) = T.randUniform {low = ~0.0008, high = 0.0008} [640] rng1
      val (noiseGapped, _) = T.randNormal {mean = 0.0, std = 0.35} [640] rng2
      val timesList =
        List.mapPartial (fn i =>
          let
            val tBase = Real.fromInt i * (2.0 / 640.0) + T.get (jitT, [i])
          in
            (* Carve out two observation gaps: [0.45, 0.72] and [1.25, 1.45] *)
            if (tBase >= 0.45 andalso tBase <= 0.72) orelse
               (tBase >= 1.25 andalso tBase <= 1.45) then NONE
            else SOME tBase
          end) (List.tabulate (640, fn i => i))
      val mObs = List.length timesList
      val times = T.fromList D.f64 ([mObs], timesList)
      val values = T.tabulate D.f64 ([mObs], fn [i] =>
        let val t = List.nth (timesList, i)
        in
          1.4 * Math.sin (twoPi * 15.0 * t)
          + 0.9 * Math.cos (twoPi * 42.0 * t)
          + T.get (noiseGapped, [i])
        end
        | _ => 0.0)
      val lsHz = T.linspace {start = 2.0, stop = 80.0, num = 313, endpoint = true}
      val lsOmega = T.mul (T.scalar D.f64 twoPi, lsHz)

      val lsFast = Spectral.lombScargleFast {
        precenter = true,
        fitMean = true,
        normalize = true,
        oversampling = 16,
        macc = 8,
        limits = FftError.defaultLimits
      } {times = times, values = values, freqs = lsOmega}
      val lsExact = Spectral.lombScargle {
        precenter = true,
        fitMean = true,
        normalize = true,
        limits = FftError.defaultLimits
      } {times = times, values = values, freqs = lsOmega}

      val lsMaxDiff = T.item (T.max {axes = NONE, keepdims = false} (T.abs (T.sub (lsFast, lsExact))))
      val () = need (lsMaxDiff < 5.0e~3, "lombScargleFast diverged from exact: " ^ fmtSci lsMaxDiff)
      val lsPeakIdx = argmaxIdx lsFast
      val lsPeakHz = T.get (lsHz, [lsPeakIdx])
      val () = need (Real.abs (lsPeakHz - 15.0) <= 0.5,
                     "Lomb-Scargle missed 15 Hz peak, got " ^ fmtFix (2, lsPeakHz))

      val tVar = T.item (T.variance {axes = NONE, keepdims = false, ddof = 1} times)
      val fap = Spectral.lombScargleFap {
        power = T.get (lsFast, [lsPeakIdx]),
        nSamples = mObs,
        maxFreq = twoPi * 80.0,
        timesVar = tVar,
        fitMean = true
      }
      val () = need (Real.isFinite fap andalso fap < 1.0e~6, "Expected tiny FAP, got " ^ fmtSci fap)

      (* 5. Plot comparative PSDs via FftPlot.psdPlot -> SVG & PNG *)
      val optsW : FftPlot.plot_opts = {
        title = SOME "Welch PSD (95% chi^2 CI) on Uniform Colored-Noise Signal",
        xLabel = SOME "Frequency (Hz)",
        yLabel = SOME "PSD (dB/Hz)",
        widthPt = 480.0,
        heightPt = 180.0,
        theme = FftPlotTheme.publication
      }
      val optsMt : FftPlot.plot_opts = {
        title = SOME "Thomson Multitaper PSD (NW=2.5, K=4)",
        xLabel = SOME "Frequency (Hz)",
        yLabel = SOME "PSD (dB/Hz)",
        widthPt = 480.0,
        heightPt = 180.0,
        theme = FftPlotTheme.publication
      }
      val optsLs : FftPlot.plot_opts = {
        title = SOME "Fast Press-Rybicki Lomb-Scargle (Gapped Uneven Sampling)",
        xLabel = SOME "Frequency (Hz)",
        yLabel = SOME "Normalized Power",
        widthPt = 480.0,
        heightPt = 180.0,
        theme = FftPlotTheme.publication
      }

      val figW = FftPlot.psdPlot optsW {
        freqs = wFreqs, psd = wPsd, ciLow = SOME wLo, ciHigh = SOME wHi,
        db = true, logX = false, peaks = SOME [wPeakIdx], label = SOME "Welch"
      }
      val figMt = FftPlot.psdPlot optsMt {
        freqs = mtFreqs, psd = mtPsd, ciLow = NONE, ciHigh = NONE,
        db = true, logX = false, peaks = SOME [mtPeakIdx], label = SOME "Multitaper"
      }
      val figLs = FftPlot.psdPlot optsLs {
        freqs = lsHz, psd = lsFast, ciLow = NONE, ciHigh = NONE,
        db = false, logX = false, peaks = SOME [lsPeakIdx], label = SOME "Lomb-Scargle"
      }
      val fig = VizFigure.col 8.0 [figW, figMt, figLs]

      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val hdr = Png.inspectHeader pngBytes
      val () = need (String.isSubstring "<svg" svgStr andalso String.size svgStr > 500, "invalid SVG")
      val () = need (#width hdr > 100 andalso #height hdr > 100 andalso Word8Vector.length pngBytes > 100,
                     "invalid PNG")

      val () = writeText (OS.Path.concat (dir, "spectral_psd.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "spectral_psd.png"), pngBytes)
    in
      print ("welch_multitaper_lombscargle PASS: welchPeak=" ^ fmtFix (2, wPeakHz)
             ^ "Hz mtPeak=" ^ fmtFix (2, mtPeakHz)
             ^ "Hz fTestMax=" ^ fmtFix (1, fTestMax)
             ^ " lsObs=" ^ Int.toString mObs
             ^ " lsPeak=" ^ fmtFix (2, lsPeakHz)
             ^ "Hz lsFastDiff=" ^ fmtSci lsMaxDiff
             ^ " fap=" ^ fmtSci fap
             ^ " svg=" ^ Int.toString (String.size svgStr) ^ "B"
             ^ " png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B\n")
    end

  fun main () : unit =
    (case parseArgs (CommandLine.arguments ()) of
       Help => print "Usage: welch_multitaper_lombscargle [--out DIR] [-h|--help]\n"
     | Run NONE => withTempDir runInDir
     | Run (SOME d) => (ensureDir d; runInDir d))
    handle FftError.FftError e => raise Fail (FftError.format e)
end

val () = WelchMultitaperLombScargleExample.main ()
