(* Stochastic simulation (`G05`): `RandomEngine`- and `Qmc`-backed univariate,
   multivariate, and copula samplers; exact dyadic Brownian bridge and
   correlated GBM/OU/CIR SDE simulators; Dietrich-Newsam / Wood-Chan 1D & 2D
   circulant-embedding stationary Gaussian random fields and fractional Brownian
   motion over `Fft`; and ARMA/VARMA/GARCH path generators.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G05` (`g05k*`, `g05p*`, `g05q*`, `g05r*`-`t*`,
   `g05xa`-`xe`, `g05y*`, `g05zm`-`zt`); Dietrich & Newsam (1997); Wood & Chan
   (1994); Glasserman (2004). *)
signature STATS_SIM =
sig
  (* Stationary isotropic covariance kernel for 1D and 2D Gaussian random fields. *)
  datatype cov_kernel =
      KernelSqExp of {lengthScale : real, variance : real}          (* Squared-exponential (Gaussian) kernel `variance * exp(-r^2 / (2 * l^2))`. *)
    | KernelExp of {lengthScale : real, variance : real}            (* Exponential (Ornstein-Uhlenbeck) kernel `variance * exp(-r / l)`. *)
    | KernelMatern of {nu : real, lengthScale : real, variance : real} (* Matern kernel of smoothness `nu > 0`. *)
    | KernelPowerLaw of {alpha : real, scale : real, variance : real}  (* Generalized Cauchy / power-law kernel `variance * (1 + (r / s)^2)^(-alpha / 2)`. *)
    | KernelCustom of real -> real                                  (* User-supplied positive-definite stationary covariance function `gamma(r)` for `r >= 0`. *)

  (* Output of 1D or 2D circulant-embedding Gaussian random field simulation. *)
  type grf_result = {
    samples : Tensor.f64,
    embeddingSize : int list,
    minEigenvalue : real,
    exactEmbedding : bool,
    engine : RandomEngine.state
  }

  (* ---- `RandomEngine` & `Qmc` Distribution and Copula Samplers (`G05Q*`, `G05R*`-`T*`) ---- *)

  (* `sampleDist d eng` draws one variate from continuous distribution `d` using immutable `RandomEngine.state`.

     Raises: `StatsError.Error` on invalid distribution parameters. *)
  val sampleDist : Dist.t -> RandomEngine.state -> real * RandomEngine.state

  (* `sampleDistN d (n, eng)` draws `n` variates from `d` using `eng`.

     Raises: `StatsError.Error` on invalid `d`, `n < 0`, or `n` exceeding limits. *)
  val sampleDistN : Dist.t -> int * RandomEngine.state -> RealVector.vector * RandomEngine.state

  (* `sampleDistQmc d (n, qmc)` draws `n` quasi-random variates from `d` via inverse CDF over the first coordinate of `qmc`.

     Raises: `StatsError.Error` on invalid `d`, `n < 0`, or `n` exceeding limits. *)
  val sampleDistQmc : Dist.t -> int * Qmc.state -> RealVector.vector * Qmc.state

  (* `sampleDiscrete d eng` draws one variate from discrete distribution `d` using `eng`.

     Raises: `StatsError.Error` on invalid distribution parameters. *)
  val sampleDiscrete : Dist.discrete_t -> RandomEngine.state -> int * RandomEngine.state

  (* `sampleDiscreteN d (n, eng)` draws `n` variates from discrete distribution `d` using `eng`.

     Raises: `StatsError.Error` on invalid `d`, `n < 0`, or `n` exceeding limits. *)
  val sampleDiscreteN : Dist.discrete_t -> int * RandomEngine.state -> int vector * RandomEngine.state

  (* `sampleMvNormal {mean, cov, n, engine}` draws `[n, d]` samples from `N(mean, cov)` using `engine`.

     Raises: `StatsError.Error` on shape mismatch, non-SPD `cov`, invalid `n`, or limit violation.

     Equivalents: NAG `g05rz`. *)
  val sampleMvNormal : {
    mean : Tensor.f64,
    cov : Tensor.f64,
    n : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* `sampleMvNormalQmc {mean, cov, n, qmc}` draws `[n, d]` quasi-random normal vectors from `N(mean, cov)` using `qmc` (dim `d`).

     Raises: `StatsError.Error` on dimension mismatch, non-SPD `cov`, invalid `n`, or limit violation.

     Equivalents: NAG `g05yj`. *)
  val sampleMvNormalQmc : {
    mean : Tensor.f64,
    cov : Tensor.f64,
    n : int,
    qmc : Qmc.state
  } -> Tensor.f64 * Qmc.state

  (* `sampleMvStudentT {df, mean, scale, n, engine}` draws `[n, d]` samples from multivariate Student-t `(df, mean, scale)`.

     Raises: `StatsError.Error` on `df <= 0`, shape mismatch, non-SPD `scale`, or invalid `n`.

     Equivalents: NAG `g05ry`. *)
  val sampleMvStudentT : {
    df : real,
    mean : Tensor.f64,
    scale : Tensor.f64,
    n : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* `sampleCopula {copula, n, engine}` draws `[n, d]` uniform-marginal vectors from parametric `copula` using `engine`.

     Raises: `StatsError.Error` on invalid `copula`, `n < 0`, or limit violation.

     Equivalents: NAG `g05rc`, `g05rd`, `g05q*`. *)
  val sampleCopula : {
    copula : StatsDist.copula_t,
    n : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* `sampleCopulaQmc {copula, n, qmc}` draws `[n, d]` quasi-random vectors from `copula` using `qmc` (dim `d`).

     Raises: `StatsError.Error` on invalid `copula`, dimension mismatch, `n < 0`, or limit violation. *)
  val sampleCopulaQmc : {
    copula : StatsDist.copula_t,
    n : int,
    qmc : Qmc.state
  } -> Tensor.f64 * Qmc.state

  (* ---- Dyadic Brownian Bridge & Correlated SDEs (`G05XA`-`G05XE`) ---- *)

  (* `brownianBridge {times, startVal, endVal, sigma, zDraws}` constructs an exact dyadic-bisection Brownian bridge path on `times`.

     Requires `length zDraws = length times - 2` standard normals ordered by BFS dyadic bisection for QMC variance reduction.

     Raises: `StatsError.Error` on non-increasing `times`, length mismatch, `sigma < 0`, or non-finite inputs.

     Equivalents: NAG `g05xa`, `g05xb`, `g05xc`, `g05xd`, `g05xe`. *)
  val brownianBridge : {
    times : RealVector.vector,
    startVal : real,
    endVal : real,
    sigma : real,
    zDraws : RealVector.vector
  } -> RealVector.vector

  (* `brownianBridgePaths {times, startVal, endVal, sigma, nPaths, engine}` simulates `[nPaths, m]` exact Brownian bridge paths using `engine`.

     Raises: `StatsError.Error` on invalid `times`, `sigma < 0`, or invalid `nPaths`. *)
  val brownianBridgePaths : {
    times : RealVector.vector,
    startVal : real,
    endVal : real,
    sigma : real,
    nPaths : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* `simulateGbm spec` simulates `[nPaths, nSteps + 1, d]` exact correlated Geometric Brownian Motion paths.

     Raises: `StatsError.Error` on shape mismatch, non-PSD `corr`, non-positive `s0`/`dt`, negative `vol`, or limit violation. *)
  val simulateGbm : {
    limits : StatsLimits.t,
    s0 : RealVector.vector,
    drift : RealVector.vector,
    vol : RealVector.vector,
    corr : Tensor.f64,
    dt : real,
    nSteps : int,
    nPaths : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* `simulateOu spec` simulates `[nPaths, nSteps + 1]` exact discrete-time Ornstein-Uhlenbeck paths `dX = kappa * (theta - X) dt + sigma dW`.

     Raises: `StatsError.Error` on `kappa <= 0`, `sigma < 0`, `dt <= 0`, invalid dimensions, or limit violation. *)
  val simulateOu : {
    limits : StatsLimits.t,
    x0 : real,
    theta : real,
    kappa : real,
    sigma : real,
    dt : real,
    nSteps : int,
    nPaths : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* `simulateCir spec` simulates `[nPaths, nSteps + 1]` exact noncentral-chi-square Cox-Ingersoll-Ross paths `dX = kappa * (theta - X) dt + sigma sqrt(X) dW`.

     Raises: `StatsError.Error` on negative `x0`/`theta`, `kappa <= 0`, `sigma < 0`, `dt <= 0`, or limit violation. *)
  val simulateCir : {
    limits : StatsLimits.t,
    x0 : real,
    theta : real,
    kappa : real,
    sigma : real,
    dt : real,
    nSteps : int,
    nPaths : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* ---- Circulant-Embedding 1D/2D Gaussian Random Fields & fBm (`G05ZM`-`G05ZT`) ---- *)

  (* `circulantEmbed1d spec` generates `[nSamples, n]` exact stationary 1D Gaussian random fields via Dietrich-Newsam / Wood-Chan FFT circulant embedding.

     Raises: `StatsError.Error` on invalid grid/kernel parameters or limit violation.

     Equivalents: NAG `g05zm`, `g05zn`, `g05zp`; Dietrich & Newsam (1997). *)
  val circulantEmbed1d : {
    limits : StatsLimits.t,
    n : int,
    dx : real,
    kernel : cov_kernel,
    nSamples : int,
    maxPadFactor : int,
    engine : RandomEngine.state
  } -> grf_result

  (* `circulantEmbed2d spec` generates `[nSamples, nx, ny]` exact stationary 2D Gaussian random fields via 2D BCCB FFT circulant embedding.

     Raises: `StatsError.Error` on invalid grid/kernel parameters or limit violation.

     Equivalents: NAG `g05zq`, `g05zr`, `g05zs`; Wood & Chan (1994). *)
  val circulantEmbed2d : {
    limits : StatsLimits.t,
    nx : int,
    ny : int,
    dx : real,
    dy : real,
    kernel : cov_kernel,
    nSamples : int,
    maxPadFactor : int,
    engine : RandomEngine.state
  } -> grf_result

  (* `simulateFbm spec` generates `[nPaths, n + 1]` exact fractional Brownian motion paths with Hurst exponent `hurst in (0, 1)` via Davies-Harte circulant embedding.

     Raises: `StatsError.Error` on `hurst` outside `(0, 1)`, `horizon <= 0`, invalid `n`/`nPaths`, or limit violation.

     Equivalents: NAG `g05zm`/`g05zn` (fBm); Davies & Harte (1987). *)
  val simulateFbm : {
    limits : StatsLimits.t,
    n : int,
    hurst : real,
    horizon : real,
    nPaths : int,
    engine : RandomEngine.state
  } -> Tensor.f64 * RandomEngine.state

  (* ---- ARMA, VARMA & GARCH Path Simulators (`G05P*`) ---- *)

  (* `simulateArma spec` simulates a length-`n` stationary `ARMA(p, q)` series after `burnIn` steps using `engine`.

     Raises: `StatsError.Error` on invalid `n`/`burnIn`/`sigma` or non-finite parameters.

     Equivalents: NAG `g05ph`, `g05pj`. *)
  val simulateArma : {
    n : int,
    burnIn : int,
    mu : real,
    ar : RealVector.vector,
    ma : RealVector.vector,
    sigma : real,
    engine : RandomEngine.state
  } -> {y : Tensor.f64, innovations : Tensor.f64, engine : RandomEngine.state}

  (* `simulateVarma spec` simulates an `[n, k]` multivariate `VARMA(p, q)` trajectory with AR tensor `[p, k, k]`, MA tensor `[q, k, k]`, and SPD `cov [k, k]`.

     Raises: `StatsError.Error` on shape mismatch, non-SPD `cov`, invalid `n`/`burnIn`, or non-finite inputs.

     Equivalents: NAG `g05pm`. *)
  val simulateVarma : {
    limits : StatsLimits.t,
    n : int,
    burnIn : int,
    mu : RealVector.vector,
    ar : Tensor.f64 option,
    ma : Tensor.f64 option,
    cov : Tensor.f64,
    engine : RandomEngine.state
  } -> {y : Tensor.f64, innovations : Tensor.f64, engine : RandomEngine.state}

  (* `simulateGarch spec` simulates a length-`n` GARCH / GJR-GARCH return series and conditional volatilities `sigma_t`.

     Raises: `StatsError.Error` on invalid `n`/`burnIn`/`omega`, negative weights, or non-stationary persistence `>= 1`.

     Equivalents: NAG `g05pd`, `g05pe`, `g05pf`. *)
  val simulateGarch : {
    n : int,
    burnIn : int,
    mu : real,
    omega : real,
    alpha : RealVector.vector,
    beta : RealVector.vector,
    gamma : RealVector.vector option,
    engine : RandomEngine.state
  } -> {y : Tensor.f64, sigma : Tensor.f64, engine : RandomEngine.state}
end
