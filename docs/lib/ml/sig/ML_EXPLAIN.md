# signature ML_EXPLAIN

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_EXPLAIN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_explain\_sig.sml](../../../../lib/ml/ml_explain_sig.sml) |

## Synopsis

```sml
signature ML_EXPLAIN
structure MlExplain :> ML_EXPLAIN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlExplain`](../str/MlExplain.md) | Model explainability: permutation feature importance, 1-D and 2-D partial dependence with individual conditional expectation (ICE), exact polynomial-time TreeSHAP and TreeSHAP pairwise interactions, analytical LinearSHAP, and model-agnostic KernelSHAP. | [lib/ml/ml\_explain.sml](../../../../lib/ml/ml_explain.sml) |

Model explainability: permutation feature importance, 1-D and 2-D partial
dependence with individual conditional expectation (ICE), exact
polynomial-time TreeSHAP and TreeSHAP pairwise interactions, analytical
LinearSHAP, and model-agnostic KernelSHAP.

External equivalents: scikit-learn sklearn.inspection, Python `shap`
(`TreeExplainer`, `LinearExplainer`, `KernelExplainer`), R `treeshap`/`iml`,
XGBoost `pred_contribs`/`pred_interactions`.

## Contents

[Permutation Importance &amp; Partial Dependence](#permutation-importance--partial-dependence) &middot;
[Exact Polynomial-Time TreeSHAP](#exact-polynomial-time-treeshap) &middot;
[Analytical LinearSHAP &amp; Model-Agnostic KernelSHAP](#analytical-linearshap--model-agnostic-kernelshap)

## Interface

<pre>
signature ML_EXPLAIN =
sig
  datatype <a href="#type-shap_perturbation">shap_perturbation</a> =
      <a href="#con-treepathdependent">TreePathDependent</a>
    | <a href="#con-interventional">Interventional</a> of Tensor.f64
  type <a href="#type-shap_explanation">shap_explanation</a> = {
    <a href="#fld-shap_explanation.basevalues">baseValues</a> : Tensor.f64,
    <a href="#fld-shap_explanation.values">values</a> : Tensor.f64
  }
  val <a href="#val-permutationimportance">permutationImportance</a> : {
    <a href="#fld-permutationimportance.predictscore">predictScore</a> : Tensor.f64 -&gt; real,
    <a href="#fld-permutationimportance.x">x</a> : Tensor.f64,
    <a href="#fld-permutationimportance.nrepeats">nRepeats</a> : int,
    <a href="#fld-permutationimportance.seed">seed</a> : Word64.word
  } -&gt; {importancesMean : Tensor.f64, importancesStd : Tensor.f64, importances : Tensor.f64}
  val <a href="#val-partialdependence1d">partialDependence1d</a> : {
    <a href="#fld-partialdependence1d.predictfn">predictFn</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-partialdependence1d.x">x</a> : Tensor.f64,
    <a href="#fld-partialdependence1d.feature">feature</a> : int,
    <a href="#fld-partialdependence1d.gridresolution">gridResolution</a> : int,
    <a href="#fld-partialdependence1d.percentiles">percentiles</a> : real * real
  } -&gt; {grid : Tensor.f64, average : Tensor.f64, individual : Tensor.f64}
  val <a href="#val-partialdependence2d">partialDependence2d</a> : {
    <a href="#fld-partialdependence2d.predictfn">predictFn</a> : Tensor.f64 -&gt; Tensor.f64,
    <a href="#fld-partialdependence2d.x">x</a> : Tensor.f64,
    <a href="#fld-partialdependence2d.features">features</a> : int * int,
    <a href="#fld-partialdependence2d.gridresolution">gridResolution</a> : int * int,
    <a href="#fld-partialdependence2d.percentiles">percentiles</a> : real * real
  } -&gt; {gridX : Tensor.f64, gridY : Tensor.f64, average : Tensor.f64}
  val <a href="#val-treeshapgbdtregressor">treeShapGbdtRegressor</a> : shap_perturbation -&gt; MlGbdt.regressor_model -&gt; Tensor.f64 -&gt; shap_explanation
  val <a href="#val-treeshapgbdtclassifier">treeShapGbdtClassifier</a> : shap_perturbation -&gt; MlGbdt.classifier_model -&gt; Tensor.f64 -&gt; shap_explanation
  val <a href="#val-treeshapforestregressor">treeShapForestRegressor</a> : shap_perturbation -&gt; MlTree.rf_regressor -&gt; Tensor.f64 -&gt; shap_explanation
  val <a href="#val-treeshapforestclassifier">treeShapForestClassifier</a> : shap_perturbation -&gt; MlTree.rf_classifier -&gt; Tensor.f64 -&gt; shap_explanation
  val <a href="#val-treeshaptreeregressor">treeShapTreeRegressor</a> : shap_perturbation -&gt; MlTree.dt_regressor -&gt; Tensor.f64 -&gt; shap_explanation
  val <a href="#val-treeshapinteractionsgbdt">treeShapInteractionsGbdt</a> : MlGbdt.regressor_model -&gt; Tensor.f64 -&gt; {<a href="#fld-treeshapinteractionsgbdt.basevalue">baseValue</a> : real, <a href="#fld-treeshapinteractionsgbdt.interactions">interactions</a> : Tensor.f64}
  val <a href="#val-linearshap">linearShap</a> : {<a href="#fld-linearshap.coef">coef</a> : Tensor.f64, <a href="#fld-linearshap.intercept">intercept</a> : real, <a href="#fld-linearshap.background">background</a> : Tensor.f64, <a href="#fld-linearshap.correlated">correlated</a> : bool}
                   -&gt; Tensor.f64
                   -&gt; shap_explanation
  val <a href="#val-kernelshap">kernelShap</a> : {<a href="#fld-kernelshap.predictfn">predictFn</a> : Tensor.f64 -&gt; Tensor.f64, <a href="#fld-kernelshap.background">background</a> : Tensor.f64, <a href="#fld-kernelshap.nsamples">nSamples</a> : int, <a href="#fld-kernelshap.seed">seed</a> : Word64.word}
                   -&gt; Tensor.f64
                   -&gt; shap_explanation
end
</pre>

### <a name="type-shap_perturbation"></a>`shap_perturbation`

```sml
datatype shap_perturbation =
    TreePathDependent
  | Interventional of Tensor.f64
```

Feature perturbation model for TreeSHAP attribution.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-treepathdependent"></a>`TreePathDependent` |  | Exact conditional expectation along training node covers (Lundberg et al. 2020). |
| <a name="con-interventional"></a>`Interventional` | `Tensor.f64` | Marginal expectation over an explicit `[nBackground, nFeatures]` reference dataset. |

### <a name="type-shap_explanation"></a>`shap_explanation`

```sml
type shap_explanation = {
  baseValues : Tensor.f64,
  values : Tensor.f64
}
```

Shapley additive explanation values satisfying `baseValues + sum_j values = f(x)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shap_explanation.basevalues"></a>`baseValues` | `Tensor.f64` |  |
| <a name="fld-shap_explanation.values"></a>`values` | `Tensor.f64` |  |

## Permutation Importance &amp; Partial Dependence

### <a name="val-permutationimportance"></a>`permutationImportance`

```sml
val permutationImportance : {
  predictScore : Tensor.f64 -> real,
  x : Tensor.f64,
  nRepeats : int,
  seed : Word64.word
} -> {importancesMean : Tensor.f64, importancesStd : Tensor.f64, importances : Tensor.f64}
```

`permutationImportance spec` measures score drops when permuting each feature column over `nRepeats` draws.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid inputs, non-positive `nRepeats`, or non-finite scores.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-permutationimportance.predictscore"></a>`predictScore` | `Tensor.f64 -> real` |  |
| <a name="fld-permutationimportance.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-permutationimportance.nrepeats"></a>`nRepeats` | `int` |  |
| <a name="fld-permutationimportance.seed"></a>`seed` | `Word64.word` |  |

### <a name="val-partialdependence1d"></a>`partialDependence1d`

```sml
val partialDependence1d : {
  predictFn : Tensor.f64 -> Tensor.f64,
  x : Tensor.f64,
  feature : int,
  gridResolution : int,
  percentiles : real * real
} -> {grid : Tensor.f64, average : Tensor.f64, individual : Tensor.f64}
```

`partialDependence1d spec` computes 1-D partial dependence and ICE curves for `feature` over `gridResolution` grid points.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `feature`, `gridResolution < 2`, invalid `percentiles`, or prediction mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialdependence1d.predictfn"></a>`predictFn` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-partialdependence1d.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-partialdependence1d.feature"></a>`feature` | `int` |  |
| <a name="fld-partialdependence1d.gridresolution"></a>`gridResolution` | `int` |  |
| <a name="fld-partialdependence1d.percentiles"></a>`percentiles` | `real * real` |  |

### <a name="val-partialdependence2d"></a>`partialDependence2d`

```sml
val partialDependence2d : {
  predictFn : Tensor.f64 -> Tensor.f64,
  x : Tensor.f64,
  features : int * int,
  gridResolution : int * int,
  percentiles : real * real
} -> {gridX : Tensor.f64, gridY : Tensor.f64, average : Tensor.f64}
```

`partialDependence2d spec` computes 2-D partial dependence over the Cartesian grid of `features`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `features`, grid resolution `< 2`, invalid `percentiles`, or prediction mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-partialdependence2d.predictfn"></a>`predictFn` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-partialdependence2d.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-partialdependence2d.features"></a>`features` | `int * int` |  |
| <a name="fld-partialdependence2d.gridresolution"></a>`gridResolution` | `int * int` |  |
| <a name="fld-partialdependence2d.percentiles"></a>`percentiles` | `real * real` |  |

## Exact Polynomial-Time TreeSHAP

### <a name="val-treeshapgbdtregressor"></a>`treeShapGbdtRegressor`

```sml
val treeShapGbdtRegressor : shap_perturbation -> MlGbdt.regressor_model -> Tensor.f64 -> shap_explanation
```

`treeShapGbdtRegressor perturb model x` computes exact TreeSHAP values in raw additive margin space for `model`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid background matrix, or non-finite `+Inf`/`-Inf` inputs.

### <a name="val-treeshapgbdtclassifier"></a>`treeShapGbdtClassifier`

```sml
val treeShapGbdtClassifier : shap_perturbation -> MlGbdt.classifier_model -> Tensor.f64 -> shap_explanation
```

`treeShapGbdtClassifier perturb model x` computes exact TreeSHAP values matching [`MlGbdt.predictRawClassifier`](../sig/ML_GBDT.md#val-predictrawclassifier).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid background matrix, or non-finite `+Inf`/`-Inf` inputs.

### <a name="val-treeshapforestregressor"></a>`treeShapForestRegressor`

```sml
val treeShapForestRegressor : shap_perturbation -> MlTree.rf_regressor -> Tensor.f64 -> shap_explanation
```

`treeShapForestRegressor perturb model x` computes exact TreeSHAP values for a Random Forest regressor.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid background matrix, or non-finite inputs.

### <a name="val-treeshapforestclassifier"></a>`treeShapForestClassifier`

```sml
val treeShapForestClassifier : shap_perturbation -> MlTree.rf_classifier -> Tensor.f64 -> shap_explanation
```

`treeShapForestClassifier perturb model x` computes exact per-class TreeSHAP values matching [`MlTree.predictProbaRf`](../sig/ML_TREE.md#val-predictprobarf).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid background matrix, or non-finite inputs.

### <a name="val-treeshaptreeregressor"></a>`treeShapTreeRegressor`

```sml
val treeShapTreeRegressor : shap_perturbation -> MlTree.dt_regressor -> Tensor.f64 -> shap_explanation
```

`treeShapTreeRegressor perturb model x` computes exact TreeSHAP values for a CART decision tree regressor.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, invalid background matrix, or non-finite inputs.

### <a name="val-treeshapinteractionsgbdt"></a>`treeShapInteractionsGbdt`

```sml
val treeShapInteractionsGbdt : MlGbdt.regressor_model -> Tensor.f64 -> {baseValue : real, interactions : Tensor.f64}
```

`treeShapInteractionsGbdt model x` computes exact `[nSamples, nFeatures, nFeatures]` pairwise SHAP interaction tensors.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch or non-finite `+Inf`/`-Inf` inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-treeshapinteractionsgbdt.basevalue"></a>`baseValue` | `real` |  |
| <a name="fld-treeshapinteractionsgbdt.interactions"></a>`interactions` | `Tensor.f64` |  |

## Analytical LinearSHAP &amp; Model-Agnostic KernelSHAP

### <a name="val-linearshap"></a>`linearShap`

```sml
val linearShap : {coef : Tensor.f64, intercept : real, background : Tensor.f64, correlated : bool}
                 -> Tensor.f64
                 -> shap_explanation
```

`linearShap spec x` computes exact Shapley values for a linear model under independent or correlated Gaussian background.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on shape mismatch, non-finite inputs, or singular/invalid inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linearshap.coef"></a>`coef` | `Tensor.f64` |  |
| <a name="fld-linearshap.intercept"></a>`intercept` | `real` |  |
| <a name="fld-linearshap.background"></a>`background` | `Tensor.f64` |  |
| <a name="fld-linearshap.correlated"></a>`correlated` | `bool` |  |

### <a name="val-kernelshap"></a>`kernelShap`

```sml
val kernelShap : {predictFn : Tensor.f64 -> Tensor.f64, background : Tensor.f64, nSamples : int, seed : Word64.word}
                 -> Tensor.f64
                 -> shap_explanation
```

`kernelShap spec x` estimates Shapley values via weighted linear regression over coalition masks with exact efficiency.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on invalid `nSamples`, shape mismatch, or non-finite inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kernelshap.predictfn"></a>`predictFn` | `Tensor.f64 -> Tensor.f64` |  |
| <a name="fld-kernelshap.background"></a>`background` | `Tensor.f64` |  |
| <a name="fld-kernelshap.nsamples"></a>`nSamples` | `int` |  |
| <a name="fld-kernelshap.seed"></a>`seed` | `Word64.word` |  |

---

<sub>Generated by runedoc from lib/ml/ml\_explain\_sig.sml; do not edit.</sub>
