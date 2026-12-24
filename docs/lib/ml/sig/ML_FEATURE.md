# signature ML_FEATURE

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_FEATURE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 63 of 63 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_feature\_sig.sml](../../../../lib/ml/ml_feature_sig.sml) |

## Synopsis

```sml
signature ML_FEATURE
structure MlFeature :> ML_FEATURE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlFeature`](../str/MlFeature.md) | Univariate statistical feature scoring (ANOVA F, chi-squared, and Kraskov/Ross KdTree mutual information), variance thresholding, k-best and percentile filters, model-based selection, and RFE/RFECV wrappers. | [lib/ml/ml\_feature.sml](../../../../lib/ml/ml_feature.sml) |

Univariate statistical feature scoring (ANOVA F, chi-squared, and
Kraskov/Ross KdTree mutual information), variance thresholding, k-best and
percentile filters, model-based selection, and RFE/RFECV wrappers.

External equivalents: scikit-learn sklearn.feature\_selection
(`VarianceThreshold`, `f_classif`, `f_regression`, [`chi2`](#val-chi2),
`mutual_info_classif`, `mutual_info_regression`, `SelectKBest`,
`SelectPercentile`, `SelectFromModel`, `RFE`, `RFECV`), R `FSelectorRcpp`.

## Contents

[Opaque Feature Selector Types](#opaque-feature-selector-types) &middot;
[VarianceThreshold](#variancethreshold) &middot;
[Univariate Statistical Scoring](#univariate-statistical-scoring) &middot;
[SelectKBest &amp; SelectPercentile](#selectkbest--selectpercentile) &middot;
[Model-Based Selection &amp; Recursive Feature Elimination](#model-based-selection--recursive-feature-elimination) &middot;
[MlPipe Adapters](#mlpipe-adapters)

## Interface

<pre>
signature ML_FEATURE =
sig
  type <a href="#type-variance_threshold">variance_threshold</a>
  type <a href="#type-select_k_best">select_k_best</a>
  type <a href="#type-select_percentile">select_percentile</a>
  type <a href="#type-select_from_model">select_from_model</a>
  type <a href="#type-rfe_model">rfe_model</a>
  type <a href="#type-rfecv_model">rfecv_model</a>
  val <a href="#val-fitvariancethreshold">fitVarianceThreshold</a> : {<a href="#fld-fitvariancethreshold.threshold">threshold</a> : real} -&gt; Tensor.f64 -&gt; variance_threshold
  val <a href="#val-transformvariancethreshold">transformVarianceThreshold</a> : variance_threshold -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformvariancethreshold">inverseTransformVarianceThreshold</a> : variance_threshold -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-getsupport">getSupport</a> : variance_threshold -&gt; Tensor.mask
  val <a href="#val-variances">variances</a> : variance_threshold -&gt; Tensor.f64
  val <a href="#val-fclassif">fClassif</a> : Tensor.f64 * Tensor.i64 -&gt; {<a href="#fld-fclassif.scores">scores</a> : Tensor.f64, <a href="#fld-fclassif.pvalues">pvalues</a> : Tensor.f64}
  val <a href="#val-fregression">fRegression</a> : Tensor.f64 * Tensor.f64 -&gt; {<a href="#fld-fregression.scores">scores</a> : Tensor.f64, <a href="#fld-fregression.pvalues">pvalues</a> : Tensor.f64}
  val <a href="#val-chi2">chi2</a> : Tensor.f64 * Tensor.i64 -&gt; {<a href="#fld-chi2.scores">scores</a> : Tensor.f64, <a href="#fld-chi2.pvalues">pvalues</a> : Tensor.f64}
  val <a href="#val-mutualinfoclassif">mutualInfoClassif</a> : {<a href="#fld-mutualinfoclassif.nneighbors">nNeighbors</a> : int, <a href="#fld-mutualinfoclassif.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.i64 -&gt; Tensor.f64
  val <a href="#val-mutualinforegression">mutualInfoRegression</a> : {<a href="#fld-mutualinforegression.nneighbors">nNeighbors</a> : int, <a href="#fld-mutualinforegression.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-miclassscorefunc">miClassScoreFunc</a> : {<a href="#fld-miclassscorefunc.nneighbors">nNeighbors</a> : int, <a href="#fld-miclassscorefunc.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.i64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}
  val <a href="#val-miregscorefunc">miRegScoreFunc</a> : {<a href="#fld-miregscorefunc.nneighbors">nNeighbors</a> : int, <a href="#fld-miregscorefunc.seed">seed</a> : Word64.word} -&gt; Tensor.f64 * Tensor.f64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}
  val <a href="#val-fitselectkbestclass">fitSelectKBestClass</a> : {<a href="#fld-fitselectkbestclass.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.i64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-fitselectkbestclass.k">k</a> : int}
                            -&gt; Tensor.f64 * Tensor.i64 -&gt; select_k_best
  val <a href="#val-fitselectkbestreg">fitSelectKBestReg</a> : {<a href="#fld-fitselectkbestreg.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.f64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-fitselectkbestreg.k">k</a> : int}
                          -&gt; Tensor.f64 * Tensor.f64 -&gt; select_k_best
  val <a href="#val-transformselectkbest">transformSelectKBest</a> : select_k_best -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformselectkbest">inverseTransformSelectKBest</a> : select_k_best -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-kbestsupport">kBestSupport</a> : select_k_best -&gt; Tensor.mask
  val <a href="#val-kbestscores">kBestScores</a> : select_k_best -&gt; {<a href="#fld-kbestscores.scores">scores</a> : Tensor.f64, <a href="#fld-kbestscores.pvalues">pvalues</a> : Tensor.f64}
  val <a href="#val-fitselectpercentileclass">fitSelectPercentileClass</a> : {<a href="#fld-fitselectpercentileclass.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.i64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-fitselectpercentileclass.percentile">percentile</a> : real}
                                 -&gt; Tensor.f64 * Tensor.i64 -&gt; select_percentile
  val <a href="#val-fitselectpercentilereg">fitSelectPercentileReg</a> : {<a href="#fld-fitselectpercentilereg.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.f64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-fitselectpercentilereg.percentile">percentile</a> : real}
                               -&gt; Tensor.f64 * Tensor.f64 -&gt; select_percentile
  val <a href="#val-transformselectpercentile">transformSelectPercentile</a> : select_percentile -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformselectpercentile">inverseTransformSelectPercentile</a> : select_percentile -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-percentilesupport">percentileSupport</a> : select_percentile -&gt; Tensor.mask
  val <a href="#val-percentilescores">percentileScores</a> : select_percentile -&gt; {<a href="#fld-percentilescores.scores">scores</a> : Tensor.f64, <a href="#fld-percentilescores.pvalues">pvalues</a> : Tensor.f64}
  val <a href="#val-ridgeimportance">ridgeImportance</a> : {<a href="#fld-ridgeimportance.alpha">alpha</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-lassoimportance">lassoImportance</a> : {<a href="#fld-lassoimportance.alpha">alpha</a> : real} -&gt; Tensor.f64 * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-logisticimportance">logisticImportance</a> : {<a href="#fld-logisticimportance.c">c</a> : real} -&gt; Tensor.f64 * Tensor.i64 -&gt; Tensor.f64
  val <a href="#val-fitselectfrommodelclass">fitSelectFromModelClass</a> : {<a href="#fld-fitselectfrommodelclass.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64, <a href="#fld-fitselectfrommodelclass.threshold">threshold</a> : real option, <a href="#fld-fitselectfrommodelclass.maxfeatures">maxFeatures</a> : int option}
                                -&gt; Tensor.f64 * Tensor.i64 -&gt; select_from_model
  val <a href="#val-fitselectfrommodelreg">fitSelectFromModelReg</a> : {<a href="#fld-fitselectfrommodelreg.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64, <a href="#fld-fitselectfrommodelreg.threshold">threshold</a> : real option, <a href="#fld-fitselectfrommodelreg.maxfeatures">maxFeatures</a> : int option}
                              -&gt; Tensor.f64 * Tensor.f64 -&gt; select_from_model
  val <a href="#val-transformselectfrommodel">transformSelectFromModel</a> : select_from_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformselectfrommodel">inverseTransformSelectFromModel</a> : select_from_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-frommodelsupport">fromModelSupport</a> : select_from_model -&gt; Tensor.mask
  val <a href="#val-frommodelimportances">fromModelImportances</a> : select_from_model -&gt; Tensor.f64
  val <a href="#val-fitrfeclass">fitRfeClass</a> : {<a href="#fld-fitrfeclass.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64, <a href="#fld-fitrfeclass.nfeaturestoselect">nFeaturesToSelect</a> : int, <a href="#fld-fitrfeclass.step">step</a> : int}
                    -&gt; Tensor.f64 * Tensor.i64 -&gt; rfe_model
  val <a href="#val-fitrfereg">fitRfeReg</a> : {<a href="#fld-fitrfereg.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64, <a href="#fld-fitrfereg.nfeaturestoselect">nFeaturesToSelect</a> : int, <a href="#fld-fitrfereg.step">step</a> : int}
                  -&gt; Tensor.f64 * Tensor.f64 -&gt; rfe_model
  val <a href="#val-transformrfe">transformRfe</a> : rfe_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformrfe">inverseTransformRfe</a> : rfe_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-rfesupport">rfeSupport</a> : rfe_model -&gt; Tensor.mask
  val <a href="#val-rferanking">rfeRanking</a> : rfe_model -&gt; Tensor.i64
  val <a href="#val-fitrfecvclass">fitRfecvClass</a> : {<a href="#fld-fitrfecvclass.estimator">estimator</a> : MlPipe.classifier_spec, <a href="#fld-fitrfecvclass.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64, <a href="#fld-fitrfecvclass.minfeaturestoselect">minFeaturesToSelect</a> : int, <a href="#fld-fitrfecvclass.step">step</a> : int, <a href="#fld-fitrfecvclass.cv">cv</a> : int, <a href="#fld-fitrfecvclass.seed">seed</a> : Word64.word}
                      -&gt; Tensor.f64 * Tensor.i64 -&gt; rfecv_model
  val <a href="#val-fitrfecvreg">fitRfecvReg</a> : {<a href="#fld-fitrfecvreg.estimator">estimator</a> : MlPipe.regressor_spec, <a href="#fld-fitrfecvreg.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64, <a href="#fld-fitrfecvreg.minfeaturestoselect">minFeaturesToSelect</a> : int, <a href="#fld-fitrfecvreg.step">step</a> : int, <a href="#fld-fitrfecvreg.cv">cv</a> : int, <a href="#fld-fitrfecvreg.seed">seed</a> : Word64.word}
                    -&gt; Tensor.f64 * Tensor.f64 -&gt; rfecv_model
  val <a href="#val-transformrfecv">transformRfecv</a> : rfecv_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-inversetransformrfecv">inverseTransformRfecv</a> : rfecv_model -&gt; Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-rfecvsupport">rfecvSupport</a> : rfecv_model -&gt; Tensor.mask
  val <a href="#val-rfecvranking">rfecvRanking</a> : rfecv_model -&gt; Tensor.i64
  val <a href="#val-rfecvgridscores">rfecvGridScores</a> : rfecv_model -&gt; {<a href="#fld-rfecvgridscores.nfeatures">nFeatures</a> : Tensor.i64, <a href="#fld-rfecvgridscores.meanscores">meanScores</a> : Tensor.f64}
  val <a href="#val-asvariancethreshold">asVarianceThreshold</a> : {<a href="#fld-asvariancethreshold.threshold">threshold</a> : real} -&gt; MlPipe.transformer_spec
  val <a href="#val-asselectkbestclass">asSelectKBestClass</a> : {<a href="#fld-asselectkbestclass.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.i64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-asselectkbestclass.k">k</a> : int}
                           -&gt; MlPipe.transformer_spec
  val <a href="#val-asselectkbestreg">asSelectKBestReg</a> : {<a href="#fld-asselectkbestreg.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.f64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-asselectkbestreg.k">k</a> : int}
                         -&gt; MlPipe.transformer_spec
  val <a href="#val-asselectpercentileclass">asSelectPercentileClass</a> : {<a href="#fld-asselectpercentileclass.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.i64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-asselectpercentileclass.percentile">percentile</a> : real}
                                -&gt; MlPipe.transformer_spec
  val <a href="#val-asselectpercentilereg">asSelectPercentileReg</a> : {<a href="#fld-asselectpercentilereg.scorefunc">scoreFunc</a> : Tensor.f64 * Tensor.f64 -&gt; {scores : Tensor.f64, pvalues : Tensor.f64}, <a href="#fld-asselectpercentilereg.percentile">percentile</a> : real}
                              -&gt; MlPipe.transformer_spec
  val <a href="#val-asselectfrommodelclass">asSelectFromModelClass</a> : {<a href="#fld-asselectfrommodelclass.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64, <a href="#fld-asselectfrommodelclass.threshold">threshold</a> : real option, <a href="#fld-asselectfrommodelclass.maxfeatures">maxFeatures</a> : int option}
                               -&gt; MlPipe.transformer_spec
  val <a href="#val-asselectfrommodelreg">asSelectFromModelReg</a> : {<a href="#fld-asselectfrommodelreg.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64, <a href="#fld-asselectfrommodelreg.threshold">threshold</a> : real option, <a href="#fld-asselectfrommodelreg.maxfeatures">maxFeatures</a> : int option}
                             -&gt; MlPipe.transformer_spec
  val <a href="#val-asrfeclass">asRfeClass</a> : {<a href="#fld-asrfeclass.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64, <a href="#fld-asrfeclass.nfeaturestoselect">nFeaturesToSelect</a> : int, <a href="#fld-asrfeclass.step">step</a> : int}
                   -&gt; MlPipe.transformer_spec
  val <a href="#val-asrfereg">asRfeReg</a> : {<a href="#fld-asrfereg.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64, <a href="#fld-asrfereg.nfeaturestoselect">nFeaturesToSelect</a> : int, <a href="#fld-asrfereg.step">step</a> : int}
                 -&gt; MlPipe.transformer_spec
  val <a href="#val-asrfecvclass">asRfecvClass</a> : {<a href="#fld-asrfecvclass.estimator">estimator</a> : MlPipe.classifier_spec, <a href="#fld-asrfecvclass.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64, <a href="#fld-asrfecvclass.minfeaturestoselect">minFeaturesToSelect</a> : int, <a href="#fld-asrfecvclass.step">step</a> : int, <a href="#fld-asrfecvclass.cv">cv</a> : int, <a href="#fld-asrfecvclass.seed">seed</a> : Word64.word}
                     -&gt; MlPipe.transformer_spec
  val <a href="#val-asrfecvreg">asRfecvReg</a> : {<a href="#fld-asrfecvreg.estimator">estimator</a> : MlPipe.regressor_spec, <a href="#fld-asrfecvreg.fitimportance">fitImportance</a> : Tensor.f64 * Tensor.f64 -&gt; Tensor.f64, <a href="#fld-asrfecvreg.minfeaturestoselect">minFeaturesToSelect</a> : int, <a href="#fld-asrfecvreg.step">step</a> : int, <a href="#fld-asrfecvreg.cv">cv</a> : int, <a href="#fld-asrfecvreg.seed">seed</a> : Word64.word}
                   -&gt; MlPipe.transformer_spec
end
</pre>

## Opaque Feature Selector Types

### <a name="type-variance_threshold"></a>`variance_threshold`

```sml
type variance_threshold
```

Fitted low-variance feature filter.

### <a name="type-select_k_best"></a>`select_k_best`

```sml
type select_k_best
```

Fitted top-k univariate feature selector.

### <a name="type-select_percentile"></a>`select_percentile`

```sml
type select_percentile
```

Fitted top-percentile univariate feature selector.

### <a name="type-select_from_model"></a>`select_from_model`

```sml
type select_from_model
```

Fitted model-importance feature selector.

### <a name="type-rfe_model"></a>`rfe_model`

```sml
type rfe_model
```

Fitted Recursive Feature Elimination (RFE) selector.

### <a name="type-rfecv_model"></a>`rfecv_model`

```sml
type rfecv_model
```

Fitted cross-validated Recursive Feature Elimination (RFECV) selector.

## VarianceThreshold

### <a name="val-fitvariancethreshold"></a>`fitVarianceThreshold`

```sml
val fitVarianceThreshold : {threshold : real} -> Tensor.f64 -> variance_threshold
```

`fitVarianceThreshold {threshold} x` removes features whose population variance is at most `threshold`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on negative/non-finite `threshold`, empty data, non-finite inputs, or if all features are removed.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitvariancethreshold.threshold"></a>`threshold` | `real` |  |

### <a name="val-transformvariancethreshold"></a>`transformVarianceThreshold`

```sml
val transformVarianceThreshold : variance_threshold -> Tensor.f64 -> Tensor.f64
```

`transformVarianceThreshold model x` projects `x` onto features passing the variance threshold.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformvariancethreshold"></a>`inverseTransformVarianceThreshold`

```sml
val inverseTransformVarianceThreshold : variance_threshold -> Tensor.f64 -> Tensor.f64
```

`inverseTransformVarianceThreshold model x` expands selected features back to full width with zeros.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on column mismatch, invalid shape, or non-finite inputs.

### <a name="val-getsupport"></a>`getSupport`

```sml
val getSupport : variance_threshold -> Tensor.mask
```

`getSupport model` returns the 1-D boolean [`Tensor.mask`](../../tensor/sig/TENSOR.md#type-mask) of selected features.

### <a name="val-variances"></a>`variances`

```sml
val variances : variance_threshold -> Tensor.f64
```

`variances model` returns the fitted 1-D per-feature population variances.

## Univariate Statistical Scoring

### <a name="val-fclassif"></a>`fClassif`

```sml
val fClassif : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}
```

`fClassif (x, y)` computes one-way ANOVA F-statistics and [`Dist.FisherF`](../../math/stats/sig/DIST.md#con-fisherf) p-values per feature.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on fewer than 2 classes, insufficient samples, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fclassif.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-fclassif.pvalues"></a>`pvalues` | `Tensor.f64` |  |

### <a name="val-fregression"></a>`fRegression`

```sml
val fRegression : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}
```

`fRegression (x, y)` computes univariate linear regression F-statistics and [`Dist.FisherF`](../../math/stats/sig/DIST.md#con-fisherf) p-values.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on fewer than 3 samples, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fregression.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-fregression.pvalues"></a>`pvalues` | `Tensor.f64` |  |

### <a name="val-chi2"></a>`chi2`

```sml
val chi2 : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}
```

`chi2 (x, y)` computes Pearson chi-squared statistics and [`Dist.ChiSquare`](../../math/stats/sig/DIST.md#con-chisquare) p-values for non-negative `x`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`InvalidInput`) on negative entries in `x`, fewer than 2 classes, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chi2.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-chi2.pvalues"></a>`pvalues` | `Tensor.f64` |  |

### <a name="val-mutualinfoclassif"></a>`mutualInfoClassif`

```sml
val mutualInfoClassif : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> Tensor.f64
```

`mutualInfoClassif {nNeighbors, seed} (x, y)` estimates discrete-continuous MI via Ross (2014) `KdTree` and [`Special.digamma`](../../math/float/sig/SPECIAL.md#val-digamma).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nNeighbors`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mutualinfoclassif.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-mutualinfoclassif.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-mutualinforegression"></a>`mutualInfoRegression`

```sml
val mutualInfoRegression : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`mutualInfoRegression {nNeighbors, seed} (x, y)` estimates continuous MI via KSG I `KdTree` and [`Special.digamma`](../../math/float/sig/SPECIAL.md#val-digamma).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nNeighbors`, fewer than 2 samples, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mutualinforegression.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-mutualinforegression.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-miclassscorefunc"></a>`miClassScoreFunc`

```sml
val miClassScoreFunc : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}
```

`miClassScoreFunc cfg` adapts `mutualInfoClassif cfg` into a score-and-pvalue function for `SelectKBest` and `SelectPercentile`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-miclassscorefunc.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-miclassscorefunc.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-miregscorefunc"></a>`miRegScoreFunc`

```sml
val miRegScoreFunc : {nNeighbors : int, seed : Word64.word} -> Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}
```

`miRegScoreFunc cfg` adapts `mutualInfoRegression cfg` into a score-and-pvalue function for `SelectKBest` and `SelectPercentile`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-miregscorefunc.nneighbors"></a>`nNeighbors` | `int` |  |
| <a name="fld-miregscorefunc.seed"></a>`seed` | `Word64.word` |  |

## SelectKBest &amp; SelectPercentile

### <a name="val-fitselectkbestclass"></a>`fitSelectKBestClass`

```sml
val fitSelectKBestClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                          -> Tensor.f64 * Tensor.i64 -> select_k_best
```

`fitSelectKBestClass {scoreFunc, k} (x, y)` selects the `k` highest-scoring classification features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `k < 1` or `k > nFeatures`, shape mismatch, or scoring failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitselectkbestclass.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-fitselectkbestclass.k"></a>`k` | `int` |  |

### <a name="val-fitselectkbestreg"></a>`fitSelectKBestReg`

```sml
val fitSelectKBestReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                        -> Tensor.f64 * Tensor.f64 -> select_k_best
```

`fitSelectKBestReg {scoreFunc, k} (x, y)` selects the `k` highest-scoring regression features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `k < 1` or `k > nFeatures`, shape mismatch, or scoring failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitselectkbestreg.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-fitselectkbestreg.k"></a>`k` | `int` |  |

### <a name="val-transformselectkbest"></a>`transformSelectKBest`

```sml
val transformSelectKBest : select_k_best -> Tensor.f64 -> Tensor.f64
```

`transformSelectKBest model x` subsets `x` to the selected `k` features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformselectkbest"></a>`inverseTransformSelectKBest`

```sml
val inverseTransformSelectKBest : select_k_best -> Tensor.f64 -> Tensor.f64
```

`inverseTransformSelectKBest model x` expands selected `k` features back to full width with zeros.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on column mismatch, invalid shape, or non-finite inputs.

### <a name="val-kbestsupport"></a>`kBestSupport`

```sml
val kBestSupport : select_k_best -> Tensor.mask
```

`kBestSupport model` returns the 1-D boolean [`Tensor.mask`](../../tensor/sig/TENSOR.md#type-mask) of selected features.

### <a name="val-kbestscores"></a>`kBestScores`

```sml
val kBestScores : select_k_best -> {scores : Tensor.f64, pvalues : Tensor.f64}
```

`kBestScores model` returns per-feature `scores` and `pvalues`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kbestscores.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-kbestscores.pvalues"></a>`pvalues` | `Tensor.f64` |  |

### <a name="val-fitselectpercentileclass"></a>`fitSelectPercentileClass`

```sml
val fitSelectPercentileClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                               -> Tensor.f64 * Tensor.i64 -> select_percentile
```

`fitSelectPercentileClass {scoreFunc, percentile} (x, y)` selects the top `percentile` percent of classification features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `percentile` outside `(0, 100]`, shape mismatch, or scoring failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitselectpercentileclass.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-fitselectpercentileclass.percentile"></a>`percentile` | `real` |  |

### <a name="val-fitselectpercentilereg"></a>`fitSelectPercentileReg`

```sml
val fitSelectPercentileReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                             -> Tensor.f64 * Tensor.f64 -> select_percentile
```

`fitSelectPercentileReg {scoreFunc, percentile} (x, y)` selects the top `percentile` percent of regression features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on `percentile` outside `(0, 100]`, shape mismatch, or scoring failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitselectpercentilereg.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-fitselectpercentilereg.percentile"></a>`percentile` | `real` |  |

### <a name="val-transformselectpercentile"></a>`transformSelectPercentile`

```sml
val transformSelectPercentile : select_percentile -> Tensor.f64 -> Tensor.f64
```

`transformSelectPercentile model x` subsets `x` to the selected top-percentile features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformselectpercentile"></a>`inverseTransformSelectPercentile`

```sml
val inverseTransformSelectPercentile : select_percentile -> Tensor.f64 -> Tensor.f64
```

`inverseTransformSelectPercentile model x` expands selected features back to full width with zeros.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on column mismatch, invalid shape, or non-finite inputs.

### <a name="val-percentilesupport"></a>`percentileSupport`

```sml
val percentileSupport : select_percentile -> Tensor.mask
```

`percentileSupport model` returns the 1-D boolean [`Tensor.mask`](../../tensor/sig/TENSOR.md#type-mask) of selected features.

### <a name="val-percentilescores"></a>`percentileScores`

```sml
val percentileScores : select_percentile -> {scores : Tensor.f64, pvalues : Tensor.f64}
```

`percentileScores model` returns per-feature `scores` and `pvalues`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-percentilescores.scores"></a>`scores` | `Tensor.f64` |  |
| <a name="fld-percentilescores.pvalues"></a>`pvalues` | `Tensor.f64` |  |

## Model-Based Selection &amp; Recursive Feature Elimination

### <a name="val-ridgeimportance"></a>`ridgeImportance`

```sml
val ridgeImportance : {alpha : real} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`ridgeImportance {alpha} (x, y)` fits [`MlLinear.fitRidge`](../sig/ML_LINEAR.md#val-fitridge) and returns absolute coefficient magnitudes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `alpha`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ridgeimportance.alpha"></a>`alpha` | `real` |  |

### <a name="val-lassoimportance"></a>`lassoImportance`

```sml
val lassoImportance : {alpha : real} -> Tensor.f64 * Tensor.f64 -> Tensor.f64
```

`lassoImportance {alpha} (x, y)` fits [`MlLinear.fitLasso`](../sig/ML_LINEAR.md#val-fitlasso) and returns absolute coefficient magnitudes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `alpha`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lassoimportance.alpha"></a>`alpha` | `real` |  |

### <a name="val-logisticimportance"></a>`logisticImportance`

```sml
val logisticImportance : {c : real} -> Tensor.f64 * Tensor.i64 -> Tensor.f64
```

`logisticImportance {c} (x, y)` fits [`MlLinear.fitLogistic`](../sig/ML_LINEAR.md#val-fitlogistic) and returns per-feature L1-aggregated coefficient magnitudes.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `c`, fewer than 2 classes, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-logisticimportance.c"></a>`c` | `real` |  |

### <a name="val-fitselectfrommodelclass"></a>`fitSelectFromModelClass`

```sml
val fitSelectFromModelClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                              -> Tensor.f64 * Tensor.i64 -> select_from_model
```

`fitSelectFromModelClass cfg (x, y)` selects features whose model importance meets `threshold` (`NONE` \= mean).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `maxFeatures` or `threshold`, empty selection, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitselectfrommodelclass.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.i64 -> Tensor.f64` |  |
| <a name="fld-fitselectfrommodelclass.threshold"></a>`threshold` | `real option` |  |
| <a name="fld-fitselectfrommodelclass.maxfeatures"></a>`maxFeatures` | `int option` |  |

### <a name="val-fitselectfrommodelreg"></a>`fitSelectFromModelReg`

```sml
val fitSelectFromModelReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                            -> Tensor.f64 * Tensor.f64 -> select_from_model
```

`fitSelectFromModelReg cfg (x, y)` selects regression features whose model importance meets `threshold` (`NONE` \= mean).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `maxFeatures` or `threshold`, empty selection, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitselectfrommodelreg.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-fitselectfrommodelreg.threshold"></a>`threshold` | `real option` |  |
| <a name="fld-fitselectfrommodelreg.maxfeatures"></a>`maxFeatures` | `int option` |  |

### <a name="val-transformselectfrommodel"></a>`transformSelectFromModel`

```sml
val transformSelectFromModel : select_from_model -> Tensor.f64 -> Tensor.f64
```

`transformSelectFromModel model x` subsets `x` to the model-selected features.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformselectfrommodel"></a>`inverseTransformSelectFromModel`

```sml
val inverseTransformSelectFromModel : select_from_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformSelectFromModel model x` expands selected features back to full width with zeros.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on column mismatch, invalid shape, or non-finite inputs.

### <a name="val-frommodelsupport"></a>`fromModelSupport`

```sml
val fromModelSupport : select_from_model -> Tensor.mask
```

`fromModelSupport model` returns the 1-D boolean [`Tensor.mask`](../../tensor/sig/TENSOR.md#type-mask) of selected features.

### <a name="val-frommodelimportances"></a>`fromModelImportances`

```sml
val fromModelImportances : select_from_model -> Tensor.f64
```

`fromModelImportances model` returns the 1-D feature importance vector computed during fitting.

### <a name="val-fitrfeclass"></a>`fitRfeClass`

```sml
val fitRfeClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
                  -> Tensor.f64 * Tensor.i64 -> rfe_model
```

`fitRfeClass cfg (x, y)` recursively eliminates the lowest-importance features down to `nFeaturesToSelect`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nFeaturesToSelect` or `step`, shape mismatch, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrfeclass.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.i64 -> Tensor.f64` |  |
| <a name="fld-fitrfeclass.nfeaturestoselect"></a>`nFeaturesToSelect` | `int` |  |
| <a name="fld-fitrfeclass.step"></a>`step` | `int` |  |

### <a name="val-fitrfereg"></a>`fitRfeReg`

```sml
val fitRfeReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
                -> Tensor.f64 * Tensor.f64 -> rfe_model
```

`fitRfeReg cfg (x, y)` recursively eliminates the lowest-importance regression features down to `nFeaturesToSelect`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nFeaturesToSelect` or `step`, shape mismatch, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrfereg.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-fitrfereg.nfeaturestoselect"></a>`nFeaturesToSelect` | `int` |  |
| <a name="fld-fitrfereg.step"></a>`step` | `int` |  |

### <a name="val-transformrfe"></a>`transformRfe`

```sml
val transformRfe : rfe_model -> Tensor.f64 -> Tensor.f64
```

`transformRfe model x` subsets `x` to the features retained by RFE.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformrfe"></a>`inverseTransformRfe`

```sml
val inverseTransformRfe : rfe_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformRfe model x` expands RFE-selected features back to full width with zeros.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on column mismatch, invalid shape, or non-finite inputs.

### <a name="val-rfesupport"></a>`rfeSupport`

```sml
val rfeSupport : rfe_model -> Tensor.mask
```

`rfeSupport model` returns the 1-D boolean [`Tensor.mask`](../../tensor/sig/TENSOR.md#type-mask) of RFE-selected features.

### <a name="val-rferanking"></a>`rfeRanking`

```sml
val rfeRanking : rfe_model -> Tensor.i64
```

`rfeRanking model` returns 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) feature rankings (`1` for selected, `> 1` for eliminated).

### <a name="val-fitrfecvclass"></a>`fitRfecvClass`

```sml
val fitRfecvClass : {estimator : MlPipe.classifier_spec, fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                    -> Tensor.f64 * Tensor.i64 -> rfecv_model
```

`fitRfecvClass cfg (x, y)` selects the optimal RFE subset size via stratified cross-validation.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `minFeaturesToSelect`, `step`, or `cv`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrfecvclass.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-fitrfecvclass.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.i64 -> Tensor.f64` |  |
| <a name="fld-fitrfecvclass.minfeaturestoselect"></a>`minFeaturesToSelect` | `int` |  |
| <a name="fld-fitrfecvclass.step"></a>`step` | `int` |  |
| <a name="fld-fitrfecvclass.cv"></a>`cv` | `int` |  |
| <a name="fld-fitrfecvclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-fitrfecvreg"></a>`fitRfecvReg`

```sml
val fitRfecvReg : {estimator : MlPipe.regressor_spec, fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                  -> Tensor.f64 * Tensor.f64 -> rfecv_model
```

`fitRfecvReg cfg (x, y)` selects the optimal RFE subset size via K-fold cross-validation.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `minFeaturesToSelect`, `step`, or `cv`, or estimator failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitrfecvreg.estimator"></a>`estimator` | `MlPipe.regressor_spec` |  |
| <a name="fld-fitrfecvreg.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-fitrfecvreg.minfeaturestoselect"></a>`minFeaturesToSelect` | `int` |  |
| <a name="fld-fitrfecvreg.step"></a>`step` | `int` |  |
| <a name="fld-fitrfecvreg.cv"></a>`cv` | `int` |  |
| <a name="fld-fitrfecvreg.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-transformrfecv"></a>`transformRfecv`

```sml
val transformRfecv : rfecv_model -> Tensor.f64 -> Tensor.f64
```

`transformRfecv model x` subsets `x` to the optimal CV-selected feature subset.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on feature mismatch, invalid shape, or non-finite inputs.

### <a name="val-inversetransformrfecv"></a>`inverseTransformRfecv`

```sml
val inverseTransformRfecv : rfecv_model -> Tensor.f64 -> Tensor.f64
```

`inverseTransformRfecv model x` expands RFECV-selected features back to full width with zeros.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on column mismatch, invalid shape, or non-finite inputs.

### <a name="val-rfecvsupport"></a>`rfecvSupport`

```sml
val rfecvSupport : rfecv_model -> Tensor.mask
```

`rfecvSupport model` returns the 1-D boolean [`Tensor.mask`](../../tensor/sig/TENSOR.md#type-mask) of RFECV-selected features.

### <a name="val-rfecvranking"></a>`rfecvRanking`

```sml
val rfecvRanking : rfecv_model -> Tensor.i64
```

`rfecvRanking model` returns 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) feature rankings (`1` for selected).

### <a name="val-rfecvgridscores"></a>`rfecvGridScores`

```sml
val rfecvGridScores : rfecv_model -> {nFeatures : Tensor.i64, meanScores : Tensor.f64}
```

`rfecvGridScores model` returns evaluated subset sizes `nFeatures` and mean CV `meanScores`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rfecvgridscores.nfeatures"></a>`nFeatures` | `Tensor.i64` |  |
| <a name="fld-rfecvgridscores.meanscores"></a>`meanScores` | `Tensor.f64` |  |

## MlPipe Adapters

### <a name="val-asvariancethreshold"></a>`asVarianceThreshold`

```sml
val asVarianceThreshold : {threshold : real} -> MlPipe.transformer_spec
```

`asVarianceThreshold cfg` wraps `VarianceThreshold` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asvariancethreshold.threshold"></a>`threshold` | `real` |  |

### <a name="val-asselectkbestclass"></a>`asSelectKBestClass`

```sml
val asSelectKBestClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                         -> MlPipe.transformer_spec
```

`asSelectKBestClass cfg` wraps classification `SelectKBest` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asselectkbestclass.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-asselectkbestclass.k"></a>`k` | `int` |  |

### <a name="val-asselectkbestreg"></a>`asSelectKBestReg`

```sml
val asSelectKBestReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, k : int}
                       -> MlPipe.transformer_spec
```

`asSelectKBestReg cfg` wraps regression `SelectKBest` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec) expecting regression targets in the 3rd fit argument.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asselectkbestreg.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-asselectkbestreg.k"></a>`k` | `int` |  |

### <a name="val-asselectpercentileclass"></a>`asSelectPercentileClass`

```sml
val asSelectPercentileClass : {scoreFunc : Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                              -> MlPipe.transformer_spec
```

`asSelectPercentileClass cfg` wraps classification `SelectPercentile` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asselectpercentileclass.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.i64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-asselectpercentileclass.percentile"></a>`percentile` | `real` |  |

### <a name="val-asselectpercentilereg"></a>`asSelectPercentileReg`

```sml
val asSelectPercentileReg : {scoreFunc : Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}, percentile : real}
                            -> MlPipe.transformer_spec
```

`asSelectPercentileReg cfg` wraps regression `SelectPercentile` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec) expecting regression targets in the 3rd fit argument.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asselectpercentilereg.scorefunc"></a>`scoreFunc` | `Tensor.f64 * Tensor.f64 -> {scores : Tensor.f64, pvalues : Tensor.f64}` |  |
| <a name="fld-asselectpercentilereg.percentile"></a>`percentile` | `real` |  |

### <a name="val-asselectfrommodelclass"></a>`asSelectFromModelClass`

```sml
val asSelectFromModelClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                             -> MlPipe.transformer_spec
```

`asSelectFromModelClass cfg` wraps classification `SelectFromModel` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asselectfrommodelclass.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.i64 -> Tensor.f64` |  |
| <a name="fld-asselectfrommodelclass.threshold"></a>`threshold` | `real option` |  |
| <a name="fld-asselectfrommodelclass.maxfeatures"></a>`maxFeatures` | `int option` |  |

### <a name="val-asselectfrommodelreg"></a>`asSelectFromModelReg`

```sml
val asSelectFromModelReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, threshold : real option, maxFeatures : int option}
                           -> MlPipe.transformer_spec
```

`asSelectFromModelReg cfg` wraps regression `SelectFromModel` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec) expecting regression targets in the 3rd fit argument.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asselectfrommodelreg.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-asselectfrommodelreg.threshold"></a>`threshold` | `real option` |  |
| <a name="fld-asselectfrommodelreg.maxfeatures"></a>`maxFeatures` | `int option` |  |

### <a name="val-asrfeclass"></a>`asRfeClass`

```sml
val asRfeClass : {fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
                 -> MlPipe.transformer_spec
```

`asRfeClass cfg` wraps classification `RFE` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asrfeclass.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.i64 -> Tensor.f64` |  |
| <a name="fld-asrfeclass.nfeaturestoselect"></a>`nFeaturesToSelect` | `int` |  |
| <a name="fld-asrfeclass.step"></a>`step` | `int` |  |

### <a name="val-asrfereg"></a>`asRfeReg`

```sml
val asRfeReg : {fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, nFeaturesToSelect : int, step : int}
               -> MlPipe.transformer_spec
```

`asRfeReg cfg` wraps regression `RFE` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec) expecting regression targets in the 3rd fit argument.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asrfereg.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-asrfereg.nfeaturestoselect"></a>`nFeaturesToSelect` | `int` |  |
| <a name="fld-asrfereg.step"></a>`step` | `int` |  |

### <a name="val-asrfecvclass"></a>`asRfecvClass`

```sml
val asRfecvClass : {estimator : MlPipe.classifier_spec, fitImportance : Tensor.f64 * Tensor.i64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                   -> MlPipe.transformer_spec
```

`asRfecvClass cfg` wraps classification `RFECV` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asrfecvclass.estimator"></a>`estimator` | `MlPipe.classifier_spec` |  |
| <a name="fld-asrfecvclass.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.i64 -> Tensor.f64` |  |
| <a name="fld-asrfecvclass.minfeaturestoselect"></a>`minFeaturesToSelect` | `int` |  |
| <a name="fld-asrfecvclass.step"></a>`step` | `int` |  |
| <a name="fld-asrfecvclass.cv"></a>`cv` | `int` |  |
| <a name="fld-asrfecvclass.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-asrfecvreg"></a>`asRfecvReg`

```sml
val asRfecvReg : {estimator : MlPipe.regressor_spec, fitImportance : Tensor.f64 * Tensor.f64 -> Tensor.f64, minFeaturesToSelect : int, step : int, cv : int, seed : Word64.word}
                 -> MlPipe.transformer_spec
```

`asRfecvReg cfg` wraps regression `RFECV` as an [`MlPipe.transformer_spec`](../sig/ML_PIPE.md#type-transformer_spec) expecting regression targets in the 3rd fit argument.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asrfecvreg.estimator"></a>`estimator` | `MlPipe.regressor_spec` |  |
| <a name="fld-asrfecvreg.fitimportance"></a>`fitImportance` | `Tensor.f64 * Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-asrfecvreg.minfeaturestoselect"></a>`minFeaturesToSelect` | `int` |  |
| <a name="fld-asrfecvreg.step"></a>`step` | `int` |  |
| <a name="fld-asrfecvreg.cv"></a>`cv` | `int` |  |
| <a name="fld-asrfecvreg.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_feature\_sig.sml; do not edit.</sub>
