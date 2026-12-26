(* Continuous and discrete probability distributions: density/PMF, log-density,
   CDF, survival, log-CDF, log-survival, quantiles, moments, and sampling.

   Area: Numerical computing and statistics *)
signature DIST =
sig
  (* Continuous univariate probability distribution family and parameters. *)
  datatype t =
      Normal of {mu : real, sigma : real}              (* Normal (Gaussian) distribution with mean `mu` and standard deviation `sigma > 0`. *)
    | Uniform of {a : real, b : real}                  (* Continuous uniform distribution on `[a, b]` with `a < b`. *)
    | StudentT of {df : real}                          (* Student's t distribution with `df > 0` degrees of freedom. *)
    | ChiSquare of {df : real}                         (* Chi-square distribution with `df > 0` degrees of freedom. *)
    | FisherF of {df1 : real, df2 : real}              (* Fisher-Snedecor F distribution with `df1 > 0` and `df2 > 0` degrees of freedom. *)
    | Exponential of {rate : real}                     (* Exponential distribution with `rate > 0`. *)
    | GammaDist of {shape : real, rate : real}         (* Gamma distribution with `shape > 0` and `rate > 0`. *)
    | BetaDist of {alpha : real, beta : real}          (* Beta distribution on `[0, 1]` with `alpha > 0` and `beta > 0`. *)
    | LogNormal of {muLog : real, sigmaLog : real}     (* Log-normal distribution with log-scale location `muLog` and scale `sigmaLog > 0`. *)
    | Weibull of {shape : real, scale : real}          (* Weibull distribution with `shape > 0` and `scale > 0`. *)
    | Cauchy of {loc : real, scale : real}             (* Cauchy distribution with location `loc` and scale `scale > 0`. *)
    | Laplace of {loc : real, scale : real}            (* Laplace distribution with location `loc` and scale `scale > 0`. *)
    | Logistic of {loc : real, scale : real}           (* Logistic distribution with location `loc` and scale `scale > 0`. *)
    | Pareto of {scale : real, shape : real}           (* Pareto Type I distribution on `[scale, +inf)` with `scale > 0` and `shape > 0`. *)
    | HalfNormal of {sigma : real}                     (* Half-normal distribution on `[0, +inf)` with scale `sigma > 0`. *)
    | HalfCauchy of {scale : real}                     (* Half-Cauchy distribution on `[0, +inf)` with `scale > 0`. *)
    | HalfStudentT of {df : real, scale : real}        (* Half-Student's t distribution on `[0, +inf)` with `df > 0` and `scale > 0`. *)
    | InverseGamma of {shape : real, scale : real}     (* Inverse-gamma distribution on `(0, +inf)` with `shape > 0` and `scale > 0`. *)
    | InverseGaussian of {mu : real, lambda : real}    (* Inverse-Gaussian (Wald) distribution on `(0, +inf)` with mean `mu > 0` and shape `lambda > 0`. *)
    | Gumbel of {loc : real, scale : real}             (* Right-skewed Gumbel (Type I extreme value) distribution with `loc` and `scale > 0`. *)

  (* Discrete univariate probability distribution family and parameters. *)
  datatype discrete_t =
      Bernoulli of {p : real}                                       (* Bernoulli distribution on `{0, 1}` with success probability `p in [0, 1]`. *)
    | Binomial of {n : int, p : real}                               (* Binomial distribution on `{0, ..., n}` with `n >= 0` and `p in [0, 1]`. *)
    | Poisson of {lambda : real}                                    (* Poisson distribution on `{0, 1, ...}` with rate `lambda >= 0`. *)
    | Geometric of {p : real}                                       (* Zero-based geometric distribution (`k >= 0` failures before first success) with `p in (0, 1]`. *)
    | NegativeBinomial of {r : real, p : real}                      (* Negative binomial distribution (`k >= 0` failures before `r > 0` successes) with `p in (0, 1]`. *)
    | Hypergeometric of {popN : int, succK : int, drawsN : int}     (* Hypergeometric distribution drawing `drawsN` from `popN` items containing `succK` successes. *)
    | DiscreteUniform of {lo : int, hi : int}                       (* Discrete uniform distribution on integers `{lo, ..., hi}` with `lo <= hi`. *)
    | Categorical of {probs : real vector}                          (* Categorical distribution on `{0, ..., length probs - 1}` with non-negative weights summing > 0. *)

  (* `pdf d x` evaluates the probability density function of `d` at `x`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `Real.abs (pdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 1.0 / Math.sqrt (2.0 * Math.pi)) < 1.0e~14` *)
  val pdf : t -> real -> real

  (* `logPdf d x` evaluates the natural logarithm of the probability density of `d` at `x`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val logPdf : t -> real -> real

  (* `cdf d x` evaluates the cumulative distribution function `P(X <= x)` of `d` at `x`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `Real.abs (cdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 0.5) < 1.0e~15` *)
  val cdf : t -> real -> real

  (* `sf d x` evaluates the survival function `P(X > x) = 1 - cdf d x` accurately in the upper tail.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val sf : t -> real -> real

  (* `logCdf d x` evaluates `ln P(X <= x)` accurately in the lower tail without underflow.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `Real.isFinite (logCdf (Normal {mu = 0.0, sigma = 1.0}) ~50.0)` *)
  val logCdf : t -> real -> real

  (* `logSf d x` evaluates `ln P(X > x)` accurately in the upper tail without underflow.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `Real.isFinite (logSf (Normal {mu = 0.0, sigma = 1.0}) 50.0)` *)
  val logSf : t -> real -> real

  (* `quantile d p` evaluates the inverse cumulative distribution function of `d` at probability `p in [0, 1]`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid, or `StatsError.InvalidInput`/`StatsError.NonFiniteInput` if `p` is outside `[0, 1]`.

     Example: `Real.abs (quantile (Normal {mu = 0.0, sigma = 1.0}) 0.975 - 1.959963984540054) < 1.0e~13` *)
  val quantile : t -> real -> real

  (* `mean d` returns `SOME` of the finite expected value of `d`, or `NONE` when undefined or infinite.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val mean : t -> real option

  (* `variance d` returns `SOME` of the finite variance of `d`, or `NONE` when undefined or infinite.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val variance : t -> real option

  (* `sample d g` draws one variate from continuous distribution `d` and advances `g`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `let val (x, _) = sample (Uniform {a = 0.0, b = 1.0}) (Random.fromSeed 0w1) in x >= 0.0 andalso x <= 1.0 end` *)
  val sample : t -> Random.gen -> real * Random.gen

  (* `sampleN d (n, g)` draws `n` variates from continuous distribution `d` and advances `g`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid, or `StatsError.InvalidInput` if `n < 0`.

     Example: `RealVector.length (#1 (sampleN (Normal {mu = 0.0, sigma = 1.0}) (4, Random.fromSeed 0w1))) = 4` *)
  val sampleN : t -> int * Random.gen -> RealVector.vector * Random.gen

  (* `pmf d k` evaluates the probability mass function `P(X = k)` of discrete distribution `d` at `k`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `Real.abs (pmf (Geometric {p = 0.3}) 0 - 0.3) < 1.0e~14` *)
  val pmf : discrete_t -> int -> real

  (* `logPmf d k` evaluates `ln P(X = k)` of discrete distribution `d` at `k`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val logPmf : discrete_t -> int -> real

  (* `discreteCdf d k` evaluates the cumulative distribution function `P(X <= k)` of `d` at `k`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `Real.abs (discreteCdf (Bernoulli {p = 0.3}) 0 - 0.7) < 1.0e~14` *)
  val discreteCdf : discrete_t -> int -> real

  (* `discreteSf d k` evaluates the survival function `P(X > k) = 1 - discreteCdf d k`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val discreteSf : discrete_t -> int -> real

  (* `discreteLogCdf d k` evaluates `ln P(X <= k)` accurately in the lower tail without underflow.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val discreteLogCdf : discrete_t -> int -> real

  (* `discreteLogSf d k` evaluates `ln P(X > k)` accurately in the upper tail without underflow.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val discreteLogSf : discrete_t -> int -> real

  (* `discreteQuantile d p` returns the smallest integer `k` in support with `P(X <= k) >= p`.

     Raises: `StatsError.Error` if `d` is invalid, `p` is outside `[0, 1]`, or `p = 1.0` for an unbounded distribution.

     Example: `discreteQuantile (DiscreteUniform {lo = 1, hi = 6}) 0.5 = 3` *)
  val discreteQuantile : discrete_t -> real -> int

  (* `discreteMean d` returns the finite expected value of discrete distribution `d`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `Real.abs (discreteMean (Poisson {lambda = 3.5}) - 3.5) < 1.0e~14` *)
  val discreteMean : discrete_t -> real

  (* `discreteVariance d` returns the finite variance of discrete distribution `d`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid. *)
  val discreteVariance : discrete_t -> real

  (* `sampleDiscrete d g` draws one integer variate from discrete distribution `d` and advances `g`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid.

     Example: `let val (k, _) = sampleDiscrete (Bernoulli {p = 0.5}) (Random.fromSeed 0w7) in k = 0 orelse k = 1 end` *)
  val sampleDiscrete : discrete_t -> Random.gen -> int * Random.gen

  (* `sampleDiscreteN d (n, g)` draws `n` integer variates from discrete distribution `d` and advances `g`.

     Raises: `StatsError.Error` with `StatsError.InvalidDistribution` if the parameters of `d` are invalid, or `StatsError.InvalidInput` if `n < 0`.

     Example: `Vector.length (#1 (sampleDiscreteN (DiscreteUniform {lo = 1, hi = 6}) (5, Random.fromSeed 0w2))) = 5` *)
  val sampleDiscreteN : discrete_t -> int * Random.gen -> int vector * Random.gen
end
