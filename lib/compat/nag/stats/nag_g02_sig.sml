(* NAG Mark 31.1 Chapter `G02` compatibility facade: nearest correlation
   matrices, Pearson/partial/MCD correlation, OLS/GLM/robust/quantile/Ridge/
   LARS/PLS/PCR regression, and stepwise/best-subsets selection.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G02` (`g02aa`, `g02ab`, `g02aj`, `g02ak`,
   `g02ap`, `g02bx`, `g02by`, `g02da`, `g02ee`, `g02ef`, `g02ga`, `g02ha`,
   `g02hl`, `g02ka`, `g02la`, `g02ma`, `g02qg`); `StatsMultivar`, `Regression`,
   `Glm`. *)
signature NAG_G02 =
sig
  (* `g02aa args` computes the unweighted nearest correlation matrix (`StatsMultivar.nearestCorrelation`).

     Equivalents: NAG `g02aa` (`nag_correg_corrmat_nearest`). *)
  val g02aa : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result

  (* `nag_correg_corrmat_nearest args` computes the nearest correlation matrix (`g02aa`). *)
  val nag_correg_corrmat_nearest : {limits : StatsLimits.t, matrix : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result

  (* `g02ab args` computes the weighted nearest correlation matrix (`StatsMultivar.nearestCorrelation`).

     Equivalents: NAG `g02ab` (`nag_correg_corrmat_nearest_weighted`). *)
  val g02ab : {limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result

  (* `nag_correg_corrmat_nearest_weighted args` computes the weighted nearest correlation matrix (`g02ab`). *)
  val nag_correg_corrmat_nearest_weighted : {limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64, tol : real, maxIter : int} -> StatsMultivar.nearest_corr_result

  (* `g02aj args` computes the nearest correlation matrix with minimum eigenvalue bound (`StatsMultivar.nearestCorrelation`).

     Equivalents: NAG `g02aj` (`nag_correg_corrmat_nearest_bounded`). *)
  val g02aj : {
    limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64 option,
    minEigenvalue : real, tol : real, maxIter : int
  } -> StatsMultivar.nearest_corr_result

  (* `nag_correg_corrmat_nearest_bounded args` computes the eigenvalue-bounded nearest correlation matrix (`g02aj`). *)
  val nag_correg_corrmat_nearest_bounded : {
    limits : StatsLimits.t, matrix : Tensor.f64, weights : Tensor.f64 option,
    minEigenvalue : real, tol : real, maxIter : int
  } -> StatsMultivar.nearest_corr_result

  (* `g02ak args` computes the fixed-rank or factor-structure nearest correlation matrix (`StatsMultivar.nearestCorrelationFixedRank`).

     Equivalents: NAG `g02ak` (`nag_correg_corrmat_nearest_rank`). *)
  val g02ak : {
    limits : StatsLimits.t, matrix : Tensor.f64, rank : int,
    strictRank : bool, minDiag : real, tol : real, maxIter : int
  } -> StatsMultivar.fixed_rank_corr_result

  (* `nag_correg_corrmat_nearest_rank args` computes the fixed-rank nearest correlation matrix (`g02ak`). *)
  val nag_correg_corrmat_nearest_rank : {
    limits : StatsLimits.t, matrix : Tensor.f64, rank : int,
    strictRank : bool, minDiag : real, tol : real, maxIter : int
  } -> StatsMultivar.fixed_rank_corr_result

  (* `g02ap args` computes the nearest correlation matrix fixing masked target entries (`StatsMultivar.nearestCorrelationTarget`).

     Equivalents: NAG `g02ap` (`nag_correg_corrmat_nearest_target`). *)
  val g02ap : {
    limits : StatsLimits.t, matrix : Tensor.f64, fixedMask : Tensor.mask,
    minEigenvalue : real, tol : real, maxIter : int
  } -> StatsMultivar.nearest_corr_result

  (* `nag_correg_corrmat_nearest_target args` computes the fixed-target nearest correlation matrix (`g02ap`). *)
  val nag_correg_corrmat_nearest_target : {
    limits : StatsLimits.t, matrix : Tensor.f64, fixedMask : Tensor.mask,
    minEigenvalue : real, tol : real, maxIter : int
  } -> StatsMultivar.nearest_corr_result

  (* `g02bx series` computes the sample Pearson correlation matrix (`Stats.corMatrix`).

     Equivalents: NAG `g02bx` (`nag_correg_coeffs_pearson`). *)
  val g02bx : real vector vector -> RealVector.vector vector

  (* `nag_correg_coeffs_pearson series` computes the sample Pearson correlation matrix (`g02bx`). *)
  val nag_correg_coeffs_pearson : real vector vector -> RealVector.vector vector

  (* `g02by args` computes the partial correlation matrix and significance tests (`StatsMultivar.partialCorrelation`).

     Equivalents: NAG `g02by` (`nag_correg_coeffs_pearson_partial`). *)
  val g02by : {limits : StatsLimits.t, data : Tensor.f64} -> StatsMultivar.partial_corr_result

  (* `nag_correg_coeffs_pearson_partial args` computes the partial correlation matrix (`g02by`). *)
  val nag_correg_coeffs_pearson_partial : {limits : StatsLimits.t, data : Tensor.f64} -> StatsMultivar.partial_corr_result

  (* `g02da args` fits ordinary or weighted least-squares linear regression (`Regression.fitOls`).

     Equivalents: NAG `g02da` (`nag_correg_linregm_fit`). *)
  val g02da : {
    x : Tensor.f64, y : Tensor.f64, weights : Tensor.f64 option,
    featureNames : string vector option, covType : Regression.cov_type, alpha : real
  } -> Regression.ols_fit

  (* `nag_correg_linregm_fit args` fits linear regression (`g02da`). *)
  val nag_correg_linregm_fit : {
    x : Tensor.f64, y : Tensor.f64, weights : Tensor.f64 option,
    featureNames : string vector option, covType : Regression.cov_type, alpha : real
  } -> Regression.ols_fit

  (* `g02ee args` runs forward, backward, or bidirectional stepwise regression (`StatsMultivar.stepwiseRegression`).

     Equivalents: NAG `g02ee` (`nag_correg_linregm_fit_stepwise`). *)
  val g02ee : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
    direction : StatsMultivar.stepwise_direction, criterion : StatsMultivar.subset_criterion, maxSteps : int option
  } -> StatsMultivar.stepwise_result

  (* `nag_correg_linregm_fit_stepwise args` runs stepwise regression (`g02ee`). *)
  val nag_correg_linregm_fit_stepwise : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
    direction : StatsMultivar.stepwise_direction, criterion : StatsMultivar.subset_criterion, maxSteps : int option
  } -> StatsMultivar.stepwise_result

  (* `g02ef args` finds globally optimal regression subsets via Furnival-Wilson leaps-and-bounds (`StatsMultivar.bestSubsets`).

     Equivalents: NAG `g02ef` (`nag_correg_linregs_all`). *)
  val g02ef : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
    maxSize : int option, criterion : StatsMultivar.subset_criterion
  } -> StatsMultivar.best_subsets_result

  (* `nag_correg_linregs_all args` finds globally optimal regression subsets (`g02ef`). *)
  val nag_correg_linregs_all : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
    maxSize : int option, criterion : StatsMultivar.subset_criterion
  } -> StatsMultivar.best_subsets_result

  (* `g02ha cfg data` fits robust M-estimation regression (`Regression.fitRobustM`).

     Equivalents: NAG `g02ha` (`nag_correg_robustm_fit`). *)
  val g02ha : {norm : Regression.robust_norm, maxIter : int, tol : real} -> {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -> Regression.robust_fit

  (* `nag_correg_robustm_fit cfg data` fits robust M-estimation regression (`g02ha`). *)
  val nag_correg_robustm_fit : {norm : Regression.robust_norm, maxIter : int, tol : real} -> {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -> Regression.robust_fit

  (* `g02hl args` computes Fast-MCD robust location, covariance, and correlation (`StatsMultivar.mcdRobustCov`).

     Equivalents: NAG `g02hl` (`nag_robust_cov_mcd`). *)
  val g02hl : {
    limits : StatsLimits.t, data : Tensor.f64, alpha : real, nTrials : int, rng : Random.gen
  } -> StatsMultivar.mcd_result

  (* `nag_robust_cov_mcd args` computes Fast-MCD robust covariance (`g02hl`). *)
  val nag_robust_cov_mcd : {
    limits : StatsLimits.t, data : Tensor.f64, alpha : real, nTrials : int, rng : Random.gen
  } -> StatsMultivar.mcd_result

  (* `g02ka args` fits SVD Ridge regression (`StatsMultivar.ridgeFit`).

     Equivalents: NAG `g02ka` (`nag_correg_ridge`). *)
  val g02ka : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lambda : real, fitIntercept : bool
  } -> {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}

  (* `nag_correg_ridge args` fits Ridge regression (`g02ka`). *)
  val nag_correg_ridge : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lambda : real, fitIntercept : bool
  } -> {coef : Tensor.f64, intercept : real, dfEff : real, gcv : real}

  (* `g02la args` fits NIPALS or SIMPLS Partial Least Squares regression (`StatsMultivar.plsFit`).

     Equivalents: NAG `g02la` (`nag_correg_pls_orth_scores`). *)
  val g02la : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
    nComponents : int, method : StatsMultivar.pls_method, scale : bool
  } -> StatsMultivar.pls_result

  (* `nag_correg_pls_orth_scores args` fits PLS regression (`g02la`). *)
  val nag_correg_pls_orth_scores : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64,
    nComponents : int, method : StatsMultivar.pls_method, scale : bool
  } -> StatsMultivar.pls_result

  (* `g02lb args` fits Principal Component Regression (`StatsMultivar.pcrFit`). *)
  val g02lb : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, nComponents : int, standardize : bool
  } -> StatsMultivar.pcr_result

  (* `nag_correg_pcr args` fits Principal Component Regression (`g02lb`). *)
  val nag_correg_pcr : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, nComponents : int, standardize : bool
  } -> StatsMultivar.pcr_result

  (* `g02ma args` computes the LARS / LASSO piecewise-linear path (`StatsMultivar.larsPath`).

     Equivalents: NAG `g02ma` (`nag_correg_lars`). *)
  val g02ma : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lassoMode : bool, maxSteps : int option
  } -> {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}

  (* `nag_correg_lars args` computes the LARS / LASSO regularization path (`g02ma`). *)
  val nag_correg_lars : {
    limits : StatsLimits.t, x : Tensor.f64, y : Tensor.f64, lassoMode : bool, maxSteps : int option
  } -> {alphas : RealVector.vector, coefPath : Tensor.f64, activeOrder : int vector}

  (* `g02qg cfg data` fits linear quantile regression (`Regression.fitQuantile`).

     Equivalents: NAG `g02qg` (`nag_correg_quantile_linreg`). *)
  val g02qg : {tau : real, seMethod : string, bootstrapReps : int, seed : Word64.word, alpha : real} -> {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -> Regression.quantile_fit

  (* `nag_correg_quantile_linreg cfg data` fits linear quantile regression (`g02qg`). *)
  val nag_correg_quantile_linreg : {tau : real, seMethod : string, bootstrapReps : int, seed : Word64.word, alpha : real} -> {
    x : Tensor.f64, y : Tensor.f64, featureNames : string vector option
  } -> Regression.quantile_fit
end
