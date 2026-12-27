(* Analytic conjugate Bayesian posterior families, MAP optimization, Laplace
   approximation, and Mean-Field / Full-Rank ADVI with PSIS-k diagnostics.

   Area: Numerical computing and statistics *)
signature BAYESIAN =
sig
  (* ---- Conjugate Posterior Result Types ---- *)

  (* Exact Beta-Binomial conjugate posterior, credible interval, and predictive summary. *)
  type beta_binomial_result = {
    alpha : real,
    beta : real,
    mean : real,
    variance : real,
    mode : real option,
    ci95 : real * real,
    credibleInterval : real -> real * real,
    predictivePmf : {trials : int, successes : int} -> real,
    predictiveMean : int -> real,
    predictiveVar : int -> real,
    logMarginalLik : real
  }

  (* Exact Gamma-Poisson conjugate posterior and Negative Binomial predictive summary. *)
  type gamma_poisson_result = {
    shape : real,
    rate : real,
    mean : real,
    variance : real,
    mode : real option,
    ci95 : real * real,
    credibleInterval : real -> real * real,
    predictiveDist : Dist.discrete_t,
    predictivePmf : int -> real,
    predictiveMean : real,
    predictiveVar : real,
    logMarginalLik : real
  }

  (* Exact Normal-Normal (known variance) conjugate posterior and predictive summary. *)
  type normal_known_var_result = {
    mu : real,
    variance : real,
    sd : real,
    ci95 : real * real,
    credibleInterval : real -> real * real,
    predictiveDist : Dist.t,
    predictiveMean : real,
    predictiveVar : real,
    predictivePdf : real -> real,
    predictiveLogPdf : real -> real,
    logMarginalLik : real
  }

  (* Exact Normal-Inverse-Gamma conjugate posterior, marginals, and Student-t predictive summary. *)
  type normal_inv_gamma_result = {
    mu : real,
    kappa : real,
    alpha : real,
    beta : real,
    muMean : real,
    muVar : real option,
    muCi95 : real * real,
    muCredibleInterval : real -> real * real,
    muMarginalLogPdf : real -> real,
    sigma2Dist : Dist.t,
    sigma2Mean : real option,
    sigma2Var : real option,
    predictiveDf : real,
    predictiveLoc : real,
    predictiveScale : real,
    predictiveMean : real,
    predictiveVar : real option,
    predictivePdf : real -> real,
    predictiveLogPdf : real -> real,
    logMarginalLik : real
  }

  (* Exact Normal-Inverse-Wishart conjugate posterior and multivariate Student-t predictive summary. *)
  type normal_inv_wishart_result = {
    mu : Tensor.f64,
    kappa : real,
    nu : real,
    psi : Tensor.f64,
    muMean : Tensor.f64,
    sigmaMean : Tensor.f64 option,
    predictiveDf : real,
    predictiveDist : StatsDist.mv_t,
    logMarginalLik : real
  }

  (* Exact Dirichlet-Multinomial conjugate posterior and predictive mean/covariance summary. *)
  type dirichlet_multinomial_result = {
    alpha : Tensor.f64,
    mean : Tensor.f64,
    cov : Tensor.f64,
    predictiveMean : Tensor.f64,
    predictiveCov : Tensor.f64,
    predictiveMeanFor : int -> Tensor.f64,
    predictiveCovFor : int -> Tensor.f64,
    predictiveDist : int -> StatsDist.mv_t,
    logMarginalLik : real
  }

  (* ---- MAP, Laplace & ADVI Configuration and Result Types ---- *)

  (* Configuration for multi-start L-BFGS MAP estimation (`fitMap`). *)
  type map_config = {
    init : Tensor.f64 option,
    nStarts : int,
    maxIter : int,
    gradTol : real,
    stepTol : real,
    seed : Word64.word
  }

  (* Result of Maximum A Posteriori (`fitMap`) optimization in unconstrained and constrained space. *)
  type map_result = {
    params : (string * Tensor.f64) list,
    mode : Tensor.f64,
    logPosterior : real,
    gradNorm : real,
    iterations : int,
    converged : bool
  }

  (* Configuration for Gaussian Laplace posterior approximation (`laplaceApprox`). *)
  type laplace_config = {
    mapConfig : map_config,
    nDraws : int,
    seed : Word64.word
  }

  (* Result of Laplace approximation including covariance, posterior draws, and log marginal likelihood. *)
  type laplace_result = {
    params : (string * Tensor.f64) list,
    mode : Tensor.f64,
    cov : Tensor.f64,
    hessian : Tensor.f64,
    logPosterior : real,
    logMarginalLikLaplace : real,
    idata : Mcmc.inference_data
  }

  (* Variational family covariance parameterization for Automatic Differentiation Variational Inference. *)
  datatype advi_kind =
      AdviMeanField (* Factorized diagonal Gaussian variational posterior `q(u) = N(mu, diag(sigma^2))`. *)
    | AdviFullRank  (* Full-rank correlated Gaussian variational posterior `q(u) = N(mu, L L^T)`. *)

  (* Configuration for stochastic reparameterization ADVI (`fitAdvi`). *)
  type advi_config = {
    kind : advi_kind,
    init : Tensor.f64 option,
    nDraws : int,
    maxIter : int,
    mcSamples : int,
    learningRate : real,
    tol : real,
    seed : Word64.word
  }

  (* Result of ADVI optimization including variational moments, ELBO trace, PSIS-k, and draws. *)
  type advi_result = {
    idata : Mcmc.inference_data,
    mean : Tensor.f64,
    cov : Tensor.f64,
    elbo : real,
    elboHistory : real vector,
    paretoK : real,
    paretoKPassed : bool,
    iterations : int,
    converged : bool
  }

  (* ---- Analytic Conjugate Families ---- *)

  (* `betaBinomial spec` computes the exact Beta-Binomial conjugate posterior and predictive summary.

     Raises: `StatsError.Error` on non-positive/non-finite priors or invalid `successes`/`trials`.

     Example: `let val r = betaBinomial {priorAlpha = 2.0, priorBeta = 2.0, successes = 3, trials = 5} in Real.abs (#alpha r - 5.0) < 1.0e~12 andalso Real.abs (#beta r - 4.0) < 1.0e~12 end` *)
  val betaBinomial : {
    priorAlpha : real,
    priorBeta : real,
    successes : int,
    trials : int
  } -> beta_binomial_result

  (* `gammaPoisson spec` computes the exact Gamma-Poisson conjugate posterior and NegBin predictive.

     Raises: `StatsError.Error` on non-positive/non-finite priors, negative `sumY`, or invalid `n`.

     Example: `let val r = gammaPoisson {priorShape = 2.0, priorRate = 1.0, sumY = 8.0, n = 4} in Real.abs (#shape r - 10.0) < 1.0e~12 andalso Real.abs (#rate r - 5.0) < 1.0e~12 end` *)
  val gammaPoisson : {
    priorShape : real,
    priorRate : real,
    sumY : real,
    n : int
  } -> gamma_poisson_result

  (* `normalKnownVar spec` computes the exact Normal conjugate posterior for known observation variance.

     Raises: `StatsError.Error` on invalid variances, empty/non-finite `y`, or shape mismatch.

     Example: `let val y = Tensor.fromList TensorDtype.f64 ([2], [1.0, 3.0]) val r = normalKnownVar {priorMu = 0.0, priorVar = 1.0, obsVar = 2.0, y = y} in Real.abs (#mu r - 1.0) < 1.0e~12 andalso Real.abs (#variance r - 0.5) < 1.0e~12 end` *)
  val normalKnownVar : {
    priorMu : real,
    priorVar : real,
    obsVar : real,
    y : Tensor.f64
  } -> normal_known_var_result

  (* `normalInvGamma spec` computes the exact Normal-Inverse-Gamma conjugate posterior and t-predictive.

     Raises: `StatsError.Error` on invalid hyperparameters, empty/non-finite `y`, or shape mismatch.

     Example: `let val y = Tensor.fromList TensorDtype.f64 ([2], [1.0, 3.0]) val r = normalInvGamma {mu0 = 0.0, kappa0 = 1.0, alpha0 = 2.0, beta0 = 1.0, y = y} in Real.abs (#kappa r - 3.0) < 1.0e~12 andalso Real.abs (#alpha r - 3.0) < 1.0e~12 end` *)
  val normalInvGamma : {
    mu0 : real,
    kappa0 : real,
    alpha0 : real,
    beta0 : real,
    y : Tensor.f64
  } -> normal_inv_gamma_result

  (* `normalInvWishart spec` computes the exact Normal-Inverse-Wishart conjugate posterior.

     Raises: `StatsError.Error` on invalid hyperparameters, non-SPD `psi0`, non-finite inputs, or shape mismatch. *)
  val normalInvWishart : {
    mu0 : Tensor.f64,
    kappa0 : real,
    nu0 : real,
    psi0 : Tensor.f64,
    yMat : Tensor.f64
  } -> normal_inv_wishart_result

  (* `dirichletMultinomial spec` computes the exact Dirichlet-Multinomial conjugate posterior.

     Raises: `StatsError.Error` on non-positive `alpha`, invalid `counts`, non-finite inputs, or shape mismatch.

     Example: `let val a = Tensor.fromList TensorDtype.f64 ([2], [1.0, 1.0]) val c = Tensor.fromList TensorDtype.f64 ([2], [3.0, 5.0]) val r = dirichletMultinomial {alpha = a, counts = c} in Real.abs (Tensor.get (#mean r, [0]) - 0.4) < 1.0e~12 end` *)
  val dirichletMultinomial : {
    alpha : Tensor.f64,
    counts : Tensor.f64
  } -> dirichlet_multinomial_result

  (* ---- MAP, Laplace Approximation & ADVI ---- *)

  (* Default MAP configuration: `nStarts = 3`, `maxIter = 500`, `gradTol = 1e~7`, `stepTol = 1e~10`. *)
  val defaultMapConfig : map_config

  (* `fitMap cfg model` maximizes the unconstrained log-posterior of `model` via multi-start L-BFGS.

     Raises: `StatsError.Error` on invalid configuration, shape mismatch, resource limits, or optimization failure.

     Example: `let val m = BayesModel.build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 2.5), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)} (p "mu"), pointwiseLogLik = NONE, generated = NONE} val r = fitMap defaultMapConfig m in #converged r andalso Real.abs (Tensor.item (#mode r) - 2.5) < 1.0e~6 end` *)
  val fitMap : map_config -> BayesModel.t -> map_result

  (* Default Laplace configuration: `defaultMapConfig`, `nDraws = 1000`, `seed = 0w42`. *)
  val defaultLaplaceConfig : laplace_config

  (* `laplaceApprox cfg model` fits a Gaussian approximation at the MAP mode and draws posterior samples.

     Raises: `StatsError.Error` on invalid configuration, non-negative-definite Hessian, or optimization failure.

     Example: `let val m = BayesModel.build {params = [{name = "mu", bijector = Bijector.identity 1}], logProbVar = fn p => LogProb.normal {mu = Autograd.const (Tensor.scalar TensorDtype.f64 1.0), sigma = Autograd.const (Tensor.scalar TensorDtype.f64 0.5)} (p "mu"), pointwiseLogLik = NONE, generated = NONE} val r = laplaceApprox {mapConfig = defaultMapConfig, nDraws = 20, seed = 0w1} m in Real.abs (#logMarginalLikLaplace r) < 1.0e~8 andalso Real.abs (Tensor.get (#cov r, [0, 0]) - 0.25) < 1.0e~8 end` *)
  val laplaceApprox : laplace_config -> BayesModel.t -> laplace_result

  (* Default ADVI configuration: `AdviMeanField`, `nDraws = 1000`, `maxIter = 2000`, `mcSamples = 8`. *)
  val defaultAdviConfig : advi_config

  (* `fitAdvi cfg model` maximizes the stochastic ELBO via Adam and checks PSIS-k reliability.

     Raises: `StatsError.Error` on invalid configuration, resource limits, non-finite gradients, or optimization failure. *)
  val fitAdvi : advi_config -> BayesModel.t -> advi_result
end
