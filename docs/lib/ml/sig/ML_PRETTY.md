# signature ML_PRETTY

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_PRETTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_pretty\_sig.sml](../../../../lib/ml/ml_pretty_sig.sml) |

## Synopsis

```sml
signature ML_PRETTY
structure MlPretty :> ML_PRETTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlPretty`](../str/MlPretty.md) | Pretty-printing documents and tabular/tree summaries for machine learning metrics, cross-validation results, hyperparameter search leaderboards, fitted models, feature importances, and Shapley explanations. | [lib/ml/ml\_pretty.sml](../../../../lib/ml/ml_pretty.sml) |

Pretty-printing documents and tabular/tree summaries for machine learning
metrics, cross-validation results, hyperparameter search leaderboards,
fitted models, feature importances, and Shapley explanations.

**Equivalents** scikit-learn `classification_report` / `export_text`;
Python `shap` text plots.

## Interface

<pre>
signature ML_PRETTY =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.precision">precision</a> : int,
    <a href="#fld-print_options.maxrows">maxRows</a> : int,
    <a href="#fld-print_options.maxdepth">maxDepth</a> : int,
    <a href="#fld-print_options.linewidth">lineWidth</a> : int,
    <a href="#fld-print_options.unicode">unicode</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-docconfusionmatrix">docConfusionMatrix</a> : print_options -&gt; {<a href="#fld-docconfusionmatrix.labels">labels</a> : Tensor.i64, <a href="#fld-docconfusionmatrix.matrix">matrix</a> : Tensor.i64} -&gt; unit Pretty.doc
  val <a href="#val-docclassreport">docClassReport</a> : print_options -&gt; MlMetrics.class_report -&gt; unit Pretty.doc
  val <a href="#val-doccvscores">docCvScores</a> : print_options -&gt; {<a href="#fld-doccvscores.name">name</a> : string, <a href="#fld-doccvscores.scores">scores</a> : Tensor.f64} -&gt; unit Pretty.doc
  val <a href="#val-dochporesult">docHpoResult</a> : print_options -&gt; MlHpo.hpo_result -&gt; unit Pretty.doc
  val <a href="#val-docdtclassifier">docDtClassifier</a> : print_options -&gt; MlTree.dt_classifier -&gt; unit Pretty.doc
  val <a href="#val-docdtregressor">docDtRegressor</a> : print_options -&gt; MlTree.dt_regressor -&gt; unit Pretty.doc
  val <a href="#val-docgbdtclassifier">docGbdtClassifier</a> : print_options -&gt; MlGbdt.classifier_model -&gt; unit Pretty.doc
  val <a href="#val-docgbdtregressor">docGbdtRegressor</a> : print_options -&gt; MlGbdt.regressor_model -&gt; unit Pretty.doc
  val <a href="#val-docsvc">docSvc</a> : print_options -&gt; MlSvm.svc_model -&gt; unit Pretty.doc
  val <a href="#val-doclogistic">docLogistic</a> : print_options -&gt; MlLinear.logistic_model -&gt; unit Pretty.doc
  val <a href="#val-dockmeans">docKMeans</a> : print_options -&gt; MlCluster.kmeans_model -&gt; unit Pretty.doc
  val <a href="#val-docpca">docPca</a> : print_options -&gt; MlDimReduce.pca_model -&gt; unit Pretty.doc
  val <a href="#val-docfeatureimportances">docFeatureImportances</a> : print_options
                              -&gt; {<a href="#fld-docfeatureimportances.names">names</a> : string vector option, <a href="#fld-docfeatureimportances.importances">importances</a> : Tensor.f64}
                              -&gt; unit Pretty.doc
  val <a href="#val-docshap">docShap</a> : print_options
                -&gt; {<a href="#fld-docshap.names">names</a> : string vector option, <a href="#fld-docshap.sampleidx">sampleIdx</a> : int, <a href="#fld-docshap.explanation">explanation</a> : MlExplain.shap_explanation}
                -&gt; unit Pretty.doc
  val <a href="#val-render">render</a> : int -&gt; unit Pretty.doc -&gt; string
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  precision : int,
  maxRows : int,
  maxDepth : int,
  lineWidth : int,
  unicode : bool
}
```

Formatting options controlling numeric precision, row/depth truncation, line width, and ASCII vs Unicode drawing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.precision"></a>`precision` | `int` |  |
| <a name="fld-print_options.maxrows"></a>`maxRows` | `int` |  |
| <a name="fld-print_options.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-print_options.linewidth"></a>`lineWidth` | `int` |  |
| <a name="fld-print_options.unicode"></a>`unicode` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`precision = 4`, `maxRows = 20`, `maxDepth = 4`, `lineWidth = 80`, `unicode = false`).

### <a name="val-docconfusionmatrix"></a>`docConfusionMatrix`

```sml
val docConfusionMatrix : print_options -> {labels : Tensor.i64, matrix : Tensor.i64} -> unit Pretty.doc
```

`docConfusionMatrix opts {labels, matrix}` formats an aligned `[K, K]` confusion matrix table.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on non-1-D `labels`, non-square `matrix`, or dimension mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docconfusionmatrix.labels"></a>`labels` | `Tensor.i64` |  |
| <a name="fld-docconfusionmatrix.matrix"></a>`matrix` | `Tensor.i64` |  |

### <a name="val-docclassreport"></a>`docClassReport`

```sml
val docClassReport : print_options -> MlMetrics.class_report -> unit Pretty.doc
```

`docClassReport opts report` formats per-class precision, recall, F1, support, and macro/weighted averages.

### <a name="val-doccvscores"></a>`docCvScores`

```sml
val docCvScores : print_options -> {name : string, scores : Tensor.f64} -> unit Pretty.doc
```

`docCvScores opts {name, scores}` formats cross-validation fold scores with mean, standard deviation, and range.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty or non-1-D `scores`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-doccvscores.name"></a>`name` | `string` |  |
| <a name="fld-doccvscores.scores"></a>`scores` | `Tensor.f64` |  |

### <a name="val-dochporesult"></a>`docHpoResult`

```sml
val docHpoResult : print_options -> MlHpo.hpo_result -> unit Pretty.doc
```

`docHpoResult opts res` formats the best hyperparameter configuration and ranked CV leaderboard table.

### <a name="val-docdtclassifier"></a>`docDtClassifier`

```sml
val docDtClassifier : print_options -> MlTree.dt_classifier -> unit Pretty.doc
```

`docDtClassifier opts model` formats a CART classification tree summary and ASCII/Unicode diagram up to `maxDepth`.

### <a name="val-docdtregressor"></a>`docDtRegressor`

```sml
val docDtRegressor : print_options -> MlTree.dt_regressor -> unit Pretty.doc
```

`docDtRegressor opts model` formats a CART regression tree summary and ASCII/Unicode diagram up to `maxDepth`.

### <a name="val-docgbdtclassifier"></a>`docGbdtClassifier`

```sml
val docGbdtClassifier : print_options -> MlGbdt.classifier_model -> unit Pretty.doc
```

`docGbdtClassifier opts model` formats a gradient-boosted classifier summary, top gain importances, and root tree preview.

### <a name="val-docgbdtregressor"></a>`docGbdtRegressor`

```sml
val docGbdtRegressor : print_options -> MlGbdt.regressor_model -> unit Pretty.doc
```

`docGbdtRegressor opts model` formats a gradient-boosted regressor summary, top gain importances, and root tree preview.

### <a name="val-docsvc"></a>`docSvc`

```sml
val docSvc : print_options -> MlSvm.svc_model -> unit Pretty.doc
```

`docSvc opts model` formats an SVM classifier summary with kernel, support vector counts, and KKT violation.

### <a name="val-doclogistic"></a>`docLogistic`

```sml
val docLogistic : print_options -> MlLinear.logistic_model -> unit Pretty.doc
```

`docLogistic opts model` formats a logistic regression summary with classes, intercepts, and leading weights.

### <a name="val-dockmeans"></a>`docKMeans`

```sml
val docKMeans : print_options -> MlCluster.kmeans_model -> unit Pretty.doc
```

`docKMeans opts model` formats a K-Means clustering summary with inertia, cluster sizes, and centroid preview.

### <a name="val-docpca"></a>`docPca`

```sml
val docPca : print_options -> MlDimReduce.pca_model -> unit Pretty.doc
```

`docPca opts model` formats a PCA model summary with singular values and cumulative explained variance ratios.

### <a name="val-docfeatureimportances"></a>`docFeatureImportances`

```sml
val docFeatureImportances : print_options
                            -> {names : string vector option, importances : Tensor.f64}
                            -> unit Pretty.doc
```

`docFeatureImportances opts {names, importances}` formats ranked feature importances with proportional bar charts.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on empty or non-1-D `importances` or `names` length mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docfeatureimportances.names"></a>`names` | `string vector option` |  |
| <a name="fld-docfeatureimportances.importances"></a>`importances` | `Tensor.f64` |  |

### <a name="val-docshap"></a>`docShap`

```sml
val docShap : print_options
              -> {names : string vector option, sampleIdx : int, explanation : MlExplain.shap_explanation}
              -> unit Pretty.doc
```

`docShap opts {names, sampleIdx, explanation}` formats Shapley base value, prediction sum, and top feature contributions.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) on out-of-range `sampleIdx`, invalid shapes, or `names` length mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docshap.names"></a>`names` | `string vector option` |  |
| <a name="fld-docshap.sampleidx"></a>`sampleIdx` | `int` |  |
| <a name="fld-docshap.explanation"></a>`explanation` | `MlExplain.shap_explanation` |  |

### <a name="val-render"></a>`render`

```sml
val render : int -> unit Pretty.doc -> string
```

`render width doc` renders `doc` to a string wrapped at `width` columns (minimum 20).

---

<sub>Generated by runedoc from lib/ml/ml\_pretty\_sig.sml; do not edit.</sub>
