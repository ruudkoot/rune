# signature ML_MATRIX

[Classical machine learning](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ML_MATRIX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/ml/ml\_matrix\_sig.sml](../../../../lib/ml/ml_matrix_sig.sml) |

## Synopsis

```sml
signature ML_MATRIX
structure MlMatrix :> ML_MATRIX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MlMatrix`](../str/MlMatrix.md) | Design matrix abstraction (`Tensor.f64` dense or `SparseLinAlg.csr_mat` sparse), dataset/label/target/weight validators, and row indexing utilities. | [lib/ml/ml\_matrix.sml](../../../../lib/ml/ml_matrix.sml) |

Design matrix abstraction ([`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) dense or [`SparseLinAlg.csr_mat`](../../math/float/sig/SPARSE_LIN_ALG.md#type-csr_mat)
sparse), dataset/label/target/weight validators, and row indexing utilities.

## Interface

<pre>
signature ML_MATRIX =
sig
  datatype <a href="#type-design">design</a> =
      <a href="#con-dense">Dense</a> of Tensor.f64
    | <a href="#con-sparse">Sparse</a> of SparseLinAlg.csr_mat
  val <a href="#val-nsamples">nSamples</a> : design -&gt; int
  val <a href="#val-nfeatures">nFeatures</a> : design -&gt; int
  val <a href="#val-todense">toDense</a> : design -&gt; Tensor.f64
  val <a href="#val-validatedense2d">validateDense2d</a> : {<a href="#fld-validatedense2d.allownan">allowNaN</a> : bool} -&gt; Tensor.f64 -&gt; int * int
  val <a href="#val-validatesparse">validateSparse</a> : SparseLinAlg.csr_mat -&gt; int * int
  val <a href="#val-validatelabels">validateLabels</a> : int * Tensor.i64 -&gt; {<a href="#fld-validatelabels.classes">classes</a> : Tensor.i64, <a href="#fld-validatelabels.counts">counts</a> : Tensor.i64}
  val <a href="#val-validatetarget1d">validateTarget1d</a> : int * Tensor.f64 -&gt; unit
  val <a href="#val-validatetarget2d">validateTarget2d</a> : int * Tensor.f64 -&gt; int
  val <a href="#val-validateweights">validateWeights</a> : int * Tensor.f64 option -&gt; Tensor.f64
  val <a href="#val-takerows">takeRows</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64
  val <a href="#val-takerowsdesign">takeRowsDesign</a> : design * Tensor.i64 -&gt; design
  val <a href="#val-takelabels">takeLabels</a> : Tensor.i64 * Tensor.i64 -&gt; Tensor.i64
  val <a href="#val-taketargets">takeTargets</a> : Tensor.f64 * Tensor.i64 -&gt; Tensor.f64
end
</pre>

### <a name="type-design"></a>`design`

```sml
datatype design =
    Dense of Tensor.f64
  | Sparse of SparseLinAlg.csr_mat
```

Unified feature design matrix accepting dense tensors or sparse CSR matrices.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dense"></a>`Dense` | `Tensor.f64` | Dense `[nSamples, nFeatures]` `Tensor.f64` matrix. |
| <a name="con-sparse"></a>`Sparse` | `SparseLinAlg.csr_mat` | Sparse `[nSamples, nFeatures]` CSR matrix. |

### <a name="val-nsamples"></a>`nSamples`

```sml
val nSamples : design -> int
```

`nSamples d` returns the sample count (row count) of design matrix `d`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if dense `d` is not rank-2.

### <a name="val-nfeatures"></a>`nFeatures`

```sml
val nFeatures : design -> int
```

`nFeatures d` returns the feature count (column count) of design matrix `d`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if dense `d` is not rank-2.

### <a name="val-todense"></a>`toDense`

```sml
val toDense : design -> Tensor.f64
```

`toDense d` returns `d` as a contiguous `[nSamples, nFeatures]` [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) if dense `d` is not rank-2 or sparse `d` exceeds limits.

### <a name="val-validatedense2d"></a>`validateDense2d`

```sml
val validateDense2d : {allowNaN : bool} -> Tensor.f64 -> int * int
```

`validateDense2d {allowNaN} x` verifies `x` is non-empty 2-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64), within resource limits, and finite (allowing `NaN` only if `allowNaN`).

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch`, `EmptyData`, `LimitExceeded`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatedense2d.allownan"></a>`allowNaN` | `bool` |  |

### <a name="val-validatesparse"></a>`validateSparse`

```sml
val validateSparse : SparseLinAlg.csr_mat -> int * int
```

`validateSparse a` verifies `a` is non-empty, within resource limits, and has finite entries.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`EmptyData`, `LimitExceeded`, or `NonFiniteInput`).

### <a name="val-validatelabels"></a>`validateLabels`

```sml
val validateLabels : int * Tensor.i64 -> {classes : Tensor.i64, counts : Tensor.i64}
```

`validateLabels (n, y)` verifies `y` is 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) of length `n > 0` and returns sorted unique `classes` and `counts`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch`, `EmptyData`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatelabels.classes"></a>`classes` | `Tensor.i64` |  |
| <a name="fld-validatelabels.counts"></a>`counts` | `Tensor.i64` |  |

### <a name="val-validatetarget1d"></a>`validateTarget1d`

```sml
val validateTarget1d : int * Tensor.f64 -> unit
```

`validateTarget1d (n, y)` verifies `y` is finite 1-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) of length `n > 0`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch`, `EmptyData`, or `NonFiniteInput`).

### <a name="val-validatetarget2d"></a>`validateTarget2d`

```sml
val validateTarget2d : int * Tensor.f64 -> int
```

`validateTarget2d (n, y)` verifies `y` is finite 2-D `[n, t]` [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) with `n > 0`, `t > 0`, returning `t`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch`, `EmptyData`, `LimitExceeded`, or `NonFiniteInput`).

### <a name="val-validateweights"></a>`validateWeights`

```sml
val validateWeights : int * Tensor.f64 option -> Tensor.f64
```

`validateWeights (n, wOpt)` validates optional 1-D non-negative finite weights of length `n` with positive sum, defaulting to ones.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`EmptyData`, `ShapeMismatch`, `NonFiniteInput`, or `InvalidInput`).

### <a name="val-takerows"></a>`takeRows`

```sml
val takeRows : Tensor.f64 * Tensor.i64 -> Tensor.f64
```

`takeRows (x, idx)` gathers rows of 2-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) `x` at 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) indices `idx`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch` or `InvalidInput`).

### <a name="val-takerowsdesign"></a>`takeRowsDesign`

```sml
val takeRowsDesign : design * Tensor.i64 -> design
```

`takeRowsDesign (d, idx)` gathers rows of design matrix `d` at 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) indices `idx`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch` or `InvalidInput`).

### <a name="val-takelabels"></a>`takeLabels`

```sml
val takeLabels : Tensor.i64 * Tensor.i64 -> Tensor.i64
```

`takeLabels (y, idx)` gathers elements of 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) `y` at 1-D [`Tensor.i64`](../../tensor/sig/TENSOR.md#type-i64) indices `idx`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch` or `InvalidInput`).

### <a name="val-taketargets"></a>`takeTargets`

```sml
val takeTargets : Tensor.f64 * Tensor.i64 -> Tensor.f64
```

`takeTargets (y, idx)` gathers elements or rows along axis 0 of 1-D or 2-D [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) `y` at `idx`.

**Raises** [`MlError.MlError`](../sig/ML_ERROR.md#exn-mlerror) (`ShapeMismatch` or `InvalidInput`).

---

<sub>Generated by runedoc from lib/ml/ml\_matrix\_sig.sml; do not edit.</sub>
