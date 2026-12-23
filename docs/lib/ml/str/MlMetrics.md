# structure MlMetrics

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlMetrics**

|  |  |
| --- | --- |
| Signature | [`ML_METRICS`](../sig/ML_METRICS.md) |
| Status | required |
| Members | 61 |
| Tests | not listed |
| Source | [lib/ml/ml\_metrics.sml](../../../../lib/ml/ml_metrics.sml) |

## Synopsis

```sml
structure MlMetrics :> ML_METRICS
```

Classification, regression, clustering, ranking, and probability calibration
evaluation metrics plus composable scorer objects for cross-validation and
hyperparameter optimization.

## Members

What each means is on [`ML_METRICS`](../sig/ML_METRICS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`average`](../sig/ML_METRICS.md#type-average) | `AvgBinary` &#124; `AvgMicro` &#124; `AvgMacro` &#124; `AvgWeighted` |
| type | [`class_report`](../sig/ML_METRICS.md#type-class_report) | `{accuracy : real, macroAvg : {f1 : real, precision : real, recall : real}, rows : class_report_row vector, totalSupport : int, weightedAvg : {f1 : real, precision : real, recall : real}}` |
| type | [`class_report_row`](../sig/ML_METRICS.md#type-class_report_row) | `{f1 : real, label : Int64.int, precision : real, recall : real, support : int}` |
| type | [`class_scorer`](../sig/ML_METRICS.md#type-class_scorer) | `{name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}` |
| datatype | [`multi_class_roc`](../sig/ML_METRICS.md#type-multi_class_roc) | `RocOvr` &#124; `RocOvo` |
| type | [`reg_scorer`](../sig/ML_METRICS.md#type-reg_scorer) | `{name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}` |
| val | [`accuracy`](../sig/ML_METRICS.md#val-accuracy) | `{sampleWeight : real Tensor.t option, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`accuracyScorer`](../sig/ML_METRICS.md#val-accuracyscorer) | `class_scorer` |
| val | [`adjustedMutualInfo`](../sig/ML_METRICS.md#val-adjustedmutualinfo) | `{labelsPred : Int64.int Tensor.t, labelsTrue : Int64.int Tensor.t} -> real` |
| val | [`adjustedRandScore`](../sig/ML_METRICS.md#val-adjustedrandscore) | `{labelsPred : Int64.int Tensor.t, labelsTrue : Int64.int Tensor.t} -> real` |
| val | [`averagePrecision`](../sig/ML_METRICS.md#val-averageprecision) | `{yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`averagePrecisionAtK`](../sig/ML_METRICS.md#val-averageprecisionatk) | `{k : int, yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`balancedAccuracy`](../sig/ML_METRICS.md#val-balancedaccuracy) | `{sampleWeight : real Tensor.t option, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`balancedAccuracyScorer`](../sig/ML_METRICS.md#val-balancedaccuracyscorer) | `class_scorer` |
| val | [`brierScore`](../sig/ML_METRICS.md#val-brierscore) | `{yProb : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`calibrationCurve`](../sig/ML_METRICS.md#val-calibrationcurve) | `{nBins : int, strategy : string, yProb : real Tensor.t, yTrue : Int64.int Tensor.t} -> {counts : Int64.int Tensor.t, probPred : real Tensor.t, probTrue : real Tensor.t}` |
| val | [`calinskiHarabasz`](../sig/ML_METRICS.md#val-calinskiharabasz) | `{labels : Int64.int Tensor.t, x : real Tensor.t} -> real` |
| val | [`classificationReport`](../sig/ML_METRICS.md#val-classificationreport) | `{yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> class_report` |
| val | [`cohenKappa`](../sig/ML_METRICS.md#val-cohenkappa) | `{yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`confusionMatrix`](../sig/ML_METRICS.md#val-confusionmatrix) | `{labels : Int64.int Tensor.t option, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> {labels : Int64.int Tensor.t, matrix : Int64.int Tensor.t}` |
| val | [`daviesBouldin`](../sig/ML_METRICS.md#val-daviesbouldin) | `{labels : Int64.int Tensor.t, x : real Tensor.t} -> real` |
| val | [`expectedCalibrationError`](../sig/ML_METRICS.md#val-expectedcalibrationerror) | `{nBins : int, yProb : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`explainedVariance`](../sig/ML_METRICS.md#val-explainedvariance) | `{yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`f1`](../sig/ML_METRICS.md#val-f1) | `{average : average, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`f1MacroScorer`](../sig/ML_METRICS.md#val-f1macroscorer) | `class_scorer` |
| val | [`fbeta`](../sig/ML_METRICS.md#val-fbeta) | `{average : average, beta : real, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`fowlkesMallows`](../sig/ML_METRICS.md#val-fowlkesmallows) | `{labelsPred : Int64.int Tensor.t, labelsTrue : Int64.int Tensor.t} -> real` |
| val | [`hammingLoss`](../sig/ML_METRICS.md#val-hammingloss) | `{yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`homogeneityCompletenessVMeasure`](../sig/ML_METRICS.md#val-homogeneitycompletenessvmeasure) | `{labelsPred : Int64.int Tensor.t, labelsTrue : Int64.int Tensor.t} -> {completeness : real, homogeneity : real, vMeasure : real}` |
| val | [`huberLoss`](../sig/ML_METRICS.md#val-huberloss) | `{delta : real, yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`jaccardScore`](../sig/ML_METRICS.md#val-jaccardscore) | `{average : average, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`logLoss`](../sig/ML_METRICS.md#val-logloss) | `{eps : real, yProba : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`mae`](../sig/ML_METRICS.md#val-mae) | `{sampleWeight : real Tensor.t option, yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`mape`](../sig/ML_METRICS.md#val-mape) | `{yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`matthewsCorrcoef`](../sig/ML_METRICS.md#val-matthewscorrcoef) | `{yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`maxCalibrationError`](../sig/ML_METRICS.md#val-maxcalibrationerror) | `{nBins : int, yProb : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`maxError`](../sig/ML_METRICS.md#val-maxerror) | `{yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`meanPinballLoss`](../sig/ML_METRICS.md#val-meanpinballloss) | `{alpha : real, yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`meanPoissonDeviance`](../sig/ML_METRICS.md#val-meanpoissondeviance) | `{yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`medianAbsoluteError`](../sig/ML_METRICS.md#val-medianabsoluteerror) | `{yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`mrrScore`](../sig/ML_METRICS.md#val-mrrscore) | `{yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`mse`](../sig/ML_METRICS.md#val-mse) | `{sampleWeight : real Tensor.t option, yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`ndcgScore`](../sig/ML_METRICS.md#val-ndcgscore) | `{k : int option, yScore : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`negLogLossScorer`](../sig/ML_METRICS.md#val-negloglossscorer) | `class_scorer` |
| val | [`negMaeScorer`](../sig/ML_METRICS.md#val-negmaescorer) | `reg_scorer` |
| val | [`negMseScorer`](../sig/ML_METRICS.md#val-negmsescorer) | `reg_scorer` |
| val | [`negRmseScorer`](../sig/ML_METRICS.md#val-negrmsescorer) | `reg_scorer` |
| val | [`normalizedMutualInfo`](../sig/ML_METRICS.md#val-normalizedmutualinfo) | `{labelsPred : Int64.int Tensor.t, labelsTrue : Int64.int Tensor.t} -> real` |
| val | [`prCurve`](../sig/ML_METRICS.md#val-prcurve) | `{yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> {precision : real Tensor.t, recall : real Tensor.t, thresholds : real Tensor.t}` |
| val | [`precision`](../sig/ML_METRICS.md#val-precision) | `{average : average, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`r2`](../sig/ML_METRICS.md#val-r2) | `{sampleWeight : real Tensor.t option, yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`r2Scorer`](../sig/ML_METRICS.md#val-r2scorer) | `reg_scorer` |
| val | [`recall`](../sig/ML_METRICS.md#val-recall) | `{average : average, yPred : Int64.int Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`rmse`](../sig/ML_METRICS.md#val-rmse) | `{sampleWeight : real Tensor.t option, yPred : real Tensor.t, yTrue : real Tensor.t} -> real` |
| val | [`rocAuc`](../sig/ML_METRICS.md#val-rocauc) | `{yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`rocAucMulticlass`](../sig/ML_METRICS.md#val-rocaucmulticlass) | `{average : average, multiClass : multi_class_roc, yProba : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |
| val | [`rocAucScorer`](../sig/ML_METRICS.md#val-rocaucscorer) | `class_scorer` |
| val | [`rocCurve`](../sig/ML_METRICS.md#val-roccurve) | `{yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> {fpr : real Tensor.t, thresholds : real Tensor.t, tpr : real Tensor.t}` |
| val | [`silhouetteSamples`](../sig/ML_METRICS.md#val-silhouettesamples) | `{labels : Int64.int Tensor.t, metric : Tensor.dist_metric, x : real Tensor.t} -> real Tensor.t` |
| val | [`silhouetteScore`](../sig/ML_METRICS.md#val-silhouettescore) | `{labels : Int64.int Tensor.t, metric : Tensor.dist_metric, x : real Tensor.t} -> real` |
| val | [`topKAccuracy`](../sig/ML_METRICS.md#val-topkaccuracy) | `{k : int, yScore : real Tensor.t, yTrue : Int64.int Tensor.t} -> real` |

---

<sub>Generated by runedoc from lib/ml/ml\_metrics.sml; do not edit.</sub>
