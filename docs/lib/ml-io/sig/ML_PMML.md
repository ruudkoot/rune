# signature ML_PMML

[Machine learning persistence and interchange](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_PMML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/ml/io/ml\_pmml\_sig.sml](../../../../lib/ml/io/ml_pmml_sig.sml) |

## Synopsis

```sml
signature ML_PMML
structure MlPmml :> ML_PMML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlPmml`](../str/MlPmml.md) | Pure-SML DMG PMML 4.4 XML exporter (`xmlns="http://www.dmg.org/PMML-4_4"`, `version="4.4"`) built over `lib/xml`. | [lib/ml/io/ml\_pmml.sml](../../../../lib/ml/io/ml_pmml.sml) |

Pure-SML DMG PMML 4.4 XML exporter (`xmlns="http://www.dmg.org/PMML-4_4"`,
`version="4.4"`) built over `lib/xml`.

External equivalents: `sklearn2pmml`, R `pmml`, `jpmml`.

## Interface

<pre>
signature ML_PMML =
sig
  val <a href="#val-pmmlnamespace">pmmlNamespace</a> : string
  val <a href="#val-pmmlversion">pmmlVersion</a> : string
  val <a href="#val-exportlinearregression">exportLinearRegression</a> : {<a href="#fld-exportlinearregression.featurenames">featureNames</a> : string vector option, <a href="#fld-exportlinearregression.targetname">targetName</a> : string option}
                               -&gt; MlLinear.linear_reg_model -&gt; Xml.document
  val <a href="#val-exportlogisticregression">exportLogisticRegression</a> : {<a href="#fld-exportlogisticregression.featurenames">featureNames</a> : string vector option, <a href="#fld-exportlogisticregression.targetname">targetName</a> : string option}
                                 -&gt; MlLinear.logistic_model -&gt; Xml.document
  val <a href="#val-exportdecisiontree">exportDecisionTree</a> : {<a href="#fld-exportdecisiontree.featurenames">featureNames</a> : string vector option, <a href="#fld-exportdecisiontree.targetname">targetName</a> : string option}
                           -&gt; MlTree.dt_classifier -&gt; Xml.document
  val <a href="#val-exportrandomforest">exportRandomForest</a> : {<a href="#fld-exportrandomforest.featurenames">featureNames</a> : string vector option, <a href="#fld-exportrandomforest.targetname">targetName</a> : string option}
                           -&gt; MlTree.rf_classifier -&gt; Xml.document
  val <a href="#val-exportgbdt">exportGbdt</a> : {<a href="#fld-exportgbdt.featurenames">featureNames</a> : string vector option, <a href="#fld-exportgbdt.targetname">targetName</a> : string option}
                   -&gt; MlGbdt.classifier_model -&gt; Xml.document
  val <a href="#val-exportsvc">exportSvc</a> : {<a href="#fld-exportsvc.featurenames">featureNames</a> : string vector option, <a href="#fld-exportsvc.targetname">targetName</a> : string option}
                  -&gt; MlSvm.svc_model -&gt; Xml.document
  val <a href="#val-exportkmeans">exportKMeans</a> : {<a href="#fld-exportkmeans.featurenames">featureNames</a> : string vector option}
                     -&gt; MlCluster.kmeans_model -&gt; Xml.document
  val <a href="#val-exportnaivebayes">exportNaiveBayes</a> : {<a href="#fld-exportnaivebayes.featurenames">featureNames</a> : string vector option, <a href="#fld-exportnaivebayes.targetname">targetName</a> : string option}
                         -&gt; MlLinear.nb_model -&gt; Xml.document
  val <a href="#val-tostring">toString</a> : Xml.document -&gt; string
  val <a href="#val-writefile">writeFile</a> : string * Xml.document -&gt; unit
end
</pre>

### <a name="val-pmmlnamespace"></a>`pmmlNamespace`

```sml
val pmmlNamespace : string
```

DMG PMML 4.4 XML namespace URI (`"http://www.dmg.org/PMML-4_4"`).

### <a name="val-pmmlversion"></a>`pmmlVersion`

```sml
val pmmlVersion : string
```

DMG PMML schema version string (`"4.4"`).

### <a name="val-exportlinearregression"></a>`exportLinearRegression`

```sml
val exportLinearRegression : {featureNames : string vector option, targetName : string option}
                             -> MlLinear.linear_reg_model -> Xml.document
```

`exportLinearRegression spec model` exports `model` as a DMG PMML 4.4 `RegressionModel` document.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on feature name length mismatch or non-finite parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportlinearregression.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-exportlinearregression.targetname"></a>`targetName` | `string option` |  |

### <a name="val-exportlogisticregression"></a>`exportLogisticRegression`

```sml
val exportLogisticRegression : {featureNames : string vector option, targetName : string option}
                               -> MlLinear.logistic_model -> Xml.document
```

`exportLogisticRegression spec model` exports binary or multiclass `model` as a PMML 4.4 `RegressionModel`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on feature name length mismatch or non-finite parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportlogisticregression.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-exportlogisticregression.targetname"></a>`targetName` | `string option` |  |

### <a name="val-exportdecisiontree"></a>`exportDecisionTree`

```sml
val exportDecisionTree : {featureNames : string vector option, targetName : string option}
                         -> MlTree.dt_classifier -> Xml.document
```

`exportDecisionTree spec model` exports `model` as a PMML 4.4 `TreeModel` document.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on feature name mismatch or tree depth exceeding `maxPmmlDepth`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportdecisiontree.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-exportdecisiontree.targetname"></a>`targetName` | `string option` |  |

### <a name="val-exportrandomforest"></a>`exportRandomForest`

```sml
val exportRandomForest : {featureNames : string vector option, targetName : string option}
                         -> MlTree.rf_classifier -> Xml.document
```

`exportRandomForest spec model` exports `model` as a PMML 4.4 `MiningModel` forest ensemble.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on feature name mismatch or tree depth exceeding `maxPmmlDepth`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportrandomforest.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-exportrandomforest.targetname"></a>`targetName` | `string option` |  |

### <a name="val-exportgbdt"></a>`exportGbdt`

```sml
val exportGbdt : {featureNames : string vector option, targetName : string option}
                 -> MlGbdt.classifier_model -> Xml.document
```

`exportGbdt spec model` exports `model` as a PMML 4.4 `MiningModel` gradient-boosted tree ensemble.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on feature name mismatch or tree depth exceeding `maxPmmlDepth`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportgbdt.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-exportgbdt.targetname"></a>`targetName` | `string option` |  |

### <a name="val-exportsvc"></a>`exportSvc`

```sml
val exportSvc : {featureNames : string vector option, targetName : string option}
                -> MlSvm.svc_model -> Xml.document
```

`exportSvc spec model` exports `model` as a PMML 4.4 `SupportVectorMachineModel` document.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on `PrecomputedKernel` or feature name mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportsvc.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-exportsvc.targetname"></a>`targetName` | `string option` |  |

### <a name="val-exportkmeans"></a>`exportKMeans`

```sml
val exportKMeans : {featureNames : string vector option}
                   -> MlCluster.kmeans_model -> Xml.document
```

`exportKMeans spec model` exports `model` as a PMML 4.4 `ClusteringModel` document.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on feature name mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportkmeans.featurenames"></a>`featureNames` | `string vector option` |  |

### <a name="val-exportnaivebayes"></a>`exportNaiveBayes`

```sml
val exportNaiveBayes : {featureNames : string vector option, targetName : string option}
                       -> MlLinear.nb_model -> Xml.document
```

`exportNaiveBayes spec model` exports `model` as a PMML 4.4 `NaiveBayesModel` document.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on feature name mismatch.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exportnaivebayes.featurenames"></a>`featureNames` | `string vector option` |  |
| <a name="fld-exportnaivebayes.targetname"></a>`targetName` | `string option` |  |

### <a name="val-tostring"></a>`toString`

```sml
val toString : Xml.document -> string
```

`toString doc` serializes a PMML 4.4 [`Xml.document`](../../xml/sig/XML.md#type-document) with an XML declaration.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * Xml.document -> unit
```

`writeFile (path, doc)` atomically writes PMML 4.4 XML document `doc` to `path`.

**Raises** [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

---

<sub>Generated by runedoc from lib/ml/io/ml\_pmml\_sig.sml; do not edit.</sub>
