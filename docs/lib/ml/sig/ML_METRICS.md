# signature ML_METRICS

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_METRICS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_metrics\_sig.sml](../../../../lib/ml/ml_metrics_sig.sml) |

## Synopsis

```sml
signature ML_METRICS
structure MlMetrics :> ML_METRICS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlMetrics`](../str/MlMetrics.md) | Classification, regression, clustering, ranking, and probability calibration evaluation metrics plus composable scorer objects for cross-validation and hyperparameter optimization. | [lib/ml/ml\_metrics.sml](../../../../lib/ml/ml_metrics.sml) |

Classification, regression, clustering, ranking, and probability calibration
evaluation metrics plus composable scorer objects for cross-validation and
hyperparameter optimization.

## Contents

[Classification Metrics](#classification-metrics) &middot;
[Regression Metrics](#regression-metrics) &middot;
[Clustering Metrics](#clustering-metrics) &middot;
[Ranking &amp; Calibration Metrics](#ranking--calibration-metrics) &middot;
[Composable CV / HPO Scorers](#composable-cv--hpo-scorers)

## Interface

<pre>
signature ML_METRICS =
sig
  datatype <a href="#type-average">average</a> =
      <a href="#con-avgbinary">AvgBinary</a>
    | <a href="#con-avgmicro">AvgMicro</a>
    | <a href="#con-avgmacro">AvgMacro</a>
    | <a href="#con-avgweighted">AvgWeighted</a>
  datatype <a href="#type-multi_class_roc">multi_class_roc</a> =
      <a href="#con-rocovr">RocOvr</a>
    | <a href="#con-rocovo">RocOvo</a>
  type <a href="#type-class_report_row">class_report_row</a> = {
    <a href="#fld-class_report_row.label">label</a> : Int64.int,
    <a href="#fld-class_report_row.precision">precision</a> : real,
    <a href="#fld-class_report_row.recall">recall</a> : real,
    <a href="#fld-class_report_row.f1">f1</a> : real,
    <a href="#fld-class_report_row.support">support</a> : int
  }
  type <a href="#type-class_report">class_report</a> = {
    <a href="#fld-class_report.rows">rows</a> : class_report_row vector,
    <a href="#fld-class_report.accuracy">accuracy</a> : real,
    <a href="#fld-class_report.macroavg">macroAvg</a> : {precision : real, recall : real, f1 : real},
    <a href="#fld-class_report.weightedavg">weightedAvg</a> : {precision : real, recall : real, f1 : real},
    <a href="#fld-class_report.totalsupport">totalSupport</a> : int
  }
  type <a href="#type-class_scorer">class_scorer</a> = {
    <a href="#fld-class_scorer.name">name</a> : string,
    <a href="#fld-class_scorer.needsproba">needsProba</a> : bool,
    <a href="#fld-class_scorer.score">score</a> : {yTrue : Tensor.i64, yPred : Tensor.i64, yProba : Tensor.f64 option} -&gt; real
  }
  type <a href="#type-reg_scorer">reg_scorer</a> = {
    <a href="#fld-reg_scorer.name">name</a> : string,
    <a href="#fld-reg_scorer.score">score</a> : {yTrue : Tensor.f64, yPred : Tensor.f64} -&gt; real
  }
  val <a href="#val-accuracy">accuracy</a> : {<a href="#fld-accuracy.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-accuracy.ypred">yPred</a> : Tensor.i64, <a href="#fld-accuracy.sampleweight">sampleWeight</a> : Tensor.f64 option} -&gt; real
  val <a href="#val-balancedaccuracy">balancedAccuracy</a> : {<a href="#fld-balancedaccuracy.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-balancedaccuracy.ypred">yPred</a> : Tensor.i64, <a href="#fld-balancedaccuracy.sampleweight">sampleWeight</a> : Tensor.f64 option} -&gt; real
  val <a href="#val-confusionmatrix">confusionMatrix</a> : {<a href="#fld-confusionmatrix.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-confusionmatrix.ypred">yPred</a> : Tensor.i64, <a href="#fld-confusionmatrix.labels">labels</a> : Tensor.i64 option} -&gt; {labels : Tensor.i64, matrix : Tensor.i64}
  val <a href="#val-precision">precision</a> : {<a href="#fld-precision.average">average</a> : average, <a href="#fld-precision.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-precision.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-recall">recall</a> : {<a href="#fld-recall.average">average</a> : average, <a href="#fld-recall.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-recall.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-f1">f1</a> : {<a href="#fld-f1.average">average</a> : average, <a href="#fld-f1.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-f1.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-fbeta">fbeta</a> : {<a href="#fld-fbeta.beta">beta</a> : real, <a href="#fld-fbeta.average">average</a> : average, <a href="#fld-fbeta.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-fbeta.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-classificationreport">classificationReport</a> : {<a href="#fld-classificationreport.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-classificationreport.ypred">yPred</a> : Tensor.i64} -&gt; class_report
  val <a href="#val-roccurve">rocCurve</a> : {<a href="#fld-roccurve.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-roccurve.yscore">yScore</a> : Tensor.f64} -&gt; {fpr : Tensor.f64, tpr : Tensor.f64, thresholds : Tensor.f64}
  val <a href="#val-rocauc">rocAuc</a> : {<a href="#fld-rocauc.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-rocauc.yscore">yScore</a> : Tensor.f64} -&gt; real
  val <a href="#val-rocaucmulticlass">rocAucMulticlass</a> : {<a href="#fld-rocaucmulticlass.multiclass">multiClass</a> : multi_class_roc, <a href="#fld-rocaucmulticlass.average">average</a> : average, <a href="#fld-rocaucmulticlass.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-rocaucmulticlass.yproba">yProba</a> : Tensor.f64} -&gt; real
  val <a href="#val-prcurve">prCurve</a> : {<a href="#fld-prcurve.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-prcurve.yscore">yScore</a> : Tensor.f64} -&gt; {precision : Tensor.f64, recall : Tensor.f64, thresholds : Tensor.f64}
  val <a href="#val-averageprecision">averagePrecision</a> : {<a href="#fld-averageprecision.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-averageprecision.yscore">yScore</a> : Tensor.f64} -&gt; real
  val <a href="#val-logloss">logLoss</a> : {<a href="#fld-logloss.eps">eps</a> : real, <a href="#fld-logloss.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-logloss.yproba">yProba</a> : Tensor.f64} -&gt; real
  val <a href="#val-brierscore">brierScore</a> : {<a href="#fld-brierscore.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-brierscore.yprob">yProb</a> : Tensor.f64} -&gt; real
  val <a href="#val-matthewscorrcoef">matthewsCorrcoef</a> : {<a href="#fld-matthewscorrcoef.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-matthewscorrcoef.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-cohenkappa">cohenKappa</a> : {<a href="#fld-cohenkappa.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-cohenkappa.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-topkaccuracy">topKAccuracy</a> : {<a href="#fld-topkaccuracy.k">k</a> : int, <a href="#fld-topkaccuracy.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-topkaccuracy.yscore">yScore</a> : Tensor.f64} -&gt; real
  val <a href="#val-hammingloss">hammingLoss</a> : {<a href="#fld-hammingloss.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-hammingloss.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-jaccardscore">jaccardScore</a> : {<a href="#fld-jaccardscore.average">average</a> : average, <a href="#fld-jaccardscore.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-jaccardscore.ypred">yPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-mse">mse</a> : {<a href="#fld-mse.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-mse.ypred">yPred</a> : Tensor.f64, <a href="#fld-mse.sampleweight">sampleWeight</a> : Tensor.f64 option} -&gt; real
  val <a href="#val-rmse">rmse</a> : {<a href="#fld-rmse.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-rmse.ypred">yPred</a> : Tensor.f64, <a href="#fld-rmse.sampleweight">sampleWeight</a> : Tensor.f64 option} -&gt; real
  val <a href="#val-mae">mae</a> : {<a href="#fld-mae.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-mae.ypred">yPred</a> : Tensor.f64, <a href="#fld-mae.sampleweight">sampleWeight</a> : Tensor.f64 option} -&gt; real
  val <a href="#val-mape">mape</a> : {<a href="#fld-mape.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-mape.ypred">yPred</a> : Tensor.f64} -&gt; real
  val <a href="#val-medianabsoluteerror">medianAbsoluteError</a> : {<a href="#fld-medianabsoluteerror.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-medianabsoluteerror.ypred">yPred</a> : Tensor.f64} -&gt; real
  val <a href="#val-maxerror">maxError</a> : {<a href="#fld-maxerror.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-maxerror.ypred">yPred</a> : Tensor.f64} -&gt; real
  val <a href="#val-r2">r2</a> : {<a href="#fld-r2.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-r2.ypred">yPred</a> : Tensor.f64, <a href="#fld-r2.sampleweight">sampleWeight</a> : Tensor.f64 option} -&gt; real
  val <a href="#val-explainedvariance">explainedVariance</a> : {<a href="#fld-explainedvariance.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-explainedvariance.ypred">yPred</a> : Tensor.f64} -&gt; real
  val <a href="#val-meanpinballloss">meanPinballLoss</a> : {<a href="#fld-meanpinballloss.alpha">alpha</a> : real, <a href="#fld-meanpinballloss.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-meanpinballloss.ypred">yPred</a> : Tensor.f64} -&gt; real
  val <a href="#val-huberloss">huberLoss</a> : {<a href="#fld-huberloss.delta">delta</a> : real, <a href="#fld-huberloss.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-huberloss.ypred">yPred</a> : Tensor.f64} -&gt; real
  val <a href="#val-meanpoissondeviance">meanPoissonDeviance</a> : {<a href="#fld-meanpoissondeviance.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-meanpoissondeviance.ypred">yPred</a> : Tensor.f64} -&gt; real
  val <a href="#val-silhouettesamples">silhouetteSamples</a> : {<a href="#fld-silhouettesamples.metric">metric</a> : Tensor.dist_metric, <a href="#fld-silhouettesamples.x">x</a> : Tensor.f64, <a href="#fld-silhouettesamples.labels">labels</a> : Tensor.i64} -&gt; Tensor.f64
  val <a href="#val-silhouettescore">silhouetteScore</a> : {<a href="#fld-silhouettescore.metric">metric</a> : Tensor.dist_metric, <a href="#fld-silhouettescore.x">x</a> : Tensor.f64, <a href="#fld-silhouettescore.labels">labels</a> : Tensor.i64} -&gt; real
  val <a href="#val-calinskiharabasz">calinskiHarabasz</a> : {<a href="#fld-calinskiharabasz.x">x</a> : Tensor.f64, <a href="#fld-calinskiharabasz.labels">labels</a> : Tensor.i64} -&gt; real
  val <a href="#val-daviesbouldin">daviesBouldin</a> : {<a href="#fld-daviesbouldin.x">x</a> : Tensor.f64, <a href="#fld-daviesbouldin.labels">labels</a> : Tensor.i64} -&gt; real
  val <a href="#val-adjustedrandscore">adjustedRandScore</a> : {<a href="#fld-adjustedrandscore.labelstrue">labelsTrue</a> : Tensor.i64, <a href="#fld-adjustedrandscore.labelspred">labelsPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-normalizedmutualinfo">normalizedMutualInfo</a> : {<a href="#fld-normalizedmutualinfo.labelstrue">labelsTrue</a> : Tensor.i64, <a href="#fld-normalizedmutualinfo.labelspred">labelsPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-adjustedmutualinfo">adjustedMutualInfo</a> : {<a href="#fld-adjustedmutualinfo.labelstrue">labelsTrue</a> : Tensor.i64, <a href="#fld-adjustedmutualinfo.labelspred">labelsPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-homogeneitycompletenessvmeasure">homogeneityCompletenessVMeasure</a> : {<a href="#fld-homogeneitycompletenessvmeasure.labelstrue">labelsTrue</a> : Tensor.i64, <a href="#fld-homogeneitycompletenessvmeasure.labelspred">labelsPred</a> : Tensor.i64}
                                        -&gt; {homogeneity : real, completeness : real, vMeasure : real}
  val <a href="#val-fowlkesmallows">fowlkesMallows</a> : {<a href="#fld-fowlkesmallows.labelstrue">labelsTrue</a> : Tensor.i64, <a href="#fld-fowlkesmallows.labelspred">labelsPred</a> : Tensor.i64} -&gt; real
  val <a href="#val-ndcgscore">ndcgScore</a> : {<a href="#fld-ndcgscore.k">k</a> : int option, <a href="#fld-ndcgscore.ytrue">yTrue</a> : Tensor.f64, <a href="#fld-ndcgscore.yscore">yScore</a> : Tensor.f64} -&gt; real
  val <a href="#val-averageprecisionatk">averagePrecisionAtK</a> : {<a href="#fld-averageprecisionatk.k">k</a> : int, <a href="#fld-averageprecisionatk.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-averageprecisionatk.yscore">yScore</a> : Tensor.f64} -&gt; real
  val <a href="#val-mrrscore">mrrScore</a> : {<a href="#fld-mrrscore.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-mrrscore.yscore">yScore</a> : Tensor.f64} -&gt; real
  val <a href="#val-calibrationcurve">calibrationCurve</a> : {<a href="#fld-calibrationcurve.nbins">nBins</a> : int, <a href="#fld-calibrationcurve.strategy">strategy</a> : string, <a href="#fld-calibrationcurve.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-calibrationcurve.yprob">yProb</a> : Tensor.f64}
                         -&gt; {probTrue : Tensor.f64, probPred : Tensor.f64, counts : Tensor.i64}
  val <a href="#val-expectedcalibrationerror">expectedCalibrationError</a> : {<a href="#fld-expectedcalibrationerror.nbins">nBins</a> : int, <a href="#fld-expectedcalibrationerror.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-expectedcalibrationerror.yprob">yProb</a> : Tensor.f64} -&gt; real
  val <a href="#val-maxcalibrationerror">maxCalibrationError</a> : {<a href="#fld-maxcalibrationerror.nbins">nBins</a> : int, <a href="#fld-maxcalibrationerror.ytrue">yTrue</a> : Tensor.i64, <a href="#fld-maxcalibrationerror.yprob">yProb</a> : Tensor.f64} -&gt; real
  val <a href="#val-accuracyscorer">accuracyScorer</a> : class_scorer
  val <a href="#val-balancedaccuracyscorer">balancedAccuracyScorer</a> : class_scorer
  val <a href="#val-f1macroscorer">f1MacroScorer</a> : class_scorer
  val <a href="#val-rocaucscorer">rocAucScorer</a> : class_scorer
  val <a href="#val-negloglossscorer">negLogLossScorer</a> : class_scorer
  val <a href="#val-r2scorer">r2Scorer</a> : reg_scorer
  val <a href="#val-negmsescorer">negMseScorer</a> : reg_scorer
  val <a href="#val-negrmsescorer">negRmseScorer</a> : reg_scorer
  val <a href="#val-negmaescorer">negMaeScorer</a> : reg_scorer
end
</pre>

### <a name="type-average"></a>`average`

```sml
datatype average =
    AvgBinary
  | AvgMicro
  | AvgMacro
  | AvgWeighted
```

Averaging strategy for multiclass classification metrics.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-avgbinary"></a>`AvgBinary` |  | Binary positive-class score (requires at most two classes). |
| <a name="con-avgmicro"></a>`AvgMicro` |  | Global micro-averaged counts across all classes. |
| <a name="con-avgmacro"></a>`AvgMacro` |  | Unweighted arithmetic mean across all classes. |
| <a name="con-avgweighted"></a>`AvgWeighted` |  | Support-weighted mean across all classes. |

### <a name="type-multi_class_roc"></a>`multi_class_roc`

```sml
datatype multi_class_roc =
    RocOvr
  | RocOvo
```

Multiclass ROC AUC reduction strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rocovr"></a>`RocOvr` |  | One-vs-Rest ROC AUC per class. |
| <a name="con-rocovo"></a>`RocOvo` |  | Pairwise One-vs-One ROC AUC across all class pairs. |

### <a name="type-class_report_row"></a>`class_report_row`

```sml
type class_report_row = {
  label : Int64.int,
  precision : real,
  recall : real,
  f1 : real,
  support : int
}
```

Per-class row of a classification report.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_report_row.label"></a>`label` | `Int64.int` |  |
| <a name="fld-class_report_row.precision"></a>`precision` | `real` |  |
| <a name="fld-class_report_row.recall"></a>`recall` | `real` |  |
| <a name="fld-class_report_row.f1"></a>`f1` | `real` |  |
| <a name="fld-class_report_row.support"></a>`support` | `int` |  |

### <a name="type-class_report"></a>`class_report`

```sml
type class_report = {
  rows : class_report_row vector,
  accuracy : real,
  macroAvg : {precision : real, recall : real, f1 : real},
  weightedAvg : {precision : real, recall : real, f1 : real},
  totalSupport : int
}
```

Full classification report summarizing per-class and aggregate scores.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_report.rows"></a>`rows` | `class_report_row vector` |  |
| <a name="fld-class_report.accuracy"></a>`accuracy` | `real` |  |
| <a name="fld-class_report.macroavg"></a>`macroAvg` | `{precision : real, recall : real, f1 : real}` |  |
| <a name="fld-class_report.weightedavg"></a>`weightedAvg` | `{precision : real, recall : real, f1 : real}` |  |
| <a name="fld-class_report.totalsupport"></a>`totalSupport` | `int` |  |

### <a name="type-class_scorer"></a>`class_scorer`

```sml
type class_scorer = {
  name : string,
  needsProba : bool,
  score : {yTrue : Tensor.i64, yPred : Tensor.i64, yProba : Tensor.f64 option} -> real
}
```

Composable classification scorer record for cross-validation and HPO.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-class_scorer.name"></a>`name` | `string` |  |
| <a name="fld-class_scorer.needsproba"></a>`needsProba` | `bool` |  |
| <a name="fld-class_scorer.score"></a>`score` | `{yTrue : Tensor.i64, yPred : Tensor.i64, yProba : Tensor.f64 option} -> real` |  |

### <a name="type-reg_scorer"></a>`reg_scorer`

```sml
type reg_scorer = {
  name : string,
  score : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
}
```

Composable regression scorer record for cross-validation and HPO.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reg_scorer.name"></a>`name` | `string` |  |
| <a name="fld-reg_scorer.score"></a>`score` | `{yTrue : Tensor.f64, yPred : Tensor.f64} -> real` |  |

## Classification Metrics

### <a name="val-accuracy"></a>`accuracy`

```sml
val accuracy : {yTrue : Tensor.i64, yPred : Tensor.i64, sampleWeight : Tensor.f64 option} -> real
```

`accuracy {yTrue, yPred, sampleWeight}` computes weighted or unweighted classification accuracy.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or invalid weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-accuracy.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-accuracy.ypred"></a>`yPred` | `Tensor.i64` |  |
| <a name="fld-accuracy.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |

### <a name="val-balancedaccuracy"></a>`balancedAccuracy`

```sml
val balancedAccuracy : {yTrue : Tensor.i64, yPred : Tensor.i64, sampleWeight : Tensor.f64 option} -> real
```

`balancedAccuracy {yTrue, yPred, sampleWeight}` computes the average per-class recall.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or invalid weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-balancedaccuracy.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-balancedaccuracy.ypred"></a>`yPred` | `Tensor.i64` |  |
| <a name="fld-balancedaccuracy.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |

### <a name="val-confusionmatrix"></a>`confusionMatrix`

```sml
val confusionMatrix : {yTrue : Tensor.i64, yPred : Tensor.i64, labels : Tensor.i64 option} -> {labels : Tensor.i64, matrix : Tensor.i64}
```

`confusionMatrix {yTrue, yPred, labels}` computes the `[K, K]` integer confusion matrix and sorted label vector.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or duplicate `labels`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-confusionmatrix.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-confusionmatrix.ypred"></a>`yPred` | `Tensor.i64` |  |
| <a name="fld-confusionmatrix.labels"></a>`labels` | `Tensor.i64 option` |  |

### <a name="val-precision"></a>`precision`

```sml
val precision : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`precision {average, yTrue, yPred}` computes classification precision under `average`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-binary data with [`AvgBinary`](#con-avgbinary).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-precision.average"></a>`average` | `average` |  |
| <a name="fld-precision.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-precision.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-recall"></a>`recall`

```sml
val recall : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`recall {average, yTrue, yPred}` computes classification recall under `average`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-binary data with [`AvgBinary`](#con-avgbinary).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recall.average"></a>`average` | `average` |  |
| <a name="fld-recall.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-recall.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-f1"></a>`f1`

```sml
val f1 : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`f1 {average, yTrue, yPred}` computes the harmonic F1 score under `average`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-binary data with [`AvgBinary`](#con-avgbinary).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f1.average"></a>`average` | `average` |  |
| <a name="fld-f1.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-f1.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-fbeta"></a>`fbeta`

```sml
val fbeta : {beta : real, average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`fbeta {beta, average, yTrue, yPred}` computes the F-beta score weighting recall by `beta > 0`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `beta`, shape mismatch, or non-binary data with [`AvgBinary`](#con-avgbinary).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fbeta.beta"></a>`beta` | `real` |  |
| <a name="fld-fbeta.average"></a>`average` | `average` |  |
| <a name="fld-fbeta.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-fbeta.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-classificationreport"></a>`classificationReport`

```sml
val classificationReport : {yTrue : Tensor.i64, yPred : Tensor.i64} -> class_report
```

`classificationReport {yTrue, yPred}` builds per-class precision, recall, F1, support, and macro/weighted averages.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-classificationreport.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-classificationreport.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-roccurve"></a>`rocCurve`

```sml
val rocCurve : {yTrue : Tensor.i64, yScore : Tensor.f64} -> {fpr : Tensor.f64, tpr : Tensor.f64, thresholds : Tensor.f64}
```

`rocCurve {yTrue, yScore}` computes binary `(fpr, tpr, thresholds)` ROC curve coordinates.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite scores, or non-binary `yTrue`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-roccurve.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-roccurve.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-rocauc"></a>`rocAuc`

```sml
val rocAuc : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real
```

`rocAuc {yTrue, yScore}` computes the area under the binary ROC curve via trapezoidal integration.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite scores, or single-class/non-binary `yTrue`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rocauc.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-rocauc.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-rocaucmulticlass"></a>`rocAucMulticlass`

```sml
val rocAucMulticlass : {multiClass : multi_class_roc, average : average, yTrue : Tensor.i64, yProba : Tensor.f64} -> real
```

`rocAucMulticlass {multiClass, average, yTrue, yProba}` computes OvR or OvO multiclass ROC AUC.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite probabilities, or invalid configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rocaucmulticlass.multiclass"></a>`multiClass` | `multi_class_roc` |  |
| <a name="fld-rocaucmulticlass.average"></a>`average` | `average` |  |
| <a name="fld-rocaucmulticlass.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-rocaucmulticlass.yproba"></a>`yProba` | `Tensor.f64` |  |

### <a name="val-prcurve"></a>`prCurve`

```sml
val prCurve : {yTrue : Tensor.i64, yScore : Tensor.f64} -> {precision : Tensor.f64, recall : Tensor.f64, thresholds : Tensor.f64}
```

`prCurve {yTrue, yScore}` computes binary `(precision, recall, thresholds)` precision-recall curve coordinates.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite scores, or non-binary `yTrue`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-prcurve.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-prcurve.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-averageprecision"></a>`averagePrecision`

```sml
val averagePrecision : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real
```

`averagePrecision {yTrue, yScore}` computes average precision summarizing the precision-recall curve.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite scores, or single-class/non-binary `yTrue`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-averageprecision.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-averageprecision.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-logloss"></a>`logLoss`

```sml
val logLoss : {eps : real, yTrue : Tensor.i64, yProba : Tensor.f64} -> real
```

`logLoss {eps, yTrue, yProba}` computes cross-entropy log-loss with probability clipping `eps`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `eps`, shape mismatch, non-finite input, or invalid labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logloss.eps"></a>`eps` | `real` |  |
| <a name="fld-logloss.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-logloss.yproba"></a>`yProba` | `Tensor.f64` |  |

### <a name="val-brierscore"></a>`brierScore`

```sml
val brierScore : {yTrue : Tensor.i64, yProb : Tensor.f64} -> real
```

`brierScore {yTrue, yProb}` computes mean squared error of binary predicted probabilities `yProb`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite input, or non-binary labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-brierscore.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-brierscore.yprob"></a>`yProb` | `Tensor.f64` |  |

### <a name="val-matthewscorrcoef"></a>`matthewsCorrcoef`

```sml
val matthewsCorrcoef : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`matthewsCorrcoef {yTrue, yPred}` computes the Matthews correlation coefficient (binary and multiclass Gorodkin).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matthewscorrcoef.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-matthewscorrcoef.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-cohenkappa"></a>`cohenKappa`

```sml
val cohenKappa : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`cohenKappa {yTrue, yPred}` computes Cohen's kappa inter-rater agreement statistic.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cohenkappa.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-cohenkappa.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-topkaccuracy"></a>`topKAccuracy`

```sml
val topKAccuracy : {k : int, yTrue : Tensor.i64, yScore : Tensor.f64} -> real
```

`topKAccuracy {k, yTrue, yScore}` computes top-`k` classification accuracy for `k >= 1`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `k < 1`, shape mismatch, or non-finite scores.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-topkaccuracy.k"></a>`k` | `int` |  |
| <a name="fld-topkaccuracy.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-topkaccuracy.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-hammingloss"></a>`hammingLoss`

```sml
val hammingLoss : {yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`hammingLoss {yTrue, yPred}` computes the fraction of mismatched labels.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hammingloss.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-hammingloss.ypred"></a>`yPred` | `Tensor.i64` |  |

### <a name="val-jaccardscore"></a>`jaccardScore`

```sml
val jaccardScore : {average : average, yTrue : Tensor.i64, yPred : Tensor.i64} -> real
```

`jaccardScore {average, yTrue, yPred}` computes the Jaccard similarity coefficient under `average`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-binary data with [`AvgBinary`](#con-avgbinary).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jaccardscore.average"></a>`average` | `average` |  |
| <a name="fld-jaccardscore.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-jaccardscore.ypred"></a>`yPred` | `Tensor.i64` |  |

## Regression Metrics

### <a name="val-mse"></a>`mse`

```sml
val mse : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
```

`mse {yTrue, yPred, sampleWeight}` computes weighted or unweighted mean squared error.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite input, or invalid weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mse.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-mse.ypred"></a>`yPred` | `Tensor.f64` |  |
| <a name="fld-mse.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |

### <a name="val-rmse"></a>`rmse`

```sml
val rmse : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
```

`rmse {yTrue, yPred, sampleWeight}` computes root mean squared error.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite input, or invalid weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rmse.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-rmse.ypred"></a>`yPred` | `Tensor.f64` |  |
| <a name="fld-rmse.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |

### <a name="val-mae"></a>`mae`

```sml
val mae : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
```

`mae {yTrue, yPred, sampleWeight}` computes weighted or unweighted mean absolute error.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite input, or invalid weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mae.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-mae.ypred"></a>`yPred` | `Tensor.f64` |  |
| <a name="fld-mae.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |

### <a name="val-mape"></a>`mape`

```sml
val mape : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
```

`mape {yTrue, yPred}` computes mean absolute percentage error with safe zero-denominator guard.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mape.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-mape.ypred"></a>`yPred` | `Tensor.f64` |  |

### <a name="val-medianabsoluteerror"></a>`medianAbsoluteError`

```sml
val medianAbsoluteError : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
```

`medianAbsoluteError {yTrue, yPred}` computes the median of absolute residuals `|yTrue - yPred|`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-medianabsoluteerror.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-medianabsoluteerror.ypred"></a>`yPred` | `Tensor.f64` |  |

### <a name="val-maxerror"></a>`maxError`

```sml
val maxError : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
```

`maxError {yTrue, yPred}` computes the maximum residual magnitude `max |yTrue - yPred|`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxerror.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-maxerror.ypred"></a>`yPred` | `Tensor.f64` |  |

### <a name="val-r2"></a>`r2`

```sml
val r2 : {yTrue : Tensor.f64, yPred : Tensor.f64, sampleWeight : Tensor.f64 option} -> real
```

`r2 {yTrue, yPred, sampleWeight}` computes the coefficient of determination `R^2`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite input, or invalid weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-r2.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-r2.ypred"></a>`yPred` | `Tensor.f64` |  |
| <a name="fld-r2.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |

### <a name="val-explainedvariance"></a>`explainedVariance`

```sml
val explainedVariance : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
```

`explainedVariance {yTrue, yPred}` computes the explained variance regression score.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-explainedvariance.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-explainedvariance.ypred"></a>`yPred` | `Tensor.f64` |  |

### <a name="val-meanpinballloss"></a>`meanPinballLoss`

```sml
val meanPinballLoss : {alpha : real, yTrue : Tensor.f64, yPred : Tensor.f64} -> real
```

`meanPinballLoss {alpha, yTrue, yPred}` computes the pinball (quantile) loss for `alpha in [0, 1]`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `alpha` outside `[0, 1]`, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meanpinballloss.alpha"></a>`alpha` | `real` |  |
| <a name="fld-meanpinballloss.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-meanpinballloss.ypred"></a>`yPred` | `Tensor.f64` |  |

### <a name="val-huberloss"></a>`huberLoss`

```sml
val huberLoss : {delta : real, yTrue : Tensor.f64, yPred : Tensor.f64} -> real
```

`huberLoss {delta, yTrue, yPred}` computes the Huber regression loss with threshold `delta > 0`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `delta <= 0`, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-huberloss.delta"></a>`delta` | `real` |  |
| <a name="fld-huberloss.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-huberloss.ypred"></a>`yPred` | `Tensor.f64` |  |

### <a name="val-meanpoissondeviance"></a>`meanPoissonDeviance`

```sml
val meanPoissonDeviance : {yTrue : Tensor.f64, yPred : Tensor.f64} -> real
```

`meanPoissonDeviance {yTrue, yPred}` computes the mean Poisson deviance for `yTrue >= 0` and `yPred > 0`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid domain values, shape mismatch, or non-finite input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meanpoissondeviance.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-meanpoissondeviance.ypred"></a>`yPred` | `Tensor.f64` |  |

## Clustering Metrics

### <a name="val-silhouettesamples"></a>`silhouetteSamples`

```sml
val silhouetteSamples : {metric : Tensor.dist_metric, x : Tensor.f64, labels : Tensor.i64} -> Tensor.f64
```

`silhouetteSamples {metric, x, labels}` computes per-sample silhouette coefficients in `[-1, 1]`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-silhouettesamples.metric"></a>`metric` | `Tensor.dist_metric` |  |
| <a name="fld-silhouettesamples.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-silhouettesamples.labels"></a>`labels` | `Tensor.i64` |  |

### <a name="val-silhouettescore"></a>`silhouetteScore`

```sml
val silhouetteScore : {metric : Tensor.dist_metric, x : Tensor.f64, labels : Tensor.i64} -> real
```

`silhouetteScore {metric, x, labels}` computes the mean silhouette coefficient across all samples.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-silhouettescore.metric"></a>`metric` | `Tensor.dist_metric` |  |
| <a name="fld-silhouettescore.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-silhouettescore.labels"></a>`labels` | `Tensor.i64` |  |

### <a name="val-calinskiharabasz"></a>`calinskiHarabasz`

```sml
val calinskiHarabasz : {x : Tensor.f64, labels : Tensor.i64} -> real
```

`calinskiHarabasz {x, labels}` computes the Calinski-Harabasz variance ratio index.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calinskiharabasz.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-calinskiharabasz.labels"></a>`labels` | `Tensor.i64` |  |

### <a name="val-daviesbouldin"></a>`daviesBouldin`

```sml
val daviesBouldin : {x : Tensor.f64, labels : Tensor.i64} -> real
```

`daviesBouldin {x, labels}` computes the Davies-Bouldin cluster separation index.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `x` or `labels`, or cluster count outside `[2, n - 1]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-daviesbouldin.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-daviesbouldin.labels"></a>`labels` | `Tensor.i64` |  |

### <a name="val-adjustedrandscore"></a>`adjustedRandScore`

```sml
val adjustedRandScore : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real
```

`adjustedRandScore {labelsTrue, labelsPred}` computes the Hubert-Arabie Adjusted Rand Index.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adjustedrandscore.labelstrue"></a>`labelsTrue` | `Tensor.i64` |  |
| <a name="fld-adjustedrandscore.labelspred"></a>`labelsPred` | `Tensor.i64` |  |

### <a name="val-normalizedmutualinfo"></a>`normalizedMutualInfo`

```sml
val normalizedMutualInfo : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real
```

`normalizedMutualInfo {labelsTrue, labelsPred}` computes normalized mutual information with arithmetic averaging.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalizedmutualinfo.labelstrue"></a>`labelsTrue` | `Tensor.i64` |  |
| <a name="fld-normalizedmutualinfo.labelspred"></a>`labelsPred` | `Tensor.i64` |  |

### <a name="val-adjustedmutualinfo"></a>`adjustedMutualInfo`

```sml
val adjustedMutualInfo : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real
```

`adjustedMutualInfo {labelsTrue, labelsPred}` computes chance-adjusted mutual information (Vinh et al. 2010).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adjustedmutualinfo.labelstrue"></a>`labelsTrue` | `Tensor.i64` |  |
| <a name="fld-adjustedmutualinfo.labelspred"></a>`labelsPred` | `Tensor.i64` |  |

### <a name="val-homogeneitycompletenessvmeasure"></a>`homogeneityCompletenessVMeasure`

```sml
val homogeneityCompletenessVMeasure : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64}
                                      -> {homogeneity : real, completeness : real, vMeasure : real}
```

`homogeneityCompletenessVMeasure {labelsTrue, labelsPred}` computes cluster homogeneity, completeness, and V-measure.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-homogeneitycompletenessvmeasure.labelstrue"></a>`labelsTrue` | `Tensor.i64` |  |
| <a name="fld-homogeneitycompletenessvmeasure.labelspred"></a>`labelsPred` | `Tensor.i64` |  |

### <a name="val-fowlkesmallows"></a>`fowlkesMallows`

```sml
val fowlkesMallows : {labelsTrue : Tensor.i64, labelsPred : Tensor.i64} -> real
```

`fowlkesMallows {labelsTrue, labelsPred}` computes the Fowlkes-Mallows geometric mean of pairwise precision and recall.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty inputs or shape mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fowlkesmallows.labelstrue"></a>`labelsTrue` | `Tensor.i64` |  |
| <a name="fld-fowlkesmallows.labelspred"></a>`labelsPred` | `Tensor.i64` |  |

## Ranking &amp; Calibration Metrics

### <a name="val-ndcgscore"></a>`ndcgScore`

```sml
val ndcgScore : {k : int option, yTrue : Tensor.f64, yScore : Tensor.f64} -> real
```

`ndcgScore {k, yTrue, yScore}` computes Normalized Discounted Cumulative Gain at optional cutoff `k`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite inputs, negative relevance, or invalid `k`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ndcgscore.k"></a>`k` | `int option` |  |
| <a name="fld-ndcgscore.ytrue"></a>`yTrue` | `Tensor.f64` |  |
| <a name="fld-ndcgscore.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-averageprecisionatk"></a>`averagePrecisionAtK`

```sml
val averagePrecisionAtK : {k : int, yTrue : Tensor.i64, yScore : Tensor.f64} -> real
```

`averagePrecisionAtK {k, yTrue, yScore}` computes Mean Average Precision at cutoff `k >= 1`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `k < 1`, shape mismatch, or non-finite scores.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-averageprecisionatk.k"></a>`k` | `int` |  |
| <a name="fld-averageprecisionatk.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-averageprecisionatk.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-mrrscore"></a>`mrrScore`

```sml
val mrrScore : {yTrue : Tensor.i64, yScore : Tensor.f64} -> real
```

`mrrScore {yTrue, yScore}` computes Mean Reciprocal Rank across one or more queries.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite scores.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mrrscore.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-mrrscore.yscore"></a>`yScore` | `Tensor.f64` |  |

### <a name="val-calibrationcurve"></a>`calibrationCurve`

```sml
val calibrationCurve : {nBins : int, strategy : string, yTrue : Tensor.i64, yProb : Tensor.f64}
                       -> {probTrue : Tensor.f64, probPred : Tensor.f64, counts : Tensor.i64}
```

`calibrationCurve {nBins, strategy, yTrue, yProb}` computes reliability diagram bin frequencies (`"uniform"` or `"quantile"`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nBins` or `strategy`, shape mismatch, or out-of-range inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-calibrationcurve.nbins"></a>`nBins` | `int` |  |
| <a name="fld-calibrationcurve.strategy"></a>`strategy` | `string` |  |
| <a name="fld-calibrationcurve.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-calibrationcurve.yprob"></a>`yProb` | `Tensor.f64` |  |

### <a name="val-expectedcalibrationerror"></a>`expectedCalibrationError`

```sml
val expectedCalibrationError : {nBins : int, yTrue : Tensor.i64, yProb : Tensor.f64} -> real
```

`expectedCalibrationError {nBins, yTrue, yProb}` computes weighted mean calibration error across `nBins` uniform bins.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nBins`, shape mismatch, or out-of-range inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-expectedcalibrationerror.nbins"></a>`nBins` | `int` |  |
| <a name="fld-expectedcalibrationerror.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-expectedcalibrationerror.yprob"></a>`yProb` | `Tensor.f64` |  |

### <a name="val-maxcalibrationerror"></a>`maxCalibrationError`

```sml
val maxCalibrationError : {nBins : int, yTrue : Tensor.i64, yProb : Tensor.f64} -> real
```

`maxCalibrationError {nBins, yTrue, yProb}` computes worst-bin calibration error across `nBins` uniform bins.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nBins`, shape mismatch, or out-of-range inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-maxcalibrationerror.nbins"></a>`nBins` | `int` |  |
| <a name="fld-maxcalibrationerror.ytrue"></a>`yTrue` | `Tensor.i64` |  |
| <a name="fld-maxcalibrationerror.yprob"></a>`yProb` | `Tensor.f64` |  |

## Composable CV / HPO Scorers

### <a name="val-accuracyscorer"></a>`accuracyScorer`

```sml
val accuracyScorer : class_scorer
```

Scorer maximizing [`accuracy`](#val-accuracy).

### <a name="val-balancedaccuracyscorer"></a>`balancedAccuracyScorer`

```sml
val balancedAccuracyScorer : class_scorer
```

Scorer maximizing [`balancedAccuracy`](#val-balancedaccuracy).

### <a name="val-f1macroscorer"></a>`f1MacroScorer`

```sml
val f1MacroScorer : class_scorer
```

Scorer maximizing macro-averaged [`f1`](#val-f1).

### <a name="val-rocaucscorer"></a>`rocAucScorer`

```sml
val rocAucScorer : class_scorer
```

Scorer maximizing binary or OvR macro [`rocAuc`](#val-rocauc) (requires `yProba`).

### <a name="val-negloglossscorer"></a>`negLogLossScorer`

```sml
val negLogLossScorer : class_scorer
```

Scorer maximizing negative [`logLoss`](#val-logloss) (requires `yProba`).

### <a name="val-r2scorer"></a>`r2Scorer`

```sml
val r2Scorer : reg_scorer
```

Scorer maximizing [`r2`](#val-r2).

### <a name="val-negmsescorer"></a>`negMseScorer`

```sml
val negMseScorer : reg_scorer
```

Scorer maximizing negative [`mse`](#val-mse).

### <a name="val-negrmsescorer"></a>`negRmseScorer`

```sml
val negRmseScorer : reg_scorer
```

Scorer maximizing negative [`rmse`](#val-rmse).

### <a name="val-negmaescorer"></a>`negMaeScorer`

```sml
val negMaeScorer : reg_scorer
```

Scorer maximizing negative [`mae`](#val-mae).

---

<sub>Generated by runedoc from lib/ml/ml\_metrics\_sig.sml; do not edit.</sub>
