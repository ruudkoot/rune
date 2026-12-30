(* libraries: test/unit collections color geom2d font image draw viz plot svg svg/draw png math/float tensor fft fft/plot *)
(* Black-box acceptance tests for `FftPlotTheme` and all 8 `FftPlot` figure builders. *)
structure FftPlotTests =
struct
  structure E = FftError
  structure PT = FftPlotTheme
  structure FP = FftPlot
  structure T = Tensor
  structure D = TensorDtype
  structure C = Complex

  val check = Expect.that

  fun expectFftErr (label : string, expectedCode : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.FftError {code, ...} => code = expectedCode | _ => false,
      f)

  fun wrapDiag (f : unit -> unit) () : unit =
    f ()
    handle E.FftError e => Expect.fail ("FftError: " ^ E.format e)

  fun verifyFigure (book : FontBook.t, name : string, fig : Plot.figure) : bool =
    let
      val sc = Plot.toDraw book fig
      val svgDoc = SvgDraw.fromDraw sc
      val svgStr = Svg.toString svgDoc
      val hasSvg = String.isSubstring "<svg" svgStr andalso String.size svgStr > 100
      val img = Plot.toImage (book, {dpi = 48.0, supersample = 1}) fig
      val pngBytes = Png.encode img
      val pngOk =
        Image.width img > 20 andalso Image.height img > 20
        andalso Word8Vector.length pngBytes > 32
        andalso Word8Vector.sub (pngBytes, 0) = 0wx89
        andalso Word8Vector.sub (pngBytes, 1) = 0wx50
    in
      if not (#widthPt sc > 0.0 andalso #heightPt sc > 0.0 andalso hasSvg andalso pngOk) then
        (Expect.fail (name ^ ": invalid scene/SVG/PNG output"); false)
      else true
    end

  fun testThemes () =
    let
      val pub = PT.publication
      val drk = PT.dark
      val sci = PT.scientific
      val aud = PT.audio
      val pubResized = PT.withSizePt (520.0, 320.0) pub
      val pubMin = PT.withPlotTheme PlotTheme.minimal pub
      val pubCiv = PT.withSpectrogramCmap ColorPalette.cividis pub
    in
      check ("All 4 FftPlotTheme themes valid",
        #name (#base (#plotTheme pub)) = "publication"
        andalso not (#showTopRightSpines (#plotTheme pub))
        andalso Color.luminance (#background (#base (#plotTheme drk))) < 0.1
        andalso #showTopRightSpines (#plotTheme sci)
        andalso #showMinorGrid (#plotTheme sci)
        andalso Color.luminance (#panelBackground (#plotTheme aud)) < 0.1
        andalso Vector.length (#palette aud) >= 6);
      check ("Theme modifiers withPlotTheme, withSizePt, withSpectrogramCmap",
        #name (#base (#plotTheme pubMin)) = "minimal"
        andalso Real.== (#widthPt (#plotTheme pubResized), 520.0)
        andalso Real.== (#heightPt (#plotTheme pubResized), 320.0)
        andalso List.length (#spectrogramCmap pubCiv) = List.length ColorPalette.cividis)
    end

  fun testAll8PlotBuilders () =
    let
      val book = FontBook.default ()
      val twoPi = 2.0 * Math.pi
      val fs = 256.0
      val nSig = 256
      val sigTone = T.tabulate D.f64 ([nSig], fn [i] =>
        let val t = Real.fromInt i / fs
        in Math.sin (twoPi * 32.0 * t) + 0.5 * Math.cos (twoPi * 64.0 * t) end | _ => 0.0)

      (* 1. psdPlot with CI ribbon & peak markers *)
      val wOut = Spectral.welch {
        fs = fs, window = SpectralWindow.Hann, windowSym = SpectralWindow.Periodic,
        nperseg = SOME 64, noverlap = SOME 32, nfft = NONE,
        detrend = Spectral.DetrendConstant, onesided = true,
        scaling = Spectral.Density, average = Spectral.AvgMean,
        ciAlpha = SOME 0.05, axis = ~1, limits = E.defaultLimits
      } sigTone
      val fPos = T.slice (#freqs wOut, [T.Range {start = SOME 1, stop = NONE, step = NONE}])
      val pPos = T.slice (#psd wOut, [T.Range {start = SOME 1, stop = NONE, step = NONE}])
      val loPos = T.slice (valOf (#ciLow wOut), [T.Range {start = SOME 1, stop = NONE, step = NONE}])
      val hiPos = T.slice (valOf (#ciHigh wOut), [T.Range {start = SOME 1, stop = NONE, step = NONE}])
      val figPsd = FP.psdPlot FP.defaultOpts {
        freqs = fPos, psd = pPos,
        ciLow = SOME loPos, ciHigh = SOME hiPos,
        db = true, logX = true, peaks = SOME [7, 15], label = SOME "Welch PSD"
      }

      (* 2. bodePlot with groupDelay *)
      val bFreqs = T.fromList D.f64 ([6], [1.0, 5.0, 10.0, 25.0, 50.0, 100.0])
      val bResp = T.fromList D.c128 ([6], List.map (fn f =>
        C.divide (C.one, C.rect (1.0, f / 10.0))) [1.0, 5.0, 10.0, 25.0, 50.0, 100.0])
      val bGd = T.fromList D.f64 ([6], [1.0, 0.8, 0.5, 0.2, 0.1, 0.05])
      val figBode = FP.bodePlot FP.defaultOpts {
        freqs = bFreqs, response = bResp, groupDelay = SOME bGd,
        unwrapPhase = true, logX = true, label = SOME "1st-Order LP"
      }

      (* 3. coherencePlot with threshold *)
      val cohFreqs = T.fromList D.f64 ([5], [0.0, 20.0, 40.0, 60.0, 80.0])
      val cohVals = T.fromList D.f64 ([5], [0.95, 0.88, 0.52, 0.21, 0.10])
      val figCoh = FP.coherencePlot {
        title = SOME "Coherence", xLabel = SOME "Hz", yLabel = SOME "Coh",
        widthPt = 440.0, heightPt = 280.0, theme = PT.scientific
      } {freqs = cohFreqs, coherence = cohVals, threshold = SOME 0.5, logX = false, label = SOME "coh"}

      (* 4. spectrogramPlot *)
      val sOpts : Stft.stft_opts = {
        nFft = 32, hopLength = 8, winLength = NONE,
        window = SpectralWindow.Hann, windowSym = SpectralWindow.Periodic,
        center = true, padMode = Stft.Reflect, onesided = true,
        limits = E.defaultLimits
      }
      val spec = Stft.spectrogram {stft = sOpts, mode = Stft.Power} sigTone
      val nT = case T.shape spec of [_, nt] => nt | _ => 0
      val sFreqs = Fft.rfftfreq {n = 32, d = 1.0 / fs}
      val sTimes = T.tabulate D.f64 ([nT], fn [i] => Real.fromInt i * 8.0 / fs | _ => 0.0)
      val figSpec = FP.spectrogramPlot {
        title = SOME "STFT", xLabel = NONE, yLabel = NONE,
        widthPt = 460.0, heightPt = 300.0, theme = PT.audio
      } {freqs = sFreqs, times = sTimes, values = spec,
         db = true, dynamicRangeDb = SOME 60.0, logY = false, unitLabel = SOME "dB"}

      (* 5. scalogramPlot with COI *)
      val scales = T.fromList D.f64 ([6], [2.0, 4.0, 6.0, 8.0, 12.0, 16.0])
      val {coeffs = cwtCoeffs, frequencies = cwtFreqs, coi = cwtCoi} =
        Wavelet.cwt {wavelet = Wavelet.Morlet 6.0, scales = scales, dt = 1.0 / fs, limits = E.defaultLimits} sigTone
      val cwtTimes = T.tabulate D.f64 ([nSig], fn [i] => Real.fromInt i / fs | _ => 0.0)
      val figScalo = FP.scalogramPlot FP.defaultOpts {
        times = cwtTimes, frequencies = cwtFreqs, coeffs = cwtCoeffs,
        coi = SOME cwtCoi, logY = true, power = true, unitLabel = SOME "Power"
      }

      (* 6. waveletSubbandsPlot *)
      val dwtCoeffs = Wavelet.wavedec {
        wavelet = Wavelet.Db 4, mode = Wavelet.Symmetric,
        level = SOME 3, limits = E.defaultLimits
      } sigTone
      val figSubbands = FP.waveletSubbandsPlot FP.defaultOpts {
        coeffs = dwtCoeffs, labels = SOME ["A3", "D3", "D2", "D1"]
      }

      (* 7. windowResponsePlot *)
      val wHann = SpectralWindow.window (SpectralWindow.Hann, 32, SpectralWindow.Periodic)
      val wBlk = SpectralWindow.window (SpectralWindow.BlackmanHarris, 32, SpectralWindow.Periodic)
      val figWin = FP.windowResponsePlot {
        title = SOME "Windows", xLabel = NONE, yLabel = NONE,
        widthPt = 460.0, heightPt = 300.0, theme = PT.dark
      } {windows = [("Hann", wHann), ("BlackmanHarris", wBlk)], nfft = SOME 256, floorDb = ~100.0}

      (* 8. spectrum2dPlot *)
      val img2 = T.tabulate D.f64 ([16, 16], fn [r, c] =>
        Math.cos (twoPi * Real.fromInt (2 * r + 3 * c) / 16.0) | _ => 0.0)
      val spec2 = Fft.fft2 (T.makeComplex128 (img2, T.zeros D.f64 [16, 16]))
      val fig2d = FP.spectrum2dPlot FP.defaultOpts {
        spectrum = spec2, shifted = true, logMagnitude = true, unitLabel = SOME "log10 |F|"
      }
    in
      check ("psdPlot renders valid Draw/SVG/PNG", verifyFigure (book, "psdPlot", figPsd));
      check ("bodePlot renders valid Draw/SVG/PNG", verifyFigure (book, "bodePlot", figBode));
      check ("coherencePlot renders valid Draw/SVG/PNG", verifyFigure (book, "coherencePlot", figCoh));
      check ("spectrogramPlot renders valid Draw/SVG/PNG", verifyFigure (book, "spectrogramPlot", figSpec));
      check ("scalogramPlot renders valid Draw/SVG/PNG", verifyFigure (book, "scalogramPlot", figScalo));
      check ("waveletSubbandsPlot renders valid Draw/SVG/PNG", verifyFigure (book, "waveletSubbandsPlot", figSubbands));
      check ("windowResponsePlot renders valid Draw/SVG/PNG", verifyFigure (book, "windowResponsePlot", figWin));
      check ("spectrum2dPlot renders valid Draw/SVG/PNG", verifyFigure (book, "spectrum2dPlot", fig2d));

      expectFftErr ("psdPlot shape mismatch rejected", E.ShapeMismatch,
        fn () => FP.psdPlot FP.defaultOpts {
          freqs = T.ones D.f64 [4], psd = T.ones D.f64 [5],
          ciLow = NONE, ciHigh = NONE, db = false, logX = false, peaks = NONE, label = NONE
        });
      expectFftErr ("spectrum2dPlot 1-D input rejected", E.InvalidShape,
        fn () => FP.spectrum2dPlot FP.defaultOpts {
          spectrum = T.zeros D.c128 [8], shifted = false, logMagnitude = true, unitLabel = NONE
        })
    end

  fun testAuditRegressions () =
    let
      val book = FontBook.default ()

      (* 1. Large-magnitude (1e200) finite complex inputs in bodePlot, scalogramPlot, spectrum2dPlot *)
      val bFreqs = T.fromList D.f64 ([3], [1.0, 10.0, 100.0])
      val bHuge = T.fromList D.c128 ([3], [C.rect (1.0e200, 1.0e200), C.rect (2.0e200, ~1.0e200), C.rect (0.5e200, 1.5e200)])
      val figBodeHuge = FP.bodePlot FP.defaultOpts {
        freqs = bFreqs, response = bHuge, groupDelay = NONE,
        unwrapPhase = true, logX = true, label = SOME "huge"
      }

      val sHuge = T.fromList D.c128 ([2, 2], [
        C.rect (1.0e200, 1.0e200), C.rect (2.0e200, 0.0),
        C.rect (0.0, 1.5e200), C.rect (~1.0e200, 1.0e200)
      ])
      val fig2dHuge = FP.spectrum2dPlot FP.defaultOpts {
        spectrum = sHuge, shifted = true, logMagnitude = true, unitLabel = NONE
      }
      val figScaloMagHuge = FP.scalogramPlot FP.defaultOpts {
        times = T.fromList D.f64 ([2], [0.0, 1.0]),
        frequencies = T.fromList D.f64 ([2], [10.0, 20.0]),
        coeffs = sHuge, coi = NONE, logY = true, power = false, unitLabel = NONE
      }

      (* 2. Sub-femtohertz logY spectrogramPlot and tiny time span *)
      val figSpecTiny = FP.spectrogramPlot FP.defaultOpts {
        freqs = T.fromList D.f64 ([3], [1.0e~20, 1.0e~18, 1.0e~16]),
        times = T.fromList D.f64 ([2], [1.0e~18, 2.0e~18]),
        values = T.fromList D.f64 ([3, 2], [0.1, 0.2, 1.0, 0.8, 0.05, 0.1]),
        db = true, dynamicRangeDb = SOME 60.0, logY = true, unitLabel = NONE
      }
    in
      check ("bodePlot handles 1e200 complex values via hypot", verifyFigure (book, "bodeHuge", figBodeHuge));
      check ("spectrum2dPlot handles 1e200 complex values via hypot", verifyFigure (book, "spec2dHuge", fig2dHuge));
      check ("scalogramPlot (magnitude) handles 1e200 complex values via hypot", verifyFigure (book, "scaloMagHuge", figScaloMagHuge));
      expectFftErr ("scalogramPlot (power) rejects overflow beyond finite range", E.InvalidArgument,
        fn () => FP.scalogramPlot FP.defaultOpts {
          times = T.fromList D.f64 ([2], [0.0, 1.0]),
          frequencies = T.fromList D.f64 ([2], [10.0, 20.0]),
          coeffs = sHuge, coi = NONE, logY = true, power = true, unitLabel = NONE
        });
      check ("spectrogramPlot handles sub-1e-15 frequency & time spans", verifyFigure (book, "specTiny", figSpecTiny))
    end

  val tests =
    Test.describe "fft/plot"
      [Test.it "themes-and-modifiers" (wrapDiag testThemes),
       Test.it "all-8-plot-builders-svg-png" (wrapDiag testAll8PlotBuilders),
       Test.it "audit-regressions" (wrapDiag testAuditRegressions)]
end

structure FftPlotTestsMain =
  Main (struct val name = "fft/plot" val tests = FftPlotTests.tests end)
val () = FftPlotTestsMain.main ()
