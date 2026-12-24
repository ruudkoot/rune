# signature ML_XGBOOST_JSON

[Machine learning persistence and interchange](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_XGBOOST_JSON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/ml/io/ml\_xgboost\_json\_sig.sml](../../../../lib/ml/io/ml_xgboost_json_sig.sml) |

## Synopsis

```sml
signature ML_XGBOOST_JSON
structure MlXgboostJson :> ML_XGBOOST_JSON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlXgboostJson`](../str/MlXgboostJson.md) | Official XGBoost JSON model interchange (`MlGbdt.regressor_model` and `MlGbdt.classifier_model`) with pre-allocation `MlError.limits`, nesting depth, and tree acyclicity verification. | [lib/ml/io/ml\_xgboost\_json.sml](../../../../lib/ml/io/ml_xgboost_json.sml) |

Official XGBoost JSON model interchange ([`MlGbdt.regressor_model`](../../ml/sig/ML_GBDT.md#type-regressor_model) and
[`MlGbdt.classifier_model`](../../ml/sig/ML_GBDT.md#type-classifier_model)) with pre-allocation [`MlError.limits`](../../ml/sig/ML_ERROR.md#type-limits), nesting depth,
and tree acyclicity verification.

External equivalents: `XGBoost` (Booster.save\_model / load\_model JSON
format).

## Interface

<pre>
signature ML_XGBOOST_JSON =
sig
  val <a href="#val-encoderegressor">encodeRegressor</a> : MlGbdt.regressor_model -&gt; string
  val <a href="#val-decoderegressor">decodeRegressor</a> : MlError.limits -&gt; string -&gt; MlGbdt.regressor_model
  val <a href="#val-encodeclassifier">encodeClassifier</a> : MlGbdt.classifier_model -&gt; string
  val <a href="#val-decodeclassifier">decodeClassifier</a> : MlError.limits -&gt; string -&gt; MlGbdt.classifier_model
  val <a href="#val-readregressorfile">readRegressorFile</a> : MlError.limits -&gt; string -&gt; MlGbdt.regressor_model
  val <a href="#val-writeregressorfile">writeRegressorFile</a> : string * MlGbdt.regressor_model -&gt; unit
  val <a href="#val-readclassifierfile">readClassifierFile</a> : MlError.limits -&gt; string -&gt; MlGbdt.classifier_model
  val <a href="#val-writeclassifierfile">writeClassifierFile</a> : string * MlGbdt.classifier_model -&gt; unit
end
</pre>

### <a name="val-encoderegressor"></a>`encodeRegressor`

```sml
val encodeRegressor : MlGbdt.regressor_model -> string
```

`encodeRegressor model` serializes `model` in official XGBoost JSON format.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) if `model` uses an unsupported ranking objective or cannot be serialized.

### <a name="val-decoderegressor"></a>`decodeRegressor`

```sml
val decodeRegressor : MlError.limits -> string -> MlGbdt.regressor_model
```

`decodeRegressor lim json` parses XGBoost JSON `json` under `lim` and reconstructs [`MlGbdt.regressor_model`](../../ml/sig/ML_GBDT.md#type-regressor_model).

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on malformed JSON, cyclic or oversized trees, exceeded limits, or unsupported objective.

### <a name="val-encodeclassifier"></a>`encodeClassifier`

```sml
val encodeClassifier : MlGbdt.classifier_model -> string
```

`encodeClassifier model` serializes binary or multiclass `model` in official XGBoost JSON format.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) if `model` cannot be serialized.

### <a name="val-decodeclassifier"></a>`decodeClassifier`

```sml
val decodeClassifier : MlError.limits -> string -> MlGbdt.classifier_model
```

`decodeClassifier lim json` parses XGBoost JSON `json` under `lim` and reconstructs [`MlGbdt.classifier_model`](../../ml/sig/ML_GBDT.md#type-classifier_model).

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on malformed JSON, cyclic or oversized trees, exceeded limits, or unsupported objective.

### <a name="val-readregressorfile"></a>`readRegressorFile`

```sml
val readRegressorFile : MlError.limits -> string -> MlGbdt.regressor_model
```

`readRegressorFile lim path` reads and decodes an XGBoost JSON regressor from `path` under `lim`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid or oversized input, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writeregressorfile"></a>`writeRegressorFile`

```sml
val writeRegressorFile : string * MlGbdt.regressor_model -> unit
```

`writeRegressorFile (path, model)` atomically encodes and writes `model` as XGBoost JSON to `path`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

### <a name="val-readclassifierfile"></a>`readClassifierFile`

```sml
val readClassifierFile : MlError.limits -> string -> MlGbdt.classifier_model
```

`readClassifierFile lim path` reads and decodes an XGBoost JSON classifier from `path` under `lim`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid or oversized input, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writeclassifierfile"></a>`writeClassifierFile`

```sml
val writeClassifierFile : string * MlGbdt.classifier_model -> unit
```

`writeClassifierFile (path, model)` atomically encodes and writes `model` as XGBoost JSON to `path`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

---

<sub>Generated by runedoc from lib/ml/io/ml\_xgboost\_json\_sig.sml; do not edit.</sub>
