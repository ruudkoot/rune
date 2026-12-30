(* Censored and grouped univariate MLE with profile-likelihood confidence
   intervals, Huber Proposal-2 simultaneous location/scale M-estimation,
   trimmed and Winsorized means, and Peirce's outlier criterion (`G07`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G07` (`g07bb`, `g07be`, `g07da`, `g07db`,
   `g07dd`); R `MASS::hubers`, `fitdistrplus::fitdistcens`; Peirce (1852);
   Ross (2003). *)
signature STATS_ROBUST =
sig
  (* Observation type for exact, right-, left-, or interval-censored univariate data. *)
  datatype censor_obs =
      ObsExact of real           (* Exact uncensored observation `X = x`. *)
    | ObsRight of real           (* Right-censored observation `X >= c`. *)
    | ObsLeft of real            (* Left-censored observation `X <= c`. *)
    | ObsInterval of real * real (* Interval-censored observation `lo <= X <= hi`. *)

  (* Fitted two-parameter censored/grouped MLE with Hessian SEs and profile-likelihood CIs. *)
  type censored_fit = {
    family : string,
    paramNames : string vector,
    params : RealVector.vector,
    se : RealVector.vector,
    profileCi : (real * real) vector,
    logLik : real,
    aic : real,
    bic : real,
    nObs : int,
    nExact : int,
    nCensored : int,
    converged : bool
  }

  (* ---- Censored & Grouped Parametric MLE with Profile CIs (`G07`) ---- *)

  (* `fitCensoredNormal {obs, confLevel, maxIter, tol}` fits Normal `(mu, sigma)` by MLE under exact/right/left/interval censoring with profile-likelihood CIs.

     Raises: `StatsError.Error` on empty/non-finite observations, invalid intervals or `confLevel`, or convergence failure.

     Equivalents: NAG `g07bb` (`nag_univar_normal_censored`). *)
  val fitCensoredNormal : {
    obs : censor_obs vector,
    confLevel : real,
    maxIter : int,
    tol : real
  } -> censored_fit

  (* `fitGroupedNormal {edges, counts, confLevel, maxIter, tol}` fits Normal `(mu, sigma)` to grouped frequency bins `[edges[i], edges[i+1]]` with counts.

     Outer edges may be `Real.negInf` or `Real.posInf`.

     Raises: `StatsError.Error` on invalid edges, negative counts, zero total count, or invalid `confLevel`.

     Equivalents: NAG `g07bb`. *)
  val fitGroupedNormal : {
    edges : RealVector.vector,
    counts : int vector,
    confLevel : real,
    maxIter : int,
    tol : real
  } -> censored_fit

  (* `fitCensoredWeibull {obs, confLevel, maxIter, tol}` fits Weibull `(shape, scale)` to positive censored/interval observations with profile-likelihood CIs.

     Raises: `StatsError.Error` on non-positive values, empty data, invalid intervals, or convergence failure.

     Equivalents: NAG `g07be` (`nag_univar_weibull_censored`). *)
  val fitCensoredWeibull : {
    obs : censor_obs vector,
    confLevel : real,
    maxIter : int,
    tol : real
  } -> censored_fit

  (* `fitCensoredGpd {obs, threshold, confLevel, maxIter, tol}` fits Generalized Pareto `(scale, shape)` above `threshold` under censoring with profile CIs.

     Raises: `StatsError.Error` on observations below `threshold`, empty data, invalid intervals, or convergence failure. *)
  val fitCensoredGpd : {
    obs : censor_obs vector,
    threshold : real,
    confLevel : real,
    maxIter : int,
    tol : real
  } -> censored_fit

  (* ---- Robust Location/Scale Estimators & Outlier Detection (`G07`) ---- *)

  (* `huberProposal2 {k, maxIter, tol} xs` computes Huber's Proposal-2 simultaneous M-estimator of location and scale with tuning constant `k > 0`.

     Raises: `StatsError.Error` on empty/non-finite data, zero MAD scale, or invalid `k`/`maxIter`/`tol`.

     Equivalents: NAG `g07db` (`nag_robust_1var_mestim`); R `MASS::hubers`. *)
  val huberProposal2 : {k : real, maxIter : int, tol : real} -> real vector -> {
    location : real,
    scale : real,
    seLocation : real,
    iterations : int,
    converged : bool
  }

  (* `trimmedMean {trim, confLevel} xs` computes the symmetric `trim`-trimmed mean and Tukey-McLaughlin Student-t confidence interval.

     Requires `trim in [0.0, 0.5)`.

     Raises: `StatsError.Error` on empty/non-finite data, invalid `trim` or `confLevel`, or fewer than 2 remaining observations.

     Equivalents: NAG `g07dd` (`nag_univar_trimmed_mean`); R `mean(x, trim = ...)`. *)
  val trimmedMean : {trim : real, confLevel : real} -> real vector -> {
    mean : real,
    se : real,
    df : int,
    ciLo : real,
    ciHi : real,
    nTrimmedEach : int
  }

  (* `winsorizedMean {trim, confLevel} xs` computes the symmetric `trim`-Winsorized mean, Winsorized variance, and confidence interval.

     Requires `trim in [0.0, 0.5)`.

     Raises: `StatsError.Error` on empty/non-finite data, invalid `trim` or `confLevel`, or insufficient observations. *)
  val winsorizedMean : {trim : real, confLevel : real} -> real vector -> {
    mean : real,
    variance : real,
    se : real,
    df : int,
    ciLo : real,
    ciHi : real,
    nWinsorizedEach : int
  }

  (* `peirceOutlierTest {nParams, maxOutliers} xs` applies Peirce's criterion to iteratively identify suspect outliers in `xs`.

     `nParams` is the number of fitted model parameters (`>= 1`, typically `1` for sample mean).

     Raises: `StatsError.Error` on insufficient data (`n <= nParams + 1`), zero variance, non-finite inputs, or invalid options.

     Equivalents: NAG `g07da`; `Peirce (1852)` / `Ross (2003)`. *)
  val peirceOutlierTest : {nParams : int, maxOutliers : int option} -> real vector -> {
    outlierIndices : int vector,
    cutoffZ : real,
    mean : real,
    sd : real,
    nOutliers : int
  }
end
