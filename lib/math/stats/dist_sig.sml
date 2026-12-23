(* Continuous probability distributions: density, log-density, CDF, survival,
   and high-precision quantiles.

   Area: Mathematics, time, and finance *)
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

  (* Raised when distribution parameters are invalid or a probability lies outside `[0, 1]`. *)
  exception DomainError of string

  (* `pdf d x` evaluates the probability density function of `d` at `x`.

     Raises: `DomainError` if the parameters of `d` are invalid.

     Example: `Real.abs (pdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 1.0 / Math.sqrt (2.0 * Math.pi)) < 1.0e~14` *)
  val pdf : t -> real -> real

  (* `logPdf d x` evaluates the natural logarithm of the probability density of `d` at `x`.

     Raises: `DomainError` if the parameters of `d` are invalid. *)
  val logPdf : t -> real -> real

  (* `cdf d x` evaluates the cumulative distribution function `P(X <= x)` of `d` at `x`.

     Raises: `DomainError` if the parameters of `d` are invalid.

     Example: `Real.abs (cdf (Normal {mu = 0.0, sigma = 1.0}) 0.0 - 0.5) < 1.0e~15` *)
  val cdf : t -> real -> real

  (* `sf d x` evaluates the survival function `P(X > x) = 1 - cdf d x` accurately in the upper tail.

     Raises: `DomainError` if the parameters of `d` are invalid. *)
  val sf : t -> real -> real

  (* `quantile d p` evaluates the inverse cumulative distribution function of `d` at probability `p in [0, 1]`.

     Raises: `DomainError` if the parameters of `d` are invalid or `p` is outside `[0, 1]`.

     Example: `Real.abs (quantile (Normal {mu = 0.0, sigma = 1.0}) 0.975 - 1.959963984540054) < 1.0e~13` *)
  val quantile : t -> real -> real

  (* `mean d` returns `SOME` of the finite expected value of `d`, or `NONE` when the expectation is undefined or infinite.

     Raises: `DomainError` if the parameters of `d` are invalid. *)
  val mean : t -> real option

  (* `variance d` returns `SOME` of the finite variance of `d`, or `NONE` when the variance is undefined or infinite.

     Raises: `DomainError` if the parameters of `d` are invalid. *)
  val variance : t -> real option
end
