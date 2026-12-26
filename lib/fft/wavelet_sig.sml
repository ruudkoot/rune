(* 1-D and 2-D discrete, stationary, packet, and FFT-accelerated continuous
   wavelet transforms, shrinkage denoising, and Torrence-Compo Cone-of-Influence.

   Supports exact PyWavelets (`pywt`) filter banks for Haar, Daubechies
   (`db1`..`db20`), Symlets (`sym2`..`sym20`), Coiflets (`coif1`..`coif5`),
   Discrete Meyer (`dmey`), all 15 Biorthogonal / Reverse-Biorthogonal spline
   pairs, custom QMF/biorthogonal banks, and all 7 boundary extension modes.

   Equivalents: `PyWavelets` (`pywt`), Julia `Wavelets.jl` /
   `ContinuousWavelets.jl`, MATLAB Wavelet Toolbox, and R `wavelets`.

   Area: Numerical computing and statistics *)
signature WAVELET =
sig
  (* Discrete wavelet family and order selector. *)
  datatype family =
      Haar                                                                  (* Haar orthogonal wavelet (`db1`, length 2). *)
    | Db of int                                                             (* Daubechies extremal-phase orthogonal wavelet (`1..20`, length `2 * p`). *)
    | Sym of int                                                            (* Daubechies least-asymmetric Symlet orthogonal wavelet (`2..20`, length `2 * p`). *)
    | Coif of int                                                           (* Coiflet near-symmetric orthogonal wavelet (`1..5`, length `6 * p`). *)
    | Bior of int * int                                                     (* Biorthogonal spline wavelet (`(1,1)..(6,8)` matching PyWavelets). *)
    | Rbio of int * int                                                     (* Reverse-biorthogonal spline wavelet swapping decomposition and reconstruction. *)
    | Dmey                                                                  (* 62-tap FIR discrete approximation of the Meyer wavelet. *)
    | CustomBank of {name : string, decLo : real vector,
                     decHi : real vector, recLo : real vector,
                     recHi : real vector}                                   (* User-supplied even-length 4-filter QMF or biorthogonal filter bank. *)

  (* Signal boundary extension policy matching PyWavelets (pywt.Modes). *)
  datatype border_mode =
      Zero          (* Zero-padding outside the signal domain (`0, 0 | x0 .. xn | 0, 0`). *)
    | Constant      (* Replicating boundary values (`x0, x0 | x0 .. xn | xn, xn`). *)
    | Symmetric     (* Whole-sample symmetric mirroring (`x1, x0 | x0 .. xn | xn, x_{n-1}`). *)
    | Reflect       (* Half-sample reflect mirroring (`x2, x1 | x0 .. xn | x_{n-1}, x_{n-2}`). *)
    | Periodic      (* Circular wrap-around extension with standard output length `(N + F - 1) div 2`. *)
    | Periodization (* Even-padded circular extension producing minimal `ceil(N / 2)` coefficients. *)
    | Smooth        (* Linear first-order derivative extrapolation at both boundaries. *)

  (* Continuous wavelet family selector for FFT-accelerated `cwt`, `scaleToFrequency`, and `coi`. *)
  datatype cwt_wavelet =
      Morlet of real                                   (* Analytic Torrence-Compo Morlet wavelet with carrier frequency `w0 > 0`. *)
    | ComplexMorlet of {bw : real, centerFreq : real}  (* Complex Morlet (`cmorB-C`) with bandwidth `bw > 0` and center frequency `centerFreq > 0`. *)
    | Ricker                                           (* Normalized Mexican-hat (second derivative of Gaussian) wavelet. *)
    | Paul of int                                      (* Analytic Paul wavelet of integer order `m >= 1`. *)
    | Dog of int                                       (* Real-valued `m`-th derivative of Gaussian wavelet (`m >= 1`). *)
    | Shannon of {bw : real, centerFreq : real}        (* Complex Shannon sinc wavelet (`shanB-C`) with `bw > 0` and `centerFreq > 0`. *)

  (* Subband selector for single-branch reconstruction via `upcoef`. *)
  datatype coeff_part =
      Approx (* Reconstruct from approximation (low-pass) coefficients. *)
    | Detail (* Reconstruct from detail (high-pass) coefficients. *)

  (* Additive cost functional used by `wpBestBasis` for Coifman-Wickerhauser pruning. *)
  datatype entropy_kind =
      ShannonEntropy          (* Unnormalized Shannon entropy `-sum(e_i * ln e_i)` for `e_i = x_i^2`. *)
    | LogEnergyEntropy        (* Log-energy entropy `sum(ln(x_i^2))` ignoring zeros. *)
    | ThresholdEntropy of real (* Count of coefficients with `|x_i| > eps`. *)
    | NormEntropy of real     (* `l^p`-norm cost `sum(|x_i|^p)` for `p >= 1`. *)

  (* Coefficient shrinkage rule applied by `threshold`, `denoise1d`, and `denoise2d`. *)
  datatype threshold_mode =
      Soft (* Shrink magnitudes toward zero by threshold `t`: `sgn(x) * max(0, |x| - t)`. *)
    | Hard (* Keep coefficients with `|x| > t` unchanged and zero all others. *)

  (* Automatic threshold selection strategy for `denoise1d` and `denoise2d`. *)
  datatype threshold_rule =
      VisuShrink             (* Donoho-Johnstone universal threshold `sigma * sqrt(2 * ln N)`. *)
    | BayesShrink            (* Subband-adaptive Bayesian MAP threshold `sigma^2 / sigma_x`. *)
    | SureShrink             (* Level-dependent Stein's Unbiased Risk Estimate (`SURE`) threshold. *)
    | FixedThreshold of real (* Explicit user-supplied non-negative threshold applied across detail subbands. *)

  (* Resolved 4-filter analysis/synthesis bank returned by `filters`. *)
  type filter_bank = {
    name : string,
    decLo : real vector,
    decHi : real vector,
    recLo : real vector,
    recHi : real vector
  }

  (* Single-level 2-D DWT or SWT subbands `(LL, LH, HL, HH)`. *)
  type dwt2_coeffs = {
    cA : Tensor.f64,
    cH : Tensor.f64,
    cV : Tensor.f64,
    cD : Tensor.f64
  }

  (* Detail triple `(LH, HL, HH)` for one level of `wavedec2` / `waverec2`. *)
  type detail2 = {
    cH : Tensor.f64,
    cV : Tensor.f64,
    cD : Tensor.f64
  }

  (* Opaque 1-D wavelet packet decomposition tree produced by `wpdec`. *)
  type wp_tree

  (* ---- Filter Banks & Level Helpers ---- *)

  (* `filters fam` validates `fam` and returns its exact 4-vector decomposition and reconstruction bank.

     Raises: `FftError.FftError` (`FftError.UnsupportedWavelet`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `Vector.length (#decLo (filters (Db 4))) = 8` *)
  val filters : family -> filter_bank

  (* `filterLength fam` returns the tap count of wavelet `fam`.

     Raises: `FftError.FftError` (`FftError.UnsupportedWavelet` or invalid custom bank error).

     Example: `filterLength (Coif 2) = 12` *)
  val filterLength : family -> int

  (* `dwtMaxLevel {dataLen, wavelet}` returns the maximum useful decomposition level `floor(log2(dataLen / (F - 1)))`.

     Equivalents: `pywt.dwt_max_level`

     Raises: `FftError.FftError` (`FftError.InvalidLength` if `dataLen < 0`, `FftError.UnsupportedWavelet` if `wavelet` is invalid).

     Example: `dwtMaxLevel {dataLen = 100, wavelet = Db 4} = 3` *)
  val dwtMaxLevel : {dataLen : int, wavelet : family} -> int

  (* ---- 1-D Discrete, Multilevel & Stationary Wavelet Transforms ---- *)

  (* `dwt opts x` computes the single-level 1-D DWT along the last axis of `x`, returning `{cA, cD}`.

     Equivalents: `pywt.dwt`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val dwt : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64}

  (* `idwt opts {cA, cD}` reconstructs a 1-D (or batched) tensor from approximation `cA` and detail `cD`.

     Equivalents: `pywt.idwt`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val idwt : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64

  (* `wavedec opts x` computes the multilevel 1-D DWT returning `[cA_n, cD_n, ..., cD_1]`.

     Equivalents: `pywt.wavedec`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val wavedec : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64 list

  (* `waverec opts coeffs` reconstructs a 1-D (or batched) signal from `[cA_n, cD_n, ..., cD_1]`.

     Equivalents: `pywt.waverec`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val waverec : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 list -> Tensor.f64

  (* `upcoef opts coeffs` projects single-branch `Approx` or `Detail` coefficients up `level` synthesis stages.

     Equivalents: `pywt.upcoef`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidArgument`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val upcoef : {part : coeff_part, wavelet : family, level : int, take : int option, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64

  (* `swt opts x` computes the translation-invariant 1-D Stationary Wavelet Transform returning `[(cA_n, cD_n), ..., (cA_1, cD_1)]`.

     Equivalents: `pywt.swt`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val swt : {wavelet : family, level : int option, startLevel : int, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, cD : Tensor.f64} list

  (* `iswt opts coeffs` inverts a 1-D Stationary Wavelet Transform coefficient list via dual-sublattice averaging.

     Equivalents: `pywt.iswt`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val iswt : {wavelet : family, limits : FftError.limits} -> {cA : Tensor.f64, cD : Tensor.f64} list -> Tensor.f64

  (* ---- 1-D Wavelet Packets ---- *)

  (* `wpdec opts x` builds a full binary 1-D wavelet packet tree up to `maxLevel`.

     Equivalents: `pywt.WaveletPacket`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val wpdec : {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits} -> Tensor.f64 -> wp_tree

  (* `wprec tree` reconstructs the full 1-D signal from the leaves of `tree`.

     Raises: `FftError.FftError` (`FftError.LimitExceeded`). *)
  val wprec : wp_tree -> Tensor.f64

  (* `wpLevel tree` returns the maximum decomposition depth of `tree`. *)
  val wpLevel : wp_tree -> int

  (* `wpNode tree path` returns the 1-D coefficient tensor at packet path `path` (composed of `#"a"` and `#"d"`).

     Raises: `FftError.FftError` (`FftError.InvalidArgument`) if `path` is malformed or absent from `tree`. *)
  val wpNode : wp_tree -> string -> Tensor.f64

  (* `wpPaths tree level` lists all valid packet paths at depth `level` in frequency-ordered sequence.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`) if `level < 0` or `level > wpLevel tree`. *)
  val wpPaths : wp_tree -> int -> string list

  (* `wpBestBasis tree entropy` selects the minimum-cost orthogonal packet cover via Coifman-Wickerhauser pruning.

     Raises: `FftError.FftError` (`FftError.InvalidArgument`) on invalid `entropy` parameters. *)
  val wpBestBasis : wp_tree -> entropy_kind -> string list

  (* `wpReconstructFrom tree overrides` reconstructs a 1-D signal after substituting coefficient tensors at paths in `overrides`.

     Raises: `FftError.FftError` (`FftError.InvalidArgument` or `FftError.ShapeMismatch`). *)
  val wpReconstructFrom : wp_tree -> (string * Tensor.f64) list -> Tensor.f64

  (* ---- 2-D Discrete, Multilevel & Stationary Wavelet Transforms ---- *)

  (* `dwt2 opts x` computes the single-level 2-D separable DWT over the last two axes returning `{cA, cH, cV, cD}`.

     Equivalents: `pywt.dwt2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val dwt2 : {wavelet : family, mode : border_mode, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs

  (* `idwt2 opts coeffs` reconstructs a 2-D (or batched) tensor from optional `{cA, cH, cV, cD}` subbands.

     Equivalents: `pywt.idwt2`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val idwt2 : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} -> Tensor.f64

  (* `wavedec2 opts x` computes the multilevel 2-D DWT returning `{cA, details = [lvl_n, ..., lvl_1]}`.

     Equivalents: `pywt.wavedec2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val wavedec2 : {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits} -> Tensor.f64 -> {cA : Tensor.f64, details : detail2 list}

  (* `waverec2 opts coeffs` reconstructs a 2-D (or batched) tensor from `{cA, details}` produced by `wavedec2`.

     Equivalents: `pywt.waverec2`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val waverec2 : {wavelet : family, mode : border_mode, limits : FftError.limits} -> {cA : Tensor.f64, details : detail2 list} -> Tensor.f64

  (* `swt2 opts x` computes the translation-invariant 2-D Stationary Wavelet Transform returning `[lvl_n, ..., lvl_1]`.

     Equivalents: `pywt.swt2`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val swt2 : {wavelet : family, level : int option, startLevel : int, limits : FftError.limits} -> Tensor.f64 -> dwt2_coeffs list

  (* `iswt2 opts coeffs` inverts a 2-D Stationary Wavelet Transform subband list.

     Equivalents: `pywt.iswt2`

     Raises: `FftError.FftError` (`FftError.InvalidArgument`, `FftError.ShapeMismatch`, `FftError.InvalidLength`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val iswt2 : {wavelet : family, limits : FftError.limits} -> dwt2_coeffs list -> Tensor.f64

  (* ---- Thresholding & Shrinkage Denoising ---- *)

  (* `threshold mode t x` applies `Soft` or `Hard` shrinkage with threshold `t >= 0.0` elementwise to `x`.

     Equivalents: `pywt.threshold`

     Raises: `FftError.FftError` (`FftError.InvalidArgument` or `FftError.NonFiniteInput`).

     Example: `Real.abs (Tensor.get (threshold Soft 1.0 (Tensor.fromList TensorDtype.f64 ([3], [~2.5, 0.5, 3.0])), [0]) + 1.5) < 1.0e~12` *)
  val threshold : threshold_mode -> real -> Tensor.f64 -> Tensor.f64

  (* `denoise1d opts x` denoises a 1-D (or batched) signal using wavelet shrinkage under `VisuShrink`, `BayesShrink`, `SureShrink`, or `FixedThreshold`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val denoise1d : {wavelet : family, mode : border_mode, level : int option, rule : threshold_rule, threshMode : threshold_mode, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64

  (* `denoise2d opts x` denoises a 2-D (or batched) image using 2-D wavelet shrinkage under `VisuShrink`, `BayesShrink`, `SureShrink`, or `FixedThreshold`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, `FftError.UnsupportedWavelet`, or `FftError.LimitExceeded`). *)
  val denoise2d : {wavelet : family, mode : border_mode, level : int option, rule : threshold_rule, threshMode : threshold_mode, limits : FftError.limits} -> Tensor.f64 -> Tensor.f64

  (* ---- FFT-Accelerated Continuous Wavelet Transform & Cone of Influence ---- *)

  (* `cwt opts x` computes the FFT-accelerated CWT `[nScales, nSamples]` of 1-D `x`, returning `{coeffs, frequencies, coi}`.

     Equivalents: `pywt.cwt`, `ContinuousWavelets.jl`, Torrence & Compo (1998)

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val cwt : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real, limits : FftError.limits} -> Tensor.f64 -> {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64}

  (* `scaleToFrequency {wavelet, scales, dt}` converts positive CWT `scales` into pseudo-frequencies in Hz for sampling period `dt > 0.0`.

     Equivalents: `pywt.scale2frequency`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `Real.abs (Tensor.get (scaleToFrequency {wavelet = ComplexMorlet {bw = 1.5, centerFreq = 1.0}, scales = Tensor.fromList TensorDtype.f64 ([1], [4.0]), dt = 0.01}, [0]) - 25.0) < 1.0e~12` *)
  val scaleToFrequency : {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real} -> Tensor.f64

  (* `coi {wavelet, n, dt}` computes the Torrence-Compo Cone-of-Influence minimum reliable frequency in Hz at each sample `0 .. n-1`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `Tensor.shape (coi {wavelet = Morlet 6.0, n = 64, dt = 0.01}) = [64]` *)
  val coi : {wavelet : cwt_wavelet, n : int, dt : real} -> Tensor.f64
end
