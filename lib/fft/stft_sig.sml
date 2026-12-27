(* Short-Time Fourier Transform (`stft`, `istft`, `spectrogram`), O(1)-memory
   streaming `StftStream` analyzer and synthesizer, Fast Griffin-Lim phase
   reconstruction (`griffinLim`), Auger-Flandrin reassigned and synchrosqueezed
   STFT (`reassignedStft`, `synchrosqueezedStft`), Constant-Q / Variable-Q
   Transforms (`cqt`, `icqt`, `vqt`), and Mel filterbanks / MFCC / Savitzky-Golay
   delta features (`hzToMel`, `melToHz`, `melFilterbank`, `melSpectrogram`,
   `mfcc`, `delta`).

   Equivalents: `scipy.signal.{stft,istft}`, `librosa.{stft,istft,griffinlim,reassigned_spectrogram,cqt,icqt,vqt}`,
   `librosa.filters.mel`, and `librosa.feature.{melspectrogram,mfcc,delta}`.

   Area: Numerical computing and statistics *)
signature STFT =
sig
  (* Boundary padding mode applied when `center = true` in `stft` and `StftStream`. *)
  datatype pad_mode =
      Reflect          (* Mirror reflection around boundaries without repeating the edge sample. *)
    | Zero             (* Constant `0.0` zero-padding at signal boundaries. *)
    | Constant of real (* Constant scalar `c` padding at signal boundaries. *)
    | Edge             (* Replicate edge boundary samples (`a a | a b c | c c`). *)

  (* Output scaling mode for `spectrogram`. *)
  datatype spec_mode =
      Power                                                   (* Squared magnitude `|S|^2`. *)
    | Magnitude                                               (* Magnitude `|S|`. *)
    | Db of {refVal : real, amin : real, topDb : real option} (* Decibels `10 * log10(max(amin, |S|^2 / refVal))`, optionally clamped to `maxDb - topDb`. *)

  (* Mel frequency warping scale convention. *)
  datatype mel_scale =
      Slaney (* Auditory Toolbox piecewise linear-log scale (`< 1000 Hz` linear, `>= 1000 Hz` logarithmic). *)
    | Htk    (* HTK logarithmic scale `2595 * log10(1 + f / 700)`. *)

  (* Mel filterbank row normalization mode. *)
  datatype mel_norm =
      MelNormNone   (* Unnormalized triangular bandpass filters peaking at `1.0`. *)
    | MelNormSlaney (* Area normalization `2.0 / (f_{m+2} - f_m)` preserving constant energy per Mel band. *)

  (* Configuration for forward STFT and streaming analysis. *)
  type stft_opts = {
    nFft : int,
    hopLength : int,
    winLength : int option,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    center : bool,
    padMode : pad_mode,
    onesided : bool,
    limits : FftError.limits
  }

  (* Configuration for inverse STFT and streaming synthesis. *)
  type istft_opts = {
    nFft : int,
    hopLength : int,
    winLength : int option,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    center : bool,
    onesided : bool,
    length : int option,
    nolaTol : real,
    limits : FftError.limits
  }

  (* Configuration for `spectrogram`. *)
  type spectrogram_opts = {
    stft : stft_opts,
    mode : spec_mode
  }

  (* Configuration for Perraudin's Fast Griffin-Lim phase reconstruction (`griffinLim`). *)
  type griffin_lim_opts = {
    stft : stft_opts,
    nIter : int,
    momentum : real,
    seed : Word64.word option,
    length : int option,
    nolaTol : real
  }

  (* Configuration for Auger-Flandrin `reassignedStft` and `synchrosqueezedStft`. *)
  type reassigned_opts = {
    stft : stft_opts,
    fs : real,
    magThresh : real
  }

  (* Configuration for Schorkhuber-Klapuri octave-recursive `cqt`, `icqt`, and `vqt`. *)
  type cqt_opts = {
    fs : real,
    hopLength : int,
    fmin : real,
    nBins : int,
    binsPerOctave : int,
    filterScale : real,
    gamma : real,
    window : SpectralWindow.window_kind,
    norm : bool,
    limits : FftError.limits
  }

  (* Configuration for `melFilterbank`. *)
  type mel_filterbank_opts = {
    fs : real,
    nFft : int,
    nMels : int,
    fmin : real,
    fmax : real option,
    scale : mel_scale,
    norm : mel_norm
  }

  (* Configuration for `melSpectrogram`. *)
  type mel_spectrogram_opts = {
    stft : stft_opts,
    fs : real,
    nMels : int,
    fmin : real,
    fmax : real option,
    scale : mel_scale,
    norm : mel_norm,
    power : real
  }

  (* Configuration for `mfcc`. *)
  type mfcc_opts = {
    mel : mel_spectrogram_opts,
    nMfcc : int,
    dctNorm : Dct.norm,
    lifter : real,
    topDb : real option,
    amin : real
  }

  (* Configuration for Savitzky-Golay `delta`. *)
  type delta_opts = {
    width : int,
    order : int,
    axis : int
  }

  (* Default STFT options (`nFft = 2048`, `hopLength = 512`, `Hann`, `Periodic`, `center = true`, `Reflect`, `onesided = true`).

     Example: `#nFft defaultStftOpts = 2048 andalso #hopLength defaultStftOpts = 512` *)
  val defaultStftOpts : stft_opts

  (* Default inverse STFT options matching `defaultStftOpts` with `nolaTol = 1.0e~12`.

     Example: `#nFft defaultIstftOpts = 2048 andalso #center defaultIstftOpts` *)
  val defaultIstftOpts : istft_opts

  (* Default spectrogram options (`stft = defaultStftOpts`, `mode = Power`).

     Example: `#nFft (#stft defaultSpectrogramOpts) = 2048` *)
  val defaultSpectrogramOpts : spectrogram_opts

  (* Default Fast Griffin-Lim options (`nIter = 32`, `momentum = 0.99`, `seed = NONE`).

     Example: `#nIter defaultGriffinLimOpts = 32` *)
  val defaultGriffinLimOpts : griffin_lim_opts

  (* Default reassigned STFT options (`stft = defaultStftOpts`, `fs = 1.0`, `magThresh = 1.0e~12`).

     Example: `Real.== (#fs defaultReassignedOpts, 1.0)` *)
  val defaultReassignedOpts : reassigned_opts

  (* Default Constant-Q options (`fs = 22050.0`, `hopLength = 512`, `fmin = 32.70319566257483`, `nBins = 84`, `binsPerOctave = 12`).

     Example: `#nBins defaultCqtOpts = 84 andalso #binsPerOctave defaultCqtOpts = 12` *)
  val defaultCqtOpts : cqt_opts

  (* Default Mel filterbank options (`fs = 22050.0`, `nFft = 2048`, `nMels = 128`, `Slaney`, `MelNormSlaney`).

     Example: `#nMels defaultMelFilterbankOpts = 128` *)
  val defaultMelFilterbankOpts : mel_filterbank_opts

  (* Default Mel spectrogram options (`nMels = 128`, `power = 2.0`, `Slaney`, `MelNormSlaney`).

     Example: `Real.== (#power defaultMelSpectrogramOpts, 2.0)` *)
  val defaultMelSpectrogramOpts : mel_spectrogram_opts

  (* Default MFCC options (`nMfcc = 20`, `dctNorm = Dct.Ortho`, `lifter = 0.0`, `topDb = SOME 80.0`).

     Example: `#nMfcc defaultMfccOpts = 20` *)
  val defaultMfccOpts : mfcc_opts

  (* Default Savitzky-Golay delta options (`width = 9`, `order = 1`, `axis = ~1`).

     Example: `#width defaultDeltaOpts = 9 andalso #order defaultDeltaOpts = 1` *)
  val defaultDeltaOpts : delta_opts

  (* ---- Short-Time Fourier Transform, Inverse STFT & Spectrogram ---- *)

  (* `stft opts x` computes the Short-Time Fourier Transform of `x` (`[..., L] -> [..., nBins, numFrames]`).

     Equivalents: `scipy.signal.stft`, `librosa.stft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (stft {nFft = 8, hopLength = 4, winLength = NONE, window = SpectralWindow.Hann, windowSym = SpectralWindow.Periodic, center = true, padMode = Zero, onesided = true, limits = FftError.defaultLimits} (Tensor.ones TensorDtype.f64 [16])) = [5, 5]` *)
  val stft : stft_opts -> Tensor.f64 -> Tensor.c128

  (* `istft opts z` reconstructs a real time-domain signal from STFT tensor `z` (`[..., nBins, numFrames] -> [..., L]`) using canonical NOLA dual-window overlap-add.

     Equivalents: `scipy.signal.istft`, `librosa.istft`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val istft : istft_opts -> Tensor.c128 -> Tensor.f64

  (* `spectrogram opts x` computes the power, magnitude, or decibel spectrogram of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val spectrogram : spectrogram_opts -> Tensor.f64 -> Tensor.f64

  (* ---- O(1)-Memory Streaming STFT Analyzer & Synthesizer ---- *)

  (* Stateful O(1)-memory streaming STFT analyzer and overlap-add synthesizer backed by fixed circular ring buffers and preallocated FFT plans. *)
  structure StftStream :
  sig
    (* Opaque mutable streaming STFT analyzer state. *)
    type analyzer

    (* Opaque mutable streaming ISTFT overlap-add synthesizer state. *)
    type synthesizer

    (* `initAnalyzer opts` preallocates a fixed circular ring buffer, window, `FftPlan`, and scratch workspace for streaming analysis.

       Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
    val initAnalyzer : stft_opts -> analyzer

    (* `pushAnalyze st chunk` ingests a 1-D sample chunk into `st` and returns newly completed STFT frames of shape `[nBins, k]`.

       Raises: `FftError.FftError` (`FftError.InvalidShape` or `FftError.LimitExceeded`). *)
    val pushAnalyze : analyzer -> Tensor.f64 -> Tensor.c128

    (* `flushAnalyze st` pads and flushes remaining buffered frames from `st` and resets `st` for reuse. *)
    val flushAnalyze : analyzer -> Tensor.c128

    (* `resetAnalyzer st` clears internal ring-buffer state in `st` without reallocating buffers. *)
    val resetAnalyzer : analyzer -> unit

    (* `initSynthesizer opts` preallocates a fixed circular overlap-add buffer, NOLA check, `FftPlan`, and scratch workspace.

       Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
    val initSynthesizer : istft_opts -> synthesizer

    (* `pushSynthesize st frames` ingests STFT frames `[nBins, k]` into `st` and emits finalized time-domain samples `[m]`.

       Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
    val pushSynthesize : synthesizer -> Tensor.c128 -> Tensor.f64

    (* `flushSynthesize st` drains the remaining overlap-add tail from `st` and resets `st` for reuse. *)
    val flushSynthesize : synthesizer -> Tensor.f64

    (* `resetSynthesizer st` clears internal overlap-add state in `st` without reallocating buffers. *)
    val resetSynthesizer : synthesizer -> unit
  end

  (* ---- Phase Reconstruction, Reassignment & Synchrosqueezing ---- *)

  (* `griffinLim opts mag` reconstructs a time-domain signal from magnitude spectrogram `mag` using Perraudin's Fast Griffin-Lim algorithm with momentum.

     Equivalents: `librosa.griffinlim`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val griffinLim : griffin_lim_opts -> Tensor.f64 -> Tensor.f64

  (* `reassignedStft opts x` computes the Auger-Flandrin reassigned STFT using time-ramped `Th` and derivative `Dh` windows.

     Equivalents: `librosa.reassigned_spectrogram`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val reassignedStft : reassigned_opts -> Tensor.f64 -> {
    stft : Tensor.c128,
    instFreq : Tensor.f64,
    groupDelay : Tensor.f64,
    reassigned : Tensor.f64,
    freqs : Tensor.f64,
    times : Tensor.f64
  }

  (* `synchrosqueezedStft opts x` computes the frequency-synchrosqueezed STFT (FSST) concentrating energy along instantaneous frequency curves.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val synchrosqueezedStft : reassigned_opts -> Tensor.f64 -> {
    squeezed : Tensor.c128,
    instFreq : Tensor.f64,
    freqs : Tensor.f64,
    times : Tensor.f64
  }

  (* ---- Constant-Q & Variable-Q Transforms ---- *)

  (* `cqt opts x` computes the Constant-Q Transform (`gamma = 0`) using Schorkhuber-Klapuri octave-recursive sparse FFT kernels.

     Equivalents: `librosa.cqt`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val cqt : cqt_opts -> Tensor.f64 -> Tensor.c128

  (* `vqt opts x` computes the Variable-Q Transform with bandwidth offset `gamma >= 0`.

     Equivalents: `librosa.vqt`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val vqt : cqt_opts -> Tensor.f64 -> Tensor.c128

  (* `icqt opts c` synthesizes a real time-domain signal from Constant-Q / Variable-Q coefficients `c`.

     Equivalents: `librosa.icqt`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val icqt : cqt_opts -> Tensor.c128 -> Tensor.f64

  (* `icqtWithLength (opts, lengthOpt) c` synthesizes a real time-domain signal from CQT/VQT coefficients trimmed or padded to `lengthOpt`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val icqtWithLength : cqt_opts * int option -> Tensor.c128 -> Tensor.f64

  (* `cqtFrequencies opts` returns the `nBins` geometrically spaced center frequencies in Hz.

     Equivalents: `librosa.cqt_frequencies`

     Raises: `FftError.FftError` (`FftError.InvalidArgument` or `FftError.NonFiniteInput`).

     Example: `Tensor.shape (cqtFrequencies defaultCqtOpts) = [84]` *)
  val cqtFrequencies : cqt_opts -> Tensor.f64

  (* ---- Mel Filterbanks, MFCC & Savitzky-Golay Delta Features ---- *)

  (* `hzToMel scale hz` converts frequency `hz >= 0` in Hertz to the Mel scale (`Slaney` or `Htk`).

     Equivalents: `librosa.hz_to_mel`

     Raises: `FftError.FftError` (`FftError.InvalidArgument` or `FftError.NonFiniteInput`).

     Example: `Real.abs (hzToMel Slaney 1000.0 - 15.0) < 1.0e~12` *)
  val hzToMel : mel_scale -> real -> real

  (* `melToHz scale mel` converts Mel coordinate `mel >= 0` back to Hertz (`Slaney` or `Htk`).

     Equivalents: `librosa.mel_to_hz`

     Raises: `FftError.FftError` (`FftError.InvalidArgument` or `FftError.NonFiniteInput`).

     Example: `Real.abs (melToHz Slaney 15.0 - 1000.0) < 1.0e~12` *)
  val melToHz : mel_scale -> real -> real

  (* `melFilterbank opts` builds the `[nMels, nFft div 2 + 1]` triangular Mel filterbank matrix.

     Equivalents: `librosa.filters.mel`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `Tensor.shape (melFilterbank defaultMelFilterbankOpts) = [128, 1025]` *)
  val melFilterbank : mel_filterbank_opts -> Tensor.f64

  (* `melSpectrogram opts x` computes the Mel-scaled spectrogram `[..., nMels, numFrames]` of `x`.

     Equivalents: `librosa.feature.melspectrogram`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val melSpectrogram : mel_spectrogram_opts -> Tensor.f64 -> Tensor.f64

  (* `mfcc opts x` computes Mel-Frequency Cepstral Coefficients `[..., nMfcc, numFrames]` via `Dct.dct` Type-II and optional sinusoidal liftering.

     Equivalents: `librosa.feature.mfcc`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val mfcc : mfcc_opts -> Tensor.f64 -> Tensor.f64

  (* `delta opts feat` computes Savitzky-Golay polynomial derivative features along `axis` of `feat`.

     Equivalents: `librosa.feature.delta`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`). *)
  val delta : delta_opts -> Tensor.f64 -> Tensor.f64
end
