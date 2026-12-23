(* Publication-grade spectral, time-frequency, harmonic, and wavelet
   visualizations over `lib/fft`, `lib/plot`, and `lib/viz`.

   Provides `Plot.figure` (`VizFigure.t`) builders for PSD curves with
   confidence bands and peak markers, dual-panel Bode magnitude/phase/group-delay
   diagrams, magnitude-squared coherence plots, rasterized STFT/CQT/Mel
   spectrograms, CWT scalograms with Torrence-Compo Cone-of-Influence overlays,
   stacked DWT subband waterfalls, dual-panel window time/dB frequency-response
   comparisons, and 2-D shifted log-magnitude spectra.

   Equivalents: `scipy.signal` / `matplotlib` spectral figures, `librosa.display`,
   and `PyWavelets` scalogram/subband plots.

   Area: Mathematics, time, and finance *)
signature FFT_PLOT =
sig
  (* ---- Types & Configuration ---- *)

  (* Shared figure layout, label overrides, and theme options for all `FftPlot` charts. *)
  type plot_opts = {
    title : string option,
    xLabel : string option,
    yLabel : string option,
    widthPt : real,
    heightPt : real,
    theme : FftPlotTheme.t
  }

  (* Default `plot_opts` (`460 x 300 pt`, `FftPlotTheme.publication`, automatic titles and axis labels).

     Example: `Real.== (#widthPt defaultOpts, 460.0) andalso Real.== (#heightPt defaultOpts, 300.0)` *)
  val defaultOpts : plot_opts

  (* ---- 1-D Spectral & Frequency-Response Plots ---- *)

  (* `psdPlot opts spec` plots a Welch, multitaper, Lomb-Scargle, or periodogram PSD with optional confidence ribbon and peak markers.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `let val f = Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]) val p = Tensor.fromList TensorDtype.f64 ([4], [0.1, 1.0, 0.2, 0.05]) val sc = toDraw (FontBook.default ()) (psdPlot defaultOpts {freqs = f, psd = p, ciLow = NONE, ciHigh = NONE, db = true, logX = false, peaks = SOME [1], label = SOME "Welch"}) in #widthPt sc > 0.0 end` *)
  val psdPlot : plot_opts -> {
    freqs : Tensor.f64,
    psd : Tensor.f64,
    ciLow : Tensor.f64 option,
    ciHigh : Tensor.f64 option,
    db : bool,
    logX : bool,
    peaks : int list option,
    label : string option
  } -> Plot.figure

  (* `bodePlot opts spec` plots a stacked multi-panel Bode magnitude (dB) and phase (degrees) diagram with optional group delay.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `let val f = Tensor.fromList TensorDtype.f64 ([3], [1.0, 10.0, 100.0]) val h = Tensor.fromList TensorDtype.c128 ([3], [{re = 1.0, im = 0.0}, {re = 0.707, im = ~0.707}, {re = 0.1, im = ~0.99}]) val sc = toDraw (FontBook.default ()) (bodePlot defaultOpts {freqs = f, response = h, groupDelay = NONE, unwrapPhase = true, logX = true, label = NONE}) in #heightPt sc > 0.0 end` *)
  val bodePlot : plot_opts -> {
    freqs : Tensor.f64,
    response : Tensor.c128,
    groupDelay : Tensor.f64 option,
    unwrapPhase : bool,
    logX : bool,
    label : string option
  } -> Plot.figure

  (* `coherencePlot opts spec` plots magnitude-squared coherence `gamma^2_{xy}(f)` in `[0, 1]` with an optional threshold line.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `let val f = Tensor.fromList TensorDtype.f64 ([4], [0.0, 10.0, 20.0, 30.0]) val c = Tensor.fromList TensorDtype.f64 ([4], [0.9, 0.85, 0.3, 0.1]) val sc = toDraw (FontBook.default ()) (coherencePlot defaultOpts {freqs = f, coherence = c, threshold = SOME 0.5, logX = false, label = NONE}) in #widthPt sc > 0.0 end` *)
  val coherencePlot : plot_opts -> {
    freqs : Tensor.f64,
    coherence : Tensor.f64,
    threshold : real option,
    logX : bool,
    label : string option
  } -> Plot.figure

  (* ---- Time-Frequency, Scalogram & Wavelet Plots ---- *)

  (* `spectrogramPlot opts spec` renders a 2-D STFT, reassigned, CQT, or Mel spectrogram heatmap with a colorbar.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `let val f = Tensor.fromList TensorDtype.f64 ([3], [10.0, 20.0, 30.0]) val t = Tensor.fromList TensorDtype.f64 ([2], [0.0, 0.5]) val v = Tensor.fromList TensorDtype.f64 ([3, 2], [0.1, 0.2, 1.0, 0.8, 0.05, 0.1]) val sc = toDraw (FontBook.default ()) (spectrogramPlot defaultOpts {freqs = f, times = t, values = v, db = true, dynamicRangeDb = SOME 60.0, logY = false, unitLabel = NONE}) in #widthPt sc > 0.0 end` *)
  val spectrogramPlot : plot_opts -> {
    freqs : Tensor.f64,
    times : Tensor.f64,
    values : Tensor.f64,
    db : bool,
    dynamicRangeDb : real option,
    logY : bool,
    unitLabel : string option
  } -> Plot.figure

  (* `scalogramPlot opts spec` renders a CWT magnitude or power scalogram heatmap with optional Torrence-Compo Cone-of-Influence overlay.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `let val t = Tensor.fromList TensorDtype.f64 ([3], [0.0, 0.25, 0.5]) val f = Tensor.fromList TensorDtype.f64 ([2], [40.0, 10.0]) val c = Tensor.fromList TensorDtype.c128 ([2, 3], [{re = 1.0, im = 0.0}, {re = 0.5, im = 0.5}, {re = 0.2, im = 0.1}, {re = 0.3, im = 0.4}, {re = 0.9, im = 0.1}, {re = 0.4, im = 0.2}]) val coi = Tensor.fromList TensorDtype.f64 ([3], [30.0, 12.0, 30.0]) val sc = toDraw (FontBook.default ()) (scalogramPlot defaultOpts {times = t, frequencies = f, coeffs = c, coi = SOME coi, logY = true, power = false, unitLabel = NONE}) in #widthPt sc > 0.0 end` *)
  val scalogramPlot : plot_opts -> {
    times : Tensor.f64,
    frequencies : Tensor.f64,
    coeffs : Tensor.c128,
    coi : Tensor.f64 option,
    logY : bool,
    power : bool,
    unitLabel : string option
  } -> Plot.figure

  (* `waveletSubbandsPlot opts spec` plots vertically stacked multi-level DWT approximation and detail coefficient panels.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `let val a1 = Tensor.fromList TensorDtype.f64 ([4], [1.0, 1.2, 0.8, 1.1]) val d1 = Tensor.fromList TensorDtype.f64 ([4], [0.1, ~0.2, 0.15, ~0.05]) val sc = toDraw (FontBook.default ()) (waveletSubbandsPlot defaultOpts {coeffs = [a1, d1], labels = NONE}) in #heightPt sc > 0.0 end` *)
  val waveletSubbandsPlot : plot_opts -> {
    coeffs : Tensor.f64 list,
    labels : string list option
  } -> Plot.figure

  (* ---- Window & 2-D Spectrum Plots ---- *)

  (* `windowResponsePlot opts spec` builds a dual-panel comparison of window time envelopes and zero-padded dB sidelobe frequency responses.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`).

     Example: `let val w1 = SpectralWindow.window (SpectralWindow.Hann, 16, SpectralWindow.Periodic) val w2 = SpectralWindow.window (SpectralWindow.Hamming, 16, SpectralWindow.Periodic) val sc = toDraw (FontBook.default ()) (windowResponsePlot defaultOpts {windows = [("Hann", w1), ("Hamming", w2)], nfft = SOME 128, floorDb = ~100.0}) in #widthPt sc > 0.0 end` *)
  val windowResponsePlot : plot_opts -> {
    windows : (string * Tensor.f64) list,
    nfft : int option,
    floorDb : real
  } -> Plot.figure

  (* `spectrum2dPlot opts spec` renders a centered 2-D shifted magnitude or log-magnitude FFT heatmap with a colorbar.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`).

     Example: `let val s = Tensor.fromList TensorDtype.c128 ([4, 4], List.tabulate (16, fn i => {re = Real.fromInt (i + 1), im = 0.0})) val sc = toDraw (FontBook.default ()) (spectrum2dPlot defaultOpts {spectrum = s, shifted = false, logMagnitude = true, unitLabel = NONE}) in #widthPt sc > 0.0 end` *)
  val spectrum2dPlot : plot_opts -> {
    spectrum : Tensor.c128,
    shifted : bool,
    logMagnitude : bool,
    unitLabel : string option
  } -> Plot.figure

  (* ---- Rendering Convenience ---- *)

  (* `toDraw book fig` compiles `fig` and returns its pure native `Draw.scene` for SVG or PDF export.

     Example: `let val f = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]) val c = Tensor.fromList TensorDtype.f64 ([3], [0.8, 0.5, 0.2]) val sc = toDraw (FontBook.default ()) (coherencePlot defaultOpts {freqs = f, coherence = c, threshold = NONE, logX = false, label = NONE}) in #widthPt sc > 0.0 end` *)
  val toDraw : FontBook.t -> Plot.figure -> Draw.scene

  (* `toImage (book, cfg) fig` compiles `fig` and rasterizes it at `#dpi cfg` into a pure native `Image.t` for PNG export.

     Example: `let val f = Tensor.fromList TensorDtype.f64 ([3], [1.0, 2.0, 3.0]) val c = Tensor.fromList TensorDtype.f64 ([3], [0.8, 0.5, 0.2]) val img = toImage (FontBook.default (), {dpi = 72.0}) (coherencePlot defaultOpts {freqs = f, coherence = c, threshold = NONE, logX = false, label = NONE}) in Image.width img > 0 andalso Image.height img > 0 end` *)
  val toImage : FontBook.t * {dpi : real} -> Plot.figure -> Image.t
end
