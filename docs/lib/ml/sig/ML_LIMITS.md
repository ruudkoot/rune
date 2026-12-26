# signature ML_LIMITS

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_limits\_sig.sml](../../../../lib/ml/ml_limits_sig.sml) |

## Synopsis

```sml
signature ML_LIMITS
structure MlLimits :> ML_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlLimits`](../str/MlLimits.md) | Pre-allocation resource bounds shared across `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and `lib/ml/plot`. | [lib/ml/ml\_limits.sml](../../../../lib/ml/ml_limits.sml) |

Pre-allocation resource bounds shared across `lib/ml`, `lib/ml/io`,
`lib/ml/relation`, and `lib/ml/plot` to guard against oversized datasets,
deep trees, and serialization bombs.

**Equivalents** [`TensorLimits`](../../tensor/str/TensorLimits.md), [`StatsLimits`](../../stats-core/str/StatsLimits.md), and [`SparseLimits`](../../sparse/str/SparseLimits.md) resource
guards; scikit-learn / XGBoost allocation caps.

## Interface

<pre>
signature ML_LIMITS =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.maxsamples">maxSamples</a> : int,
    <a href="#fld-t.maxfeatures">maxFeatures</a> : int,
    <a href="#fld-t.maxclasses">maxClasses</a> : int,
    <a href="#fld-t.maxtrees">maxTrees</a> : int,
    <a href="#fld-t.maxtreedepth">maxTreeDepth</a> : int,
    <a href="#fld-t.maxnodes">maxNodes</a> : int,
    <a href="#fld-t.maxsupportvectors">maxSupportVectors</a> : int,
    <a href="#fld-t.maxbins">maxBins</a> : int,
    <a href="#fld-t.maxclusters">maxClusters</a> : int,
    <a href="#fld-t.maxcomponents">maxComponents</a> : int,
    <a href="#fld-t.maxiter">maxIter</a> : int,
    <a href="#fld-t.maxbytes">maxBytes</a> : IntInf.int,
    <a href="#fld-t.maxjsondepth">maxJsonDepth</a> : int,
    <a href="#fld-t.maxpmmldepth">maxPmmlDepth</a> : int
  }
  type <a href="#type-limits">limits</a> = t
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict">strict</a> : t
  val <a href="#val-unlimited">unlimited</a> : t
  val <a href="#val-validate">validate</a> : t -&gt; unit
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t = {
  maxSamples : int,
  maxFeatures : int,
  maxClasses : int,
  maxTrees : int,
  maxTreeDepth : int,
  maxNodes : int,
  maxSupportVectors : int,
  maxBins : int,
  maxClusters : int,
  maxComponents : int,
  maxIter : int,
  maxBytes : IntInf.int,
  maxJsonDepth : int,
  maxPmmlDepth : int
}
```

Resource ceilings protecting ML estimators and codecs against adversarial inputs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.maxsamples"></a>`maxSamples` | `int` | Maximum number of training or inference samples. |
| <a name="fld-t.maxfeatures"></a>`maxFeatures` | `int` | Maximum number of input or expanded features. |
| <a name="fld-t.maxclasses"></a>`maxClasses` | `int` | Maximum number of distinct classification labels. |
| <a name="fld-t.maxtrees"></a>`maxTrees` | `int` | Maximum number of trees in an ensemble. |
| <a name="fld-t.maxtreedepth"></a>`maxTreeDepth` | `int` | Maximum allowed decision/GBDT tree depth. |
| <a name="fld-t.maxnodes"></a>`maxNodes` | `int` | Maximum number of nodes across decoded trees. |
| <a name="fld-t.maxsupportvectors"></a>`maxSupportVectors` | `int` | Maximum number of support vectors in an SVM model. |
| <a name="fld-t.maxbins"></a>`maxBins` | `int` | Maximum histogram bin count for GBDT / discretizers. |
| <a name="fld-t.maxclusters"></a>`maxClusters` | `int` | Maximum clusters or mixture components. |
| <a name="fld-t.maxcomponents"></a>`maxComponents` | `int` | Maximum dimensionality-reduction or latent components. |
| <a name="fld-t.maxiter"></a>`maxIter` | `int` | Maximum solver or EM iterations. |
| <a name="fld-t.maxbytes"></a>`maxBytes` | `IntInf.int` | Maximum serialized `.rml`, JSON, or LIBSVM payload byte size. |
| <a name="fld-t.maxjsondepth"></a>`maxJsonDepth` | `int` | Maximum nested JSON depth for model codecs. |
| <a name="fld-t.maxpmmldepth"></a>`maxPmmlDepth` | `int` | Maximum XML tree depth for PMML export. |

### <a name="type-limits"></a>`limits`

```sml
type limits = t
```

Backwards-compatible alias for [`t`](#type-t).

### <a name="val-default"></a>`default`

```sml
val default : t
```

Default resource bounds rejecting adversarial bombs while allowing large datasets.

### <a name="val-strict"></a>`strict`

```sml
val strict : t
```

Tight resource limits proven safe inside a 16 MiB fixed-heap VM.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : t
```

Generous positive resource bounds for trusted large-scale ML workloads.

### <a name="val-validate"></a>`validate`

```sml
val validate : t -> unit
```

`validate lim` checks that every cap in `lim` is strictly positive (`> 0`).

**Raises** [`MlError.Error`](../sig/ML_ERROR.md#exn-error) with [`MlError.InvalidConfig`](../sig/ML_ERROR.md#con-invalidconfig) if any cap is `<= 0`.

**Example** `(validate default; true)`

## See also

[`ML_ERROR`](../sig/ML_ERROR.md)

---

<sub>Generated by runedoc from lib/ml/ml\_limits\_sig.sml; do not edit.</sub>
