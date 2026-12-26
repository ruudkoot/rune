(* Window functions (scipy.signal.windows catalog plus Planck-taper, Sine,
   Kaiser-Bessel-Derived, Vorbis, and Custom), Slepian DPSS tapers via
   `Lapack.eigh`, window figures of merit, and COLA/NOLA overlap checks.

   Equivalents: `scipy.signal.windows`, `scipy.signal.check_COLA`,
   `scipy.signal.check_NOLA`, `DSP.jl` `Windows`, `multitaper::dpss`.

   Area: Numerical computing and statistics *)
signature SPECTRAL_WINDOW =
sig
  (* Window symmetry convention controlling DFT-even vs filter-design endpoints. *)
  datatype symmetry =
      Periodic  (* DFT-even periodic window (computes length `n + 1` and drops final sample). *)
    | Symmetric (* Symmetric window including both endpoints (standard for FIR filter design). *)

  (* Catalog of 29 spectral analysis, filter-design, and MDCT window functions. *)
  datatype window_kind =
      Boxcar                                            (* Rectangular (uniform) window `w[n] = 1`. *)
    | Triangular                                        (* Triangular window with non-zero endpoints. *)
    | Bartlett                                          (* Triangular window with zero endpoints. *)
    | Hann                                              (* Raised cosine Hann window (`0.5 - 0.5 cos(...)`). *)
    | Povey                                             (* Kaldi Povey window (`(0.5 - 0.5 cos(...))^0.85`). *)
    | Hamming                                           (* Raised cosine Hamming window (`0.54 - 0.46 cos(...)`). *)
    | Blackman                                          (* 3-term Blackman cosine-sum window. *)
    | BlackmanHarris                                    (* Minimum 4-term Blackman-Harris window. *)
    | Nuttall                                           (* Minimum 4-term Nuttall4c Blackman-Harris window. *)
    | FlatTop                                           (* 5-term maximally flat-top amplitude-calibration window. *)
    | BartlettHann                                      (* Modified Bartlett-Hann hybrid window. *)
    | Bohman                                            (* Convolution of two half-duration cosine lobes. *)
    | Parzen                                            (* Piecewise-cubic B-spline Parzen window. *)
    | Cosine                                            (* Half-cycle sine/cosine window `sin(pi * (n + 0.5) / M)`. *)
    | Tukey of real                                     (* Tapered cosine window with cosine fraction `alpha` in `[0, 1]`. *)
    | Kaiser of real                                    (* Kaiser-Bessel window with shape parameter `beta`. *)
    | Gaussian of real                                  (* Gaussian window with standard deviation `std > 0`. *)
    | GeneralGaussian of {p : real, sigma : real}       (* Generalized Gaussian `exp(-0.5 * |n / sigma|^(2*p))`. *)
    | GeneralHamming of real                            (* Generalized Hamming `alpha - (1 - alpha) cos(...)`. *)
    | GeneralCosine of real list                        (* Weighted sum of cosines `sum a_k cos(k * x)`. *)
    | DolphChebyshev of real                            (* Equiripple Dolph-Chebyshev window with `at` dB attenuation. *)
    | Lanczos                                           (* Lanczos `sinc` window `sincPi(2*n/(M-1) - 1)`. *)
    | Exponential of {center : real option, tau : real} (* Exponential (Poisson) window `exp(-|n - center| / tau)`. *)
    | Taylor of {nbar : int, sll : real, norm : bool}   (* Taylor radar taper with `nbar` nearly constant sidelobes at `-sll` dB. *)
    | PlancksTaper of real                              (* Smooth C-infinity Planck-taper window with taper fraction `eps` in `[0, 0.5]`. *)
    | Sine                                              (* Princen-Bradley MDCT sine window `sin(pi * (n + 0.5) / M)`. *)
    | Kbd of real                                       (* Princen-Bradley Kaiser-Bessel-Derived window for even lengths (`Symmetric`). *)
    | Vorbis                                            (* Princen-Bradley Vorbis MDCT window `sin(pi/2 * sin^2(pi*(n+0.5)/M))`. *)
    | Custom of Tensor.f64                              (* User-supplied 1-D window tensor validated against length `n`. *)

  (* `window (kind, n, sym)` generates a 1-D `Tensor.f64` window of length `n` using `FftError.defaultLimits`.

     Equivalents: `scipy.signal.windows.get_window`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (window (Hann, 8, Periodic)) = [8]` *)
  val window : window_kind * int * symmetry -> Tensor.f64

  (* `windowWithLimits limits (kind, n, sym)` generates a 1-D `Tensor.f64` window enforcing resource bounds `limits`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val windowWithLimits : FftError.limits -> window_kind * int * symmetry -> Tensor.f64

  (* `dpss {n, nw, kmax, sym}` computes `kmax` Slepian DPSS tapers of shape `[kmax, n]` and concentration ratios `[kmax]`.

     Equivalents: `scipy.signal.windows.dpss`, `multitaper::dpss`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`).

     Example: `Tensor.shape (#tapers (dpss {n = 16, nw = 2.5, kmax = 4, sym = Symmetric})) = [4, 16]` *)
  val dpss : {n : int, nw : real, kmax : int, sym : symmetry} -> {tapers : Tensor.f64, ratios : Tensor.f64}

  (* `dpssWithLimits limits {n, nw, kmax, sym}` computes Slepian tapers and concentration ratios while enforcing `limits`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.NonFiniteInput`, or `FftError.LimitExceeded`). *)
  val dpssWithLimits : FftError.limits -> {n : int, nw : real, kmax : int, sym : symmetry} -> {tapers : Tensor.f64, ratios : Tensor.f64}

  (* `coherentGain w` returns the normalized coherent DC gain `(1 / N) * sum_n w[n]` of 1-D window `w`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.NonFiniteInput`).

     Example: `Real.abs (coherentGain (window (Hann, 16, Periodic)) - 0.5) < 1.0e~14` *)
  val coherentGain : Tensor.f64 -> real

  (* `enbw w` returns the Equivalent Noise Bandwidth in DFT bins `N * sum_n w[n]^2 / (sum_n w[n])^2`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `Real.abs (enbw (window (Hann, 16, Periodic)) - 1.5) < 1.0e~14` *)
  val enbw : Tensor.f64 -> real

  (* `processingGain w` returns the DFT processing gain in decibels `10 * log10 ((sum_n w[n])^2 / sum_n w[n]^2)`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `Real.abs (processingGain (window (Boxcar, 100, Periodic)) - 20.0) < 1.0e~13` *)
  val processingGain : Tensor.f64 -> real

  (* `scallopingLoss w` returns the worst-case half-bin scalloping loss in decibels `-20 * log10(|sum_n w[n] * exp(-i*pi*n/N)| / |sum_n w[n]|)`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.NonFiniteInput`).

     Example: `scallopingLoss (window (Boxcar, 64, Periodic)) > 3.9` *)
  val scallopingLoss : Tensor.f64 -> real

  (* `checkCola {window, nperseg, noverlap, tol}` tests whether `window` satisfies the Constant OverLap-Add (COLA) constraint within `tol`.

     Equivalents: `scipy.signal.check_COLA`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `checkCola {window = window (Hann, 64, Periodic), nperseg = 64, noverlap = 32, tol = 1.0e~10}` *)
  val checkCola : {window : Tensor.f64, nperseg : int, noverlap : int, tol : real} -> bool

  (* `checkNola {window, nperseg, noverlap, tol}` tests whether `window` satisfies the Nonzero OverLap-Add (NOLA) constraint above `tol`.

     Equivalents: `scipy.signal.check_NOLA`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, `FftError.InvalidShape`, `FftError.ShapeMismatch`, or `FftError.NonFiniteInput`).

     Example: `checkNola {window = window (Hann, 64, Symmetric), nperseg = 64, noverlap = 32, tol = 1.0e~10}` *)
  val checkNola : {window : Tensor.f64, nperseg : int, noverlap : int, tol : real} -> bool
end
