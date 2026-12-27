(* Generalized Linear Models (IRLS across 13 exponential-dispersion,
   quasi-likelihood, Tweedie, Beta, zero-inflated, and hurdle families), profile
   likelihood confidence intervals, marginal effects, and discrete-choice /
   censored models (Multinomial Logit, Ordinal, Tobit, Heckman).

   Area: Numerical computing and statistics *)
signature GLM =
sig
  (* Link function mapping response mean `mu` to linear predictor `eta`. *)
  datatype link =
      LinkCanonical     (* Canonical link associated with the selected family. *)
    | LinkIdentity      (* Identity link `eta = mu`. *)
    | LinkLog           (* Logarithm link `eta = ln(mu)` for `mu > 0`. *)
    | LinkLogit         (* Logit link `eta = ln(mu / (1 - mu))` for `mu in (0, 1)`. *)
    | LinkProbit        (* Probit link `eta = Phi^{-1}(mu)` for `mu in (0, 1)`. *)
    | LinkCloglog       (* Complementary log-log link `eta = ln(-ln(1 - mu))` for `mu in (0, 1)`. *)
    | LinkCauchit       (* Cauchit link `eta = tan(pi * (mu - 0.5))` for `mu in (0, 1)`. *)
    | LinkInverse       (* Inverse link `eta = 1 / mu` for `mu > 0`. *)
    | LinkInverseSq     (* Inverse-squared link `eta = 1 / mu^2` for `mu > 0`. *)
    | LinkSqrt          (* Square-root link `eta = sqrt(mu)` for `mu > 0`. *)
    | LinkPower of real (* Power link `eta = mu^p` (`eta = ln(mu)` when `p = 0`). *)

  (* Response distribution family for generalized linear models. *)
  datatype family =
      FamGaussian            (* Normal family with unit variance function `V(mu) = 1`. *)
    | FamBinomial            (* Binomial family with `V(mu) = mu * (1 - mu)` and fixed dispersion `1`. *)
    | FamQuasiBinomial       (* Quasi-binomial family estimating overdispersion from Pearson chi-square. *)
    | FamPoisson             (* Poisson family with `V(mu) = mu` and fixed dispersion `1`. *)
    | FamQuasiPoisson        (* Quasi-Poisson family estimating overdispersion from Pearson chi-square. *)
    | FamNegBin of real option (* Negative binomial with fixed `SOME theta` or profile-MLE `NONE`. *)
    | FamGamma               (* Gamma family with `V(mu) = mu^2`. *)
    | FamInverseGaussian     (* Inverse-Gaussian (Wald) family with `V(mu) = mu^3`. *)
    | FamTweedie of real     (* Tweedie family with variance power `p` (`1 < p < 2` or `p > 2`). *)
    | FamBeta                (* Mean-precision Beta regression on `(0, 1)` with precision `phi`. *)
    | FamZeroInflatedPoisson (* Zero-inflated Poisson mixture of point mass at `0` and Poisson. *)
    | FamZeroInflatedNegBin  (* Zero-inflated negative binomial mixture of point mass at `0` and NB. *)
    | FamHurdlePoisson       (* Two-part hurdle Poisson model (`logit` zero vs truncated Poisson). *)
    | FamHurdleNegBin        (* Two-part hurdle negative binomial model (`logit` zero vs truncated NB). *)

  (* Residual definition selector for fitted GLMs. *)
  datatype residual_kind =
      ResidResponse (* Raw response residual `y - mu`. *)
    | ResidPearson  (* Pearson residual `(y - mu) / sqrt(V(mu) / w)`. *)
    | ResidDeviance (* Signed deviance residual `sgn(y - mu) * sqrt(w * d(y, mu))`. *)
    | ResidWorking  (* IRLS working residual `(y - mu) / (dmu/deta)`. *)
    | ResidAnscombe (* Variance-stabilized Anscombe residual. *)
    | ResidQuantile (* Dunn-Smyth randomized quantile residual on normal scale. *)

  (* Fitted generalized linear, zero-inflated, or hurdle model. *)
  type glm_fit

  (* Fitted multinomial logistic regression model. *)
  type mnlogit_fit

  (* Fitted cumulative-link ordinal regression model (`polr`). *)
  type ordinal_fit

  (* Fitted censored normal Tobit regression model. *)
  type tobit_fit

  (* Fitted Heckman sample-selection model (two-step or full MLE). *)
  type heckman_fit

  (* ---- Generalized Linear Models ---- *)

  (* `fit spec` fits a generalized linear, Beta, zero-inflated, or hurdle model by IRLS or MLE.

     Raises: `StatsError.Error` on invalid configuration, non-finite/empty data, out-of-domain `y`, shape mismatch, or convergence failure.

     Example: `let val x = Tensor.fromList TensorDtype.f64 ([4, 2], [1.0, 0.0, 1.0, 1.0, 1.0, 2.0, 1.0, 3.0]) val y = Tensor.fromList TensorDtype.f64 ([4], [1.0, 2.0, 3.0, 4.0]) in #converged (summary (fit {family = FamGaussian, link = LinkCanonical, x = x, y = y, trials = NONE, weights = NONE, offset = NONE, xInflate = NONE, featureNames = NONE, covType = Regression.CovClassical, maxIter = 50, tol = 1.0e~10, alpha = 0.05})) end` *)
  val fit : {
    family : family,
    link : link,
    x : Tensor.f64,
    y : Tensor.f64,
    trials : Tensor.f64 option,
    weights : Tensor.f64 option,
    offset : Tensor.f64 option,
    xInflate : Tensor.f64 option,
    featureNames : string vector option,
    covType : Regression.cov_type,
    maxIter : int,
    tol : real,
    alpha : real
  } -> glm_fit

  (* `coefTable fit` returns parameter estimates, standard errors, test statistics, p-values, and CIs. *)
  val coefTable : glm_fit -> Regression.coef_row vector

  (* `profileCi spec fit` computes a `(1 - alpha)` profile log-likelihood confidence interval for parameter `paramIdx`.

     Raises: `StatsError.Error` if `paramIdx` is out of range/aliased, `alpha` is outside `(0, 1)`, or root-finding fails. *)
  val profileCi : {paramIdx : int, alpha : real} -> glm_fit -> real * real

  (* `residuals kind fit` computes the `[n]` vector of residuals of type `kind` for `fit`.

     Raises: `StatsError.Error` if quantile residuals cannot be evaluated cleanly. *)
  val residuals : residual_kind -> glm_fit -> Tensor.f64

  (* `summary fit` returns deviance, dispersion, information criteria, pseudo-R-squared, and convergence metadata. *)
  val summary : glm_fit -> {
    n : int,
    dfNull : int,
    dfResid : int,
    deviance : real,
    nullDeviance : real,
    pearsonChi2 : real,
    dispersion : real,
    theta : real option,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    pseudoR2McFadden : real,
    pseudoR2Nagelkerke : real,
    iterations : int,
    converged : bool
  }

  (* `predict fit spec` computes response (`"response"`) or linear-predictor (`"link"`) predictions and standard errors.

     Raises: `StatsError.Error` if `kind` is invalid, `xNew`/`offsetNew` have wrong shape, or inputs are non-finite. *)
  val predict : glm_fit -> {
    xNew : Tensor.f64,
    offsetNew : Tensor.f64 option,
    kind : string
  } -> {value : Tensor.f64, se : Tensor.f64}

  (* `likelihoodRatioTest (fit1, fit2)` tests nested models via chi-square likelihood ratio statistic `2 * (llFull - llRed)`.

     Raises: `StatsError.Error` if models differ in `n`/family, use quasi-likelihood, or have equal parameter counts. *)
  val likelihoodRatioTest : glm_fit * glm_fit -> {stat : real, df : int, pValue : real}

  (* `marginalEffects spec fit` computes average (`"ame"`) or at-the-mean (`"mem"`) marginal effects and delta-method SEs.

     Raises: `StatsError.Error` if `kind` is not `"ame"` or `"mem"`. *)
  val marginalEffects : {kind : string} -> glm_fit -> Regression.coef_row vector

  (* ---- Discrete-Choice & Censored Models ---- *)

  (* `fitMultinomialLogit spec` fits multinomial logistic regression via Newton-Raphson with class `0` as reference.

     Raises: `StatsError.Error` on invalid config, non-finite/empty inputs, invalid class labels, or convergence failure. *)
  val fitMultinomialLogit : {
    x : Tensor.f64,
    y : Tensor.i64,
    featureNames : string vector option,
    maxIter : int,
    tol : real
  } -> mnlogit_fit

  (* `mnlogitCoefTable fit` returns non-reference class coefficient estimates, SEs, z-statistics, p-values, and 95% CIs. *)
  val mnlogitCoefTable : mnlogit_fit -> Regression.coef_row vector

  (* `mnlogitSummary fit` returns sample size, class count, log-likelihood, AIC/BIC, McFadden pseudo-R2, and convergence status. *)
  val mnlogitSummary : mnlogit_fit -> {
    n : int,
    nClasses : int,
    dfResid : int,
    logLik : real,
    nullLogLik : real,
    aic : real,
    bic : real,
    pseudoR2McFadden : real,
    iterations : int,
    converged : bool
  }

  (* `mnlogitPredict fit xNew` predicts `[m, nClasses]` class probabilities and `[m]` argmax class labels at `xNew`.

     Raises: `StatsError.Error` on shape mismatch or non-finite values in `xNew`. *)
  val mnlogitPredict : mnlogit_fit -> Tensor.f64 -> {probs : Tensor.f64, classes : Tensor.i64}

  (* `fitOrdinal spec` fits a cumulative-link proportional-odds/probit/cloglog/cauchit ordinal regression model (`polr`).

     Raises: `StatsError.Error` on invalid link/config, constant intercept column, invalid labels, or convergence failure. *)
  val fitOrdinal : {
    link : link,
    x : Tensor.f64,
    y : Tensor.i64,
    featureNames : string vector option,
    maxIter : int,
    tol : real
  } -> ordinal_fit

  (* `ordinalCoefTable fit` returns slope and threshold estimates, SEs, z-statistics, p-values, and 95% CIs. *)
  val ordinalCoefTable : ordinal_fit -> Regression.coef_row vector

  (* `ordinalSummary fit` returns sample size, class count, log-likelihood, AIC, BIC, iterations, and convergence status. *)
  val ordinalSummary : ordinal_fit -> {
    n : int,
    nClasses : int,
    dfResid : int,
    logLik : real,
    nullLogLik : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }

  (* `ordinalPredict fit xNew` predicts `[m, nClasses]` class probabilities and `[m]` argmax class labels at `xNew`.

     Raises: `StatsError.Error` on shape mismatch or non-finite values in `xNew`. *)
  val ordinalPredict : ordinal_fit -> Tensor.f64 -> {probs : Tensor.f64, classes : Tensor.i64}

  (* `fitTobit spec` fits censored normal Tobit regression with optional `lower` and `upper` censoring bounds.

     Raises: `StatsError.Error` on invalid bounds, non-finite/empty inputs, out-of-bounds `y`, or convergence failure. *)
  val fitTobit : {
    lower : real option,
    upper : real option,
    x : Tensor.f64,
    y : Tensor.f64,
    featureNames : string vector option
  } -> tobit_fit

  (* `tobitCoefTable fit` returns latent-equation coefficient estimates, SEs, z-statistics, p-values, and 95% CIs. *)
  val tobitCoefTable : tobit_fit -> Regression.coef_row vector

  (* `tobitSummary fit` returns censoring counts, disturbance scale `sigma`, log-likelihood, AIC, BIC, and convergence status. *)
  val tobitSummary : tobit_fit -> {
    n : int,
    nLeftCensored : int,
    nRightCensored : int,
    nUncensored : int,
    sigma : real,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  (* `tobitPredict fit xNew` predicts latent mean `xNew * beta`, censored expected value `E[y|xNew]`, and latent SE.

     Raises: `StatsError.Error` on shape mismatch or non-finite values in `xNew`. *)
  val tobitPredict : tobit_fit -> Tensor.f64 -> {latent : Tensor.f64, expected : Tensor.f64, se : Tensor.f64}

  (* `fitHeckman spec` fits Heckman sample-selection regression by `"twostep"` (Heckit) or full `"mle"`.

     Raises: `StatsError.Error` on invalid `method`, invalid `selected` indicator, shape mismatch, or convergence failure. *)
  val fitHeckman : {
    method : string,
    xOutcome : Tensor.f64,
    yOutcome : Tensor.f64,
    xSelect : Tensor.f64,
    selected : Tensor.i64
  } -> heckman_fit

  (* `heckmanCoefTable fit` returns outcome, selection, and inverse Mills ratio estimates, SEs, and 95% CIs. *)
  val heckmanCoefTable : heckman_fit -> Regression.coef_row vector

  (* `heckmanSummary fit` returns sample/selection counts, `sigma`, `rho`, inverse Mills ratio test, and optional MLE log-likelihood. *)
  val heckmanSummary : heckman_fit -> {
    n : int,
    nSelected : int,
    sigma : real,
    rho : real,
    lambdaImr : real,
    lambdaSe : real,
    lambdaPValue : real,
    logLik : real option,
    converged : bool
  }

  (* `heckmanPredict fit spec` predicts structural outcomes `xOutcomeNew * beta` and selection probabilities `Phi(xSelectNew * gamma)`.

     Raises: `StatsError.Error` on shape mismatch or non-finite values in `xOutcomeNew` or `xSelectNew`. *)
  val heckmanPredict : heckman_fit -> {
    xOutcomeNew : Tensor.f64,
    xSelectNew : Tensor.f64 option
  } -> {outcome : Tensor.f64, selectionProb : Tensor.f64}
end
