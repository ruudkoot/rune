(* Differentiable scalar total log-probability functions over `Autograd.f64`
   for univariate, discrete-observation, and multivariate distributions.

   Area: Numerical computing and statistics *)
signature LOG_PROB =
sig
  (* ---- Univariate Continuous Log-Densities ---- *)

  (* `normal {mu, sigma} x` evaluates total normal log-density at `x`.

     Raises: `StatsError.Error` on non-finite inputs, `sigma <= 0`, or shape mismatch.

     Example: `Real.abs (Tensor.item (Autograd.primal (normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 0.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (Autograd.const (Tensor.scalar TensorDtype.f64 0.0)))) + 0.5 * Math.ln (2.0 * Math.pi)) < 1.0e~14` *)
  val normal : {mu : Autograd.f64, sigma : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `studentT {df, loc, scale} x` evaluates total Student's t log-density at `x`.

     Raises: `StatsError.Error` on non-finite inputs, `df <= 0`, `scale <= 0`, or shape mismatch. *)
  val studentT : {df : Autograd.f64, loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `halfNormal {sigma} x` evaluates total half-normal log-density at `x >= 0`.

     Raises: `StatsError.Error` on non-finite inputs, `sigma <= 0`, or `x < 0`. *)
  val halfNormal : {sigma : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `halfCauchy {scale} x` evaluates total half-Cauchy log-density at `x >= 0`.

     Raises: `StatsError.Error` on non-finite inputs, `scale <= 0`, or `x < 0`. *)
  val halfCauchy : {scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `halfStudentT {df, scale} x` evaluates total half-Student's t log-density at `x >= 0`.

     Raises: `StatsError.Error` on non-finite inputs, `df <= 0`, `scale <= 0`, or `x < 0`. *)
  val halfStudentT : {df : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `exponential {rate} x` evaluates total exponential log-density at `x >= 0`.

     Raises: `StatsError.Error` on non-finite inputs, `rate <= 0`, or `x < 0`. *)
  val exponential : {rate : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `gamma {shape, rate} x` evaluates total gamma log-density at `x > 0`.

     Raises: `StatsError.Error` on non-finite inputs, `shape <= 0`, `rate <= 0`, or `x <= 0`. *)
  val gamma : {shape : Autograd.f64, rate : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `invGamma {shape, scale} x` evaluates total inverse-gamma log-density at `x > 0`.

     Raises: `StatsError.Error` on non-finite inputs, `shape <= 0`, `scale <= 0`, or `x <= 0`. *)
  val invGamma : {shape : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `beta {alpha, beta} x` evaluates total beta log-density at `x in (0, 1)`.

     Raises: `StatsError.Error` on non-finite inputs, `alpha <= 0`, `beta <= 0`, or `x` outside `(0, 1)`. *)
  val beta : {alpha : Autograd.f64, beta : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `logNormal {muLog, sigmaLog} x` evaluates total log-normal log-density at `x > 0`.

     Raises: `StatsError.Error` on non-finite inputs, `sigmaLog <= 0`, or `x <= 0`. *)
  val logNormal : {muLog : Autograd.f64, sigmaLog : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `weibull {shape, scale} x` evaluates total Weibull log-density at `x > 0`.

     Raises: `StatsError.Error` on non-finite inputs, `shape <= 0`, `scale <= 0`, or `x <= 0`. *)
  val weibull : {shape : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `laplace {loc, scale} x` evaluates total Laplace log-density at `x`.

     Raises: `StatsError.Error` on non-finite inputs, `scale <= 0`, or shape mismatch. *)
  val laplace : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `cauchy {loc, scale} x` evaluates total Cauchy log-density at `x`.

     Raises: `StatsError.Error` on non-finite inputs, `scale <= 0`, or shape mismatch. *)
  val cauchy : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `logistic {loc, scale} x` evaluates total logistic log-density at `x`.

     Raises: `StatsError.Error` on non-finite inputs, `scale <= 0`, or shape mismatch. *)
  val logistic : {loc : Autograd.f64, scale : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* ---- Discrete-Observation Log-Probabilities ---- *)

  (* `bernoulliLogit {logits} y` evaluates total Bernoulli log-PMF for `{0, 1}` targets `y`.

     Raises: `StatsError.Error` on non-finite inputs, targets outside `{0, 1}`, or shape mismatch. *)
  val bernoulliLogit : {logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64

  (* `binomialLogit {trials, logits} k` evaluates total Binomial log-PMF for counts `k`.

     Raises: `StatsError.Error` on non-finite inputs, invalid `trials`/`k`, or shape mismatch. *)
  val binomialLogit : {trials : Tensor.f64, logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64

  (* `poissonLog {logRate} k` evaluates total Poisson log-PMF for counts `k >= 0`.

     Raises: `StatsError.Error` on non-finite inputs, invalid counts `k`, or shape mismatch. *)
  val poissonLog : {logRate : Autograd.f64} -> Tensor.f64 -> Autograd.f64

  (* `negBinLog {logMu, alpha} k` evaluates total negative binomial log-PMF for counts `k >= 0`.

     Uses mean `exp(logMu)` and Gamma-Poisson concentration `alpha > 0` (`Var = mu + mu^2 / alpha`).

     Raises: `StatsError.Error` on non-finite inputs, `alpha <= 0`, invalid `k`, or shape mismatch. *)
  val negBinLog : {logMu : Autograd.f64, alpha : Autograd.f64} -> Tensor.f64 -> Autograd.f64

  (* `categoricalLogit {logits} k` evaluates total categorical log-PMF for indices `k`.

     Raises: `StatsError.Error` on non-finite inputs, out-of-range indices `k`, or shape mismatch. *)
  val categoricalLogit : {logits : Autograd.f64} -> Tensor.i64 -> Autograd.f64

  (* ---- Multivariate & Matrix Log-Densities ---- *)

  (* `mvNormalCholesky {mean, chol} x` evaluates total multivariate normal log-density.

     `chol` is `[d, d]` lower-triangular with positive diagonal; `x` is `[d]` or `[n, d]`.

     Raises: `StatsError.Error` on invalid Cholesky factor, non-finite inputs, or shape mismatch. *)
  val mvNormalCholesky : {mean : Autograd.f64, chol : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `mvStudentTCholesky {df, mean, chol} x` evaluates total multivariate Student's t log-density.

     Raises: `StatsError.Error` on `df <= 0`, invalid Cholesky factor, non-finite inputs, or shape mismatch. *)
  val mvStudentTCholesky : {df : Autograd.f64, mean : Autograd.f64, chol : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `dirichlet {alpha} x` evaluates total Dirichlet log-density on the open simplex.

     Raises: `StatsError.Error` on `alpha <= 0`, non-simplex `x`, non-finite inputs, or shape mismatch. *)
  val dirichlet : {alpha : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `multinomialLogit {logits} counts` evaluates total multinomial log-PMF for count vectors.

     Raises: `StatsError.Error` on non-finite inputs, invalid `counts`, or shape mismatch. *)
  val multinomialLogit : {logits : Autograd.f64} -> Tensor.f64 -> Autograd.f64

  (* `wishartCholesky {df, scaleChol} cholX` evaluates Wishart log-density on lower Cholesky factor `cholX`.

     Includes the Cholesky change-of-variables Jacobian so `cholX @ cholX^T ~ Wishart(df, scaleChol @ scaleChol^T)`.

     Raises: `StatsError.Error` on `df <= d - 1`, invalid Cholesky factors, or shape mismatch. *)
  val wishartCholesky : {df : real, scaleChol : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `invWishartCholesky {df, scaleChol} cholX` evaluates inverse-Wishart log-density on lower Cholesky `cholX`.

     Includes the Cholesky change-of-variables Jacobian so `cholX @ cholX^T ~ InvWishart(df, scaleChol @ scaleChol^T)`.

     Raises: `StatsError.Error` on `df <= d - 1`, invalid Cholesky factors, or shape mismatch. *)
  val invWishartCholesky : {df : real, scaleChol : Autograd.f64} -> Autograd.f64 -> Autograd.f64

  (* `lkjCholesky {eta} chol` evaluates LKJ correlation Cholesky log-density at `chol`.

     Raises: `StatsError.Error` on `eta <= 0`, invalid correlation Cholesky factor, or shape mismatch. *)
  val lkjCholesky : {eta : real} -> Autograd.f64 -> Autograd.f64
end
