(* Standalone Rune-only example:
   Synthesize a multi-tone chirp and harmonic chord via `lib/audio`, compute
   `Stft.stft`/`Stft.istft` (asserting < 1e-13 COLA reconstruction error),
   Constant-Q `Stft.cqt`, and 13-band `Stft.mfcc` + Savitzky-Golay `Stft.delta`,
   rendering STFT and CQT spectrograms via `FftPlot.spectrogramPlot` to SVG & PNG.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure AudioStftCqtMfccExample =
struct
  structure T = Tensor
  structure D = TensorDtype

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("audio_stft_cqt_mfcc failed: " ^ msg)

  fun fmtSci (x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.SCI (SOME 3)) x)

  fun fmtFix (n : int, x : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.FIX (SOME n)) x)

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

  fun allFinite (t : T.f64) : bool =
    let
      val rv = T.toRealVector (T.contiguous t)
      val n = RealVector.length rv
      fun lp i =
        if i >= n then true
        else Real.isFinite (RealVector.sub (rv, i)) andalso lp (i + 1)
    in
      lp 0
    end

  fun runInDir (dir : string) : unit =
    let
      val sr = 16000
      val srR = Real.fromInt sr
      val nSamples = 8192
      val dur = Real.fromInt nSamples / srR
      val twoPi = 2.0 * Math.pi

      (* 1. Synthesize multi-tone chirp + A4/E5/A5 chord via Audio.tabulate *)
      val clip = Audio.tabulate {
        frames = nSamples,
        sampleRate = sr,
        format = Audio.F64,
        layout = Audio.Mono,
        packing = Audio.Interleaved
      } (fn (i, _) =>
        let
          val t = Real.fromInt i / srR
          val fade =
            let
              val u = t / dur
            in
              0.5 * (1.0 - Math.cos (twoPi * u))
            end
          val chirpPhase = twoPi * (220.0 * t + 0.5 * ((1760.0 - 220.0) / dur) * t * t)
          val chord =
            0.35 * Math.sin (twoPi * 440.0 * t)
            + 0.25 * Math.sin (twoPi * 660.0 * t)
            + 0.20 * Math.sin (twoPi * 880.0 * t)
        in
          fade * (0.45 * Math.sin chirpPhase + chord)
        end)

      val sigVec = RealVector.tabulate (nSamples, fn i => Audio.getSampleF64 (clip, i, 0))
      val signal = T.fromRealVector ([nSamples], sigVec)

      (* 2. STFT + ISTFT COLA reconstruction check (< 1e-13) *)
      val nFft = 512
      val hop = 128
      val stftOpts : Stft.stft_opts = {
        nFft = nFft,
        hopLength = hop,
        winLength = NONE,
        window = SpectralWindow.Hann,
        windowSym = SpectralWindow.Periodic,
        center = true,
        padMode = Stft.Reflect,
        onesided = true,
        limits = FftError.defaultLimits
      }
      val istftOpts : Stft.istft_opts = {
        nFft = nFft,
        hopLength = hop,
        winLength = NONE,
        window = SpectralWindow.Hann,
        windowSym = SpectralWindow.Periodic,
        center = true,
        onesided = true,
        length = SOME nSamples,
        nolaTol = 1.0e~12,
        limits = FftError.defaultLimits
      }

      val specC = Stft.stft stftOpts signal
      val recon = Stft.istft istftOpts specC
      val () = need (T.shape recon = [nSamples], "istft length mismatch")
      val maxErr = T.item (T.max {axes = NONE, keepdims = false} (T.abs (T.sub (recon, signal))))
      val () = need (Real.isFinite maxErr andalso maxErr < 1.0e~13,
                     "STFT/ISTFT reconstruction error too large: " ^ fmtSci maxErr)

      val stftPow = Stft.spectrogram {stft = stftOpts, mode = Stft.Power} signal
      val nBinsStft = T.dim (stftPow, 0)
      val nFramesStft = T.dim (stftPow, 1)

      (* 3. Constant-Q Transform (CQT) *)
      val cqtOpts : Stft.cqt_opts = {
        fs = srR,
        hopLength = hop,
        fmin = 110.0,
        nBins = 48,
        binsPerOctave = 12,
        filterScale = 1.0,
        gamma = 0.0,
        window = SpectralWindow.Hann,
        norm = true,
        limits = FftError.defaultLimits
      }
      val cqtC = Stft.cqt cqtOpts signal
      val cqtFreqs = Stft.cqtFrequencies cqtOpts
      val nFramesCqt = T.dim (cqtC, 1)
      val () = need (T.shape cqtC = [48, nFramesCqt] andalso T.shape cqtFreqs = [48],
                     "CQT shape mismatch")
      val cqtPow = T.mul (T.absC128 cqtC, T.absC128 cqtC)

      (* 4. 13-band MFCC + 1st-order Savitzky-Golay delta features *)
      val melOpts : Stft.mel_spectrogram_opts = {
        stft = stftOpts,
        fs = srR,
        nMels = 40,
        fmin = 40.0,
        fmax = SOME (0.5 * srR),
        scale = Stft.Slaney,
        norm = Stft.MelNormSlaney,
        power = 2.0
      }
      val mfccOpts : Stft.mfcc_opts = {
        mel = melOpts,
        nMfcc = 13,
        dctNorm = Dct.Ortho,
        lifter = 22.0,
        topDb = SOME 80.0,
        amin = 1.0e~10
      }
      val mfccFeat = Stft.mfcc mfccOpts signal
      val deltaFeat = Stft.delta {width = 5, order = 1, axis = ~1} mfccFeat
      val () = need (T.shape mfccFeat = [13, nFramesStft] andalso T.shape deltaFeat = [13, nFramesStft],
                     "MFCC/delta shape mismatch")
      val () = need (allFinite mfccFeat andalso allFinite deltaFeat, "MFCC/delta non-finite")

      (* 5. Plot STFT + CQT spectrograms -> SVG & PNG *)
      val stftFreqs = Fft.rfftfreq {n = nFft, d = 1.0 / srR}
      val stftTimes = T.fromRealVector ([nFramesStft],
        RealVector.tabulate (nFramesStft, fn i => Real.fromInt (i * hop) / srR))
      val cqtTimes = T.fromRealVector ([nFramesCqt],
        RealVector.tabulate (nFramesCqt, fn i => Real.fromInt (i * hop) / srR))

      val plotOptsStft : FftPlot.plot_opts = {
        title = SOME "STFT Power Spectrogram (Chirp + A4/E5/A5 Chord)",
        xLabel = SOME "Time (s)",
        yLabel = SOME "Frequency (Hz)",
        widthPt = 480.0,
        heightPt = 220.0,
        theme = FftPlotTheme.audio
      }
      val plotOptsCqt : FftPlot.plot_opts = {
        title = SOME "Constant-Q Spectrogram (12 bins/octave, 110 Hz+)",
        xLabel = SOME "Time (s)",
        yLabel = SOME "Frequency (Hz)",
        widthPt = 480.0,
        heightPt = 220.0,
        theme = FftPlotTheme.audio
      }
      val figStft = FftPlot.spectrogramPlot plotOptsStft {
        freqs = stftFreqs,
        times = stftTimes,
        values = stftPow,
        db = true,
        dynamicRangeDb = SOME 70.0,
        logY = false,
        unitLabel = SOME "dB"
      }
      val figCqt = FftPlot.spectrogramPlot plotOptsCqt {
        freqs = cqtFreqs,
        times = cqtTimes,
        values = cqtPow,
        db = true,
        dynamicRangeDb = SOME 70.0,
        logY = true,
        unitLabel = SOME "dB"
      }
      val fig = VizFigure.col 10.0 [figStft, figCqt]

      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val hdr = Png.inspectHeader pngBytes
      val () = need (String.isSubstring "<svg" svgStr andalso String.size svgStr > 500, "invalid SVG")
      val () = need (#width hdr > 100 andalso #height hdr > 100 andalso Word8Vector.length pngBytes > 100,
                     "invalid PNG")

      val pSvg = OS.Path.concat (dir, "audio_stft_cqt.svg")
      val pPng = OS.Path.concat (dir, "audio_stft_cqt.png")
      val () = writeText (pSvg, svgStr)
      val () = writeBytes (pPng, pngBytes)
    in
      print ("audio_stft_cqt_mfcc PASS: samples=" ^ Int.toString nSamples
             ^ " stft=[" ^ Int.toString nBinsStft ^ "," ^ Int.toString nFramesStft ^ "]"
             ^ " istftMaxErr=" ^ fmtSci maxErr
             ^ " cqt=[48," ^ Int.toString nFramesCqt ^ "]"
             ^ " mfcc=[13," ^ Int.toString nFramesStft ^ "]"
             ^ " cqtFmax=" ^ fmtFix (1, T.get (cqtFreqs, [47]))
             ^ " svg=" ^ Int.toString (String.size svgStr) ^ "B"
             ^ " png=" ^ Int.toString (Word8Vector.length pngBytes) ^ "B\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: audio_stft_cqt_mfcc [--out DIR] [-h|--help]\n"
    | Run NONE => withTempDir runInDir
    | Run (SOME d) => (ensureDir d; runInDir d)
end

val () = AudioStftCqtMfccExample.main ()
