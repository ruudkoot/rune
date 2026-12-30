(* NAG Mark 31.1 Chapter G02 compatibility facade.

   Implements: NAG_G02 *)
structure NagG02 :> NAG_G02 =
struct
  fun g02aa {limits, matrix, tol, maxIter} =
    StatsMultivar.nearestCorrelation {
      limits = limits, matrix = matrix, weights = NONE, minEigenvalue = 0.0, tol = tol, maxIter = maxIter
    }
  val nag_correg_corrmat_nearest = g02aa

  fun g02ab {limits, matrix, weights, tol, maxIter} =
    StatsMultivar.nearestCorrelation {
      limits = limits, matrix = matrix, weights = SOME weights, minEigenvalue = 0.0, tol = tol, maxIter = maxIter
    }
  val nag_correg_corrmat_nearest_weighted = g02ab

  val g02aj = StatsMultivar.nearestCorrelation
  val nag_correg_corrmat_nearest_bounded = g02aj

  val g02ak = StatsMultivar.nearestCorrelationFixedRank
  val nag_correg_corrmat_nearest_rank = g02ak

  val g02ap = StatsMultivar.nearestCorrelationTarget
  val nag_correg_corrmat_nearest_target = g02ap

  val g02bx = Stats.corMatrix
  val nag_correg_coeffs_pearson = g02bx

  val g02by = StatsMultivar.partialCorrelation
  val nag_correg_coeffs_pearson_partial = g02by

  val g02da = Regression.fitOls
  val nag_correg_linregm_fit = g02da

  val g02ee = StatsMultivar.stepwiseRegression
  val nag_correg_linregm_fit_stepwise = g02ee

  val g02ef = StatsMultivar.bestSubsets
  val nag_correg_linregs_all = g02ef

  val g02ha = Regression.fitRobustM
  val nag_correg_robustm_fit = g02ha

  val g02hl = StatsMultivar.mcdRobustCov
  val nag_robust_cov_mcd = g02hl

  val g02ka = StatsMultivar.ridgeFit
  val nag_correg_ridge = g02ka

  val g02la = StatsMultivar.plsFit
  val nag_correg_pls_orth_scores = g02la

  val g02lb = StatsMultivar.pcrFit
  val nag_correg_pcr = g02lb

  val g02ma = StatsMultivar.larsPath
  val nag_correg_lars = g02ma

  val g02qg = Regression.fitQuantile
  val nag_correg_quantile_linreg = g02qg
end
