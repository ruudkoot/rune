(* NAG Mark 31.1 Chapter `G07` compatibility facade: censored and grouped
   univariate Normal, Weibull, and GPD MLE with profile CIs, Huber Proposal-2
   location/scale M-estimation, trimmed/Winsorized means, and Peirce outliers.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G07` (`g07bb`, `g07bc`, `g07be`, `g07bf`,
   `g07da`, `g07db`, `g07dd`, `g07de`); `StatsRobust`. *)
signature NAG_G07 =
sig
  (* `g07bb args` fits Normal `(mu, sigma)` under censoring with profile CIs (`StatsRobust.fitCensoredNormal`).

     Equivalents: NAG `g07bb` (`nag_univar_normal_censored`). *)
  val g07bb : {
    obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `nag_univar_normal_censored args` fits censored Normal MLE (`g07bb`). *)
  val nag_univar_normal_censored : {
    obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `g07bc args` fits Normal `(mu, sigma)` to grouped frequency bins (`StatsRobust.fitGroupedNormal`). *)
  val g07bc : {
    edges : RealVector.vector, counts : int vector, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `nag_univar_normal_grouped args` fits grouped Normal MLE (`g07bc`). *)
  val nag_univar_normal_grouped : {
    edges : RealVector.vector, counts : int vector, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `g07be args` fits Weibull `(shape, scale)` under censoring with profile CIs (`StatsRobust.fitCensoredWeibull`).

     Equivalents: NAG `g07be` (`nag_univar_weibull_censored`). *)
  val g07be : {
    obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `nag_univar_weibull_censored args` fits censored Weibull MLE (`g07be`). *)
  val nag_univar_weibull_censored : {
    obs : StatsRobust.censor_obs vector, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `g07bf args` fits Generalized Pareto `(scale, shape)` under censoring (`StatsRobust.fitCensoredGpd`). *)
  val g07bf : {
    obs : StatsRobust.censor_obs vector, threshold : real, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `nag_univar_gpd_censored args` fits censored GPD MLE (`g07bf`). *)
  val nag_univar_gpd_censored : {
    obs : StatsRobust.censor_obs vector, threshold : real, confLevel : real, maxIter : int, tol : real
  } -> StatsRobust.censored_fit

  (* `g07da opts xs` runs Peirce's outlier criterion (`StatsRobust.peirceOutlierTest`). *)
  val g07da : {nParams : int, maxOutliers : int option} -> real vector -> {
    outlierIndices : int vector, cutoffZ : real, mean : real, sd : real, nOutliers : int
  }

  (* `nag_outlier_peirce opts xs` runs Peirce's outlier criterion (`g07da`). *)
  val nag_outlier_peirce : {nParams : int, maxOutliers : int option} -> real vector -> {
    outlierIndices : int vector, cutoffZ : real, mean : real, sd : real, nOutliers : int
  }

  (* `g07db opts xs` computes Huber Proposal-2 simultaneous location/scale M-estimates (`StatsRobust.huberProposal2`).

     Equivalents: NAG `g07db` (`nag_robust_1var_mestim`). *)
  val g07db : {k : real, maxIter : int, tol : real} -> real vector -> {
    location : real, scale : real, seLocation : real, iterations : int, converged : bool
  }

  (* `nag_robust_1var_mestim opts xs` computes Huber Proposal-2 M-estimates (`g07db`). *)
  val nag_robust_1var_mestim : {k : real, maxIter : int, tol : real} -> real vector -> {
    location : real, scale : real, seLocation : real, iterations : int, converged : bool
  }

  (* `g07dd opts xs` computes the symmetric trimmed mean and Student-t CI (`StatsRobust.trimmedMean`).

     Equivalents: NAG `g07dd` (`nag_univar_trimmed_mean`). *)
  val g07dd : {trim : real, confLevel : real} -> real vector -> {
    mean : real, se : real, df : int, ciLo : real, ciHi : real, nTrimmedEach : int
  }

  (* `nag_univar_trimmed_mean opts xs` computes the trimmed mean and CI (`g07dd`). *)
  val nag_univar_trimmed_mean : {trim : real, confLevel : real} -> real vector -> {
    mean : real, se : real, df : int, ciLo : real, ciHi : real, nTrimmedEach : int
  }

  (* `g07de opts xs` computes the symmetric Winsorized mean and CI (`StatsRobust.winsorizedMean`). *)
  val g07de : {trim : real, confLevel : real} -> real vector -> {
    mean : real, variance : real, se : real, df : int, ciLo : real, ciHi : real, nWinsorizedEach : int
  }

  (* `nag_univar_winsorized_mean opts xs` computes the Winsorized mean and CI (`g07de`). *)
  val nag_univar_winsorized_mean : {trim : real, confLevel : real} -> real vector -> {
    mean : real, variance : real, se : real, df : int, ciLo : real, ciHi : real, nWinsorizedEach : int
  }
end
