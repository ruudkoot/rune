(* Classification, regression, clustering, ranking, and probability calibration
   evaluation metrics plus composable scorer objects for cross-validation and
   hyperparameter optimization.

   Area: Machine learning, NLP, and vision *)
signature ML_METRICS =
sig
  (* Averaging strategy for multiclass classification metrics. *)
  datatype average =
      AvgBinary   (* Binary positive-class score (requires at most two classes). *)
    | AvgMicro    (* Global micro-averaged counts across all classes. *)
    | AvgMacro    (* Unweighted arithmetic mean across all classes. *)
    | AvgWeighted (* Support-weighted mean across all classes. *)

  (* Multiclass ROC AUC reduction strategy. *)
  datatype multi_class_roc =
      RocOvr (* One-vs-Rest ROC AUC per class. *)
    | RocOvo (* Pairwise One-vs-One ROC AUC across all class pairs. *)

  (* Per-class row of a classification report. *)
  type class_report_row = {
    label : Int64.int,
    precision : real,
    recall : real,
    f1 : real,
    support : int
  }

  (* Full classification report summarizing per-class and aggregate scores. *)
  type class_report = {
    rows : class_report_row vector,
    accuracy : real,
    macroAvg : {precision : real, recall : real, f1 : real},
    weightedAvg : {precision : real, recall : real, f1 : real},
    totalSupport : int
  }

  (* Composable classification scorer record for cross-validation and HPO. *)
  type class_scorer = {
    name : string,
    needsProba : bool,
    score : {yTrue : Tensor.i64, yPred : Tensor.i64, yProba : Tensor.f64 option} -> real
  }

  (* Composable regression scorer record for cross-validation and HPO. *)
  type reg_scorer = {
    name : string,
    score : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
  }

  (* ---- Classification Metrics ---- *)

  (* `accuracy {yTrue, yPred, sampleWeight}` computes weighted or unweighted classification accuracy.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or invalid weights. *)
  val accuracy : {yTrue : Tensor.i64, yPred : Tensor.i64, sampleWeight : Tensor.f64 option} -> real

  (* `balancedAccuracy {yTrue, yPred, sampleWeight}` computes the average per-class recall.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or invalid weights. *)
  val balancedAccuracy : {yTrue : Tensor.i64, yPred : Tensor.i64, sampleWeight : Tensor.f64 option} -> real

  (* `confusionMatrix {yTrue, yPred, labels}` computes the `[K, K]` integer confusion matrix and sorted label vector.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or duplicate `labels`. *)
  val confusionMatrix : {yTrue : Tensor.i64, yPred : Tensor.i64, labels : Tensor.i64 option} -> {labels : Tensor.i64, matrix : Tensor.i64}

  (* `precision {average, yTrue, yPred}` computes classification precision under `average`.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-binary data with `AvgBinary`. *)
  val precision : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* `recall {average, yTrue, yPred}` computes classification recall under `average`.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-binary data with `AvgBinary`. *)
  val recall : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* `f1 {average, yTrue, yPred}` computes the harmonic F1 score under `average`.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-binary data with `AvgBinary`. *)
  val f1 : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* `fbeta {beta, average, yTrue, yPred}` computes the F-beta score weighting recall by `beta > 0`.

     Raises: `MlError.MlError` on invalid `beta`, shape mismatch, or non-binary data with `AvgBinary`. *)
  val fbeta : {beta : real, average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* `classificationReport {yTrue, yPred}` builds per-class precision, recall, F1, support, and macro/weighted averages.

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val classificationReport : {yTrue : Tensor.i64, yPred : Tensor.i64} -> class_report

  (* `rocCurve {yTrue, yScore}` computes binary `(fpr, tpr, thresholds)` ROC curve coordinates.

     Raises: `MlError.MlError` on shape mismatch, non-finite scores, or non-binary `yTrue`. *)
  val rocCurve : {yTrue : Tensor.i64, yScore : Tensor.f64} -> {fpr : Tensor.f64, tpr : Tensor.f64, thresholds : Tensor.f64}

  (* `rocAuc {yTrue, yScore}` computes the area under the binary ROC curve via trapezoidal integration.

     Raises: `MlError.MlError` on shape mismatch, non-finite scores, or single-class/non-binary `yTrue`. *)
  val rocAuc : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real

  (* `rocAucMulticlass {multiClass, average, yTrue, yProba}` computes OvR or OvO multiclass ROC AUC.

     Raises: `MlError.MlError` on shape mismatch, non-finite probabilities, or invalid configuration. *)
  val rocAucMulticlass : {multiClass : multi_class_roc, average : average, yTrue : Tensor.i64, yProba : Tensor.f64} -> real

  (* `prCurve {yTrue, yScore}` computes binary `(precision, recall, thresholds)` precision-recall curve coordinates.

     Raises: `MlError.MlError` on shape mismatch, non-finite scores, or non-binary `yTrue`. *)
  val prCurve : {yTrue : Tensor.i64, yScore : Tensor.f64} -> {precision : Tensor.f64, recall : Tensor.f64, thresholds : Tensor.f64}

  (* `averagePrecision {yTrue, yScore}` computes average precision summarizing the precision-recall curve.

     Raises: `MlError.MlError` on shape mismatch, non-finite scores, or single-class/non-binary `yTrue`. *)
  val averagePrecision : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real

  (* `logLoss {eps, yTrue, yProba}` computes cross-entropy log-loss with probability clipping `eps`.

     Raises: `MlError.MlError` on invalid `eps`, shape mismatch, non-finite input, or invalid labels. *)
  val logLoss : {eps : real, yTrue : Tensor.i64, yProba : Tensor.f64} -> real

  (* `brierScore {yTrue, yProb}` computes mean squared error of binary predicted probabilities `yProb`.

     Raises: `MlError.MlError` on shape mismatch, non-finite input, or non-binary labels. *)
  val brierScore : {yTrue : Tensor.i64, yProb : Tensor.f64} -> real

  (* `matthewsCorrcoef {yTrue, yPred}` computes the Matthews correlation coefficient (binary and multiclass Gorodkin).

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val matthewsCorrcoef : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* `cohenKappa {yTrue, yPred}` computes Cohen's kappa inter-rater agreement statistic.

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val cohenKappa : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* `topKAccuracy {k, yTrue, yScore}` computes top-`k` classification accuracy for `k >= 1`.

     Raises: `MlError.MlError` on `k < 1`, shape mismatch, or non-finite scores. *)
  val topKAccuracy : {k : int, yTrue : Tensor.i64, yScore : Tensor.f64} -> real

  (* `hammingLoss {yTrue, yPred}` computes the fraction of mismatched labels.

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val hammingLoss : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* `jaccardScore {average, yTrue, yPred}` computes the Jaccard similarity coefficient under `average`.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-binary data with `AvgBinary`. *)
  val jaccardScore : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real

  (* ---- Regression Metrics ---- *)

  (* `mse {yTrue, yPred, sampleWeight}` computes weighted or unweighted mean squared error.

     Raises: `MlError.MlError` on shape mismatch, non-finite input, or invalid weights. *)
  val mse : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real

  (* `rmse {yTrue, yPred, sampleWeight}` computes root mean squared error.

     Raises: `MlError.MlError` on shape mismatch, non-finite input, or invalid weights. *)
  val rmse : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real

  (* `mae {yTrue, yPred, sampleWeight}` computes weighted or unweighted mean absolute error.

     Raises: `MlError.MlError` on shape mismatch, non-finite input, or invalid weights. *)
  val mae : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real

  (* `mape {yTrue, yPred}` computes mean absolute percentage error with safe zero-denominator guard.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-finite input. *)
  val mape : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* `medianAbsoluteError {yTrue, yPred}` computes the median of absolute residuals `|yTrue - yPred|`.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-finite input. *)
  val medianAbsoluteError : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* `maxError {yTrue, yPred}` computes the maximum residual magnitude `max |yTrue - yPred|`.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-finite input. *)
  val maxError : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* `r2 {yTrue, yPred, sampleWeight}` computes the coefficient of determination `R^2`.

     Raises: `MlError.MlError` on shape mismatch, non-finite input, or invalid weights. *)
  val r2 : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real

  (* `explainedVariance {yTrue, yPred}` computes the explained variance regression score.

     Raises: `MlError.MlError` on empty inputs, shape mismatch, or non-finite input. *)
  val explainedVariance : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* `meanPinballLoss {alpha, yTrue, yPred}` computes the pinball (quantile) loss for `alpha in [0, 1]`.

     Raises: `MlError.MlError` on `alpha` outside `[0, 1]`, shape mismatch, or non-finite input. *)
  val meanPinballLoss : {alpha : real, yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* `huberLoss {delta, yTrue, yPred}` computes the Huber regression loss with threshold `delta > 0`.

     Raises: `MlError.MlError` on `delta <= 0`, shape mismatch, or non-finite input. *)
  val huberLoss : {delta : real, yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* `meanPoissonDeviance {yTrue, yPred}` computes the mean Poisson deviance for `yTrue >= 0` and `yPred > 0`.

     Raises: `MlError.MlError` on invalid domain values, shape mismatch, or non-finite input. *)
  val meanPoissonDeviance : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real

  (* ---- Clustering Metrics ---- *)

  (* `silhouetteSamples {metric, x, labels}` computes per-sample silhouette coefficients in `[-1, 1]`.

     Raises: `MlError.MlError` on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`. *)
  val silhouetteSamples : {metric : Tensor.dist_metric, x : Tensor.f64, labels : Tensor.i64} -> Tensor.f64

  (* `silhouetteScore {metric, x, labels}` computes the mean silhouette coefficient across all samples.

     Raises: `MlError.MlError` on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`. *)
  val silhouetteScore : {metric : Tensor.dist_metric, x : Tensor.f64, labels : Tensor.i64} -> real

  (* `calinskiHarabasz {x, labels}` computes the Calinski-Harabasz variance ratio index.

     Raises: `MlError.MlError` on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`. *)
  val calinskiHarabasz : {x : Tensor.f64, labels : Tensor.i64} -> real

  (* `daviesBouldin {x, labels}` computes the Davies-Bouldin cluster separation index.

     Raises: `MlError.MlError` on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`. *)
  val daviesBouldin : {x : Tensor.f64, labels : Tensor.i64} -> real

  (* `adjustedRandScore {labelsTrue, labelsPred}` computes the Hubert-Arabie Adjusted Rand Index.

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val adjustedRandScore : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real

  (* `normalizedMutualInfo {labelsTrue, labelsPred}` computes normalized mutual information with arithmetic averaging.

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val normalizedMutualInfo : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real

  (* `adjustedMutualInfo {labelsTrue, labelsPred}` computes chance-adjusted mutual information (Vinh et al. 2010).

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val adjustedMutualInfo : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real

  (* `homogeneityCompletenessVMeasure {labelsTrue, labelsPred}` computes cluster homogeneity, completeness, and V-measure.

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val homogeneityCompletenessVMeasure : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64}
                                        -> {homogeneity : real, completeness : real, vMeasure : real}

  (* `fowlkesMallows {labelsTrue, labelsPred}` computes the Fowlkes-Mallows geometric mean of pairwise precision and recall.

     Raises: `MlError.MlError` on empty inputs or shape mismatch. *)
  val fowlkesMallows : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real

  (* ---- Ranking & Calibration Metrics ---- *)

  (* `ndcgScore {k, yTrue, yScore}` computes Normalized Discounted Cumulative Gain at optional cutoff `k`.

     Raises: `MlError.MlError` on shape mismatch, non-finite inputs, negative relevance, or invalid `k`. *)
  val ndcgScore : {k : int option, yTrue : Tensor.f64, yScore : Tensor.f64} -> real

  (* `averagePrecisionAtK {k, yTrue, yScore}` computes Mean Average Precision at cutoff `k >= 1`.

     Raises: `MlError.MlError` on `k < 1`, shape mismatch, or non-finite scores. *)
  val averagePrecisionAtK : {k : int, yTrue : Tensor.i64, yScore : Tensor.f64} -> real

  (* `mrrScore {yTrue, yScore}` computes Mean Reciprocal Rank across one or more queries.

     Raises: `MlError.MlError` on shape mismatch or non-finite scores. *)
  val mrrScore : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real

  (* `calibrationCurve {nBins, strategy, yTrue, yProb}` computes reliability diagram bin frequencies (`"uniform"` or `"quantile"`).

     Raises: `MlError.MlError` on invalid `nBins` or `strategy`, shape mismatch, or out-of-range inputs. *)
  val calibrationCurve : {nBins : int, strategy : string, yTrue : Tensor.i64, yProb : Tensor.f64}
                         -> {probTrue : Tensor.f64, probPred : Tensor.f64, counts : Tensor.i64}

  (* `expectedCalibrationError {nBins, yTrue, yProb}` computes weighted mean calibration error across `nBins` uniform bins.

     Raises: `MlError.MlError` on invalid `nBins`, shape mismatch, or out-of-range inputs. *)
  val expectedCalibrationError : {nBins : int, yTrue : Tensor.i64, yProb : Tensor.f64} -> real

  (* `maxCalibrationError {nBins, yTrue, yProb}` computes worst-bin calibration error across `nBins` uniform bins.

     Raises: `MlError.MlError` on invalid `nBins`, shape mismatch, or out-of-range inputs. *)
  val maxCalibrationError : {nBins : int, yTrue : Tensor.i64, yProb : Tensor.f64} -> real

  (* ---- Composable CV / HPO Scorers ---- *)

  (* Scorer maximizing `accuracy`. *)
  val accuracyScorer : class_scorer

  (* Scorer maximizing `balancedAccuracy`. *)
  val balancedAccuracyScorer : class_scorer

  (* Scorer maximizing macro-averaged `f1`. *)
  val f1MacroScorer : class_scorer

  (* Scorer maximizing binary or OvR macro `rocAuc` (requires `yProba`). *)
  val rocAucScorer : class_scorer

  (* Scorer maximizing negative `logLoss` (requires `yProba`). *)
  val negLogLossScorer : class_scorer

  (* Scorer maximizing `r2`. *)
  val r2Scorer : reg_scorer

  (* Scorer maximizing negative `mse`. *)
  val negMseScorer : reg_scorer

  (* Scorer maximizing negative `rmse`. *)
  val negRmseScorer : reg_scorer

  (* Scorer maximizing negative `mae`. *)
  val negMaeScorer : reg_scorer
end
