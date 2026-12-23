# signature ML_LIBSVM

[Machine learning persistence and interchange](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_LIBSVM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/ml/io/ml\_libsvm\_sig.sml](../../../../lib/ml/io/ml_libsvm_sig.sml) |

## Synopsis

```sml
signature ML_LIBSVM
structure MlLibsvm :> ML_LIBSVM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlLibsvm`](../str/MlLibsvm.md) | Constant-memory streaming LIBSVM sparse dataset reader/writer and official `svm-train` `.model` text codec (`MlSvm.svc_model` and `MlSvm.svr_model`). | [lib/ml/io/ml\_libsvm.sml](../../../../lib/ml/io/ml_libsvm.sml) |

Constant-memory streaming LIBSVM sparse dataset reader/writer and official
`svm-train` `.model` text codec ([`MlSvm.svc_model`](../../ml/sig/ML_SVM.md#type-svc_model) and [`MlSvm.svr_model`](../../ml/sig/ML_SVM.md#type-svr_model)).

1-based strictly ascending positive feature indices in LIBSVM text files
translate to 0-based [`SparseLinAlg.csr_mat`](../../math/float/sig/SPARSE_LIN_ALG.md#type-csr_mat) column indices on read and back
to 1-based indices on write.

External equivalents: `LIBSVM` (`svm-train`/`svm-predict`), scikit-learn
sklearn.datasets.load\_svmlight\_file / dump\_svmlight\_file.

## Interface

<pre>
signature ML_LIBSVM =
sig
  val <a href="#val-readsparsesource">readSparseSource</a> : MlError.limits -&gt; ByteSource.source -&gt; {
    <a href="#fld-readsparsesource.x">x</a> : SparseLinAlg.csr_mat,
    <a href="#fld-readsparsesource.y">y</a> : Tensor.f64,
    <a href="#fld-readsparsesource.nfeatures">nFeatures</a> : int
  }
  val <a href="#val-readsparsefile">readSparseFile</a> : MlError.limits -&gt; string -&gt; {
    <a href="#fld-readsparsefile.x">x</a> : SparseLinAlg.csr_mat,
    <a href="#fld-readsparsefile.y">y</a> : Tensor.f64,
    <a href="#fld-readsparsefile.nfeatures">nFeatures</a> : int
  }
  val <a href="#val-writesparsefile">writeSparseFile</a> : string * {<a href="#fld-writesparsefile.x">x</a> : SparseLinAlg.csr_mat, <a href="#fld-writesparsefile.y">y</a> : Tensor.f64} -&gt; unit
  val <a href="#val-encodesvcmodel">encodeSvcModel</a> : MlSvm.svc_model -&gt; string
  val <a href="#val-decodesvcmodel">decodeSvcModel</a> : MlError.limits -&gt; string -&gt; MlSvm.svc_model
  val <a href="#val-encodesvrmodel">encodeSvrModel</a> : MlSvm.svr_model -&gt; string
  val <a href="#val-decodesvrmodel">decodeSvrModel</a> : MlError.limits -&gt; string -&gt; MlSvm.svr_model
  val <a href="#val-readsvcmodelfile">readSvcModelFile</a> : MlError.limits -&gt; string -&gt; MlSvm.svc_model
  val <a href="#val-writesvcmodelfile">writeSvcModelFile</a> : string * MlSvm.svc_model -&gt; unit
  val <a href="#val-readsvrmodelfile">readSvrModelFile</a> : MlError.limits -&gt; string -&gt; MlSvm.svr_model
  val <a href="#val-writesvrmodelfile">writeSvrModelFile</a> : string * MlSvm.svr_model -&gt; unit
end
</pre>

### <a name="val-readsparsesource"></a>`readSparseSource`

```sml
val readSparseSource : MlError.limits -> ByteSource.source -> {
  x : SparseLinAlg.csr_mat,
  y : Tensor.f64,
  nFeatures : int
}
```

`readSparseSource lim src` streams a LIBSVM sparse dataset from `src` in bounded memory.

Translates 1-based feature indices to 0-based [`SparseLinAlg.csr_mat`](../../math/float/sig/SPARSE_LIN_ALG.md#type-csr_mat)
columns while enforcing `lim` pre-allocation bounds (`maxBytes`,
`maxSamples`, `maxFeatures`).

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid syntax, non-positive or non-increasing indices, exceeded limits, or empty data, or [`IO.Io`](../../basis/sig/IO.md#exn-io) on read error.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readsparsesource.x"></a>`x` | `SparseLinAlg.csr_mat` |  |
| <a name="fld-readsparsesource.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-readsparsesource.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-readsparsefile"></a>`readSparseFile`

```sml
val readSparseFile : MlError.limits -> string -> {
  x : SparseLinAlg.csr_mat,
  y : Tensor.f64,
  nFeatures : int
}
```

`readSparseFile lim path` streams a LIBSVM sparse dataset from `path` under `lim`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid or oversized data, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readsparsefile.x"></a>`x` | `SparseLinAlg.csr_mat` |  |
| <a name="fld-readsparsefile.y"></a>`y` | `Tensor.f64` |  |
| <a name="fld-readsparsefile.nfeatures"></a>`nFeatures` | `int` |  |

### <a name="val-writesparsefile"></a>`writeSparseFile`

```sml
val writeSparseFile : string * {x : SparseLinAlg.csr_mat, y : Tensor.f64} -> unit
```

`writeSparseFile (path, {x, y})` atomically writes sparse matrix `x` and 1-D targets `y` in LIBSVM text format.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on shape mismatch, empty data, or non-finite values, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesparsefile.x"></a>`x` | `SparseLinAlg.csr_mat` |  |
| <a name="fld-writesparsefile.y"></a>`y` | `Tensor.f64` |  |

### <a name="val-encodesvcmodel"></a>`encodeSvcModel`

```sml
val encodeSvcModel : MlSvm.svc_model -> string
```

`encodeSvcModel model` serializes `model` in official LIBSVM `svm-train` `.model` text format.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) if `model` cannot be serialized.

### <a name="val-decodesvcmodel"></a>`decodeSvcModel`

```sml
val decodeSvcModel : MlError.limits -> string -> MlSvm.svc_model
```

`decodeSvcModel lim text` parses a LIBSVM `.model` string under `lim` and reconstructs [`MlSvm.svc_model`](../../ml/sig/ML_SVM.md#type-svc_model).

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on malformed header/SV lines, non-increasing indices, exceeded limits, or unsupported `svm_type`.

### <a name="val-encodesvrmodel"></a>`encodeSvrModel`

```sml
val encodeSvrModel : MlSvm.svr_model -> string
```

`encodeSvrModel model` serializes `model` in official LIBSVM `epsilon_svr` `.model` text format.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) if `model` cannot be serialized.

### <a name="val-decodesvrmodel"></a>`decodeSvrModel`

```sml
val decodeSvrModel : MlError.limits -> string -> MlSvm.svr_model
```

`decodeSvrModel lim text` parses a LIBSVM `epsilon_svr` `.model` string under `lim` and reconstructs [`MlSvm.svr_model`](../../ml/sig/ML_SVM.md#type-svr_model).

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on malformed header/SV lines, non-increasing indices, exceeded limits, or unsupported `svm_type`.

### <a name="val-readsvcmodelfile"></a>`readSvcModelFile`

```sml
val readSvcModelFile : MlError.limits -> string -> MlSvm.svc_model
```

`readSvcModelFile lim path` reads and decodes a LIBSVM SVC `.model` file from `path` under `lim`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid or oversized input, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writesvcmodelfile"></a>`writeSvcModelFile`

```sml
val writeSvcModelFile : string * MlSvm.svc_model -> unit
```

`writeSvcModelFile (path, model)` atomically encodes and writes `model` in LIBSVM `.model` format to `path`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

### <a name="val-readsvrmodelfile"></a>`readSvrModelFile`

```sml
val readSvrModelFile : MlError.limits -> string -> MlSvm.svr_model
```

`readSvrModelFile lim path` reads and decodes a LIBSVM SVR `.model` file from `path` under `lim`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on invalid or oversized input, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be opened.

### <a name="val-writesvrmodelfile"></a>`writeSvrModelFile`

```sml
val writeSvrModelFile : string * MlSvm.svr_model -> unit
```

`writeSvrModelFile (path, model)` atomically encodes and writes `model` in LIBSVM `.model` format to `path`.

**Raises** [`MlError.MlError`](../../ml/sig/ML_ERROR.md#exn-mlerror) on serialization failure, or [`IO.Io`](../../basis/sig/IO.md#exn-io) if `path` cannot be written.

---

<sub>Generated by runedoc from lib/ml/io/ml\_libsvm\_sig.sml; do not edit.</sub>
