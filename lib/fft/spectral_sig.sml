(* Spectral estimation (`periodogram`, `welch`, `csd`, `coherence`, `tfestimate`,
   `multitaperPsd`), unevenly sampled periodograms (`lombScargle`,
   `lombScargleFast`, `lombScargleFap`), analytic signals (`hilbert`, `envelope`,
   `instantaneousFreq`), cepstral and phase tools (`realCepstrum`,
   `complexCepstrum`, `minimumPhase`, `unwrap`, `groupDelay`, `resample`), and
   spectral descriptors (`spectralCentroid`, `spectralBandwidth`,
   `spectralRolloff`, `spectralFlatness`, `spectralEntropy`).

   Equivalents: `scipy.signal.periodogram`, `scipy.signal.welch`,
   `scipy.signal.csd`, `scipy.signal.coherence`, `scipy.signal.lombscargle`,
   `scipy.signal.hilbert`, `scipy.signal.minimum_phase`,
   `scipy.signal.group_delay`, `scipy.signal.resample`, `numpy.unwrap`,
   `nitime`, and `librosa.feature`.

   Area: Numerical computing and statistics *)
signature SPECTRAL =
sig
  (* Output scaling convention for power and cross-spectral density estimates. *)
  datatype psd_scaling =
      Density  (* Power spectral density normalized by `fs * sum(w^2)` (`V^2 / Hz`). *)
    | Spectrum (* Power spectrum normalized by `(sum w)^2` (`V^2`). *)

  (* Per-segment trend removal mode applied before windowing and FFT. *)
  datatype detrend_mode =
      DetrendNone     (* Leave each segment unmodified. *)
    | DetrendConstant (* Subtract the arithmetic mean of each segment. *)
    | DetrendLinear   (* Subtract the ordinary least-squares linear trend of each segment. *)

  (* Segment averaging strategy for Welch PSD and cross-spectral estimation. *)
  datatype avg_mode =
      AvgMean   (* Arithmetic mean across segments (standard Welch estimator). *)
    | AvgMedian (* Sample median across segments divided by the Rayleigh median bias factor. *)

  (* Taper weighting strategy for Thomson multitaper spectral estimation. *)
  datatype mt_weighting =
      MtUniform  (* Concentration-ratio weighted average `sum(lambda_k * S_k) / sum(lambda_k)`. *)
    | MtAdaptive (* Thomson iterative adaptive weighting balancing bias and broadband leakage. *)

  (* Transfer function estimator variant for `tfestimate`. *)
  datatype tf_estimator =
      H1 (* `Pxy / Pxx`, unbiased in the presence of output measurement noise. *)
    | H2 (* `Pyy / Pyx`, unbiased in the presence of input measurement noise. *)

  (* Minimum-phase conversion algorithm selector for `minimumPhase`. *)
  datatype min_phase_method =
      Homomorphic (* Homomorphic complex-cepstrum folding (matching `scipy.signal.minimum_phase`). *)
    | Hilbert     (* Damera-Venkata modified discrete Hilbert transform on log magnitude. *)

  (* Configuration for single-segment `periodogram`. *)
  type periodogram_opts = {
    fs : real,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    axis : int,
    limits : FftError.limits
  }

  (* Configuration for Welch PSD estimation (`welch`) including optional chi-square confidence intervals. *)
  type welch_opts = {
    fs : real,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    nperseg : int option,
    noverlap : int option,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    average : avg_mode,
    ciAlpha : real option,
    axis : int,
    limits : FftError.limits
  }

  (* Configuration for `csd`, `coherence`, and `tfestimate`. *)
  type csd_opts = {
    fs : real,
    window : SpectralWindow.window_kind,
    windowSym : SpectralWindow.symmetry,
    nperseg : int option,
    noverlap : int option,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    average : avg_mode,
    axis : int,
    limits : FftError.limits
  }

  (* Configuration for Thomson multitaper PSD estimation (`multitaperPsd`). *)
  type multitaper_opts = {
    fs : real,
    nw : real,
    kmax : int option,
    nfft : int option,
    detrend : detrend_mode,
    onesided : bool,
    scaling : psd_scaling,
    weighting : mt_weighting,
    computeFTest : bool,
    axis : int,
    limits : FftError.limits
  }

  (* Configuration for exact O(N * M) Lomb-Scargle periodogram (`lombScargle`). *)
  type lomb_scargle_opts = {
    precenter : bool,
    fitMean : bool,
    normalize : bool,
    limits : FftError.limits
  }

  (* Configuration for Press-Rybicki O((N + M) log(N + M)) fast Lomb-Scargle (`lombScargleFast`). *)
  type lomb_scargle_fast_opts = {
    precenter : bool,
    fitMean : bool,
    normalize : bool,
    oversampling : int,
    macc : int,
    limits : FftError.limits
  }

  (* Default `periodogram` options (`fs = 1.0`, `Boxcar`, `Periodic`, `DetrendConstant`, `onesided = true`, `Density`).

     Example: `Real.== (#fs defaultPeriodogramOpts, 1.0) andalso #onesided defaultPeriodogramOpts` *)
  val defaultPeriodogramOpts : periodogram_opts

  (* Default `welch` options (`fs = 1.0`, `Hann`, `Periodic`, `DetrendConstant`, `onesided = true`, `Density`, `AvgMean`, `ciAlpha = NONE`).

     Example: `Real.== (#fs defaultWelchOpts, 1.0) andalso #axis defaultWelchOpts = ~1` *)
  val defaultWelchOpts : welch_opts

  (* Default `csd`, `coherence`, and `tfestimate` options (`fs = 1.0`, `Hann`, `Periodic`, `DetrendConstant`, `onesided = true`, `Density`, `AvgMean`).

     Example: `#average defaultCsdOpts = AvgMean` *)
  val defaultCsdOpts : csd_opts

  (* Default Thomson multitaper options (`fs = 1.0`, `nw = 4.0`, `DetrendConstant`, `MtAdaptive`, `computeFTest = false`).

     Example: `Real.== (#nw defaultMultitaperOpts, 4.0)` *)
  val defaultMultitaperOpts : multitaper_opts

  (* Default exact Lomb-Scargle options (`precenter = true`, `fitMean = false`, `normalize = false`).

     Example: `#precenter defaultLombScargleOpts andalso not (#fitMean defaultLombScargleOpts)` *)
  val defaultLombScargleOpts : lomb_scargle_opts

  (* Default Press-Rybicki fast Lomb-Scargle options (`oversampling = 16`, `macc = 8`, `precenter = true`, `fitMean = false`, `normalize = false`).

     Example: `#oversampling defaultLombScargleFastOpts = 16 andalso #macc defaultLombScargleFastOpts = 8` *)
  val defaultLombScargleFastOpts : lomb_scargle_fast_opts

  (* ---- Periodogram, Welch, CSD, Coherence & Transfer Function ---- *)

  (* `periodogram opts x` estimates the power spectral density or power spectrum along `axis` of `x`.

     Equivalents: `scipy.signal.periodogram`, `stats::spec.pgram`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (#psd (periodogram defaultPeriodogramOpts (Tensor.ones TensorDtype.f64 [16]))) = [9]` *)
  val periodogram : periodogram_opts -> Tensor.f64 -> {freqs : Tensor.f64, psd : Tensor.f64}

  (* `welch opts x` estimates the PSD along `axis` via Welch's overlapped segment averaging.

     Optionally computes chi-square confidence intervals `(ciLow, ciHigh)` when `ciAlpha` is `SOME alpha`.

     Equivalents: `scipy.signal.welch`, `DSP.jl` `welch_pgram`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (#psd (welch defaultWelchOpts (Tensor.ones TensorDtype.f64 [64]))) = [33]` *)
  val welch : welch_opts -> Tensor.f64 -> {
    freqs : Tensor.f64,
    psd : Tensor.f64,
    ciLow : Tensor.f64 option,
    ciHigh : Tensor.f64 option
  }

  (* `csd opts (x, y)` estimates the cross-spectral density `Pxy = conj(X) * Y` along `axis` using Welch's averaged periodogram.

     Equivalents: `scipy.signal.csd`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val csd : csd_opts -> Tensor.f64 * Tensor.f64 -> {freqs : Tensor.f64, csd : Tensor.c128}

  (* `coherence opts (x, y)` estimates the magnitude-squared coherence `|Pxy|^2 / (Pxx * Pyy)` in `[0, 1]` along `axis`.

     Equivalents: `scipy.signal.coherence`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val coherence : csd_opts -> Tensor.f64 * Tensor.f64 -> {freqs : Tensor.f64, coherence : Tensor.f64}

  (* `tfestimate est opts (x, y)` estimates the empirical frequency response function (`H1 = Pxy / Pxx` or `H2 = Pyy / Pyx`) from input `x` to output `y`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val tfestimate : tf_estimator -> csd_opts -> Tensor.f64 * Tensor.f64 -> {freqs : Tensor.f64, h : Tensor.c128}

  (* ---- Thomson Multitaper Spectral Estimation ---- *)

  (* `multitaperPsd opts x` computes Thomson's DPSS multitaper PSD along `axis`, with optional harmonic F-test line-component statistic.

     Equivalents: `nitime.algorithms.spectral.multi_taper_psd`, `multitaper::spec.mtm`, `DSP.jl` `mt_pgram`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val multitaperPsd : multitaper_opts -> Tensor.f64 -> {
    freqs : Tensor.f64,
    psd : Tensor.f64,
    fTest : Tensor.f64 option
  }

  (* ---- Lomb-Scargle Unevenly Sampled Periodogram ---- *)

  (* `lombScargle opts {times, values, freqs}` evaluates the exact O(N * M) Lomb-Scargle periodogram at angular frequencies `freqs`.

     Supports precentering, Zechmeister-Kurster floating-mean fitting (`fitMean`), and variance normalization.

     Equivalents: `scipy.signal.lombscargle`, `astropy.timeseries.LombScargle`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val lombScargle : lomb_scargle_opts -> {
    times : Tensor.f64,
    values : Tensor.f64,
    freqs : Tensor.f64
  } -> Tensor.f64

  (* `lombScargleFast opts {times, values, freqs}` evaluates the O((N + M) log(N + M)) Press-Rybicki fast Lomb-Scargle periodogram.

     Uses Lagrange extirpolation onto an oversampled RFFT grid followed by spectral interpolation at angular frequencies `freqs`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val lombScargleFast : lomb_scargle_fast_opts -> {
    times : Tensor.f64,
    values : Tensor.f64,
    freqs : Tensor.f64
  } -> Tensor.f64

  (* `lombScargleFap {power, nSamples, maxFreq, timesVar, fitMean}` computes Baluev's false-alarm probability upper bound for normalized `power`.

     `maxFreq` is the maximum angular frequency searched (rad per unit time) and `timesVar` is the sample variance of the observation times.

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `let val f = lombScargleFap {power = 0.8, nSamples = 64, maxFreq = 10.0, timesVar = 4.0, fitMean = true} in f > 0.0 andalso f < 1.0e~6 end` *)
  val lombScargleFap : {
    power : real,
    nSamples : int,
    maxFreq : real,
    timesVar : real,
    fitMean : bool
  } -> real

  (* ---- Analytic Signals, Cepstrum, Phase & Resampling ---- *)

  (* `hilbert opts x` computes the analytic signal `x + i * H{x}` along `axis` of real tensor `x`.

     Equivalents: `scipy.signal.hilbert`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (hilbert {n = NONE, axis = ~1, limits = FftError.defaultLimits} (Tensor.ones TensorDtype.f64 [8])) = [8]` *)
  val hilbert : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.c128

  (* `envelope opts x` computes the instantaneous amplitude envelope `|hilbert opts x|` along `axis`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val envelope : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64

  (* `instantaneousFreq opts x` computes the forward-difference instantaneous frequency in Hz (`n - 1` samples along `axis`) from the unwrapped analytic phase.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val instantaneousFreq : {fs : real, n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64

  (* `realCepstrum opts x` computes the real cepstrum `Re(IFFT(ln |FFT(x)|))` along `axis`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val realCepstrum : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64

  (* `complexCepstrum opts x` computes the 1-D complex cepstrum and removed integer linear-phase sample `delay`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val complexCepstrum : {n : int option, axis : int, limits : FftError.limits} -> Tensor.f64 -> {cepstrum : Tensor.f64, delay : int}

  (* `minimumPhase opts h` converts a 1-D symmetric linear-phase FIR filter `h` of length `>= 3` to a causal minimum-phase filter of length `(len + 1) div 2`.

     Equivalents: `scipy.signal.minimum_phase`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val minimumPhase : {method : min_phase_method, nfft : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64

  (* `unwrap opts p` unwraps phase discontinuities larger than `discont` (defaulting to `period / 2`) across `period` along `axis`.

     Equivalents: `numpy.unwrap`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `Tensor.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false} (unwrap {discont = NONE, period = 2.0 * Math.pi, axis = ~1} (Tensor.fromList TensorDtype.f64 ([3], [0.0, ~3.0, 3.0])), Tensor.fromList TensorDtype.f64 ([3], [0.0, ~3.0, 3.0 - 2.0 * Math.pi]))` *)
  val unwrap : {discont : real option, period : real, axis : int} -> Tensor.f64 -> Tensor.f64

  (* `groupDelay opts` computes the group delay `-d(phase)/dw` in samples for rational filter `(b, a)` at `freqs` (or `nFreqs` uniform points).

     Equivalents: `scipy.signal.group_delay`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`). *)
  val groupDelay : {
    b : Tensor.f64,
    a : Tensor.f64,
    freqs : Tensor.f64 option,
    nFreqs : int,
    whole : bool,
    fs : real
  } -> {freqs : Tensor.f64, delay : Tensor.f64}

  (* `resample opts x` resamples real tensor `x` to `num` samples along `axis` via bandlimited Fourier interpolation with optional frequency-domain `window`.

     Equivalents: `scipy.signal.resample`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (resample {num = 12, axis = ~1, window = NONE, limits = FftError.defaultLimits} (Tensor.ones TensorDtype.f64 [8])) = [12]` *)
  val resample : {
    num : int,
    axis : int,
    window : SpectralWindow.window_kind option,
    limits : FftError.limits
  } -> Tensor.f64 -> Tensor.f64

  (* `resampleC128 opts z` resamples complex tensor `z` to `num` samples along `axis` via bandlimited Fourier interpolation.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val resampleC128 : {
    num : int,
    axis : int,
    window : SpectralWindow.window_kind option,
    limits : FftError.limits
  } -> Tensor.c128 -> Tensor.c128

  (* ---- Spectral Descriptors ---- *)

  (* `spectralCentroid opts s` computes the frequency-weighted centroid `sum(f_k * s_k) / sum(s_k)` along `axis`, reducing that axis.

     Equivalents: `librosa.feature.spectral_centroid`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`). *)
  val spectralCentroid : {freqs : Tensor.f64, axis : int} -> Tensor.f64 -> Tensor.f64

  (* `spectralBandwidth opts s` computes the `p`-order spectral spread `(sum(s_k * |f_k - c|^p) / sum(s_k))^(1/p)` along `axis`.

     Equivalents: `librosa.feature.spectral_bandwidth`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`). *)
  val spectralBandwidth : {
    freqs : Tensor.f64,
    centroid : Tensor.f64 option,
    p : real,
    axis : int
  } -> Tensor.f64 -> Tensor.f64

  (* `spectralRolloff opts s` finds the lowest frequency in `freqs` accumulating at least `rollPercent` of total spectral energy along `axis`.

     Equivalents: `librosa.feature.spectral_rolloff`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`). *)
  val spectralRolloff : {freqs : Tensor.f64, rollPercent : real, axis : int} -> Tensor.f64 -> Tensor.f64

  (* `spectralFlatness opts s` computes the Wiener entropy (geometric-to-arithmetic mean ratio) of `s^power` floored at `amin` along `axis`.

     Equivalents: `librosa.feature.spectral_flatness`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`). *)
  val spectralFlatness : {amin : real, power : real, axis : int} -> Tensor.f64 -> Tensor.f64

  (* `spectralEntropy opts s` computes the Shannon entropy of the normalized spectrum along `axis` in base `base` (default natural log), optionally normalized to `[0, 1]`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`). *)
  val spectralEntropy : {
    base : real option,
    normalize : bool,
    amin : real,
    axis : int
  } -> Tensor.f64 -> Tensor.f64
end
