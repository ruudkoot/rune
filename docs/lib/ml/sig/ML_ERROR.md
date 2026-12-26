# signature ML_ERROR

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_error\_sig.sml](../../../../lib/ml/ml_error_sig.sml) |

## Synopsis

```sml
signature ML_ERROR
structure MlError :> ML_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlError`](../str/MlError.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and `lib/ml/plot`. | [lib/ml/ml\_error.sml](../../../../lib/ml/ml_error.sml) |

Structured diagnostic error codes, exception, and pre-allocation resource
limits shared across `lib/ml`, `lib/ml/io`, `lib/ml/relation`, and
`lib/ml/plot`.

**Equivalents** scikit-learn `exceptions`; [`StatsError`](../../stats-core/str/StatsError.md) and [`TensorError`](../../tensor/str/TensorError.md).

## Interface

<pre>
signature ML_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidconfig">InvalidConfig</a>
    | <a href="#con-invalidinput">InvalidInput</a>
    | <a href="#con-shapemismatch">ShapeMismatch</a>
    | <a href="#con-nonfiniteinput">NonFiniteInput</a>
    | <a href="#con-emptydata">EmptyData</a>
    | <a href="#con-notfitted">NotFitted</a>
    | <a href="#con-invalidlabel">InvalidLabel</a>
    | <a href="#con-convergencefailure">ConvergenceFailure</a>
    | <a href="#con-singularcovariance">SingularCovariance</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-invalidformat">InvalidFormat</a>
    | <a href="#con-unsupportedoperation">UnsupportedOperation</a>
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-error">Error</a> of info
  exception <a href="#exn-mlerror">MlError</a> of info
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxsamples">maxSamples</a> : int,
    <a href="#fld-limits.maxfeatures">maxFeatures</a> : int,
    <a href="#fld-limits.maxclasses">maxClasses</a> : int,
    <a href="#fld-limits.maxtrees">maxTrees</a> : int,
    <a href="#fld-limits.maxtreedepth">maxTreeDepth</a> : int,
    <a href="#fld-limits.maxnodes">maxNodes</a> : int,
    <a href="#fld-limits.maxsupportvectors">maxSupportVectors</a> : int,
    <a href="#fld-limits.maxbins">maxBins</a> : int,
    <a href="#fld-limits.maxclusters">maxClusters</a> : int,
    <a href="#fld-limits.maxcomponents">maxComponents</a> : int,
    <a href="#fld-limits.maxiter">maxIter</a> : int,
    <a href="#fld-limits.maxbytes">maxBytes</a> : IntInf.int,
    <a href="#fld-limits.maxjsondepth">maxJsonDepth</a> : int,
    <a href="#fld-limits.maxpmmldepth">maxPmmlDepth</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidConfig
  | InvalidInput
  | ShapeMismatch
  | NonFiniteInput
  | EmptyData
  | NotFitted
  | InvalidLabel
  | ConvergenceFailure
  | SingularCovariance
  | LimitExceeded
  | InvalidFormat
  | UnsupportedOperation
```

Diagnostic error classification for machine learning operations and codecs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidconfig"></a>`InvalidConfig` |  | Hyperparameter or configuration record is invalid. |
| <a name="con-invalidinput"></a>`InvalidInput` |  | Input array, argument, or parameter value is invalid. |
| <a name="con-shapemismatch"></a>`ShapeMismatch` |  | Sample count, feature count, or tensor shape mismatch. |
| <a name="con-nonfiniteinput"></a>`NonFiniteInput` |  | Input contains `NaN` or `Inf` where finite values are required. |
| <a name="con-emptydata"></a>`EmptyData` |  | Input dataset, target, or split is empty. |
| <a name="con-notfitted"></a>`NotFitted` |  | Estimator or transformer used before fitting. |
| <a name="con-invalidlabel"></a>`InvalidLabel` |  | Class labels are invalid, insufficient, or mismatch fitted classes. |
| <a name="con-convergencefailure"></a>`ConvergenceFailure` |  | Iterative solver failed to converge within `maxIter`. |
| <a name="con-singularcovariance"></a>`SingularCovariance` |  | Covariance or kernel matrix is singular or not positive definite. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation size, depth, iteration, or byte limit exceeded. |
| <a name="con-invalidformat"></a>`InvalidFormat` |  | Corrupted or unsupported serialized model or dataset payload. |
| <a name="con-unsupportedoperation"></a>`UnsupportedOperation` |  | Requested operation is not supported for this model or mode. |

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, message : string}
```

Structured error payload carried by [`Error`](#exn-error) and [`MlError`](#exn-mlerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform exception raised on all machine learning domain, shape, convergence, and limit errors.

### <a name="exn-mlerror"></a>`MlError`

```sml
exception MlError of info
```

Backwards-compatible alias for [`Error`](#exn-error).

### <a name="type-limits"></a>`limits`

```sml
type limits = {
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

Pre-allocation resource bounds protecting against oversized payloads and bombs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxsamples"></a>`maxSamples` | `int` |  |
| <a name="fld-limits.maxfeatures"></a>`maxFeatures` | `int` |  |
| <a name="fld-limits.maxclasses"></a>`maxClasses` | `int` |  |
| <a name="fld-limits.maxtrees"></a>`maxTrees` | `int` |  |
| <a name="fld-limits.maxtreedepth"></a>`maxTreeDepth` | `int` |  |
| <a name="fld-limits.maxnodes"></a>`maxNodes` | `int` |  |
| <a name="fld-limits.maxsupportvectors"></a>`maxSupportVectors` | `int` |  |
| <a name="fld-limits.maxbins"></a>`maxBins` | `int` |  |
| <a name="fld-limits.maxclusters"></a>`maxClusters` | `int` |  |
| <a name="fld-limits.maxcomponents"></a>`maxComponents` | `int` |  |
| <a name="fld-limits.maxiter"></a>`maxIter` | `int` |  |
| <a name="fld-limits.maxbytes"></a>`maxBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxjsondepth"></a>`maxJsonDepth` | `int` |  |
| <a name="fld-limits.maxpmmldepth"></a>`maxPmmlDepth` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds rejecting adversarial bombs while allowing large datasets.

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString code` returns the canonical human-readable name of `code`.

### <a name="val-format"></a>`format`

```sml
val format : info -> string
```

`format info` formats `info` as `"[<codeToString>] <message>"`.

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code * string -> 'a
```

`fail (code, msg)` raises `Error {code = code, message = msg}`.

**Raises** [`Error`](#exn-error) unconditionally.

---

<sub>Generated by runedoc from lib/ml/ml\_error\_sig.sml; do not edit.</sub>
