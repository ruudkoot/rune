(* Structured `lib/pretty` layout formatters and string summaries for FFT
   plans, resource limits, backend descriptors, NTT moduli, window metrics,
   wavelet families and packet trees, streaming state, and spectral peak
   tables.

   Equivalents: NumPy/SciPy plan and window repr summaries, FFTW
   `fftw_sprint_plan`, and PyWavelets `Wavelet` / `WaveletPacket` summaries.

   Area: Mathematics, time, and finance *)
signature FFT_PRETTY =
sig
  (* ---- Types & Options ---- *)

  (* Formatting options controlling numeric precision, row truncation, line width, and Unicode output. *)
  type print_options = {
    precision : int,
    maxRows : int,
    lineWidth : int,
    unicode : bool
  }

  (* Window figures of merit and overlap-add compatibility flags. *)
  type window_metrics = {
    name : string,
    length : int,
    coherentGain : real,
    enbw : real,
    processingGainDb : real,
    scallopingLossDb : real,
    cola : bool option,
    nola : bool option
  }

  (* Single spectral peak entry linking bin index, frequency, linear magnitude, and dB power. *)
  type spectral_peak = {
    bin : int,
    frequency : real,
    magnitude : real,
    powerDb : real
  }

  (* Default pretty-printing options (`precision = 4`, `maxRows = 20`, `lineWidth = 80`, `unicode = false`).

     Example: `#precision defaultOptions = 4 andalso #lineWidth defaultOptions = 80` *)
  val defaultOptions : print_options

  (* `render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20).

     Example: `render 40 (Pretty.text "fft") = "fft"` *)
  val render : int -> unit Pretty.doc -> string

  (* `renderWith opts doc` renders `doc` to a string using `#lineWidth opts`.

     Example: `renderWith defaultOptions (Pretty.text "ok") = "ok"` *)
  val renderWith : print_options -> unit Pretty.doc -> string

  (* ---- Enumeration Label Helpers ---- *)

  (* `algorithmToString alg` returns the human-readable name of FFT plan strategy `alg`.

     Example: `algorithmToString FftPlan.SplitRadix = "SplitRadix"` *)
  val algorithmToString : FftPlan.algorithm -> string

  (* `normToString norm` returns the canonical name of normalization convention `norm`.

     Example: `normToString FftPlan.Ortho = "Ortho"` *)
  val normToString : FftPlan.norm -> string

  (* `windowKindToString kind` returns a concise label for window specification `kind`.

     Example: `windowKindToString SpectralWindow.Hann = "Hann"` *)
  val windowKindToString : SpectralWindow.window_kind -> string

  (* `symmetryToString sym` returns `"Periodic"` or `"Symmetric"` for window symmetry `sym`.

     Example: `symmetryToString SpectralWindow.Periodic = "Periodic"` *)
  val symmetryToString : SpectralWindow.symmetry -> string

  (* `waveletFamilyToString fam` returns a short identifier for discrete wavelet family `fam`.

     Example: `waveletFamilyToString (Wavelet.Db 4) = "db4"` *)
  val waveletFamilyToString : Wavelet.family -> string

  (* `borderModeToString mode` returns the canonical name of boundary extension `mode`.

     Example: `borderModeToString Wavelet.Symmetric = "Symmetric"` *)
  val borderModeToString : Wavelet.border_mode -> string

  (* ---- FFT Plans, Errors, Limits & Backends ---- *)

  (* `docPlanInfo opts info` formats `FftPlan.plan_info` (length, factorization, algorithm, and estimated bytes). *)
  val docPlanInfo : print_options -> FftPlan.plan_info -> unit Pretty.doc

  (* `formatPlanInfo info` renders `info` to a string using `defaultOptions`.

     Example: `String.isSubstring "MixedRadix" (formatPlanInfo {length = 12, factors = [4, 3], algorithm = FftPlan.MixedRadix, estimatedBytes = 512})` *)
  val formatPlanInfo : FftPlan.plan_info -> string

  (* `docC128Plan opts plan` formats a `C128` 1-D FFT plan summary using `FftPlan.c128Info`. *)
  val docC128Plan : print_options -> FftPlan.c128_plan -> unit Pretty.doc

  (* `formatC128Plan plan` renders `plan` to a string using `defaultOptions`.

     Example: `String.isSubstring "n=16" (formatC128Plan (FftPlan.planC128 16))` *)
  val formatC128Plan : FftPlan.c128_plan -> string

  (* `docRfftPlan opts plan` formats a real-to-complex 1-D FFT plan summary using `FftPlan.rfftInfo`. *)
  val docRfftPlan : print_options -> FftPlan.rfft_plan -> unit Pretty.doc

  (* `formatRfftPlan plan` renders `plan` to a string using `defaultOptions`.

     Example: `String.isSubstring "n=16" (formatRfftPlan (FftPlan.planRfft 16))` *)
  val formatRfftPlan : FftPlan.rfft_plan -> string

  (* `docErrorCode code` formats an `FftError.error_code` value as a `Pretty.doc`. *)
  val docErrorCode : FftError.error_code -> unit Pretty.doc

  (* `formatErrorCode code` returns the string representation of `code`.

     Example: `formatErrorCode FftError.LimitExceeded = "LimitExceeded"` *)
  val formatErrorCode : FftError.error_code -> string

  (* `docLimits opts limits` formats an `FftError.limits` resource-bounds record. *)
  val docLimits : print_options -> FftError.limits -> unit Pretty.doc

  (* `formatLimits limits` renders `limits` to a string using `defaultOptions`.

     Example: `String.isSubstring "maxRank=32" (formatLimits FftError.defaultLimits)` *)
  val formatLimits : FftError.limits -> string

  (* `docBackend opts backend` formats an `FftBackend.backend` descriptor and its active callback hooks. *)
  val docBackend : print_options -> FftBackend.backend -> unit Pretty.doc

  (* `formatBackend backend` renders `backend` to a string using `defaultOptions`.

     Example: `String.isSubstring "pure-sml" (formatBackend FftBackend.pureBackend)` *)
  val formatBackend : FftBackend.backend -> string

  (* ---- Harmonic, NUFFT & NTT Summaries ---- *)

  (* `docCztPlan opts plan` formats a Chirp-Z Transform plan (lengths, Bluestein FFT size, contour `a`, and step `w`). *)
  val docCztPlan : print_options -> Harmonic.czt_plan -> unit Pretty.doc

  (* `formatCztPlan plan` renders `plan` to a string using `defaultOptions`.

     Example: `String.isSubstring "n=8" (formatCztPlan (Harmonic.cztPlan {n = 8, m = SOME 4, w = NONE, a = Complex.one, limits = FftError.defaultLimits}))` *)
  val formatCztPlan : Harmonic.czt_plan -> string

  (* `docNufftPlan1d opts plan` formats a 1-D NUFFT plan descriptor. *)
  val docNufftPlan1d : print_options -> Nufft.plan1d -> unit Pretty.doc

  (* `formatNufftPlan1d plan` renders `plan` to a string using `defaultOptions`. *)
  val formatNufftPlan1d : Nufft.plan1d -> string

  (* `docNufftPlan2d opts plan` formats a 2-D NUFFT plan descriptor. *)
  val docNufftPlan2d : print_options -> Nufft.plan2d -> unit Pretty.doc

  (* `formatNufftPlan2d plan` renders `plan` to a string using `defaultOptions`. *)
  val formatNufftPlan2d : Nufft.plan2d -> string

  (* `docNufftPlan3d opts plan` formats a 3-D NUFFT plan descriptor. *)
  val docNufftPlan3d : print_options -> Nufft.plan3d -> unit Pretty.doc

  (* `formatNufftPlan3d plan` renders `plan` to a string using `defaultOptions`. *)
  val formatNufftPlan3d : Nufft.plan3d -> string

  (* `docNttModulus opts m` formats an `Ntt.modulus` showing prime, bit width, arithmetic tier, and primitive root. *)
  val docNttModulus : print_options -> Ntt.modulus -> unit Pretty.doc

  (* `formatNttModulus m` renders `m` to a string using `defaultOptions`.

     Example: `String.isSubstring "998244353" (formatNttModulus Ntt.prime998244353)` *)
  val formatNttModulus : Ntt.modulus -> string

  (* ---- Spectral Window Metrics ---- *)

  (* `computeWindowMetrics {kind, n, sym, noverlap}` generates a window and computes its figures of merit and optional COLA/NOLA checks.

     Raises: `FftError.FftError` on invalid window length, parameters, or overlap. *)
  val computeWindowMetrics : {
    kind : SpectralWindow.window_kind,
    n : int,
    sym : SpectralWindow.symmetry,
    noverlap : int option
  } -> window_metrics

  (* `windowMetricsFromTensor {name, window, noverlap}` computes figures of merit for an existing 1-D window tensor `window`.

     Raises: `FftError.FftError` on invalid tensor shape, length, non-finite elements, or overlap. *)
  val windowMetricsFromTensor : {
    name : string,
    window : Tensor.f64,
    noverlap : int option
  } -> window_metrics

  (* `docWindowMetrics opts metrics` formats a `window_metrics` record as a compact structured summary. *)
  val docWindowMetrics : print_options -> window_metrics -> unit Pretty.doc

  (* `formatWindowMetrics metrics` renders `metrics` to a string using `defaultOptions`. *)
  val formatWindowMetrics : window_metrics -> string

  (* `docWindowSummary opts {kind, n, sym}` generates the window and formats its `window_metrics` summary.

     Raises: `FftError.FftError` on invalid window length or parameters. *)
  val docWindowSummary : print_options -> {
    kind : SpectralWindow.window_kind,
    n : int,
    sym : SpectralWindow.symmetry
  } -> unit Pretty.doc

  (* `formatWindowSummary cfg` generates and formats a window metrics summary string using `defaultOptions`.

     Raises: `FftError.FftError` on invalid window length or parameters.

     Example: `String.isSubstring "Hann" (formatWindowSummary {kind = SpectralWindow.Hann, n = 16, sym = SpectralWindow.Periodic})` *)
  val formatWindowSummary : {
    kind : SpectralWindow.window_kind,
    n : int,
    sym : SpectralWindow.symmetry
  } -> string

  (* `docWindowComparison opts rows` formats a list of `window_metrics` records as an aligned comparison table. *)
  val docWindowComparison : print_options -> window_metrics list -> unit Pretty.doc

  (* `formatWindowComparison rows` renders a window comparison table string using `defaultOptions`. *)
  val formatWindowComparison : window_metrics list -> string

  (* ---- Wavelet Families & Packet Trees ---- *)

  (* `docWaveletFamily opts fam` formats discrete wavelet family `fam` with filter tap length when valid. *)
  val docWaveletFamily : print_options -> Wavelet.family -> unit Pretty.doc

  (* `formatWaveletFamily fam` renders `fam` to a string using `defaultOptions`.

     Example: `String.isSubstring "taps=8" (formatWaveletFamily (Wavelet.Db 4))` *)
  val formatWaveletFamily : Wavelet.family -> string

  (* `docWpTree opts tree` formats a wavelet packet tree summary with depth, signal length, and packet paths per level. *)
  val docWpTree : print_options -> Wavelet.wp_tree -> unit Pretty.doc

  (* `formatWpTree tree` renders `tree` to a string using `defaultOptions`. *)
  val formatWpTree : Wavelet.wp_tree -> string

  (* ---- Streaming Convolution & STFT State ---- *)

  (* `docPartitionedConv opts st` formats an opaque `FftConv.PartitionedConv.state` descriptor. *)
  val docPartitionedConv : print_options -> FftConv.PartitionedConv.state -> unit Pretty.doc

  (* `formatPartitionedConv st` renders `st` to a string using `defaultOptions`. *)
  val formatPartitionedConv : FftConv.PartitionedConv.state -> string

  (* `docStftAnalyzer opts st` formats an opaque `Stft.StftStream.analyzer` descriptor. *)
  val docStftAnalyzer : print_options -> Stft.StftStream.analyzer -> unit Pretty.doc

  (* `formatStftAnalyzer st` renders `st` to a string using `defaultOptions`. *)
  val formatStftAnalyzer : Stft.StftStream.analyzer -> string

  (* `docStftSynthesizer opts st` formats an opaque `Stft.StftStream.synthesizer` descriptor. *)
  val docStftSynthesizer : print_options -> Stft.StftStream.synthesizer -> unit Pretty.doc

  (* `formatStftSynthesizer st` renders `st` to a string using `defaultOptions`. *)
  val formatStftSynthesizer : Stft.StftStream.synthesizer -> string

  (* ---- Spectral Peak Tables ---- *)

  (* `extractPeaks {freqs, spectrum, isPower, maxPeaks, minDb}` detects local spectral maxima sorted by descending magnitude.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`). *)
  val extractPeaks : {
    freqs : Tensor.f64,
    spectrum : Tensor.f64,
    isPower : bool,
    maxPeaks : int,
    minDb : real option
  } -> spectral_peak list

  (* `docPeakTable opts peaks` formats `peaks` as an aligned table of rank, bin, frequency, magnitude, and power in dB. *)
  val docPeakTable : print_options -> spectral_peak list -> unit Pretty.doc

  (* `formatPeakTable peaks` renders `peaks` as an aligned table string using `defaultOptions`.

     Example: `String.isSubstring "440" (formatPeakTable [{bin = 4, frequency = 440.0, magnitude = 1.0, powerDb = 0.0}])` *)
  val formatPeakTable : spectral_peak list -> string

  (* `docSpectrumPeaks opts cfg` extracts local spectral peaks from `cfg` and formats them as an aligned peak table.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`). *)
  val docSpectrumPeaks : print_options -> {
    freqs : Tensor.f64,
    spectrum : Tensor.f64,
    isPower : bool,
    maxPeaks : int,
    minDb : real option
  } -> unit Pretty.doc

  (* `formatSpectrumPeaks cfg` extracts peaks and renders the table string using `defaultOptions`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`). *)
  val formatSpectrumPeaks : {
    freqs : Tensor.f64,
    spectrum : Tensor.f64,
    isPower : bool,
    maxPeaks : int,
    minDb : real option
  } -> string
end
