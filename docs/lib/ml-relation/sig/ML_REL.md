# signature ML_REL

[ML Relation](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_REL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/ml/relation/ml\_rel\_sig.sml](../../../../lib/ml/relation/ml_rel_sig.sml) |

## Synopsis

```sml
signature ML_REL
structure MlRel :> ML_REL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlRel`](../str/MlRel.md) | Zero-copy columnar DataFrame bridge between `lib/relation` (`Rel.t`) and `lib/ml`: feature extraction, mixed-type `RelColumnTransformer`, and attaching model outputs back onto `Rel.t`. | [lib/ml/relation/ml\_rel.sml](../../../../lib/ml/relation/ml_rel.sml) |

Zero-copy columnar DataFrame bridge between `lib/relation` ([`Rel.t`](../../relation/sig/REL.md#type-t)) and
`lib/ml`: feature extraction, mixed-type `RelColumnTransformer`, and
attaching model outputs back onto [`Rel.t`](../../relation/sig/REL.md#type-t).

External equivalents: Python `scikit-learn` (`ColumnTransformer` on
pandas.DataFrame), R `recipes` / `yardstick`, Julia MLJ.jl +
DataFrames.jl.

## Contents

[Feature &amp; Supervised Dataset Extraction](#feature--supervised-dataset-extraction) &middot;
[Named Mixed-Type Column Transformer](#named-mixed-type-column-transformer) &middot;
[Attaching ML Outputs Back onto \`Rel.t\`](#attaching-ml-outputs-back-onto-relt)

## Interface

<pre>
signature ML_REL =
sig
  val <a href="#val-tofeaturematrix">toFeatureMatrix</a> : string list -&gt; Rel.t -&gt; Tensor.f64
  val <a href="#val-extractsupervisedclass">extractSupervisedClass</a> : {<a href="#fld-extractsupervisedclass.features">features</a> : string list, <a href="#fld-extractsupervisedclass.target">target</a> : string}
                               -&gt; Rel.t
                               -&gt; {x : Tensor.f64, y : Tensor.i64, labelEncoder : MlPreproc.label_encoder}
  val <a href="#val-extractsupervisedreg">extractSupervisedReg</a> : {<a href="#fld-extractsupervisedreg.features">features</a> : string list, <a href="#fld-extractsupervisedreg.target">target</a> : string}
                             -&gt; Rel.t
                             -&gt; {x : Tensor.f64, y : Tensor.f64}
  datatype <a href="#type-col_transform">col_transform</a> =
      <a href="#con-numericscale">NumericScale</a>
    | <a href="#con-numericimpute">NumericImpute</a> of MlPreproc.impute_strategy
    | <a href="#con-onehotencode">OneHotEncode</a>
    | <a href="#con-ordinalencode">OrdinalEncode</a>
    | <a href="#con-targetencode">TargetEncode</a> of real option
    | <a href="#con-passthrough">Passthrough</a>
    | <a href="#con-drop">Drop</a>
  type <a href="#type-rel_transformer">rel_transformer</a>
  val <a href="#val-fitreltransformer">fitRelTransformer</a> : {<a href="#fld-fitreltransformer.columns">columns</a> : (string * col_transform) list,
                           <a href="#fld-fitreltransformer.target">target</a> : string option,
                           <a href="#fld-fitreltransformer.remainder">remainder</a> : string}
                          -&gt; Rel.t
                          -&gt; rel_transformer
  val <a href="#val-transformreltransformer">transformRelTransformer</a> : rel_transformer -&gt; Rel.t -&gt; {<a href="#fld-transformreltransformer.x">x</a> : Tensor.f64, <a href="#fld-transformreltransformer.featurenames">featureNames</a> : string vector}
  val <a href="#val-reltransformerfeaturenames">relTransformerFeatureNames</a> : rel_transformer -&gt; string vector
  val <a href="#val-attachpredictions">attachPredictions</a> : string -&gt; Tensor.i64 -&gt; Rel.t -&gt; Rel.t
  val <a href="#val-attachregpredictions">attachRegPredictions</a> : string -&gt; Tensor.f64 -&gt; Rel.t -&gt; Rel.t
  val <a href="#val-attachprobabilities">attachProbabilities</a> : string list -&gt; Tensor.f64 -&gt; Rel.t -&gt; Rel.t
  val <a href="#val-attachclusters">attachClusters</a> : string -&gt; Tensor.i64 -&gt; Rel.t -&gt; Rel.t
  val <a href="#val-attachanomalyscores">attachAnomalyScores</a> : {<a href="#fld-attachanomalyscores.labelcol">labelCol</a> : string, <a href="#fld-attachanomalyscores.scorecol">scoreCol</a> : string}
                            -&gt; {labels : Tensor.i64, scores : Tensor.f64}
                            -&gt; Rel.t
                            -&gt; Rel.t
  val <a href="#val-attachconformalintervals">attachConformalIntervals</a> : {<a href="#fld-attachconformalintervals.predcol">predCol</a> : string, <a href="#fld-attachconformalintervals.lowercol">lowerCol</a> : string, <a href="#fld-attachconformalintervals.uppercol">upperCol</a> : string}
                                 -&gt; {pred : Tensor.f64, lower : Tensor.f64, upper : Tensor.f64}
                                 -&gt; Rel.t
                                 -&gt; Rel.t
  val <a href="#val-attachembedding">attachEmbedding</a> : string list -&gt; Tensor.f64 -&gt; Rel.t -&gt; Rel.t
  val <a href="#val-attachshapvalues">attachShapValues</a> : {<a href="#fld-attachshapvalues.prefix">prefix</a> : string, <a href="#fld-attachshapvalues.featurenames">featureNames</a> : string list}
                         -&gt; MlExplain.shap_explanation
                         -&gt; Rel.t
                         -&gt; Rel.t
end
</pre>

## Feature &amp; Supervised Dataset Extraction

### <a name="val-tofeaturematrix"></a>`toFeatureMatrix`

```sml
val toFeatureMatrix : string list -> Rel.t -> Tensor.f64
```

`toFeatureMatrix cols rel` extracts numeric/boolean columns `cols` from `rel` as a `[nrows, length cols]` [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) matrix.

Uses a zero-copy [`RelCol.toRealVector`](../../relation/sig/REL_COL.md#val-torealvector) \+ [`Tensor.fromRealVector`](../../tensor/sig/TENSOR.md#val-fromrealvector) fast path for non-null `KReal` columns and maps `NONE` cells in nullable columns to `NaN`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`EmptyData`, `InvalidInput`, or `LimitExceeded`).

### <a name="val-extractsupervisedclass"></a>`extractSupervisedClass`

```sml
val extractSupervisedClass : {features : string list, target : string}
                             -> Rel.t
                             -> {x : Tensor.f64, y : Tensor.i64, labelEncoder : MlPreproc.label_encoder}
```

`extractSupervisedClass {features, target} rel` extracts `[nrows, length features]` `x`, `0..K-1` labels `y`, and `labelEncoder` from `rel`.

Supports string, int, int64, and bool `target` columns without nulls.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`EmptyData`, `InvalidInput`, `InvalidLabel`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractsupervisedclass.features"></a>`features` | `string list` |  |
| <a name="fld-extractsupervisedclass.target"></a>`target` | `string` |  |

### <a name="val-extractsupervisedreg"></a>`extractSupervisedReg`

```sml
val extractSupervisedReg : {features : string list, target : string}
                           -> Rel.t
                           -> {x : Tensor.f64, y : Tensor.f64}
```

`extractSupervisedReg {features, target} rel` extracts `[nrows, length features]` `x` and finite 1-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) targets `y` from `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`EmptyData`, `InvalidInput`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extractsupervisedreg.features"></a>`features` | `string list` |  |
| <a name="fld-extractsupervisedreg.target"></a>`target` | `string` |  |

## Named Mixed-Type Column Transformer

### <a name="type-col_transform"></a>`col_transform`

```sml
datatype col_transform =
    NumericScale
  | NumericImpute of MlPreproc.impute_strategy
  | OneHotEncode
  | OrdinalEncode
  | TargetEncode of real option
  | Passthrough
  | Drop
```

Per-column transformation rule for [`fitRelTransformer`](#val-fitreltransformer).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-numericscale"></a>`NumericScale` |  | Standardize numeric/boolean column to zero mean and unit variance. |
| <a name="con-numericimpute"></a>`NumericImpute` | `MlPreproc.impute_strategy` | Impute missing values in numeric/boolean column using `MlPreproc.impute_strategy`. |
| <a name="con-onehotencode"></a>`OneHotEncode` |  | One-hot encode numeric, boolean, or string column into named indicator columns. |
| <a name="con-ordinalencode"></a>`OrdinalEncode` |  | Encode numeric, boolean, or string categories into `0..K-1` real codes. |
| <a name="con-targetencode"></a>`TargetEncode` | `real option` | Empirical-Bayes target encode column against `target` with optional smoothing. |
| <a name="con-passthrough"></a>`Passthrough` |  | Pass numeric/boolean column through unchanged, mapping `NONE` to `NaN`. |
| <a name="con-drop"></a>`Drop` |  | Drop column from transformed output. |

### <a name="type-rel_transformer"></a>`rel_transformer`

```sml
type rel_transformer
```

Fitted mixed-type relational column transformer preserving output feature names.

### <a name="val-fitreltransformer"></a>`fitRelTransformer`

```sml
val fitRelTransformer : {columns : (string * col_transform) list,
                         target : string option,
                         remainder : string}
                        -> Rel.t
                        -> rel_transformer
```

`fitRelTransformer {columns, target, remainder} rel` fits per-column transforms on `rel`, handling unlisted columns via `remainder` (`"drop"` or `"passthrough"`).

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`InvalidConfig`, `EmptyData`, `InvalidInput`, `InvalidLabel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitreltransformer.columns"></a>`columns` | `(string * col_transform) list` |  |
| <a name="fld-fitreltransformer.target"></a>`target` | `string option` |  |
| <a name="fld-fitreltransformer.remainder"></a>`remainder` | `string` |  |

### <a name="val-transformreltransformer"></a>`transformRelTransformer`

```sml
val transformRelTransformer : rel_transformer -> Rel.t -> {x : Tensor.f64, featureNames : string vector}
```

`transformRelTransformer tr rel` applies fitted transformer `tr` to `rel`, returning `[nrows, nOut]` `x` and aligned `featureNames`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`EmptyData`, `InvalidInput`, `InvalidLabel`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformreltransformer.x"></a>`x` | `Tensor.f64` |  |
| <a name="fld-transformreltransformer.featurenames"></a>`featureNames` | `string vector` |  |

### <a name="val-reltransformerfeaturenames"></a>`relTransformerFeatureNames`

```sml
val relTransformerFeatureNames : rel_transformer -> string vector
```

`relTransformerFeatureNames tr` returns the ordered output feature names emitted by `tr`.

## Attaching ML Outputs Back onto \`Rel.t\`

### <a name="val-attachpredictions"></a>`attachPredictions`

```sml
val attachPredictions : string -> Tensor.i64 -> Rel.t -> Rel.t
```

`attachPredictions colName yPred rel` appends or replaces 1-D [`Int64.int`](../../basis/sig/INTEGER.md#type-int) predictions `yPred` as `colName` on `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch`).

### <a name="val-attachregpredictions"></a>`attachRegPredictions`

```sml
val attachRegPredictions : string -> Tensor.f64 -> Rel.t -> Rel.t
```

`attachRegPredictions colName yPred rel` appends or replaces 1-D [`real`](../../basis/sig/REAL.md#val-fromint) predictions `yPred` as `colName` on `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch`).

### <a name="val-attachprobabilities"></a>`attachProbabilities`

```sml
val attachProbabilities : string list -> Tensor.f64 -> Rel.t -> Rel.t
```

`attachProbabilities colNames proba rel` appends or replaces `[nrows, k]` class probabilities `proba` as `colNames` on `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`InvalidConfig` or `ShapeMismatch`).

### <a name="val-attachclusters"></a>`attachClusters`

```sml
val attachClusters : string -> Tensor.i64 -> Rel.t -> Rel.t
```

`attachClusters colName labels rel` appends or replaces 1-D [`Int64.int`](../../basis/sig/INTEGER.md#type-int) cluster IDs `labels` as `colName` on `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch`).

### <a name="val-attachanomalyscores"></a>`attachAnomalyScores`

```sml
val attachAnomalyScores : {labelCol : string, scoreCol : string}
                          -> {labels : Tensor.i64, scores : Tensor.f64}
                          -> Rel.t
                          -> Rel.t
```

`attachAnomalyScores {labelCol, scoreCol} {labels, scores} rel` appends or replaces anomaly labels and scores on `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`InvalidConfig` or `ShapeMismatch`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attachanomalyscores.labelcol"></a>`labelCol` | `string` |  |
| <a name="fld-attachanomalyscores.scorecol"></a>`scoreCol` | `string` |  |

### <a name="val-attachconformalintervals"></a>`attachConformalIntervals`

```sml
val attachConformalIntervals : {predCol : string, lowerCol : string, upperCol : string}
                               -> {pred : Tensor.f64, lower : Tensor.f64, upper : Tensor.f64}
                               -> Rel.t
                               -> Rel.t
```

`attachConformalIntervals {predCol, lowerCol, upperCol} {pred, lower, upper} rel` appends or replaces conformal interval columns on `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`InvalidConfig` or `ShapeMismatch`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attachconformalintervals.predcol"></a>`predCol` | `string` |  |
| <a name="fld-attachconformalintervals.lowercol"></a>`lowerCol` | `string` |  |
| <a name="fld-attachconformalintervals.uppercol"></a>`upperCol` | `string` |  |

### <a name="val-attachembedding"></a>`attachEmbedding`

```sml
val attachEmbedding : string list -> Tensor.f64 -> Rel.t -> Rel.t
```

`attachEmbedding colNames emb rel` appends or replaces `[nrows, d]` embedding coordinates `emb` as `colNames` on `rel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`InvalidConfig` or `ShapeMismatch`).

### <a name="val-attachshapvalues"></a>`attachShapValues`

```sml
val attachShapValues : {prefix : string, featureNames : string list}
                       -> MlExplain.shap_explanation
                       -> Rel.t
                       -> Rel.t
```

`attachShapValues {prefix, featureNames} expl rel` appends or replaces per-feature SHAP attribution columns on `rel`.

For 2-D `[nrows, p]` SHAP values, emits columns `prefix ^ feat`; for 3-D `[nrows, p, k]` multiclass SHAP values, emits `prefix ^ feat ^ "_c" ^ Int.toString c`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) (`InvalidConfig` or `ShapeMismatch`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attachshapvalues.prefix"></a>`prefix` | `string` |  |
| <a name="fld-attachshapvalues.featurenames"></a>`featureNames` | `string list` |  |

---

<sub>Generated by runedoc from lib/ml/relation/ml\_rel\_sig.sml; do not edit.</sub>
