(* ArviZ/Stan-compatible MCMC convergence diagnostics, information criteria,
   model comparison, bridge sampling marginal likelihoods, and Simulation-Based
   Calibration (`sbc`).

   Area: Numerical computing and statistics *)
signature MCMC_DIAG =
sig
  (* Per-parameter posterior summary with HDI, quantiles, MCSE, Bulk/Tail-ESS, and split-R-hat. *)
  type param_summary = {
    name : string,
    mean : real,
    sd : real,
    hdiLo : real,
    hdiHi : real,
    q05 : real,
    median : real,
    q95 : real,
    mcseMean : real,
    mcseSd : real,
    essBulk : real,
    essTail : real,
    rHat : real
  }

  (* PSIS-LOO-CV predictive accuracy summary and per-observation Pareto-k diagnostics. *)
  type loo_result = {
    elpdLoo : real,
    se : real,
    pLoo : real,
    looIc : real,
    paretoK : Tensor.f64,
    badKCount : int,
    pointwiseElpd : Tensor.f64
  }

  (* `summarize {hdiProb} idata` computes posterior summaries across all parameters of `idata`.

     Raises: `StatsError.Error` if `hdiProb` is outside `(0, 1)` or `idata` is empty, malformed, or has fewer than 4 draws per chain. *)
  val summarize : {hdiProb : real} -> Mcmc.inference_data -> param_summary vector

  (* `rHat x` computes the Vehtari et al. (2021) rank-normalized split-R-hat diagnostic on `x`.

     Raises: `StatsError.Error` if `x` has invalid shape, non-finite values, or fewer than 4 draws per chain.

     Example: `let val x = Tensor.fromRealVector ([2, 8], RealVector.fromList [0.1, 0.7, 0.4, 0.6, 0.2, 0.8, 0.3, 0.5, 0.8, 0.2, 0.5, 0.3, 0.7, 0.1, 0.6, 0.4]) in rHat x < 1.2 end` *)
  val rHat : Tensor.f64 -> real

  (* `essBulk x` computes the bulk effective sample size on rank-normalized draws via FFT Geyer IMSE.

     Raises: `StatsError.Error` if `x` has invalid shape, non-finite values, or fewer than 4 draws per chain. *)
  val essBulk : Tensor.f64 -> real

  (* `essTail x` computes the tail effective sample size as the minimum ESS of 5% and 95% tail indicators.

     Raises: `StatsError.Error` if `x` has invalid shape, non-finite values, or fewer than 4 draws per chain. *)
  val essTail : Tensor.f64 -> real

  (* `ebfmi idata` computes the Energy Bayesian Fraction of Missing Information for each chain.

     Raises: `StatsError.Error` if `sampleStats` is absent or has fewer than 2 draws per chain. *)
  val ebfmi : Mcmc.inference_data -> real vector

  (* `hdi {prob} x` computes the shortest Highest Density Interval covering mass `prob in (0, 1)`.

     Raises: `StatsError.Error` if `prob` is outside `(0, 1)` or `x` is empty or non-finite.

     Example: `let val (lo, hi) = hdi {prob = 0.5} (Tensor.fromRealVector ([5], RealVector.fromList [0.0, 1.0, 2.0, 10.0, 20.0])) in Real.abs lo < 1.0e~12 andalso Real.abs (hi - 2.0) < 1.0e~12 end` *)
  val hdi : {prob : real} -> Tensor.f64 -> real * real

  (* `geweke {firstFrac, lastFrac} x` computes Geweke's stationarity z-score between chain segments.

     Raises: `StatsError.Error` if fractions are invalid, `x` is not a 1-D chain, or segments are too short. *)
  val geweke : {firstFrac : real, lastFrac : real} -> Tensor.f64 -> real

  (* `heidelbergerWelch x` runs Heidelberger-Welch Cramer-von Mises stationarity and half-width tests.

     Raises: `StatsError.Error` if `x` is not a 1-D chain, contains non-finite values, or has fewer than 10 draws. *)
  val heidelbergerWelch : Tensor.f64 -> {
    passed : bool,
    startIdx : int,
    pValue : real,
    halfwidthPassed : bool
  }

  (* `psisParetoK logWeights` estimates the Zhang-Stephens Pareto tail shape `k` for log importance weights.

     Raises: `StatsError.Error` if `logWeights` has fewer than 5 elements or contains non-finite values. *)
  val psisParetoK : Tensor.f64 -> real

  (* `psisLoo idata` computes Vehtari-Gelman-Gabry Pareto-smoothed importance sampling leave-one-out CV.

     Raises: `StatsError.Error` if `logLikelihood` is absent, non-finite, or has too few draws. *)
  val psisLoo : Mcmc.inference_data -> loo_result

  (* `waic idata` computes the Widely Applicable Information Criterion (WAIC2) from pointwise log-likelihoods.

     Raises: `StatsError.Error` if `logLikelihood` is absent, non-finite, or has fewer than 2 total draws. *)
  val waic : Mcmc.inference_data -> {
    elpdWaic : real,
    se : real,
    pWaic : real,
    waic : real,
    pointwiseElpd : Tensor.f64
  }

  (* `looCompare namedLoos` ranks models by `elpdLoo` with `elpdDiff`, `dSe`, and stacking weights.

     Raises: `StatsError.Error` if the list is empty, has duplicate names, or has mismatched observation counts. *)
  val looCompare : (string * loo_result) list -> {
    name : string,
    elpdLoo : real,
    elpdDiff : real,
    dSe : real,
    weight : real
  } vector

  (* `bridgeSampling {seed} (model, idata)` estimates log marginal likelihood via Meng-Wong bridge sampling.

     Raises: `StatsError.Error` on parameter mismatch, too few draws, or singular proposal covariance. *)
  val bridgeSampling : {seed : Word64.word} -> BayesModel.t * Mcmc.inference_data -> {
    logMarginalLik : real,
    relError : real
  }

  (* `bayesFactor {logMl1, logMl2}` returns `exp(logMl1 - logMl2)`.

     Raises: `StatsError.Error` if either log marginal likelihood is non-finite.

     Example: `Real.abs (bayesFactor {logMl1 = 1.0, logMl2 = 1.0} - 1.0) < 1.0e~14` *)
  val bayesFactor : {logMl1 : real, logMl2 : real} -> real

  (* `sbc cfg hooks` runs Talts et al. (2018) Simulation-Based Calibration and chi-square uniformity test.

     Raises: `StatsError.Error` on invalid configuration, resource limit violation, or shape mismatch. *)
  val sbc : {
    nSims : int,
    nRanks : int,
    seed : Word64.word
  } -> {
    priorSample : Random.gen -> Tensor.f64 * Random.gen,
    simData : Tensor.f64 * Random.gen -> 'data * Random.gen,
    fitPosterior : 'data * Random.gen -> Tensor.f64
  } -> {
    ranks : Tensor.i64,
    chi2Stat : real,
    pValue : real
  }
end
