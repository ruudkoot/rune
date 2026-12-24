# structure MlFeature

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **MlFeature**

|  |  |
| --- | --- |
| Signature | [`ML_FEATURE`](../sig/ML_FEATURE.md) |
| Status | required |
| Members | 63 |
| Tests | not listed |
| Source | [lib/ml/ml\_feature.sml](../../../../lib/ml/ml_feature.sml) |

## Synopsis

```sml
structure MlFeature :> ML_FEATURE
```

Univariate statistical feature scoring (ANOVA F, chi-squared, and
Kraskov/Ross KdTree mutual information), variance thresholding, k-best and
percentile filters, model-based selection, and RFE/RFECV wrappers.

## Members

What each means is on [`ML_FEATURE`](../sig/ML_FEATURE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`rfe_model`](../sig/ML_FEATURE.md#type-rfe_model) | *a type of its own* |
| type | [`rfecv_model`](../sig/ML_FEATURE.md#type-rfecv_model) | *a type of its own* |
| type | [`select_from_model`](../sig/ML_FEATURE.md#type-select_from_model) | *a type of its own* |
| type | [`select_k_best`](../sig/ML_FEATURE.md#type-select_k_best) | *a type of its own* |
| type | [`select_percentile`](../sig/ML_FEATURE.md#type-select_percentile) | *a type of its own* |
| type | [`variance_threshold`](../sig/ML_FEATURE.md#type-variance_threshold) | *a type of its own* |
| val | [`asRfeClass`](../sig/ML_FEATURE.md#val-asrfeclass) | `{fitImportance : real Tensor.t * Int64.int Tensor.t -> real Tensor.t, nFeaturesToSelect : int, step : int} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asRfeReg`](../sig/ML_FEATURE.md#val-asrfereg) | `{fitImportance : real Tensor.t * real Tensor.t -> real Tensor.t, nFeaturesToSelect : int, step : int} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asRfecvClass`](../sig/ML_FEATURE.md#val-asrfecvclass) | `{cv : int, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, fitImportance : real Tensor.t * Int64.int Tensor.t -> real Tensor.t, minFeaturesToSelect : int, seed : Word64.word, step : int} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asRfecvReg`](../sig/ML_FEATURE.md#val-asrfecvreg) | `{cv : int, estimator : {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, fitImportance : real Tensor.t * real Tensor.t -> real Tensor.t, minFeaturesToSelect : int, seed : Word64.word, step : int} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSelectFromModelClass`](../sig/ML_FEATURE.md#val-asselectfrommodelclass) | `{fitImportance : real Tensor.t * Int64.int Tensor.t -> real Tensor.t, maxFeatures : int option, threshold : real option} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSelectFromModelReg`](../sig/ML_FEATURE.md#val-asselectfrommodelreg) | `{fitImportance : real Tensor.t * real Tensor.t -> real Tensor.t, maxFeatures : int option, threshold : real option} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSelectKBestClass`](../sig/ML_FEATURE.md#val-asselectkbestclass) | `{k : int, scoreFunc : real Tensor.t * Int64.int Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSelectKBestReg`](../sig/ML_FEATURE.md#val-asselectkbestreg) | `{k : int, scoreFunc : real Tensor.t * real Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSelectPercentileClass`](../sig/ML_FEATURE.md#val-asselectpercentileclass) | `{percentile : real, scoreFunc : real Tensor.t * Int64.int Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asSelectPercentileReg`](../sig/ML_FEATURE.md#val-asselectpercentilereg) | `{percentile : real, scoreFunc : real Tensor.t * real Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`asVarianceThreshold`](../sig/ML_FEATURE.md#val-asvariancethreshold) | `{threshold : real} -> {fit : real Tensor.t * Int64.int Tensor.t option * real Tensor.t option -> {inverseTransform : (real Tensor.t -> real Tensor.t) option, name : string, transform : real Tensor.t -> real Tensor.t}, name : string}` |
| val | [`chi2`](../sig/ML_FEATURE.md#val-chi2) | `real Tensor.t * Int64.int Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}` |
| val | [`fClassif`](../sig/ML_FEATURE.md#val-fclassif) | `real Tensor.t * Int64.int Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}` |
| val | [`fRegression`](../sig/ML_FEATURE.md#val-fregression) | `real Tensor.t * real Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}` |
| val | [`fitRfeClass`](../sig/ML_FEATURE.md#val-fitrfeclass) | `{fitImportance : real Tensor.t * Int64.int Tensor.t -> real Tensor.t, nFeaturesToSelect : int, step : int} -> real Tensor.t * Int64.int Tensor.t -> rfe_model` |
| val | [`fitRfeReg`](../sig/ML_FEATURE.md#val-fitrfereg) | `{fitImportance : real Tensor.t * real Tensor.t -> real Tensor.t, nFeaturesToSelect : int, step : int} -> real Tensor.t * real Tensor.t -> rfe_model` |
| val | [`fitRfecvClass`](../sig/ML_FEATURE.md#val-fitrfecvclass) | `{cv : int, estimator : {fit : real Tensor.t * Int64.int Tensor.t * real Tensor.t option -> {classes : Int64.int Tensor.t, decisionFunction : (real Tensor.t -> real Tensor.t) option, name : string, predict : real Tensor.t -> Int64.int Tensor.t, predictProba : (real Tensor.t -> real Tensor.t) option}, name : string}, fitImportance : real Tensor.t * Int64.int Tensor.t -> real Tensor.t, minFeaturesToSelect : int, seed : Word64.word, step : int} -> real Tensor.t * Int64.int Tensor.t -> rfecv_model` |
| val | [`fitRfecvReg`](../sig/ML_FEATURE.md#val-fitrfecvreg) | `{cv : int, estimator : {fit : real Tensor.t * real Tensor.t * real Tensor.t option -> {name : string, predict : real Tensor.t -> real Tensor.t}, name : string}, fitImportance : real Tensor.t * real Tensor.t -> real Tensor.t, minFeaturesToSelect : int, seed : Word64.word, step : int} -> real Tensor.t * real Tensor.t -> rfecv_model` |
| val | [`fitSelectFromModelClass`](../sig/ML_FEATURE.md#val-fitselectfrommodelclass) | `{fitImportance : real Tensor.t * Int64.int Tensor.t -> real Tensor.t, maxFeatures : int option, threshold : real option} -> real Tensor.t * Int64.int Tensor.t -> select_from_model` |
| val | [`fitSelectFromModelReg`](../sig/ML_FEATURE.md#val-fitselectfrommodelreg) | `{fitImportance : real Tensor.t * real Tensor.t -> real Tensor.t, maxFeatures : int option, threshold : real option} -> real Tensor.t * real Tensor.t -> select_from_model` |
| val | [`fitSelectKBestClass`](../sig/ML_FEATURE.md#val-fitselectkbestclass) | `{k : int, scoreFunc : real Tensor.t * Int64.int Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> real Tensor.t * Int64.int Tensor.t -> select_k_best` |
| val | [`fitSelectKBestReg`](../sig/ML_FEATURE.md#val-fitselectkbestreg) | `{k : int, scoreFunc : real Tensor.t * real Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> real Tensor.t * real Tensor.t -> select_k_best` |
| val | [`fitSelectPercentileClass`](../sig/ML_FEATURE.md#val-fitselectpercentileclass) | `{percentile : real, scoreFunc : real Tensor.t * Int64.int Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> real Tensor.t * Int64.int Tensor.t -> select_percentile` |
| val | [`fitSelectPercentileReg`](../sig/ML_FEATURE.md#val-fitselectpercentilereg) | `{percentile : real, scoreFunc : real Tensor.t * real Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}} -> real Tensor.t * real Tensor.t -> select_percentile` |
| val | [`fitVarianceThreshold`](../sig/ML_FEATURE.md#val-fitvariancethreshold) | `{threshold : real} -> real Tensor.t -> variance_threshold` |
| val | [`fromModelImportances`](../sig/ML_FEATURE.md#val-frommodelimportances) | `select_from_model -> real Tensor.t` |
| val | [`fromModelSupport`](../sig/ML_FEATURE.md#val-frommodelsupport) | `select_from_model -> bool Tensor.t` |
| val | [`getSupport`](../sig/ML_FEATURE.md#val-getsupport) | `variance_threshold -> bool Tensor.t` |
| val | [`inverseTransformRfe`](../sig/ML_FEATURE.md#val-inversetransformrfe) | `rfe_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformRfecv`](../sig/ML_FEATURE.md#val-inversetransformrfecv) | `rfecv_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformSelectFromModel`](../sig/ML_FEATURE.md#val-inversetransformselectfrommodel) | `select_from_model -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformSelectKBest`](../sig/ML_FEATURE.md#val-inversetransformselectkbest) | `select_k_best -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformSelectPercentile`](../sig/ML_FEATURE.md#val-inversetransformselectpercentile) | `select_percentile -> real Tensor.t -> real Tensor.t` |
| val | [`inverseTransformVarianceThreshold`](../sig/ML_FEATURE.md#val-inversetransformvariancethreshold) | `variance_threshold -> real Tensor.t -> real Tensor.t` |
| val | [`kBestScores`](../sig/ML_FEATURE.md#val-kbestscores) | `select_k_best -> {pvalues : real Tensor.t, scores : real Tensor.t}` |
| val | [`kBestSupport`](../sig/ML_FEATURE.md#val-kbestsupport) | `select_k_best -> bool Tensor.t` |
| val | [`lassoImportance`](../sig/ML_FEATURE.md#val-lassoimportance) | `{alpha : real} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`logisticImportance`](../sig/ML_FEATURE.md#val-logisticimportance) | `{c : real} -> real Tensor.t * Int64.int Tensor.t -> real Tensor.t` |
| val | [`miClassScoreFunc`](../sig/ML_FEATURE.md#val-miclassscorefunc) | `{nNeighbors : int, seed : Word64.word} -> real Tensor.t * Int64.int Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}` |
| val | [`miRegScoreFunc`](../sig/ML_FEATURE.md#val-miregscorefunc) | `{nNeighbors : int, seed : Word64.word} -> real Tensor.t * real Tensor.t -> {pvalues : real Tensor.t, scores : real Tensor.t}` |
| val | [`mutualInfoClassif`](../sig/ML_FEATURE.md#val-mutualinfoclassif) | `{nNeighbors : int, seed : Word64.word} -> real Tensor.t * Int64.int Tensor.t -> real Tensor.t` |
| val | [`mutualInfoRegression`](../sig/ML_FEATURE.md#val-mutualinforegression) | `{nNeighbors : int, seed : Word64.word} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`percentileScores`](../sig/ML_FEATURE.md#val-percentilescores) | `select_percentile -> {pvalues : real Tensor.t, scores : real Tensor.t}` |
| val | [`percentileSupport`](../sig/ML_FEATURE.md#val-percentilesupport) | `select_percentile -> bool Tensor.t` |
| val | [`rfeRanking`](../sig/ML_FEATURE.md#val-rferanking) | `rfe_model -> Int64.int Tensor.t` |
| val | [`rfeSupport`](../sig/ML_FEATURE.md#val-rfesupport) | `rfe_model -> bool Tensor.t` |
| val | [`rfecvGridScores`](../sig/ML_FEATURE.md#val-rfecvgridscores) | `rfecv_model -> {meanScores : real Tensor.t, nFeatures : Int64.int Tensor.t}` |
| val | [`rfecvRanking`](../sig/ML_FEATURE.md#val-rfecvranking) | `rfecv_model -> Int64.int Tensor.t` |
| val | [`rfecvSupport`](../sig/ML_FEATURE.md#val-rfecvsupport) | `rfecv_model -> bool Tensor.t` |
| val | [`ridgeImportance`](../sig/ML_FEATURE.md#val-ridgeimportance) | `{alpha : real} -> real Tensor.t * real Tensor.t -> real Tensor.t` |
| val | [`transformRfe`](../sig/ML_FEATURE.md#val-transformrfe) | `rfe_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformRfecv`](../sig/ML_FEATURE.md#val-transformrfecv) | `rfecv_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformSelectFromModel`](../sig/ML_FEATURE.md#val-transformselectfrommodel) | `select_from_model -> real Tensor.t -> real Tensor.t` |
| val | [`transformSelectKBest`](../sig/ML_FEATURE.md#val-transformselectkbest) | `select_k_best -> real Tensor.t -> real Tensor.t` |
| val | [`transformSelectPercentile`](../sig/ML_FEATURE.md#val-transformselectpercentile) | `select_percentile -> real Tensor.t -> real Tensor.t` |
| val | [`transformVarianceThreshold`](../sig/ML_FEATURE.md#val-transformvariancethreshold) | `variance_threshold -> real Tensor.t -> real Tensor.t` |
| val | [`variances`](../sig/ML_FEATURE.md#val-variances) | `variance_threshold -> real Tensor.t` |

---

<sub>Generated by runedoc from lib/ml/ml\_feature.sml; do not edit.</sub>
