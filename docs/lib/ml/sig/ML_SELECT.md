# signature ML_SELECT

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_SELECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 24 of 24 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_select\_sig.sml](../../../../lib/ml/ml_select_sig.sml) |

## Synopsis

```sml
signature ML_SELECT
structure MlSelect :> ML_SELECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlSelect`](../str/MlSelect.md) | Cross-validation splitters, out-of-fold evaluation and prediction, and learning and validation curve diagnostics over [`MlPipe`](../str/MlPipe.md) estimator specs. | [lib/ml/ml\_select.sml](../../../../lib/ml/ml_select.sml) |

Cross-validation splitters, out-of-fold evaluation and prediction, and
learning and validation curve diagnostics over [`MlPipe`](../str/MlPipe.md) estimator specs.

External equivalents: scikit-learn sklearn.model\_selection, R `rsample` /
`caret::trainControl`, Julia MLJ.jl resampling, Rust `linfa` CV.

## Contents

[Split Types &amp; Cross-Validation Splitters](#split-types--cross-validation-splitters) &middot;
[Cross-Validation Scoring &amp; Out-of-Fold Prediction](#cross-validation-scoring--out-of-fold-prediction) &middot;
[Learning &amp; Validation Curves](#learning--validation-curves)

## Interface

<pre>
signature ML_SELECT =
sig
  type <a href="#type-split_indices">split_indices</a> = MlSplit.split_indices
  val <a href="#val-traintestsplit">trainTestSplit</a> : {
    <a href="#fld-traintestsplit.nsamples">nSamples</a> : int,
    <a href="#fld-traintestsplit.testsize">testSize</a> : real,
    <a href="#fld-traintestsplit.stratify">stratify</a> : Tensor.i64 option,
    <a href="#fld-traintestsplit.shuffle">shuffle</a> : bool,
    <a href="#fld-traintestsplit.seed">seed</a> : Word64.word
  } -&gt; split_indices
  val <a href="#val-kfold">kFold</a> : {
    <a href="#fld-kfold.nsamples">nSamples</a> : int,
    <a href="#fld-kfold.nsplits">nSplits</a> : int,
    <a href="#fld-kfold.shuffle">shuffle</a> : bool,
    <a href="#fld-kfold.seed">seed</a> : Word64.word
  } -&gt; split_indices vector
  val <a href="#val-stratifiedkfold">stratifiedKFold</a> : {
    <a href="#fld-stratifiedkfold.y">y</a> : Tensor.i64,
    <a href="#fld-stratifiedkfold.nsplits">nSplits</a> : int,
    <a href="#fld-stratifiedkfold.shuffle">shuffle</a> : bool,
    <a href="#fld-stratifiedkfold.seed">seed</a> : Word64.word
  } -&gt; split_indices vector
  val <a href="#val-groupkfold">groupKFold</a> : {
    <a href="#fld-groupkfold.groups">groups</a> : Tensor.i64,
    <a href="#fld-groupkfold.nsplits">nSplits</a> : int
  } -&gt; split_indices vector
  val <a href="#val-stratifiedgroupkfold">stratifiedGroupKFold</a> : {
    <a href="#fld-stratifiedgroupkfold.y">y</a> : Tensor.i64,
    <a href="#fld-stratifiedgroupkfold.groups">groups</a> : Tensor.i64,
    <a href="#fld-stratifiedgroupkfold.nsplits">nSplits</a> : int,
    <a href="#fld-stratifiedgroupkfold.shuffle">shuffle</a> : bool,
    <a href="#fld-stratifiedgroupkfold.seed">seed</a> : Word64.word
  } -&gt; split_indices vector
  val <a href="#val-repeatedkfold">repeatedKFold</a> : {
    <a href="#fld-repeatedkfold.nsamples">nSamples</a> : int,
    <a href="#fld-repeatedkfold.nsplits">nSplits</a> : int,
    <a href="#fld-repeatedkfold.nrepeats">nRepeats</a> : int,
    <a href="#fld-repeatedkfold.seed">seed</a> : Word64.word
  } -&gt; split_indices vector
  val <a href="#val-repeatedstratifiedkfold">repeatedStratifiedKFold</a> : {
    <a href="#fld-repeatedstratifiedkfold.y">y</a> : Tensor.i64,
    <a href="#fld-repeatedstratifiedkfold.nsplits">nSplits</a> : int,
    <a href="#fld-repeatedstratifiedkfold.nrepeats">nRepeats</a> : int,
    <a href="#fld-repeatedstratifiedkfold.seed">seed</a> : Word64.word
  } -&gt; split_indices vector
  val <a href="#val-leaveoneout">leaveOneOut</a> : int -&gt; split_indices vector
  val <a href="#val-leaveonegroupout">leaveOneGroupOut</a> : Tensor.i64 -&gt; split_indices vector
  val <a href="#val-shufflesplit">shuffleSplit</a> : {
    <a href="#fld-shufflesplit.nsamples">nSamples</a> : int,
    <a href="#fld-shufflesplit.nsplits">nSplits</a> : int,
    <a href="#fld-shufflesplit.testsize">testSize</a> : real,
    <a href="#fld-shufflesplit.seed">seed</a> : Word64.word
  } -&gt; split_indices vector
  val <a href="#val-stratifiedshufflesplit">stratifiedShuffleSplit</a> : {
    <a href="#fld-stratifiedshufflesplit.y">y</a> : Tensor.i64,
    <a href="#fld-stratifiedshufflesplit.nsplits">nSplits</a> : int,
    <a href="#fld-stratifiedshufflesplit.testsize">testSize</a> : real,
    <a href="#fld-stratifiedshufflesplit.seed">seed</a> : Word64.word
  } -&gt; split_indices vector
  val <a href="#val-timeseriessplit">timeSeriesSplit</a> : {
    <a href="#fld-timeseriessplit.nsamples">nSamples</a> : int,
    <a href="#fld-timeseriessplit.nsplits">nSplits</a> : int,
    <a href="#fld-timeseriessplit.maxtrainsize">maxTrainSize</a> : int option,
    <a href="#fld-timeseriessplit.gap">gap</a> : int,
    <a href="#fld-timeseriessplit.testsize">testSize</a> : int option
  } -&gt; split_indices vector
  val <a href="#val-crossvalscoreclass">crossValScoreClass</a> : {
    <a href="#fld-crossvalscoreclass.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-crossvalscoreclass.x">x</a> : Tensor.f64,
    <a href="#fld-crossvalscoreclass.y">y</a> : Tensor.i64,
    <a href="#fld-crossvalscoreclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-crossvalscoreclass.cv">cv</a> : split_indices vector,
    <a href="#fld-crossvalscoreclass.scorer">scorer</a> : MlMetrics.class_scorer
  } -&gt; Tensor.f64
  val <a href="#val-crossvalscorereg">crossValScoreReg</a> : {
    <a href="#fld-crossvalscorereg.estimator">estimator</a> : MlPipe.regressor_spec,
    <a href="#fld-crossvalscorereg.x">x</a> : Tensor.f64,
    <a href="#fld-crossvalscorereg.y">y</a> : Tensor.f64,
    <a href="#fld-crossvalscorereg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-crossvalscorereg.cv">cv</a> : split_indices vector,
    <a href="#fld-crossvalscorereg.scorer">scorer</a> : MlMetrics.reg_scorer
  } -&gt; Tensor.f64
  val <a href="#val-crossvalidateclass">crossValidateClass</a> : {
    <a href="#fld-crossvalidateclass.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-crossvalidateclass.x">x</a> : Tensor.f64,
    <a href="#fld-crossvalidateclass.y">y</a> : Tensor.i64,
    <a href="#fld-crossvalidateclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-crossvalidateclass.cv">cv</a> : split_indices vector,
    <a href="#fld-crossvalidateclass.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-crossvalidateclass.returntrainscore">returnTrainScore</a> : bool,
    <a href="#fld-crossvalidateclass.returnestimators">returnEstimators</a> : bool
  } -&gt; {
    testScores : Tensor.f64,
    trainScores : Tensor.f64 option,
    estimators : MlPipe.fitted_classifier vector option,
    meanTestScore : real,
    stdTestScore : real
  }
  val <a href="#val-crossvalidatereg">crossValidateReg</a> : {
    <a href="#fld-crossvalidatereg.estimator">estimator</a> : MlPipe.regressor_spec,
    <a href="#fld-crossvalidatereg.x">x</a> : Tensor.f64,
    <a href="#fld-crossvalidatereg.y">y</a> : Tensor.f64,
    <a href="#fld-crossvalidatereg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-crossvalidatereg.cv">cv</a> : split_indices vector,
    <a href="#fld-crossvalidatereg.scorer">scorer</a> : MlMetrics.reg_scorer,
    <a href="#fld-crossvalidatereg.returntrainscore">returnTrainScore</a> : bool,
    <a href="#fld-crossvalidatereg.returnestimators">returnEstimators</a> : bool
  } -&gt; {
    testScores : Tensor.f64,
    trainScores : Tensor.f64 option,
    estimators : MlPipe.fitted_regressor vector option,
    meanTestScore : real,
    stdTestScore : real
  }
  val <a href="#val-crossvalpredictclass">crossValPredictClass</a> : {
    <a href="#fld-crossvalpredictclass.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-crossvalpredictclass.x">x</a> : Tensor.f64,
    <a href="#fld-crossvalpredictclass.y">y</a> : Tensor.i64,
    <a href="#fld-crossvalpredictclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-crossvalpredictclass.cv">cv</a> : split_indices vector
  } -&gt; Tensor.i64
  val <a href="#val-crossvalpredictproba">crossValPredictProba</a> : {
    <a href="#fld-crossvalpredictproba.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-crossvalpredictproba.x">x</a> : Tensor.f64,
    <a href="#fld-crossvalpredictproba.y">y</a> : Tensor.i64,
    <a href="#fld-crossvalpredictproba.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-crossvalpredictproba.cv">cv</a> : split_indices vector
  } -&gt; Tensor.f64
  val <a href="#val-crossvalpredictreg">crossValPredictReg</a> : {
    <a href="#fld-crossvalpredictreg.estimator">estimator</a> : MlPipe.regressor_spec,
    <a href="#fld-crossvalpredictreg.x">x</a> : Tensor.f64,
    <a href="#fld-crossvalpredictreg.y">y</a> : Tensor.f64,
    <a href="#fld-crossvalpredictreg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-crossvalpredictreg.cv">cv</a> : split_indices vector
  } -&gt; Tensor.f64
  val <a href="#val-learningcurveclass">learningCurveClass</a> : {
    <a href="#fld-learningcurveclass.estimator">estimator</a> : MlPipe.classifier_spec,
    <a href="#fld-learningcurveclass.x">x</a> : Tensor.f64,
    <a href="#fld-learningcurveclass.y">y</a> : Tensor.i64,
    <a href="#fld-learningcurveclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-learningcurveclass.cv">cv</a> : split_indices vector,
    <a href="#fld-learningcurveclass.trainsizes">trainSizes</a> : real list,
    <a href="#fld-learningcurveclass.scorer">scorer</a> : MlMetrics.class_scorer,
    <a href="#fld-learningcurveclass.shuffle">shuffle</a> : bool,
    <a href="#fld-learningcurveclass.seed">seed</a> : Word64.word
  } -&gt; {
    trainSizesAbs : Tensor.i64,
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }
  val <a href="#val-learningcurvereg">learningCurveReg</a> : {
    <a href="#fld-learningcurvereg.estimator">estimator</a> : MlPipe.regressor_spec,
    <a href="#fld-learningcurvereg.x">x</a> : Tensor.f64,
    <a href="#fld-learningcurvereg.y">y</a> : Tensor.f64,
    <a href="#fld-learningcurvereg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-learningcurvereg.cv">cv</a> : split_indices vector,
    <a href="#fld-learningcurvereg.trainsizes">trainSizes</a> : real list,
    <a href="#fld-learningcurvereg.scorer">scorer</a> : MlMetrics.reg_scorer,
    <a href="#fld-learningcurvereg.shuffle">shuffle</a> : bool,
    <a href="#fld-learningcurvereg.seed">seed</a> : Word64.word
  } -&gt; {
    trainSizesAbs : Tensor.i64,
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }
  val <a href="#val-validationcurveclass">validationCurveClass</a> : {
    <a href="#fld-validationcurveclass.buildestimator">buildEstimator</a> : 'a -&gt; MlPipe.classifier_spec,
    <a href="#fld-validationcurveclass.paramvalues">paramValues</a> : 'a list,
    <a href="#fld-validationcurveclass.x">x</a> : Tensor.f64,
    <a href="#fld-validationcurveclass.y">y</a> : Tensor.i64,
    <a href="#fld-validationcurveclass.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-validationcurveclass.cv">cv</a> : split_indices vector,
    <a href="#fld-validationcurveclass.scorer">scorer</a> : MlMetrics.class_scorer
  } -&gt; {
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }
  val <a href="#val-validationcurvereg">validationCurveReg</a> : {
    <a href="#fld-validationcurvereg.buildestimator">buildEstimator</a> : 'a -&gt; MlPipe.regressor_spec,
    <a href="#fld-validationcurvereg.paramvalues">paramValues</a> : 'a list,
    <a href="#fld-validationcurvereg.x">x</a> : Tensor.f64,
    <a href="#fld-validationcurvereg.y">y</a> : Tensor.f64,
    <a href="#fld-validationcurvereg.sampleweight">sampleWeight</a> : Tensor.f64 option,
    <a href="#fld-validationcurvereg.cv">cv</a> : split_indices vector,
    <a href="#fld-validationcurvereg.scorer">scorer</a> : MlMetrics.reg_scorer
  } -&gt; {
    trainScores : Tensor.f64,
    testScores : Tensor.f64
  }
end
</pre>

## Split Types &amp; Cross-Validation Splitters

### <a name="type-split_indices"></a>`split_indices`

```sml
type split_indices = MlSplit.split_indices
```

Pair of 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) index vectors for training and held-out test rows.

### <a name="val-traintestsplit"></a>`trainTestSplit`

```sml
val trainTestSplit : {
  nSamples : int,
  testSize : real,
  stratify : Tensor.i64 option,
  shuffle : bool,
  seed : Word64.word
} -> split_indices
```

`trainTestSplit {nSamples, testSize, stratify, shuffle, seed}` splits `[0, nSamples)` into one train/test pair.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nSamples`, `testSize` outside `(0, 1)`, or invalid `stratify` labels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-traintestsplit.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-traintestsplit.testsize"></a>`testSize` | `real` |  |
| <a name="fld-traintestsplit.stratify"></a>`stratify` | `Tensor.i64 option` |  |
| <a name="fld-traintestsplit.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-traintestsplit.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-kfold"></a>`kFold`

```sml
val kFold : {
  nSamples : int,
  nSplits : int,
  shuffle : bool,
  seed : Word64.word
} -> split_indices vector
```

`kFold {nSamples, nSplits, shuffle, seed}` partitions `[0, nSamples)` into `nSplits` K-fold splits.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nSplits < 2`, `nSamples < nSplits`, or limit exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kfold.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-kfold.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-kfold.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-kfold.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-stratifiedkfold"></a>`stratifiedKFold`

```sml
val stratifiedKFold : {
  y : Tensor.i64,
  nSplits : int,
  shuffle : bool,
  seed : Word64.word
} -> split_indices vector
```

`stratifiedKFold {y, nSplits, shuffle, seed}` builds `nSplits` class-stratified folds preserving class proportions.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nSplits < 2`, invalid `y`, or insufficient samples.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stratifiedkfold.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-stratifiedkfold.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-stratifiedkfold.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-stratifiedkfold.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-groupkfold"></a>`groupKFold`

```sml
val groupKFold : {
  groups : Tensor.i64,
  nSplits : int
} -> split_indices vector
```

`groupKFold {groups, nSplits}` builds `nSplits` non-overlapping group folds keeping each group intact.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nSplits < 2`, empty `groups`, or fewer groups than `nSplits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-groupkfold.groups"></a>`groups` | `Tensor.i64` |  |
| <a name="fld-groupkfold.nsplits"></a>`nSplits` | `int` |  |

### <a name="val-stratifiedgroupkfold"></a>`stratifiedGroupKFold`

```sml
val stratifiedGroupKFold : {
  y : Tensor.i64,
  groups : Tensor.i64,
  nSplits : int,
  shuffle : bool,
  seed : Word64.word
} -> split_indices vector
```

`stratifiedGroupKFold {y, groups, nSplits, shuffle, seed}` builds group-disjoint folds balancing class counts.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nSplits < 2`, shape mismatch, or fewer groups than `nSplits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stratifiedgroupkfold.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-stratifiedgroupkfold.groups"></a>`groups` | `Tensor.i64` |  |
| <a name="fld-stratifiedgroupkfold.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-stratifiedgroupkfold.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-stratifiedgroupkfold.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-repeatedkfold"></a>`repeatedKFold`

```sml
val repeatedKFold : {
  nSamples : int,
  nSplits : int,
  nRepeats : int,
  seed : Word64.word
} -> split_indices vector
```

`repeatedKFold {nSamples, nSplits, nRepeats, seed}` runs `nRepeats` independently shuffled [`kFold`](#val-kfold) passes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nRepeats < 1`, `nSplits < 2`, or `nSamples < nSplits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-repeatedkfold.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-repeatedkfold.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-repeatedkfold.nrepeats"></a>`nRepeats` | `int` |  |
| <a name="fld-repeatedkfold.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-repeatedstratifiedkfold"></a>`repeatedStratifiedKFold`

```sml
val repeatedStratifiedKFold : {
  y : Tensor.i64,
  nSplits : int,
  nRepeats : int,
  seed : Word64.word
} -> split_indices vector
```

`repeatedStratifiedKFold {y, nSplits, nRepeats, seed}` runs `nRepeats` shuffled [`stratifiedKFold`](#val-stratifiedkfold) passes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nRepeats < 1`, `nSplits < 2`, or invalid `y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-repeatedstratifiedkfold.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-repeatedstratifiedkfold.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-repeatedstratifiedkfold.nrepeats"></a>`nRepeats` | `int` |  |
| <a name="fld-repeatedstratifiedkfold.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-leaveoneout"></a>`leaveOneOut`

```sml
val leaveOneOut : int -> split_indices vector
```

`leaveOneOut nSamples` builds `nSamples` leave-one-out splits holding out one sample per fold.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `nSamples < 2` or limit exceeded.

### <a name="val-leaveonegroupout"></a>`leaveOneGroupOut`

```sml
val leaveOneGroupOut : Tensor.i64 -> split_indices vector
```

`leaveOneGroupOut groups` holds out one distinct group per fold across all groups in `groups`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `groups` or fewer than 2 distinct groups.

### <a name="val-shufflesplit"></a>`shuffleSplit`

```sml
val shuffleSplit : {
  nSamples : int,
  nSplits : int,
  testSize : real,
  seed : Word64.word
} -> split_indices vector
```

`shuffleSplit {nSamples, nSplits, testSize, seed}` draws `nSplits` random subsampled train/test splits.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nSamples`, `nSplits < 1`, or `testSize` outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shufflesplit.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-shufflesplit.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-shufflesplit.testsize"></a>`testSize` | `real` |  |
| <a name="fld-shufflesplit.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-stratifiedshufflesplit"></a>`stratifiedShuffleSplit`

```sml
val stratifiedShuffleSplit : {
  y : Tensor.i64,
  nSplits : int,
  testSize : real,
  seed : Word64.word
} -> split_indices vector
```

`stratifiedShuffleSplit {y, nSplits, testSize, seed}` draws `nSplits` class-stratified random splits.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `y`, `nSplits < 1`, or `testSize` outside `(0, 1)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stratifiedshufflesplit.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-stratifiedshufflesplit.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-stratifiedshufflesplit.testsize"></a>`testSize` | `real` |  |
| <a name="fld-stratifiedshufflesplit.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-timeseriessplit"></a>`timeSeriesSplit`

```sml
val timeSeriesSplit : {
  nSamples : int,
  nSplits : int,
  maxTrainSize : int option,
  gap : int,
  testSize : int option
} -> split_indices vector
```

`timeSeriesSplit {nSamples, nSplits, maxTrainSize, gap, testSize}` builds expanding or sliding causal folds.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nSplits`, negative `gap`, or insufficient `nSamples`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-timeseriessplit.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-timeseriessplit.nsplits"></a>`nSplits` | `int` |  |
| <a name="fld-timeseriessplit.maxtrainsize"></a>`maxTrainSize` | `int option` |  |
| <a name="fld-timeseriessplit.gap"></a>`gap` | `int` |  |
| <a name="fld-timeseriessplit.testsize"></a>`testSize` | `int option` |  |

## Cross-Validation Scoring &amp; Out-of-Fold Prediction

### <a name="val-crossvalscoreclass"></a>`crossValScoreClass`

```sml
val crossValScoreClass : {
  estimator : MlPipe.classifier_spec,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  scorer : MlMetrics.class_scorer
} -> Tensor.f64
```

`crossValScoreClass spec` evaluates classifier `estimator` over folds `cv`, returning 1-D test scores.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid inputs, bad fold indices, missing `predictProba`, or fit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossvalscoreclass.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-crossvalscoreclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-crossvalscoreclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-crossvalscoreclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-crossvalscoreclass.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-crossvalscoreclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |

### <a name="val-crossvalscorereg"></a>`crossValScoreReg`

```sml
val crossValScoreReg : {
  estimator : MlPipe.regressor_spec,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  scorer : MlMetrics.reg_scorer
} -> Tensor.f64
```

`crossValScoreReg spec` evaluates regressor `estimator` over folds `cv`, returning 1-D test scores.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid inputs, bad fold indices, or fit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossvalscorereg.estimator"></a>`estimator` | `MlPipe.regressor_spec` |  |
| <a name="fld-crossvalscorereg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-crossvalscorereg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-crossvalscorereg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-crossvalscorereg.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-crossvalscorereg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |

### <a name="val-crossvalidateclass"></a>`crossValidateClass`

```sml
val crossValidateClass : {
  estimator : MlPipe.classifier_spec,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  scorer : MlMetrics.class_scorer,
  returnTrainScore : bool,
  returnEstimators : bool
} -> {
  testScores : Tensor.f64,
  trainScores : Tensor.f64 option,
  estimators : MlPipe.fitted_classifier vector option,
  meanTestScore : real,
  stdTestScore : real
}
```

`crossValidateClass spec` runs cross-validation returning test scores, optional train scores, and fitted models.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid inputs, bad fold indices, missing `predictProba`, or fit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossvalidateclass.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-crossvalidateclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-crossvalidateclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-crossvalidateclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-crossvalidateclass.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-crossvalidateclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-crossvalidateclass.returntrainscore"></a>`returnTrainScore` | `bool` |  |
| <a name="fld-crossvalidateclass.returnestimators"></a>`returnEstimators` | `bool` |  |

### <a name="val-crossvalidatereg"></a>`crossValidateReg`

```sml
val crossValidateReg : {
  estimator : MlPipe.regressor_spec,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  scorer : MlMetrics.reg_scorer,
  returnTrainScore : bool,
  returnEstimators : bool
} -> {
  testScores : Tensor.f64,
  trainScores : Tensor.f64 option,
  estimators : MlPipe.fitted_regressor vector option,
  meanTestScore : real,
  stdTestScore : real
}
```

`crossValidateReg spec` runs regression cross-validation returning scores and optional fitted models.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid inputs, bad fold indices, or fit failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossvalidatereg.estimator"></a>`estimator` | `MlPipe.regressor_spec` |  |
| <a name="fld-crossvalidatereg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-crossvalidatereg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-crossvalidatereg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-crossvalidatereg.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-crossvalidatereg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |
| <a name="fld-crossvalidatereg.returntrainscore"></a>`returnTrainScore` | `bool` |  |
| <a name="fld-crossvalidatereg.returnestimators"></a>`returnEstimators` | `bool` |  |

### <a name="val-crossvalpredictclass"></a>`crossValPredictClass`

```sml
val crossValPredictClass : {
  estimator : MlPipe.classifier_spec,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector
} -> Tensor.i64
```

`crossValPredictClass spec` computes out-of-fold class label predictions across partitioning folds `cv`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if test folds do not partition `[0, nSamples)` or fitting fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossvalpredictclass.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-crossvalpredictclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-crossvalpredictclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-crossvalpredictclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-crossvalpredictclass.cv"></a>`cv` | `split_indices vector` |  |

### <a name="val-crossvalpredictproba"></a>`crossValPredictProba`

```sml
val crossValPredictProba : {
  estimator : MlPipe.classifier_spec,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector
} -> Tensor.f64
```

`crossValPredictProba spec` computes out-of-fold `[nSamples, nClasses]` probabilities across partitioning `cv`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if test folds do not partition `[0, nSamples)`, `predictProba` is missing, or fitting fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossvalpredictproba.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-crossvalpredictproba.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-crossvalpredictproba.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-crossvalpredictproba.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-crossvalpredictproba.cv"></a>`cv` | `split_indices vector` |  |

### <a name="val-crossvalpredictreg"></a>`crossValPredictReg`

```sml
val crossValPredictReg : {
  estimator : MlPipe.regressor_spec,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector
} -> Tensor.f64
```

`crossValPredictReg spec` computes out-of-fold regression predictions across partitioning folds `cv`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if test folds do not partition `[0, nSamples)` or fitting fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crossvalpredictreg.estimator"></a>`estimator` | `MlPipe.regressor_spec` |  |
| <a name="fld-crossvalpredictreg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-crossvalpredictreg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-crossvalpredictreg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-crossvalpredictreg.cv"></a>`cv` | `split_indices vector` |  |

## Learning &amp; Validation Curves

### <a name="val-learningcurveclass"></a>`learningCurveClass`

```sml
val learningCurveClass : {
  estimator : MlPipe.classifier_spec,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  trainSizes : real list,
  scorer : MlMetrics.class_scorer,
  shuffle : bool,
  seed : Word64.word
} -> {
  trainSizesAbs : Tensor.i64,
  trainScores : Tensor.f64,
  testScores : Tensor.f64
}
```

`learningCurveClass spec` evaluates classifier train/test scores over increasing training-set fractions.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `trainSizes`, invalid `cv`, or fit/score failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-learningcurveclass.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-learningcurveclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-learningcurveclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-learningcurveclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-learningcurveclass.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-learningcurveclass.trainsizes"></a>`trainSizes` | `real list` |  |
| <a name="fld-learningcurveclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |
| <a name="fld-learningcurveclass.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-learningcurveclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-learningcurvereg"></a>`learningCurveReg`

```sml
val learningCurveReg : {
  estimator : MlPipe.regressor_spec,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  trainSizes : real list,
  scorer : MlMetrics.reg_scorer,
  shuffle : bool,
  seed : Word64.word
} -> {
  trainSizesAbs : Tensor.i64,
  trainScores : Tensor.f64,
  testScores : Tensor.f64
}
```

`learningCurveReg spec` evaluates regressor train/test scores over increasing training-set fractions.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `trainSizes`, invalid `cv`, or fit/score failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-learningcurvereg.estimator"></a>`estimator` | `MlPipe.regressor_spec` |  |
| <a name="fld-learningcurvereg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-learningcurvereg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-learningcurvereg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-learningcurvereg.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-learningcurvereg.trainsizes"></a>`trainSizes` | `real list` |  |
| <a name="fld-learningcurvereg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |
| <a name="fld-learningcurvereg.shuffle"></a>`shuffle` | `bool` |  |
| <a name="fld-learningcurvereg.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-validationcurveclass"></a>`validationCurveClass`

```sml
val validationCurveClass : {
  buildEstimator : 'a -> MlPipe.classifier_spec,
  paramValues : 'a list,
  x : Tensor.f64,
  y : Tensor.i64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  scorer : MlMetrics.class_scorer
} -> {
  trainScores : Tensor.f64,
  testScores : Tensor.f64
}
```

`validationCurveClass spec` evaluates classifier train/test CV scores across `paramValues`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `paramValues`, invalid `cv`, or fit/score failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validationcurveclass.buildestimator"></a>`buildEstimator` | `'a -> MlPipe.classifier_spec` |  |
| <a name="fld-validationcurveclass.paramvalues"></a>`paramValues` | `'a list` |  |
| <a name="fld-validationcurveclass.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-validationcurveclass.y"></a>`y` | `Tensor.i64` |  |
| <a name="fld-validationcurveclass.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-validationcurveclass.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-validationcurveclass.scorer"></a>`scorer` | `MlMetrics.class_scorer` |  |

### <a name="val-validationcurvereg"></a>`validationCurveReg`

```sml
val validationCurveReg : {
  buildEstimator : 'a -> MlPipe.regressor_spec,
  paramValues : 'a list,
  x : Tensor.f64,
  y : Tensor.f64,
  sampleWeight : Tensor.f64 option,
  cv : split_indices vector,
  scorer : MlMetrics.reg_scorer
} -> {
  trainScores : Tensor.f64,
  testScores : Tensor.f64
}
```

`validationCurveReg spec` evaluates regressor train/test CV scores across `paramValues`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty `paramValues`, invalid `cv`, or fit/score failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validationcurvereg.buildestimator"></a>`buildEstimator` | `'a -> MlPipe.regressor_spec` |  |
| <a name="fld-validationcurvereg.paramvalues"></a>`paramValues` | `'a list` |  |
| <a name="fld-validationcurvereg.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-validationcurvereg.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-validationcurvereg.sampleweight"></a>`sampleWeight` | `Tensor.f64 option` |  |
| <a name="fld-validationcurvereg.cv"></a>`cv` | `split_indices vector` |  |
| <a name="fld-validationcurvereg.scorer"></a>`scorer` | `MlMetrics.reg_scorer` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_select\_sig.sml; do not edit.</sub>
