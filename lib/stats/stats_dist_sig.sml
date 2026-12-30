(* Extended and noncentral univariate distributions, distribution combinators
   (`Truncated`, `Censored`, `Mixture`), information theory and MLE/MoM fitting,
   multivariate distributions, and parametric copulas.

   Area: Numerical computing and statistics *)
signature STATS_DIST =
sig
  (* Extended continuous and discrete univariate probability distribution families. *)
  datatype ext_t =
      NoncentralChiSquare of {df : real, ncp : real}          (* Noncentral chi-square with degrees of freedom `df > 0` and noncentrality `ncp >= 0`. *)
    | NoncentralT of {df : real, ncp : real}                  (* Noncentral Student's t with `df > 0` and finite noncentrality `ncp`. *)
    | NoncentralF of {df1 : real, df2 : real, ncp : real}     (* Noncentral Fisher F with `df1 > 0`, `df2 > 0`, and `ncp >= 0`. *)
    | BetaBinomial of {n : int, alpha : real, beta : real}    (* Discrete Beta-Binomial on `{0, ..., n}` with `n >= 0`, `alpha > 0`, `beta > 0`. *)
    | ZeroInflatedPoisson of {pi0 : real, lambda : real}      (* Discrete zero-inflated Poisson with structural zero prob `pi0 in [0, 1]` and `lambda >= 0`. *)
    | ZeroInflatedNegBin of {pi0 : real, r : real, p : real}  (* Discrete zero-inflated negative binomial with `pi0 in [0, 1]`, `r > 0`, `p in (0, 1]`. *)
    | GEV of {loc : real, scale : real, shape : real}         (* Generalized extreme value (`shape = xi`, `scale > 0`). *)
    | GPD of {loc : real, scale : real, shape : real}         (* Generalized Pareto (`shape = xi`, `scale > 0`). *)
    | SkewNormal of {loc : real, scale : real, alpha : real}  (* Azzalini skew-normal with `loc`, `scale > 0`, and slant `alpha`. *)
    | VonMises of {mu : real, kappa : real}                   (* Circular von Mises on `[mu - pi, mu + pi]` with `kappa >= 0`. *)
    | LogLogistic of {alpha : real, beta : real}              (* Log-logistic (Fisk) on `(0, +inf)` with scale `alpha > 0` and shape `beta > 0`. *)
    | BetaPrime of {alpha : real, beta : real}                (* Beta-prime (inverted beta) on `(0, +inf)` with `alpha > 0`, `beta > 0`. *)

  (* Unified univariate distribution wrapper over `Dist.t`, `Dist.discrete_t`, and `ext_t`. *)
  datatype uni_t =
      BaseContinuous of Dist.t        (* Base continuous distribution from `Dist`. *)
    | BaseDiscrete of Dist.discrete_t (* Base discrete distribution from `Dist`. *)
    | ExtDist of ext_t                (* Extended univariate distribution from `StatsDist`. *)

  (* Distribution combinator constructing truncated, censored, or finite mixture models. *)
  datatype comb_t =
      Truncated of {dist : uni_t, lower : real option, upper : real option} (* Distribution conditioned on `[lower, upper]`. *)
    | Censored of {dist : uni_t, lower : real option, upper : real option}  (* Distribution clamped to `[lower, upper]` with boundary point masses. *)
    | Mixture of {weights : real vector, components : uni_t vector}         (* Finite convex mixture of univariate components. *)

  (* Multivariate probability distribution families over vectors and SPD/correlation matrices. *)
  datatype mv_t =
      MvNormal of {mean : Tensor.f64, chol : Tensor.f64}                               (* Multivariate normal parameterized by `mean` `[d]` and lower Cholesky `chol` `[d, d]`. *)
    | MvStudentT of {df : real, mean : Tensor.f64, chol : Tensor.f64}                  (* Multivariate Student's t with `df > 0`, `mean`, and lower scale Cholesky `chol`. *)
    | Dirichlet of {alpha : Tensor.f64}                                                (* Dirichlet distribution on the open simplex with concentration `alpha > 0`. *)
    | Multinomial of {n : int, probs : Tensor.f64}                                     (* Multinomial distribution for `n >= 0` trials and probability vector `probs`. *)
    | DirichletMultinomial of {n : int, alpha : Tensor.f64}                            (* Compound Dirichlet-Multinomial for `n >= 0` trials and concentration `alpha > 0`. *)
    | Wishart of {df : real, scaleChol : Tensor.f64}                                   (* Wishart distribution on `[d, d]` SPD matrices with `df > d - 1` and lower Cholesky `scaleChol`. *)
    | InvWishart of {df : real, scaleChol : Tensor.f64}                                (* Inverse-Wishart distribution on `[d, d]` SPD matrices with `df > d - 1` and `scaleChol`. *)
    | LkjCholesky of {dim : int, eta : real}                                           (* LKJ prior on `[dim, dim]` lower-triangular correlation Cholesky factors (`eta > 0`). *)
    | MatrixNormal of {mean : Tensor.f64, rowChol : Tensor.f64, colChol : Tensor.f64}  (* Matrix normal on `[n, p]` matrices with `mean`, `rowChol` `[n, n]`, and `colChol` `[p, p]`. *)

  (* Parametric copula family identifier used for fitting and Kendall's tau conversion. *)
  datatype copula_family =
      CopulaGaussian (* Gaussian copula family. *)
    | CopulaStudentT (* Student's t copula family. *)
    | CopulaClayton  (* Bivariate Clayton Archimedean copula (`theta > 0`). *)
    | CopulaGumbel   (* Bivariate Gumbel-Hougaard Archimedean copula (`theta >= 1`). *)
    | CopulaFrank    (* Bivariate Frank Archimedean copula (`theta <> 0`). *)

  (* Fitted or parameterized copula model on `[0, 1]^d`. *)
  datatype copula_t =
      GaussianCopula of {corr : Tensor.f64}             (* `d`-dimensional Gaussian copula with correlation matrix `corr`. *)
    | TCopula of {df : real, corr : Tensor.f64}         (* `d`-dimensional Student's t copula with `df > 0` and correlation matrix `corr`. *)
    | Clayton of {theta : real}                         (* Bivariate Clayton copula with dependence parameter `theta > 0`. *)
    | Gumbel of {theta : real}                          (* Bivariate Gumbel copula with dependence parameter `theta >= 1`. *)
    | Frank of {theta : real}                           (* Bivariate Frank copula with non-zero dependence parameter `theta`. *)

  (* ---- Extended Univariate Distributions ---- *)

  (* `extPdf d x` evaluates the density (or PMF at integer `x` for discrete families) of `d`.

     Raises: `StatsError.Error` if the parameters of `d` are invalid.

     Example: `Real.abs (extPdf (SkewNormal {loc = 0.0, scale = 1.0, alpha = 0.0}) 0.0 - 1.0 / Math.sqrt (2.0 * Math.pi)) < 1.0e~13` *)
  val extPdf : ext_t -> real -> real

  (* `extLogPdf d x` evaluates the natural log-density (or log-PMF) of `d` at `x`.

     Raises: `StatsError.Error` if the parameters of `d` are invalid. *)
  val extLogPdf : ext_t -> real -> real

  (* `extPmf d k` evaluates the probability mass function of discrete extended family `d` at integer `k`.

     Raises: `StatsError.Error` if `d` is invalid or is a continuous extended family. *)
  val extPmf : ext_t -> int -> real

  (* `extLogPmf d k` evaluates the natural log-PMF of discrete extended family `d` at integer `k`.

     Raises: `StatsError.Error` if `d` is invalid or is a continuous extended family. *)
  val extLogPmf : ext_t -> int -> real

  (* `extCdf d x` evaluates the cumulative distribution function `P(X <= x)` of `d` at `x`.

     Raises: `StatsError.Error` if the parameters of `d` are invalid.

     Example: `Real.abs (extCdf (SkewNormal {loc = 0.0, scale = 1.0, alpha = 0.0}) 0.0 - 0.5) < 1.0e~14` *)
  val extCdf : ext_t -> real -> real

  (* `extSf d x` evaluates the survival function `P(X > x)` of `d` at `x`.

     Raises: `StatsError.Error` if the parameters of `d` are invalid. *)
  val extSf : ext_t -> real -> real

  (* `extQuantile d p` evaluates the quantile (inverse CDF) of `d` at probability `p in [0, 1]`.

     Raises: `StatsError.Error` if `d` is invalid, `p` is outside `[0, 1]`, or `p = 1.0` on unbounded discrete support.

     Example: `Real.abs (extQuantile (LogLogistic {alpha = 2.0, beta = 3.0}) 0.5 - 2.0) < 1.0e~12` *)
  val extQuantile : ext_t -> real -> real

  (* `extMean d` returns `SOME` of the finite mean of `d`, or `NONE` when infinite or undefined.

     Raises: `StatsError.Error` if the parameters of `d` are invalid.

     Example: `Real.abs (Option.valOf (extMean (NoncentralChiSquare {df = 4.0, ncp = 3.0})) - 7.0) < 1.0e~14` *)
  val extMean : ext_t -> real option

  (* `extVariance d` returns `SOME` of the finite variance of `d`, or `NONE` when infinite or undefined.

     Raises: `StatsError.Error` if the parameters of `d` are invalid. *)
  val extVariance : ext_t -> real option

  (* `extSample d g` draws one variate from `d` and advances generator `g`.

     Raises: `StatsError.Error` if the parameters of `d` are invalid. *)
  val extSample : ext_t -> Random.gen -> real * Random.gen

  (* `extSampleN d (n, g)` draws `n` variates from `d` and advances generator `g`.

     Raises: `StatsError.Error` if `d` is invalid, `n < 0`, or `n` exceeds `maxSamples`. *)
  val extSampleN : ext_t -> int * Random.gen -> RealVector.vector * Random.gen

  (* ---- Distribution Combinators (`Truncated`, `Censored`, `Mixture`) ---- *)

  (* `combPdf c x` evaluates the PDF/PMF of combinator distribution `c` at `x`.

     Raises: `StatsError.Error` if the combinator parameters or underlying distribution are invalid. *)
  val combPdf : comb_t -> real -> real

  (* `combLogPdf c x` evaluates the log-PDF/log-PMF of combinator distribution `c` at `x`.

     Raises: `StatsError.Error` if the combinator parameters or underlying distribution are invalid. *)
  val combLogPdf : comb_t -> real -> real

  (* `combCdf c x` evaluates the CDF `P(X <= x)` of combinator distribution `c` at `x`.

     Raises: `StatsError.Error` if the combinator parameters or underlying distribution are invalid. *)
  val combCdf : comb_t -> real -> real

  (* `combSf c x` evaluates the survival function `P(X > x)` of combinator distribution `c` at `x`.

     Raises: `StatsError.Error` if the combinator parameters or underlying distribution are invalid. *)
  val combSf : comb_t -> real -> real

  (* `combQuantile c p` evaluates the quantile of combinator distribution `c` at `p in [0, 1]`.

     Raises: `StatsError.Error` if `c` is invalid or `p` is outside `[0, 1]`. *)
  val combQuantile : comb_t -> real -> real

  (* `combMean c` returns `SOME` of the finite mean of `c`, or `NONE` when unavailable or infinite.

     Raises: `StatsError.Error` if the combinator parameters or underlying distribution are invalid. *)
  val combMean : comb_t -> real option

  (* `combVariance c` returns `SOME` of the finite variance of `c`, or `NONE` when unavailable or infinite.

     Raises: `StatsError.Error` if the combinator parameters or underlying distribution are invalid. *)
  val combVariance : comb_t -> real option

  (* `combSample c g` draws one variate from combinator distribution `c` and advances `g`.

     Raises: `StatsError.Error` if the combinator parameters or underlying distribution are invalid. *)
  val combSample : comb_t -> Random.gen -> real * Random.gen

  (* `combSampleN c (n, g)` draws `n` variates from combinator distribution `c` and advances `g`.

     Raises: `StatsError.Error` if `c` is invalid, `n < 0`, or `n` exceeds `maxSamples`. *)
  val combSampleN : comb_t -> int * Random.gen -> RealVector.vector * Random.gen

  (* `truncPdf spec x` evaluates the PDF/PMF of `dist` truncated to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if truncation bounds or `dist` are invalid. *)
  val truncPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `truncLogPdf spec x` evaluates the log-PDF/PMF of `dist` truncated to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if truncation bounds or `dist` are invalid. *)
  val truncLogPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `truncCdf spec x` evaluates the CDF of `dist` truncated to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if truncation bounds or `dist` are invalid. *)
  val truncCdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `truncSf spec x` evaluates the survival function of `dist` truncated to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if truncation bounds or `dist` are invalid. *)
  val truncSf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `truncQuantile spec p` evaluates the quantile of `dist` truncated to `[lower, upper]` at `p in [0, 1]`.

     Raises: `StatsError.Error` if truncation bounds, `dist`, or `p` are invalid. *)
  val truncQuantile : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `truncSample spec g` draws one variate from `dist` truncated to `[lower, upper]` and advances `g`.

     Raises: `StatsError.Error` if truncation bounds or `dist` are invalid. *)
  val truncSample : {dist : uni_t, lower : real option, upper : real option} -> Random.gen -> real * Random.gen

  (* `truncSampleN spec (n, g)` draws `n` variates from `dist` truncated to `[lower, upper]` and advances `g`.

     Raises: `StatsError.Error` if bounds, `dist`, or `n` are invalid. *)
  val truncSampleN : {dist : uni_t, lower : real option, upper : real option} -> int * Random.gen -> RealVector.vector * Random.gen

  (* `censorPdf spec x` evaluates the density/probability mass of `dist` censored to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if censoring bounds or `dist` are invalid. *)
  val censorPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `censorLogPdf spec x` evaluates the log-density/log-mass of `dist` censored to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if censoring bounds or `dist` are invalid. *)
  val censorLogPdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `censorCdf spec x` evaluates the CDF of `dist` censored to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if censoring bounds or `dist` are invalid. *)
  val censorCdf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `censorSf spec x` evaluates the survival function of `dist` censored to `[lower, upper]` at `x`.

     Raises: `StatsError.Error` if censoring bounds or `dist` are invalid. *)
  val censorSf : {dist : uni_t, lower : real option, upper : real option} -> real -> real

  (* `censorSample spec g` draws one variate from `dist` censored to `[lower, upper]` and advances `g`.

     Raises: `StatsError.Error` if censoring bounds or `dist` are invalid. *)
  val censorSample : {dist : uni_t, lower : real option, upper : real option} -> Random.gen -> real * Random.gen

  (* `censorSampleN spec (n, g)` draws `n` variates from `dist` censored to `[lower, upper]` and advances `g`.

     Raises: `StatsError.Error` if bounds, `dist`, or `n` are invalid. *)
  val censorSampleN : {dist : uni_t, lower : real option, upper : real option} -> int * Random.gen -> RealVector.vector * Random.gen

  (* `mixturePdf spec x` evaluates the finite mixture PDF/PMF at `x`.

     Raises: `StatsError.Error` if mixture weights or components are invalid. *)
  val mixturePdf : {weights : real vector, components : uni_t vector} -> real -> real

  (* `mixtureLogPdf spec x` evaluates the finite mixture log-PDF/log-PMF at `x`.

     Raises: `StatsError.Error` if mixture weights or components are invalid. *)
  val mixtureLogPdf : {weights : real vector, components : uni_t vector} -> real -> real

  (* `mixtureCdf spec x` evaluates the finite mixture CDF at `x`.

     Raises: `StatsError.Error` if mixture weights or components are invalid. *)
  val mixtureCdf : {weights : real vector, components : uni_t vector} -> real -> real

  (* `mixtureSf spec x` evaluates the finite mixture survival function at `x`.

     Raises: `StatsError.Error` if mixture weights or components are invalid. *)
  val mixtureSf : {weights : real vector, components : uni_t vector} -> real -> real

  (* `mixtureQuantile spec p` evaluates the finite mixture quantile at `p in [0, 1]`.

     Raises: `StatsError.Error` if mixture parameters or `p` are invalid. *)
  val mixtureQuantile : {weights : real vector, components : uni_t vector} -> real -> real

  (* `mixtureMean spec` returns `SOME` of the finite mixture mean, or `NONE` if any component mean is infinite.

     Raises: `StatsError.Error` if mixture weights or components are invalid. *)
  val mixtureMean : {weights : real vector, components : uni_t vector} -> real option

  (* `mixtureVariance spec` returns `SOME` of the finite mixture variance via total variance, or `NONE` if infinite.

     Raises: `StatsError.Error` if mixture weights or components are invalid. *)
  val mixtureVariance : {weights : real vector, components : uni_t vector} -> real option

  (* `mixtureSample spec g` draws one variate from the finite mixture and advances `g`.

     Raises: `StatsError.Error` if mixture weights or components are invalid. *)
  val mixtureSample : {weights : real vector, components : uni_t vector} -> Random.gen -> real * Random.gen

  (* `mixtureSampleN spec (n, g)` draws `n` variates from the finite mixture and advances `g`.

     Raises: `StatsError.Error` if mixture parameters or `n` are invalid. *)
  val mixtureSampleN : {weights : real vector, components : uni_t vector} -> int * Random.gen -> RealVector.vector * Random.gen

  (* ---- Information Theory & Parametric Fitting ---- *)

  (* `entropy d` computes the differential (continuous) or Shannon (discrete) entropy of `d` in nats.

     Raises: `StatsError.Error` if `d` is invalid or numerical integration fails.

     Example: `Real.abs (entropy (BaseContinuous (Dist.Normal {mu = 0.0, sigma = 1.0})) - 0.5 * Math.ln (2.0 * Math.pi * Math.e)) < 1.0e~13` *)
  val entropy : uni_t -> real

  (* `klDivergence (p, q)` computes the Kullback-Leibler divergence `D_KL(p || q)` in nats.

     Raises: `StatsError.Error` if `p` or `q` is invalid or mixes continuous and discrete families.

     Example: `Real.abs (klDivergence (BaseContinuous (Dist.Normal {mu = 0.0, sigma = 1.0}), BaseContinuous (Dist.Normal {mu = 1.0, sigma = 1.0})) - 0.5) < 1.0e~13` *)
  val klDivergence : uni_t * uni_t -> real

  (* `mleFit family xs` fits a `Dist.t` distribution of `family` to sample `xs` by maximum likelihood.

     Raises: `StatsError.Error` if `family` is unsupported, `xs` is empty/non-finite/out-of-support, or MLE fails to converge. *)
  val mleFit : string -> RealVector.vector -> {
    dist : Dist.t,
    params : real vector,
    se : real vector,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  (* `momFit family xs` fits a `Dist.t` distribution of `family` to sample `xs` by method of moments.

     Raises: `StatsError.Error` if `family` is unsupported or `xs` is empty, non-finite, or degenerate. *)
  val momFit : string -> RealVector.vector -> {
    dist : Dist.t,
    params : real vector
  }

  (* ---- Multivariate Distributions ---- *)

  (* `mvLogPdf d x` evaluates the natural log-density (or log-PMF) of multivariate distribution `d` at tensor `x`.

     Raises: `StatsError.Error` if `d` is invalid, `x` contains non-finite values, or `x`'s shape mismatches `d`. *)
  val mvLogPdf : mv_t -> Tensor.f64 -> real

  (* `mvPdf d x` evaluates the probability density (or PMF) of multivariate distribution `d` at tensor `x`.

     Raises: `StatsError.Error` if `d` is invalid, `x` contains non-finite values, or `x`'s shape mismatches `d`. *)
  val mvPdf : mv_t -> Tensor.f64 -> real

  (* `mvSample d g` draws one variate tensor from multivariate distribution `d` and advances `g`.

     Raises: `StatsError.Error` if `d` has invalid parameters or shapes. *)
  val mvSample : mv_t -> Random.gen -> Tensor.f64 * Random.gen

  (* `mvSampleN d (n, g)` draws `n` variates stacked along leading axis `0` and advances `g`.

     Raises: `StatsError.Error` if `d` is invalid, `n < 0`, or `n` exceeds `maxSamples`. *)
  val mvSampleN : mv_t -> int * Random.gen -> Tensor.f64 * Random.gen

  (* `mvMean d` returns `SOME` of the finite mean tensor of `d`, or `NONE` when infinite or undefined.

     Raises: `StatsError.Error` if `d` has invalid parameters or shapes. *)
  val mvMean : mv_t -> Tensor.f64 option

  (* `mvCov d` returns `SOME` of the finite covariance matrix of `d`, or `NONE` when infinite or undefined.

     Raises: `StatsError.Error` if `d` has invalid parameters or shapes. *)
  val mvCov : mv_t -> Tensor.f64 option

  (* ---- Parametric Copulas ---- *)

  (* `copulaLogPdf c u` evaluates the log-copula density of `c` at `[0, 1]^d` point `u`.

     Raises: `StatsError.Error` if `c` is invalid, `u` has wrong shape, or `u` contains non-finite entries. *)
  val copulaLogPdf : copula_t -> Tensor.f64 -> real

  (* `copulaPdf c u` evaluates the copula density of `c` at `[0, 1]^d` point `u`.

     Raises: `StatsError.Error` if `c` is invalid, `u` has wrong shape, or `u` contains non-finite entries. *)
  val copulaPdf : copula_t -> Tensor.f64 -> real

  (* `copulaCdf c u` evaluates the copula CDF `C(u)` of `c` at `[0, 1]^d` point `u`.

     Raises: `StatsError.Error` if `c` is invalid, `u` has wrong shape, or `u` contains non-finite entries. *)
  val copulaCdf : copula_t -> Tensor.f64 -> real

  (* `sampleCopula c (n, g)` draws `n` correlated `[0, 1]^d` vectors of shape `[n, d]` and advances `g`.

     Raises: `StatsError.Error` if `c` is invalid, `n < 0`, or `n` exceeds `maxSamples`. *)
  val sampleCopula : copula_t -> int * Random.gen -> Tensor.f64 * Random.gen

  (* `tauToTheta (fam, tau)` converts Kendall's rank correlation `tau` to the canonical dependence parameter of `fam`.

     Raises: `StatsError.Error` if `tau` is outside the valid range for `fam`.

     Example: `Real.abs (tauToTheta (CopulaClayton, 0.5) - 2.0) < 1.0e~14` *)
  val tauToTheta : copula_family * real -> real

  (* `thetaToTau c` returns the theoretical Kendall's rank correlation `tau` implied by bivariate copula `c` (or `(0, 1)` pair).

     Raises: `StatsError.Error` if `c` has invalid parameters.

     Example: `Real.abs (thetaToTau (Clayton {theta = 2.0}) - 0.5) < 1.0e~14` *)
  val thetaToTau : copula_t -> real

  (* `fitCopula fam u` fits copula family `fam` to `[n, d]` uniform or raw sample matrix `u` via pseudo-observations.

     Raises: `StatsError.Error` if `u` is invalid, non-finite, has too few rows, or mismatches `fam`'s dimension. *)
  val fitCopula : copula_family -> Tensor.f64 -> copula_t

  (* ---- Bivariate / Multivariate CDFs & Special Test Distributions (`G01`) ---- *)

  (* `bivNormalCdf spec` evaluates the standard bivariate normal CDF `P(X <= x, Y <= y)` to `< 1e~14` (`StatsMvProb.bivNormalCdf`).

     Raises: `StatsError.Error` on `NaN` bounds or invalid correlation `rho`. *)
  val bivNormalCdf : {x : real, y : real, rho : real} -> real

  (* `mvNormalCdf spec` computes multivariate normal rectangle probability via Genz Cholesky reordering and randomized Sobol QMC (`StatsMvProb.mvNormalCdf`).

     Raises: `StatsError.Error` on shape mismatch, non-SPD `cov`, invalid bounds, or limit violation. *)
  val mvNormalCdf : {
    limits : StatsLimits.t,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    cov : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> StatsMvProb.mv_prob_result

  (* `mvStudentTCdf spec` computes multivariate Student-t rectangle probability via Genz-Bretz QMC (`StatsMvProb.mvStudentTCdf`).

     Raises: `StatsError.Error` on invalid `df`, shape mismatch, non-SPD `scale`, or limit violation. *)
  val mvStudentTCdf : {
    limits : StatsLimits.t,
    df : real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    scale : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> StatsMvProb.mv_prob_result

  (* `studentizedRangeCdf spec` evaluates the Studentized range (Tukey q) CDF (`StatsMvProb.studentizedRangeCdf`).

     Raises: `StatsError.Error` on invalid `q`, `nGroups < 2`, or `df <= 0`. *)
  val studentizedRangeCdf : {q : real, nGroups : int, df : real} -> real

  (* `studentizedRangeQuantile spec` evaluates the Studentized range (Tukey q) inverse CDF (`StatsMvProb.studentizedRangeQuantile`).

     Raises: `StatsError.Error` on `p` outside `[0, 1]`, `nGroups < 2`, or `df <= 0`. *)
  val studentizedRangeQuantile : {p : real, nGroups : int, df : real} -> real

  (* `ksDistCdf spec` evaluates the exact Marsaglia-Tsang-Wang Kolmogorov-Smirnov CDF `P(D_n <= d)` (`StatsMvProb.ksDistCdf`).

     Raises: `StatsError.Error` on `n < 1` or `NaN` `d`. *)
  val ksDistCdf : {n : int, d : real} -> real

  (* `ksDistSf spec` evaluates the exact Kolmogorov-Smirnov upper-tail probability `P(D_n >= d)` (`StatsMvProb.ksDistSf`).

     Raises: `StatsError.Error` on `n < 1` or `NaN` `d`. *)
  val ksDistSf : {n : int, d : real} -> real

  (* `andersonDarlingCdf spec` evaluates the Marsaglia-Marsaglia Anderson-Darling CDF (`StatsMvProb.andersonDarlingCdf`).

     Raises: `StatsError.Error` on invalid `n` or `NaN` `a2`. *)
  val andersonDarlingCdf : {n : int option, a2 : real} -> real

  (* `andersonDarlingSf spec` evaluates the Anderson-Darling upper-tail probability (`StatsMvProb.andersonDarlingSf`).

     Raises: `StatsError.Error` on invalid `n` or `NaN` `a2`. *)
  val andersonDarlingSf : {n : int option, a2 : real} -> real
end
