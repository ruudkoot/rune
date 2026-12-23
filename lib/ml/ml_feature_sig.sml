(* Univariate statistical feature scoring (ANOVA F, chi-squared, and
   Kraskov/Ross KdTree mutual information), variance thresholding, k-best and
   percentile filters, model-based selection, and RFE/RFECV wrappers.

   External equivalents: scikit-learn sklearn.feature_selection
   (`VarianceThreshold`, `f_classif`, `f_regression`, `chi2`,
   `mutual_info_classif`, `mutual_info_regression`, `SelectKBest`,
   `SelectPercentile`, `SelectFromModel`, `RFE`, `RFECV`), R `FSelectorRcpp`.

   Area: Machine learning, NLP, and vision *)
signature ML_FEATURE =
sig
  (* ---- Opaque Feature Selector Types ---- *)

  (* Fitted low-variance feature filter. *)
  type variance_threshold

  (* Fitted top-k univariate feature selector. *)
  type select_k_best

  (* Fitted top-percentile univariate feature selector. *)
  type select_percentile

  (* Fitted model-importance feature selector. *)
  type select_from_model

  (* Fitted Recursive Feature Elimination (RFE) selector. *)
  type rfe_model

  (* Fitted cross-validated Recursive Feature Elimination (RFECV) selector. *)
  type rfecv_model

  (* ---- VarianceThreshold ---- *)

  (* `fitVarianceThreshold {threshold} x` removes features whose population variance is at most `threshold`.

     Raises: `MlError.MlError` on negative/non-finite `threshold`, empty data, non-finite inputs, or if all features are removed. *)
  val fitVarianceThreshold : {threshold : real} -> Tensor.f64 -> variance_threshold

  (* `transformVarianceThreshold model x` projects `x` onto features passing the variance threshold.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformVarianceThreshold : variance_threshold -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformVarianceThreshold model x` expands selected features back to full width with zeros.

     Raises: `MlError.MlError` on column mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformVarianceThreshold : variance_threshold -> Tensor.f64 -> Tensor.f64

  (* `getSupport model` returns the 1-D boolean `Tensor.mask` of selected features. *)
  val getSupport : variance_threshold -> Tensor.mask

  (* `variances model` returns the fitted 1-D per-feature population variances. *)
  val variances : variance_threshold -> Tensor.f64

  (* ---- Univariate Statistical Scoring ---- *)

  (* `fClassif (x, y)` computes one-way ANOVA F-statistics and `Dist.FisherF` p-values per feature.

     Raises: `MlError.MlError` on fewer than 2 classes, insufficient samples, shape mismatch, or non-finite inputs. *)
  val fClassif : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}

  (* `fRegression (x, y)` computes univariate linear regression F-statistics and `Dist.FisherF` p-values.

     Raises: `MlError.MlError` on fewer than 3 samples, shape mismatch, or non-finite inputs. *)
  val fRegression : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}

  (* `chi2 (x, y)` computes Pearson chi-squared statistics and `Dist.ChiSquare` p-values for non-negative `x`.

     Raises: `MlError.MlError` (`InvalidInput`) on negative entries in `x`, fewer than 2 classes, or non-finite inputs. *)
  val chi2 : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}

  (* `mutualInfoClassif {nNeighbors, seed} (x, y)` estimates discrete-continuous MI via Ross (2014) `KdTree` and `Special.digamma`.

     Raises: `MlError.MlError` on invalid `nNeighbors`, shape mismatch, or non-finite inputs. *)
  val mutualInfoClassif : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> Tensor.f64

  (* `mutualInfoRegression {nNeighbors, seed} (x, y)` estimates continuous MI via KSG I `KdTree` and `Special.digamma`.

     Raises: `MlError.MlError` on invalid `nNeighbors`, fewer than 2 samples, shape mismatch, or non-finite inputs. *)
  val mutualInfoRegression : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `miClassScoreFunc cfg` adapts `mutualInfoClassif cfg` into a score-and-pvalue function for `SelectKBest` and `SelectPercentile`. *)
  val miClassScoreFunc : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}

  (* `miRegScoreFunc cfg` adapts `mutualInfoRegression cfg` into a score-and-pvalue function for `SelectKBest` and `SelectPercentile`. *)
  val miRegScoreFunc : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}

  (* ---- SelectKBest & SelectPercentile ---- *)

  (* `fitSelectKBestClass {scoreFunc, k} (x, y)` selects the `k` highest-scoring classification features.

     Raises: `MlError.MlError` on `k < 1` or `k > nFeatures`, shape mismatch, or scoring failure. *)
  val fitSelectKBestClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                            -> Tensor.f64 * Tensor.i64 -> select_k_best

  (* `fitSelectKBestReg {scoreFunc, k} (x, y)` selects the `k` highest-scoring regression features.

     Raises: `MlError.MlError` on `k < 1` or `k > nFeatures`, shape mismatch, or scoring failure. *)
  val fitSelectKBestReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                          -> Tensor.f64 * Tensor.f64 -> select_k_best

  (* `transformSelectKBest model x` subsets `x` to the selected `k` features.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformSelectKBest : select_k_best -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformSelectKBest model x` expands selected `k` features back to full width with zeros.

     Raises: `MlError.MlError` on column mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformSelectKBest : select_k_best -> Tensor.f64 -> Tensor.f64

  (* `kBestSupport model` returns the 1-D boolean `Tensor.mask` of selected features. *)
  val kBestSupport : select_k_best -> Tensor.mask

  (* `kBestScores model` returns per-feature `scores` and `pvalues`. *)
  val kBestScores : select_k_best -> {scores : Tensor.f64, pvalues : Tensor.f64}

  (* `fitSelectPercentileClass {scoreFunc, percentile} (x, y)` selects the top `percentile` percent of classification features.

     Raises: `MlError.MlError` on `percentile` outside `(0, 100]`, shape mismatch, or scoring failure. *)
  val fitSelectPercentileClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                                 -> Tensor.f64 * Tensor.i64 -> select_percentile

  (* `fitSelectPercentileReg {scoreFunc, percentile} (x, y)` selects the top `percentile` percent of regression features.

     Raises: `MlError.MlError` on `percentile` outside `(0, 100]`, shape mismatch, or scoring failure. *)
  val fitSelectPercentileReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                               -> Tensor.f64 * Tensor.f64 -> select_percentile

  (* `transformSelectPercentile model x` subsets `x` to the selected top-percentile features.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformSelectPercentile : select_percentile -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformSelectPercentile model x` expands selected features back to full width with zeros.

     Raises: `MlError.MlError` on column mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformSelectPercentile : select_percentile -> Tensor.f64 -> Tensor.f64

  (* `percentileSupport model` returns the 1-D boolean `Tensor.mask` of selected features. *)
  val percentileSupport : select_percentile -> Tensor.mask

  (* `percentileScores model` returns per-feature `scores` and `pvalues`. *)
  val percentileScores : select_percentile -> {scores : Tensor.f64, pvalues : Tensor.f64}

  (* ---- Model-Based Selection & Recursive Feature Elimination ---- *)

  (* `ridgeImportance {alpha} (x, y)` fits `MlLinear.fitRidge` and returns absolute coefficient magnitudes.

     Raises: `MlError.MlError` on invalid `alpha`, shape mismatch, or non-finite inputs. *)
  val ridgeImportance : {alpha : real} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `lassoImportance {alpha} (x, y)` fits `MlLinear.fitLasso` and returns absolute coefficient magnitudes.

     Raises: `MlError.MlError` on invalid `alpha`, shape mismatch, or non-finite inputs. *)
  val lassoImportance : {alpha : real} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `logisticImportance {c} (x, y)` fits `MlLinear.fitLogistic` and returns per-feature L1-aggregated coefficient magnitudes.

     Raises: `MlError.MlError` on invalid `c`, fewer than 2 classes, shape mismatch, or non-finite inputs. *)
  val logisticImportance : {c : real} -> Tensor.f64 * Tensor.i64 -> Tensor.f64

  (* `fitSelectFromModelClass cfg (x, y)` selects features whose model importance meets `threshold` (`NONE` = mean).

     Raises: `MlError.MlError` on invalid `maxFeatures` or `threshold`, empty selection, or estimator failure. *)
  val fitSelectFromModelClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                                -> Tensor.f64 * Tensor.i64 -> select_from_model

  (* `fitSelectFromModelReg cfg (x, y)` selects regression features whose model importance meets `threshold` (`NONE` = mean).

     Raises: `MlError.MlError` on invalid `maxFeatures` or `threshold`, empty selection, or estimator failure. *)
  val fitSelectFromModelReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                              -> Tensor.f64 * Tensor.f64 -> select_from_model

  (* `transformSelectFromModel model x` subsets `x` to the model-selected features.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformSelectFromModel : select_from_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformSelectFromModel model x` expands selected features back to full width with zeros.

     Raises: `MlError.MlError` on column mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformSelectFromModel : select_from_model -> Tensor.f64 -> Tensor.f64

  (* `fromModelSupport model` returns the 1-D boolean `Tensor.mask` of selected features. *)
  val fromModelSupport : select_from_model -> Tensor.mask

  (* `fromModelImportances model` returns the 1-D feature importance vector computed during fitting. *)
  val fromModelImportances : select_from_model -> Tensor.f64

  (* `fitRfeClass cfg (x, y)` recursively eliminates the lowest-importance features down to `nFeaturesToSelect`.

     Raises: `MlError.MlError` on invalid `nFeaturesToSelect` or `step`, shape mismatch, or estimator failure. *)
  val fitRfeClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
                    -> Tensor.f64 * Tensor.i64 -> rfe_model

  (* `fitRfeReg cfg (x, y)` recursively eliminates the lowest-importance regression features down to `nFeaturesToSelect`.

     Raises: `MlError.MlError` on invalid `nFeaturesToSelect` or `step`, shape mismatch, or estimator failure. *)
  val fitRfeReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
                  -> Tensor.f64 * Tensor.f64 -> rfe_model

  (* `transformRfe model x` subsets `x` to the features retained by RFE.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformRfe : rfe_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformRfe model x` expands RFE-selected features back to full width with zeros.

     Raises: `MlError.MlError` on column mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformRfe : rfe_model -> Tensor.f64 -> Tensor.f64

  (* `rfeSupport model` returns the 1-D boolean `Tensor.mask` of RFE-selected features. *)
  val rfeSupport : rfe_model -> Tensor.mask

  (* `rfeRanking model` returns 1-D `Tensor.i64` feature rankings (`1` for selected, `> 1` for eliminated). *)
  val rfeRanking : rfe_model -> Tensor.i64

  (* `fitRfecvClass cfg (x, y)` selects the optimal RFE subset size via stratified cross-validation.

     Raises: `MlError.MlError` on invalid `minFeaturesToSelect`, `step`, or `cv`, or estimator failure. *)
  val fitRfecvClass : {estimator : MlPipe.classifier_spec, fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                      -> Tensor.f64 * Tensor.i64 -> rfecv_model

  (* `fitRfecvReg cfg (x, y)` selects the optimal RFE subset size via K-fold cross-validation.

     Raises: `MlError.MlError` on invalid `minFeaturesToSelect`, `step`, or `cv`, or estimator failure. *)
  val fitRfecvReg : {estimator : MlPipe.regressor_spec, fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                    -> Tensor.f64 * Tensor.f64 -> rfecv_model

  (* `transformRfecv model x` subsets `x` to the optimal CV-selected feature subset.

     Raises: `MlError.MlError` on feature mismatch, invalid shape, or non-finite inputs. *)
  val transformRfecv : rfecv_model -> Tensor.f64 -> Tensor.f64

  (* `inverseTransformRfecv model x` expands RFECV-selected features back to full width with zeros.

     Raises: `MlError.MlError` on column mismatch, invalid shape, or non-finite inputs. *)
  val inverseTransformRfecv : rfecv_model -> Tensor.f64 -> Tensor.f64

  (* `rfecvSupport model` returns the 1-D boolean `Tensor.mask` of RFECV-selected features. *)
  val rfecvSupport : rfecv_model -> Tensor.mask

  (* `rfecvRanking model` returns 1-D `Tensor.i64` feature rankings (`1` for selected). *)
  val rfecvRanking : rfecv_model -> Tensor.i64

  (* `rfecvGridScores model` returns evaluated subset sizes `nFeatures` and mean CV `meanScores`. *)
  val rfecvGridScores : rfecv_model -> {nFeatures : Tensor.i64, meanScores : Tensor.f64}

  (* ---- MlPipe Adapters ---- *)

  (* `asVarianceThreshold cfg` wraps `VarianceThreshold` as an `MlPipe.transformer_spec`. *)
  val asVarianceThreshold : {threshold : real} -> MlPipe.transformer_spec

  (* `asSelectKBestClass cfg` wraps classification `SelectKBest` as an `MlPipe.transformer_spec`. *)
  val asSelectKBestClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                           -> MlPipe.transformer_spec

  (* `asSelectKBestReg cfg` wraps regression `SelectKBest` as an `MlPipe.transformer_spec` expecting regression targets in the 3rd fit argument. *)
  val asSelectKBestReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                         -> MlPipe.transformer_spec

  (* `asSelectPercentileClass cfg` wraps classification `SelectPercentile` as an `MlPipe.transformer_spec`. *)
  val asSelectPercentileClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                                -> MlPipe.transformer_spec

  (* `asSelectPercentileReg cfg` wraps regression `SelectPercentile` as an `MlPipe.transformer_spec` expecting regression targets in the 3rd fit argument. *)
  val asSelectPercentileReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                              -> MlPipe.transformer_spec

  (* `asSelectFromModelClass cfg` wraps classification `SelectFromModel` as an `MlPipe.transformer_spec`. *)
  val asSelectFromModelClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                               -> MlPipe.transformer_spec

  (* `asSelectFromModelReg cfg` wraps regression `SelectFromModel` as an `MlPipe.transformer_spec` expecting regression targets in the 3rd fit argument. *)
  val asSelectFromModelReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                             -> MlPipe.transformer_spec

  (* `asRfeClass cfg` wraps classification `RFE` as an `MlPipe.transformer_spec`. *)
  val asRfeClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
                   -> MlPipe.transformer_spec

  (* `asRfeReg cfg` wraps regression `RFE` as an `MlPipe.transformer_spec` expecting regression targets in the 3rd fit argument. *)
  val asRfeReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
                 -> MlPipe.transformer_spec

  (* `asRfecvClass cfg` wraps classification `RFECV` as an `MlPipe.transformer_spec`. *)
  val asRfecvClass : {estimator : MlPipe.classifier_spec, fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                     -> MlPipe.transformer_spec

  (* `asRfecvReg cfg` wraps regression `RFECV` as an `MlPipe.transformer_spec` expecting regression targets in the 3rd fit argument. *)
  val asRfecvReg : {estimator : MlPipe.regressor_spec, fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                   -> MlPipe.transformer_spec
end
