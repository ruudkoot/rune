# signature ML_PERSIST

[Machine learning persistence and interchange](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_PERSIST**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/ml/io/ml\_persist\_sig.sml](../../../../lib/ml/io/ml_persist_sig.sml) |

## Synopsis

```sml
signature ML_PERSIST
structure MlPersist :> ML_PERSIST
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlPersist`](../str/MlPersist.md) | Bomb-bounded versioned `.rml` model persistence combining RFC 8785 canonical JSON metadata with `.safetensors` binary tensor weights. | [lib/ml/io/ml\_persist.sml](../../../../lib/ml/io/ml_persist.sml) |

Bomb-bounded versioned `.rml` model persistence combining RFC 8785 canonical
JSON metadata with `.safetensors` binary tensor weights.

External equivalents: Python `skops`, `joblib`/`safetensors`, Julia
MLJ.save.

## Interface

<pre>
signature ML_PERSIST =
sig
  datatype <a href="#type-model">model</a> =
      <a href="#con-linearregression">LinearRegression</a> of MlLinear.linear_reg_model
    | <a href="#con-ridge">Ridge</a> of MlLinear.ridge_model
    | <a href="#con-lasso">Lasso</a> of MlLinear.lasso_model
    | <a href="#con-logisticregression">LogisticRegression</a> of MlLinear.logistic_model
    | <a href="#con-ridgeclassifier">RidgeClassifier</a> of MlLinear.ridge_classifier_model
    | <a href="#con-huber">Huber</a> of MlLinear.huber_model
    | <a href="#con-quantile">Quantile</a> of MlLinear.quantile_model
    | <a href="#con-sgdclassifier">SgdClassifier</a> of MlLinear.sgd_classifier_model
    | <a href="#con-sgdregressor">SgdRegressor</a> of MlLinear.sgd_regressor_model
    | <a href="#con-nb">Nb</a> of MlLinear.nb_model
    | <a href="#con-standardscaler">StandardScaler</a> of MlPreproc.standard_scaler
    | <a href="#con-minmaxscaler">MinMaxScaler</a> of MlPreproc.min_max_scaler
    | <a href="#con-robustscaler">RobustScaler</a> of MlPreproc.robust_scaler
    | <a href="#con-maxabsscaler">MaxAbsScaler</a> of MlPreproc.max_abs_scaler
    | <a href="#con-quantiletransformer">QuantileTransformer</a> of MlPreproc.quantile_transformer
    | <a href="#con-powertransformer">PowerTransformer</a> of MlPreproc.power_transformer
    | <a href="#con-labelencoder">LabelEncoder</a> of MlPreproc.label_encoder
    | <a href="#con-onehotencoder">OneHotEncoder</a> of MlPreproc.one_hot_encoder
    | <a href="#con-ordinalencoder">OrdinalEncoder</a> of MlPreproc.ordinal_encoder
    | <a href="#con-simpleimputer">SimpleImputer</a> of MlPreproc.simple_imputer
    | <a href="#con-dtclassifier">DtClassifier</a> of MlTree.dt_classifier
    | <a href="#con-dtregressor">DtRegressor</a> of MlTree.dt_regressor
    | <a href="#con-rfclassifier">RfClassifier</a> of MlTree.rf_classifier
    | <a href="#con-rfregressor">RfRegressor</a> of MlTree.rf_regressor
    | <a href="#con-etclassifier">EtClassifier</a> of MlTree.et_classifier
    | <a href="#con-etregressor">EtRegressor</a> of MlTree.et_regressor
    | <a href="#con-adaboostclassifier">AdaBoostClassifier</a> of MlTree.adaboost_classifier
    | <a href="#con-adaboostregressor">AdaBoostRegressor</a> of MlTree.adaboost_regressor
    | <a href="#con-histgbdtclassifier">HistGbdtClassifier</a> of MlGbdt.classifier_model
    | <a href="#con-histgbdtregressor">HistGbdtRegressor</a> of MlGbdt.regressor_model
    | <a href="#con-svc">Svc</a> of MlSvm.svc_model
    | <a href="#con-svr">Svr</a> of MlSvm.svr_model
    | <a href="#con-linearsvc">LinearSvc</a> of MlSvm.linear_svc_model
    | <a href="#con-linearsvr">LinearSvr</a> of MlSvm.linear_svr_model
    | <a href="#con-gpr">Gpr</a> of MlGp.gpr_model
    | <a href="#con-kmeans">KMeans</a> of MlCluster.kmeans_model
    | <a href="#con-gmm">Gmm</a> of MlCluster.gmm_model
    | <a href="#con-iforest">IForest</a> of MlAnomaly.iforest_model
    | <a href="#con-ellipticenvelope">EllipticEnvelope</a> of MlAnomaly.elliptic_envelope_model
    | <a href="#con-pca">Pca</a> of MlDimReduce.pca_model
    | <a href="#con-truncatedsvd">TruncatedSvd</a> of MlDimReduce.truncated_svd_model
    | <a href="#con-nmf">Nmf</a> of MlDimReduce.nmf_model
    | <a href="#con-isotonic">Isotonic</a> of MlCalibrate.isotonic_model
    | <a href="#con-platt">Platt</a> of MlCalibrate.platt_model
    | <a href="#con-temperature">Temperature</a> of MlCalibrate.temperature_model
  type <a href="#type-rml_header">rml_header</a> = {
    <a href="#fld-rml_header.version">version</a> : int,
    <a href="#fld-rml_header.modeltype">modelType</a> : string,
    <a href="#fld-rml_header.metadata">metadata</a> : (string * string) list,
    <a href="#fld-rml_header.tensors">tensors</a> : TensorSafetensors.entry_info list
  }
  val <a href="#val-formatversion">formatVersion</a> : int
  val <a href="#val-modeltypename">modelTypeName</a> : model -&gt; string
  val <a href="#val-inspectheader">inspectHeader</a> : MlError.limits -&gt; Word8Vector.vector -&gt; rml_header
  val <a href="#val-inspectsource">inspectSource</a> : MlError.limits -&gt; ByteSource.source -&gt; rml_header
  val <a href="#val-inspectfile">inspectFile</a> : MlError.limits -&gt; string -&gt; rml_header
  val <a href="#val-encode">encode</a> : model -&gt; Word8Vector.vector
  val <a href="#val-decode">decode</a> : MlError.limits -&gt; Word8Vector.vector -&gt; model
  val <a href="#val-readsource">readSource</a> : MlError.limits -&gt; ByteSource.source -&gt; model
  val <a href="#val-readfile">readFile</a> : MlError.limits -&gt; string -&gt; model
  val <a href="#val-writefile">writeFile</a> : string * model -&gt; unit
end
</pre>

### <a name="type-model"></a>`model`

```sml
datatype model =
    LinearRegression of MlLinear.linear_reg_model
  | Ridge of MlLinear.ridge_model
  | Lasso of MlLinear.lasso_model
  | LogisticRegression of MlLinear.logistic_model
  | RidgeClassifier of MlLinear.ridge_classifier_model
  | Huber of MlLinear.huber_model
  | Quantile of MlLinear.quantile_model
  | SgdClassifier of MlLinear.sgd_classifier_model
  | SgdRegressor of MlLinear.sgd_regressor_model
  | Nb of MlLinear.nb_model
  | StandardScaler of MlPreproc.standard_scaler
  | MinMaxScaler of MlPreproc.min_max_scaler
  | RobustScaler of MlPreproc.robust_scaler
  | MaxAbsScaler of MlPreproc.max_abs_scaler
  | QuantileTransformer of MlPreproc.quantile_transformer
  | PowerTransformer of MlPreproc.power_transformer
  | LabelEncoder of MlPreproc.label_encoder
  | OneHotEncoder of MlPreproc.one_hot_encoder
  | OrdinalEncoder of MlPreproc.ordinal_encoder
  | SimpleImputer of MlPreproc.simple_imputer
  | DtClassifier of MlTree.dt_classifier
  | DtRegressor of MlTree.dt_regressor
  | RfClassifier of MlTree.rf_classifier
  | RfRegressor of MlTree.rf_regressor
  | EtClassifier of MlTree.et_classifier
  | EtRegressor of MlTree.et_regressor
  | AdaBoostClassifier of MlTree.adaboost_classifier
  | AdaBoostRegressor of MlTree.adaboost_regressor
  | HistGbdtClassifier of MlGbdt.classifier_model
  | HistGbdtRegressor of MlGbdt.regressor_model
  | Svc of MlSvm.svc_model
  | Svr of MlSvm.svr_model
  | LinearSvc of MlSvm.linear_svc_model
  | LinearSvr of MlSvm.linear_svr_model
  | Gpr of MlGp.gpr_model
  | KMeans of MlCluster.kmeans_model
  | Gmm of MlCluster.gmm_model
  | IForest of MlAnomaly.iforest_model
  | EllipticEnvelope of MlAnomaly.elliptic_envelope_model
  | Pca of MlDimReduce.pca_model
  | TruncatedSvd of MlDimReduce.truncated_svd_model
  | Nmf of MlDimReduce.nmf_model
  | Isotonic of MlCalibrate.isotonic_model
  | Platt of MlCalibrate.platt_model
  | Temperature of MlCalibrate.temperature_model
```

Persistable `lib/ml` fitted model, transformer, or calibrator values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-linearregression"></a>`LinearRegression` | `MlLinear.linear_reg_model` | Ordinary least squares linear regressor. |
| <a name="con-ridge"></a>`Ridge` | `MlLinear.ridge_model` | L2-regularized Ridge regressor. |
| <a name="con-lasso"></a>`Lasso` | `MlLinear.lasso_model` | L1/ElasticNet/LARS sparse regressor. |
| <a name="con-logisticregression"></a>`LogisticRegression` | `MlLinear.logistic_model` | Binary or multinomial logistic classifier. |
| <a name="con-ridgeclassifier"></a>`RidgeClassifier` | `MlLinear.ridge_classifier_model` | Ridge linear classifier. |
| <a name="con-huber"></a>`Huber` | `MlLinear.huber_model` | Outlier-robust Huber regressor. |
| <a name="con-quantile"></a>`Quantile` | `MlLinear.quantile_model` | Pinball quantile linear regressor. |
| <a name="con-sgdclassifier"></a>`SgdClassifier` | `MlLinear.sgd_classifier_model` | Online SGD linear classifier. |
| <a name="con-sgdregressor"></a>`SgdRegressor` | `MlLinear.sgd_regressor_model` | Online SGD linear regressor. |
| <a name="con-nb"></a>`Nb` | `MlLinear.nb_model` | Gaussian/Multinomial/Bernoulli/Complement Naive Bayes. |
| <a name="con-standardscaler"></a>`StandardScaler` | `MlPreproc.standard_scaler` | Zero-mean / unit-variance scaler. |
| <a name="con-minmaxscaler"></a>`MinMaxScaler` | `MlPreproc.min_max_scaler` | Affine min-max range scaler. |
| <a name="con-robustscaler"></a>`RobustScaler` | `MlPreproc.robust_scaler` | Median and IQR robust scaler. |
| <a name="con-maxabsscaler"></a>`MaxAbsScaler` | `MlPreproc.max_abs_scaler` | Maximum-absolute-value scaler. |
| <a name="con-quantiletransformer"></a>`QuantileTransformer` | `MlPreproc.quantile_transformer` | Monotonic quantile marginal transformer. |
| <a name="con-powertransformer"></a>`PowerTransformer` | `MlPreproc.power_transformer` | Yeo-Johnson or Box-Cox power transformer. |
| <a name="con-labelencoder"></a>`LabelEncoder` | `MlPreproc.label_encoder` | Bijective string class label encoder. |
| <a name="con-onehotencoder"></a>`OneHotEncoder` | `MlPreproc.one_hot_encoder` | Categorical one-hot indicator encoder. |
| <a name="con-ordinalencoder"></a>`OrdinalEncoder` | `MlPreproc.ordinal_encoder` | Integer-indexed categorical ordinal encoder. |
| <a name="con-simpleimputer"></a>`SimpleImputer` | `MlPreproc.simple_imputer` | Univariate missing-value imputer. |
| <a name="con-dtclassifier"></a>`DtClassifier` | `MlTree.dt_classifier` | CART decision tree classifier. |
| <a name="con-dtregressor"></a>`DtRegressor` | `MlTree.dt_regressor` | CART decision tree regressor. |
| <a name="con-rfclassifier"></a>`RfClassifier` | `MlTree.rf_classifier` | Random Forest classifier. |
| <a name="con-rfregressor"></a>`RfRegressor` | `MlTree.rf_regressor` | Random Forest regressor. |
| <a name="con-etclassifier"></a>`EtClassifier` | `MlTree.et_classifier` | Extremely Randomized Trees classifier. |
| <a name="con-etregressor"></a>`EtRegressor` | `MlTree.et_regressor` | Extremely Randomized Trees regressor. |
| <a name="con-adaboostclassifier"></a>`AdaBoostClassifier` | `MlTree.adaboost_classifier` | AdaBoost SAMME classifier. |
| <a name="con-adaboostregressor"></a>`AdaBoostRegressor` | `MlTree.adaboost_regressor` | AdaBoost.R2 regressor. |
| <a name="con-histgbdtclassifier"></a>`HistGbdtClassifier` | `MlGbdt.classifier_model` | Histogram/exact GBDT classifier. |
| <a name="con-histgbdtregressor"></a>`HistGbdtRegressor` | `MlGbdt.regressor_model` | Histogram/exact GBDT regressor. |
| <a name="con-svc"></a>`Svc` | `MlSvm.svc_model` | Kernel C-SVC support vector classifier. |
| <a name="con-svr"></a>`Svr` | `MlSvm.svr_model` | Kernel epsilon-SVR regressor. |
| <a name="con-linearsvc"></a>`LinearSvc` | `MlSvm.linear_svc_model` | Linear coordinate-descent SVC. |
| <a name="con-linearsvr"></a>`LinearSvr` | `MlSvm.linear_svr_model` | Linear coordinate-descent SVR. |
| <a name="con-gpr"></a>`Gpr` | `MlGp.gpr_model` | Gaussian process regressor. |
| <a name="con-kmeans"></a>`KMeans` | `MlCluster.kmeans_model` | K-Means clustering model. |
| <a name="con-gmm"></a>`Gmm` | `MlCluster.gmm_model` | Gaussian Mixture Model. |
| <a name="con-iforest"></a>`IForest` | `MlAnomaly.iforest_model` | Isolation Forest anomaly detector. |
| <a name="con-ellipticenvelope"></a>`EllipticEnvelope` | `MlAnomaly.elliptic_envelope_model` | FastMCD Elliptic Envelope detector. |
| <a name="con-pca"></a>`Pca` | `MlDimReduce.pca_model` | Principal Component Analysis model. |
| <a name="con-truncatedsvd"></a>`TruncatedSvd` | `MlDimReduce.truncated_svd_model` | Truncated SVD / LSA model. |
| <a name="con-nmf"></a>`Nmf` | `MlDimReduce.nmf_model` | Nonnegative Matrix Factorization model. |
| <a name="con-isotonic"></a>`Isotonic` | `MlCalibrate.isotonic_model` | Isotonic regression calibrator. |
| <a name="con-platt"></a>`Platt` | `MlCalibrate.platt_model` | Binary Platt sigmoid calibrator. |
| <a name="con-temperature"></a>`Temperature` | `MlCalibrate.temperature_model` | Temperature scaling calibrator. |

### <a name="type-rml_header"></a>`rml_header`

```sml
type rml_header = {
  version : int,
  modelType : string,
  metadata : (string * string) list,
  tensors : TensorSafetensors.entry_info list
}
```

Parsed `.rml` container header metadata and tensor directory without payload decoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rml_header.version"></a>`version` | `int` |  |
| <a name="fld-rml_header.modeltype"></a>`modelType` | `string` |  |
| <a name="fld-rml_header.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-rml_header.tensors"></a>`tensors` | `TensorSafetensors.entry_info list` |  |

### <a name="val-formatversion"></a>`formatVersion`

```sml
val formatVersion : int
```

Current `.rml` binary container format version (`1`).

### <a name="val-modeltypename"></a>`modelTypeName`

```sml
val modelTypeName : model -> string
```

`modelTypeName m` returns the canonical string identifier for the model variant of `m`.

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : MlError.limits -> Word8Vector.vector -> rml_header
```

`inspectHeader lim bytes` parses and validates the `.rml` header and tensor directory of `bytes` without decoding payloads.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid container header, malformed JSON, or exceeded limits.

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : MlError.limits -> ByteSource.source -> rml_header
```

`inspectSource lim src` reads and validates only the `.rml` header and `.safetensors` directory from `src`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid format or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read error.

### <a name="val-inspectfile"></a>`inspectFile`

```sml
val inspectFile : MlError.limits -> string -> rml_header
```

`inspectFile lim path` inspects the `.rml` file header at `path` in bounded memory.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid format or exceeded limits, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be read.

### <a name="val-encode"></a>`encode`

```sml
val encode : model -> Word8Vector.vector
```

`encode m` serializes `m` as a versioned `.rml` byte vector combining canonical JSON and `.safetensors` weights.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) if `m` cannot be serialized.

### <a name="val-decode"></a>`decode`

```sml
val decode : MlError.limits -> Word8Vector.vector -> model
```

`decode lim bytes` validates limits and reconstructs a [`model`](#type-model) from `.rml` bytes via `from*Spec`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid format, exceeded limits, non-finite weights, or shape mismatch.

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : MlError.limits -> ByteSource.source -> model
```

`readSource lim src` validates limits and reconstructs a [`model`](#type-model) from random-access `src`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid or oversized payload, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on truncated input.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : MlError.limits -> string -> model
```

`readFile lim path` reads and reconstructs a [`model`](#type-model) from `.rml` file `path` under `lim`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid or oversized payload, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * model -> unit
```

`writeFile (path, m)` atomically encodes and writes `m` as `.rml` to `path`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

---

<sub>Generated by runedoc from lib/ml/io/ml\_persist\_sig.sml; do not edit.</sub>
