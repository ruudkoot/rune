# structure MlSelect

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlSelect**

|  |  |
| --- | --- |
| Signature | [`ML_SELECT`](../sig/ML_SELECT.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/ml/ml\_select.sml](../../../../lib/ml/ml_select.sml) |

## Synopsis

```sml
structure MlSelect :> ML_SELECT
```

Cross-validation splitters, out-of-fold evaluation and prediction, and
learning and validation curve diagnostics over [`MlPipe`](../str/MlPipe.md) estimator specs.

## Members

What each means is on [`ML_SELECT`](../sig/ML_SELECT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`split_indices`](../sig/ML_SELECT.md#type-split_indices) | `{test : Int64.int Tensor.t, train : Int64.int Tensor.t}` |
| val | [`crossValPredictClass`](../sig/ML_SELECT.md#val-crossvalpredictclass) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, sampleWeight : real Tensor.t option, x : real Tensor.t, y : Int64.int Tensor.t} -> Int64.int Tensor.t` |
| val | [`crossValPredictProba`](../sig/ML_SELECT.md#val-crossvalpredictproba) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, sampleWeight : real Tensor.t option, x : real Tensor.t, y : Int64.int Tensor.t} -> real Tensor.t` |
| val | [`crossValPredictReg`](../sig/ML_SELECT.md#val-crossvalpredictreg) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, sampleWeight : real Tensor.t option, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t` |
| val | [`crossValScoreClass`](../sig/ML_SELECT.md#val-crossvalscoreclass) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, x : real Tensor.t, y : Int64.int Tensor.t} -> real Tensor.t` |
| val | [`crossValScoreReg`](../sig/ML_SELECT.md#val-crossvalscorereg) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, x : real Tensor.t, y : real Tensor.t} -> real Tensor.t` |
| val | [`crossValidateClass`](../sig/ML_SELECT.md#val-crossvalidateclass) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, returnEstimators : bool, returnTrainScore : bool, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, x : real Tensor.t, y : Int64.int Tensor.t} -> {estimators : {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option} vector option, meanTestScore : real, stdTestScore : real, testScores : real Tensor.t, trainScores : real Tensor.t option}` |
| val | [`crossValidateReg`](../sig/ML_SELECT.md#val-crossvalidatereg) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, returnEstimators : bool, returnTrainScore : bool, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, x : real Tensor.t, y : real Tensor.t} -> {estimators : {name : string, predict : real Tensor.t -> real Tensor.t} vector option, meanTestScore : real, stdTestScore : real, testScores : real Tensor.t, trainScores : real Tensor.t option}` |
| val | [`groupKFold`](../sig/ML_SELECT.md#val-groupkfold) | `{groups : Int64.int Tensor.t, nSplits : int} -> split_indices vector` |
| val | [`kFold`](../sig/ML_SELECT.md#val-kfold) | `{nSamples : int, nSplits : int, seed : Word64.word, shuffle : bool} -> split_indices vector` |
| val | [`learningCurveClass`](../sig/ML_SELECT.md#val-learningcurveclass) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, seed : Word64.word, shuffle : bool, trainSizes : real list, x : real Tensor.t, y : Int64.int Tensor.t} -> {testScores : real Tensor.t, trainScores : real Tensor.t, trainSizesAbs : Int64.int Tensor.t}` |
| val | [`learningCurveReg`](../sig/ML_SELECT.md#val-learningcurvereg) | `{cv : split_indices vector, estimator : {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, seed : Word64.word, shuffle : bool, trainSizes : real list, x : real Tensor.t, y : real Tensor.t} -> {testScores : real Tensor.t, trainScores : real Tensor.t, trainSizesAbs : Int64.int Tensor.t}` |
| val | [`leaveOneGroupOut`](../sig/ML_SELECT.md#val-leaveonegroupout) | `Int64.int Tensor.t -> split_indices vector` |
| val | [`leaveOneOut`](../sig/ML_SELECT.md#val-leaveoneout) | `int -> split_indices vector` |
| val | [`repeatedKFold`](../sig/ML_SELECT.md#val-repeatedkfold) | `{nRepeats : int, nSamples : int, nSplits : int, seed : Word64.word} -> split_indices vector` |
| val | [`repeatedStratifiedKFold`](../sig/ML_SELECT.md#val-repeatedstratifiedkfold) | `{nRepeats : int, nSplits : int, seed : Word64.word, y : Int64.int Tensor.t} -> split_indices vector` |
| val | [`shuffleSplit`](../sig/ML_SELECT.md#val-shufflesplit) | `{nSamples : int, nSplits : int, seed : Word64.word, testSize : real} -> split_indices vector` |
| val | [`stratifiedGroupKFold`](../sig/ML_SELECT.md#val-stratifiedgroupkfold) | `{groups : Int64.int Tensor.t, nSplits : int, seed : Word64.word, shuffle : bool, y : Int64.int Tensor.t} -> split_indices vector` |
| val | [`stratifiedKFold`](../sig/ML_SELECT.md#val-stratifiedkfold) | `{nSplits : int, seed : Word64.word, shuffle : bool, y : Int64.int Tensor.t} -> split_indices vector` |
| val | [`stratifiedShuffleSplit`](../sig/ML_SELECT.md#val-stratifiedshufflesplit) | `{nSplits : int, seed : Word64.word, testSize : real, y : Int64.int Tensor.t} -> split_indices vector` |
| val | [`timeSeriesSplit`](../sig/ML_SELECT.md#val-timeseriessplit) | `{gap : int, maxTrainSize : int option, nSamples : int, nSplits : int, testSize : int option} -> split_indices vector` |
| val | [`trainTestSplit`](../sig/ML_SELECT.md#val-traintestsplit) | `{nSamples : int, seed : Word64.word, shuffle : bool, stratify : Int64.int Tensor.t option, testSize : real} -> split_indices` |
| val | [`validationCurveClass`](../sig/ML_SELECT.md#val-validationcurveclass) | `{buildEstimator : 'a -> {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, cv : split_indices vector, paramValues : 'a list, sampleWeight : real Tensor.t option, scorer : {name : string, needsProba : bool, score : {yPred : Int64.int Tensor.t, yProba : real Tensor.t option, yTrue : Int64.int Tensor.t} -> real}, x : real Tensor.t, y : Int64.int Tensor.t} -> {testScores : real Tensor.t, trainScores : real Tensor.t}` |
| val | [`validationCurveReg`](../sig/ML_SELECT.md#val-validationcurvereg) | `{buildEstimator : 'a -> {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, cv : split_indices vector, paramValues : 'a list, sampleWeight : real Tensor.t option, scorer : {name : string, score : {yPred : real Tensor.t, yTrue : real Tensor.t} -> real}, x : real Tensor.t, y : real Tensor.t} -> {testScores : real Tensor.t, trainScores : real Tensor.t}` |

---

<sub>Generated by runedoc from lib/ml/ml\_select.sml; do not edit.</sub>
