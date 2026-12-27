(* Generalized harmonic transforms: Chirp-Z Transform (`czt`, `cztPlan`,
   `zoomFft`), Discrete Hartley Transform (`dht`, `idht`, `dht2`, `dhtn`),
   Fast Walsh-Hadamard Transform (`fwht`, `ifwht`, `fwhtI64`, `fwhtIntInf`),
   and Hamilton's FFTLog Fast Hankel Transform (`fhtLog`, `ifhtLog`,
   `fhtOffset`).

   Equivalents: `scipy.signal.CZT`, `scipy.signal.zoom_fft`,
   `scipy.signal.czt_points`, FFTW `FFTW_DHT`, `sympy.fwht`, `sympy.ifwht`,
   `scipy.fft.fht`, `scipy.fft.ifht`, and `scipy.fft.fhtoffset`.

   Area: Numerical computing and statistics *)
signature HARMONIC =
sig
  (* Walsh-Hadamard basis row ordering for power-of-two transforms. *)
  datatype fwht_order =
      Natural  (* Sylvester/Hadamard natural order (`H_1 = [1]`, `H_{2k} = [[H_k, H_k], [H_k, -H_k]]`). *)
    | Sequency (* Walsh sequency order with rows sorted by increasing sign-change count `0 .. n - 1`. *)
    | Dyadic   (* Paley dyadic order obtained by bit-reversing natural-order indices. *)

  (* Opaque reusable plan for 1-D Chirp-Z Transforms over fixed length `n`, output count `m`, and spiral `(a, w)`. *)
  type czt_plan

  (* Options for Chirp-Z Transform `czt` and `cztF64`. *)
  type czt_opts = {
    m : int option,
    w : Complex.t option,
    a : Complex.t,
    axis : int,
    limits : FftError.limits
  }

  (* Options for `zoomFft` and `zoomFftF64` evaluating the DFT on `[f1, f2]` at sampling rate `fs`. *)
  type zoom_opts = {
    f1 : real,
    f2 : real,
    m : int option,
    fs : real,
    endpoint : bool,
    axis : int,
    limits : FftError.limits
  }

  (* Options for Hamilton's FFTLog Fast Hankel Transform `fhtLog` and `ifhtLog`. *)
  type fht_opts = {
    dln : real,
    mu : real,
    offset : real,
    bias : real,
    axis : int,
    limits : FftError.limits
  }

  (* Default Chirp-Z Transform options (`m = NONE`, `w = NONE`, `a = 1 + 0i`, `axis = ~1`, `limits = FftError.defaultLimits`).

     Example: `#axis defaultCztOpts = ~1` *)
  val defaultCztOpts : czt_opts

  (* Default Zoom-FFT options (`f1 = 0.0`, `f2 = 2.0`, `m = NONE`, `fs = 2.0`, `endpoint = false`, `axis = ~1`, `limits = FftError.defaultLimits`).

     Example: `Real.== (#fs defaultZoomOpts, 2.0)` *)
  val defaultZoomOpts : zoom_opts

  (* `defaultFhtOpts {dln, mu}` constructs FFTLog options with `offset = 0.0`, `bias = 0.0`, `axis = ~1`, and `FftError.defaultLimits`.

     Example: `Real.== (#bias (defaultFhtOpts {dln = 0.1, mu = 0.0}), 0.0)` *)
  val defaultFhtOpts : {dln : real, mu : real} -> fht_opts

  (* ---- Chirp-Z Transform & Zoom FFT ---- *)

  (* `cztPlan cfg` precomputes a reusable Bluestein Chirp-Z Transform plan for length `n`, output count `m`, and spiral `(a, w)`.

     Equivalents: `scipy.signal.CZT`

     Raises: `FftError.FftError` (`FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val cztPlan : {
    n : int,
    m : int option,
    w : Complex.t option,
    a : Complex.t,
    limits : FftError.limits
  } -> czt_plan

  (* `cztPlanInfo plan` returns the input length `n`, output length `m`, padded Bluestein `fftLen`, starting point `a`, and step `w`. *)
  val cztPlanInfo : czt_plan -> {
    n : int,
    m : int,
    fftLen : int,
    a : Complex.t,
    w : Complex.t
  }

  (* `execCztPlan plan {axis} x` applies precomputed `plan` along `axis` of complex tensor `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, or `FftError.ShapeMismatch`). *)
  val execCztPlan : czt_plan -> {axis : int} -> Tensor.c128 -> Tensor.c128

  (* `execCztPlanF64 plan {axis} x` applies precomputed `plan` along `axis` of real tensor `x`, returning `Tensor.c128`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, or `FftError.ShapeMismatch`). *)
  val execCztPlanF64 : czt_plan -> {axis : int} -> Tensor.f64 -> Tensor.c128

  (* `czt opts x` computes the Chirp-Z Transform `X_k = sum_{n=0}^{N-1} x_n * a^(-n) * w^(n*k)` along `axis` of `x`.

     Equivalents: `scipy.signal.czt`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val czt : czt_opts -> Tensor.c128 -> Tensor.c128

  (* `cztF64 opts x` computes the Chirp-Z Transform along `axis` of real tensor `x`, returning `Tensor.c128`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val cztF64 : czt_opts -> Tensor.f64 -> Tensor.c128

  (* `cztPoints {m, w, a}` returns the `m` Z-plane evaluation points `a * w^(-k)` (or unit-circle roots when `w = NONE`).

     Equivalents: `scipy.signal.czt_points`

     Raises: `FftError.FftError` (`FftError.InvalidLength` or `FftError.InvalidArgument`).

     Example: `Tensor.shape (cztPoints {m = 8, w = NONE, a = Complex.one}) = [8]` *)
  val cztPoints : {m : int, w : Complex.t option, a : Complex.t} -> Tensor.c128

  (* `zoomFft opts x` computes the partial DFT of `x` on the frequency band `[f1, f2]` at sampling rate `fs`.

     Equivalents: `scipy.signal.zoom_fft`, `scipy.signal.ZoomFFT`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val zoomFft : zoom_opts -> Tensor.c128 -> Tensor.c128

  (* `zoomFftF64 opts x` computes the partial DFT of real tensor `x` on `[f1, f2]` at sampling rate `fs`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val zoomFftF64 : zoom_opts -> Tensor.f64 -> Tensor.c128

  (* `zoomFftPoints {f1, f2, m, fs, endpoint}` returns the `m` unit-circle points `exp(2*pi*i * f_k / fs)` sampled by `zoomFft`.

     Raises: `FftError.FftError` (`FftError.InvalidLength` or `FftError.InvalidArgument`).

     Example: `Tensor.shape (zoomFftPoints {f1 = 0.0, f2 = 2.0, m = 8, fs = 2.0, endpoint = false}) = [8]` *)
  val zoomFftPoints : {f1 : real, f2 : real, m : int, fs : real, endpoint : bool} -> Tensor.c128

  (* ---- Discrete Hartley Transform ---- *)

  (* `dht x` computes the 1-D unnormalized Discrete Hartley Transform `Re(X_k) - Im(X_k)` along the last axis of `x`.

     Equivalents: FFTW `FFTW_DHT`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dht : Tensor.f64 -> Tensor.f64

  (* `idht x` computes the 1-D inverse Discrete Hartley Transform (`dht(x) / n`) along the last axis of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idht : Tensor.f64 -> Tensor.f64

  (* `dhtOpts opts x` computes the 1-D forward Discrete Hartley Transform of `x` with `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dhtOpts : Fft.opts1d -> Tensor.f64 -> Tensor.f64

  (* `idhtOpts opts x` computes the 1-D inverse Discrete Hartley Transform of `x` with `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idhtOpts : Fft.opts1d -> Tensor.f64 -> Tensor.f64

  (* `dht2 x` computes the 2-D separable forward Discrete Hartley Transform over the last two axes of `x`.

     Equivalents: FFTW 2-D `FFTW_DHT`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val dht2 : Tensor.f64 -> Tensor.f64

  (* `idht2 x` computes the 2-D separable inverse Discrete Hartley Transform over the last two axes of `x`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val idht2 : Tensor.f64 -> Tensor.f64

  (* `dhtn opts x` computes the N-D separable forward Discrete Hartley Transform of `x` with `opts`.

     Equivalents: FFTW N-D `FFTW_DHT`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val dhtn : Fft.optsNd -> Tensor.f64 -> Tensor.f64

  (* `idhtn opts x` computes the N-D separable inverse Discrete Hartley Transform of `x` with `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.ShapeMismatch`, or `FftError.LimitExceeded`). *)
  val idhtn : Fft.optsNd -> Tensor.f64 -> Tensor.f64

  (* ---- Fast Walsh-Hadamard Transform ---- *)

  (* `fwht order x` computes the 1-D unnormalized Fast Walsh-Hadamard Transform along the last power-of-two axis of `x`.

     Equivalents: `sympy.fwht` (for `Natural` order)

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fwht : fwht_order -> Tensor.f64 -> Tensor.f64

  (* `ifwht order x` computes the 1-D inverse Fast Walsh-Hadamard Transform (`H^T / n`) along the last power-of-two axis of `x`.

     Equivalents: `sympy.ifwht` (for `Natural` order)

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifwht : fwht_order -> Tensor.f64 -> Tensor.f64

  (* `fwhtOpts order opts x` computes the 1-D forward Fast Walsh-Hadamard Transform of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val fwhtOpts : fwht_order -> Fft.opts1d -> Tensor.f64 -> Tensor.f64

  (* `ifwhtOpts order opts x` computes the 1-D inverse Fast Walsh-Hadamard Transform of `x` using options `opts`.

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, or `FftError.LimitExceeded`). *)
  val ifwhtOpts : fwht_order -> Fft.opts1d -> Tensor.f64 -> Tensor.f64

  (* `fwhtI64 order v` computes the exact unnormalized 64-bit integer Walsh-Hadamard Transform of power-of-two vector `v`.

     Raises: `FftError.FftError` (`FftError.InvalidLength` if `Vector.length v` is not a positive power of two, or `FftError.LimitExceeded`).

     Example: `fwhtI64 Natural (Vector.fromList [1, 2, 3, 4]) = Vector.fromList [10, ~2, ~4, 0]` *)
  val fwhtI64 : fwht_order -> Int64.int vector -> Int64.int vector

  (* `fwhtIntInf order v` computes the exact arbitrary-precision integer Walsh-Hadamard Transform of power-of-two vector `v`.

     Equivalents: `sympy.fwht` (for `Natural` order)

     Raises: `FftError.FftError` (`FftError.InvalidLength` if `Vector.length v` is not a positive power of two, or `FftError.LimitExceeded`).

     Example: `fwhtIntInf Natural (Vector.fromList [IntInf.fromInt 1, IntInf.fromInt 2]) = Vector.fromList [IntInf.fromInt 3, IntInf.fromInt ~1]` *)
  val fwhtIntInf : fwht_order -> IntInf.int vector -> IntInf.int vector

  (* ---- Hamilton FFTLog Fast Hankel Transform ---- *)

  (* `fhtLog opts a` computes Hamilton's FFTLog discrete Hankel transform of `a` along `axis`.

     Equivalents: `scipy.fft.fht`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val fhtLog : fht_opts -> Tensor.f64 -> Tensor.f64

  (* `ifhtLog opts A` computes the inverse FFTLog discrete Hankel transform of `A` along `axis`.

     Equivalents: `scipy.fft.ifht`

     Raises: `FftError.FftError` (`FftError.InvalidShape`, `FftError.InvalidAxis`, `FftError.InvalidLength`, `FftError.InvalidArgument`, or `FftError.LimitExceeded`). *)
  val ifhtLog : fht_opts -> Tensor.f64 -> Tensor.f64

  (* `fhtOffset {dln, mu, initial, bias}` returns the low-ringing logarithmic offset closest to `initial`.

     Equivalents: `scipy.fft.fhtoffset`

     Raises: `FftError.FftError` (`FftError.InvalidArgument` if `dln <= 0.0` or any parameter is non-finite).

     Example: `Real.abs (fhtOffset {dln = 0.1, mu = 0.0, initial = 0.0, bias = 0.0}) < 0.05` *)
  val fhtOffset : {dln : real, mu : real, initial : real, bias : real} -> real
end
