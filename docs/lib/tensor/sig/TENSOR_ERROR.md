# signature TENSOR_ERROR

[N-dimensional tensors, BLAS/LAPACK, einsum, and continuous optimization](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **TENSOR_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/tensor/tensor\_error\_sig.sml](../../../../lib/tensor/tensor_error_sig.sml) |

## Synopsis

```sml
signature TENSOR_ERROR
structure TensorError :> TENSOR_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorError`](../str/TensorError.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/tensor` and `lib/tensor/io`. | [lib/tensor/tensor\_error.sml](../../../../lib/tensor/tensor_error.sml) |

Structured diagnostic error codes, exception, and pre-allocation resource
limits shared across `lib/tensor` and `lib/tensor/io`.

**Equivalents** NumPy / PyTorch tensor exception diagnostics (`ValueError`,
`RuntimeError`, `LinAlgError`); `SparseError` and `StatsError`.

## Interface

<pre>
signature TENSOR_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidshape">InvalidShape</a>
    | <a href="#con-invalidstride">InvalidStride</a>
    | <a href="#con-invalidaxis">InvalidAxis</a>
    | <a href="#con-shapemismatch">ShapeMismatch</a>
    | <a href="#con-broadcasterror">BroadcastError</a>
    | <a href="#con-dtypemismatch">DtypeMismatch</a>
    | <a href="#con-unsupporteddtype">UnsupportedDtype</a>
    | <a href="#con-outofbounds">OutOfBounds</a>
    | <a href="#con-noncontiguous">NonContiguous</a>
    | <a href="#con-nonfiniteinput">NonFiniteInput</a>
    | <a href="#con-singularmatrix">SingularMatrix</a>
    | <a href="#con-notpositivedefinite">NotPositiveDefinite</a>
    | <a href="#con-notsymmetric">NotSymmetric</a>
    | <a href="#con-convergencefailure">ConvergenceFailure</a>
    | <a href="#con-invalideinsum">InvalidEinsum</a>
    | <a href="#con-invalidformat">InvalidFormat</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-backendfailure">BackendFailure</a>
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-error">Error</a> of info
  exception <a href="#exn-tensorerror">TensorError</a> of info
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxrank">maxRank</a> : int,
    <a href="#fld-limits.maxelements">maxElements</a> : IntInf.int,
    <a href="#fld-limits.maxbytes">maxBytes</a> : IntInf.int,
    <a href="#fld-limits.maxheaderbytes">maxHeaderBytes</a> : int,
    <a href="#fld-limits.maxentries">maxEntries</a> : int,
    <a href="#fld-limits.maxeinsumoperands">maxEinsumOperands</a> : int,
    <a href="#fld-limits.maxlapackiter">maxLapackIter</a> : int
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
    InvalidShape
  | InvalidStride
  | InvalidAxis
  | ShapeMismatch
  | BroadcastError
  | DtypeMismatch
  | UnsupportedDtype
  | OutOfBounds
  | NonContiguous
  | NonFiniteInput
  | SingularMatrix
  | NotPositiveDefinite
  | NotSymmetric
  | ConvergenceFailure
  | InvalidEinsum
  | InvalidFormat
  | LimitExceeded
  | BackendFailure
```

Diagnostic error classification for tensor operations and codecs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidshape"></a>`InvalidShape` |  | Negative dimension, excess rank, or invalid shape specification. |
| <a name="con-invalidstride"></a>`InvalidStride` |  | Zero step, negative/overflowing stride, or invalid strided view. |
| <a name="con-invalidaxis"></a>`InvalidAxis` |  | Axis index out of range or duplicate axis in permutation/reduction. |
| <a name="con-shapemismatch"></a>`ShapeMismatch` |  | Operand shapes are incompatible for an operation. |
| <a name="con-broadcasterror"></a>`BroadcastError` |  | Operand shapes cannot be broadcast together under NumPy rules. |
| <a name="con-dtypemismatch"></a>`DtypeMismatch` |  | Element witnesses or runtime dtypes do not match. |
| <a name="con-unsupporteddtype"></a>`UnsupportedDtype` |  | Operation does not support the given dtype. |
| <a name="con-outofbounds"></a>`OutOfBounds` |  | Tensor index or slice coordinate is out of bounds. |
| <a name="con-noncontiguous"></a>`NonContiguous` |  | Operation requires a contiguous tensor layout. |
| <a name="con-nonfiniteinput"></a>`NonFiniteInput` |  | Matrix or array contains `NaN` or `Inf` where finite input is required. |
| <a name="con-singularmatrix"></a>`SingularMatrix` |  | Matrix is singular or rank-deficient. |
| <a name="con-notpositivedefinite"></a>`NotPositiveDefinite` |  | Matrix failed Cholesky positive-definiteness check. |
| <a name="con-notsymmetric"></a>`NotSymmetric` |  | Matrix failed symmetry or Hermitian check. |
| <a name="con-convergencefailure"></a>`ConvergenceFailure` |  | Iterative solver or eigensolver failed to converge within `maxLapackIter`. |
| <a name="con-invalideinsum"></a>`InvalidEinsum` |  | Malformed Einstein summation subscript expression or mismatched operands. |
| <a name="con-invalidformat"></a>`InvalidFormat` |  | Corrupted or unsupported `.npy`, `.npz`, or `.safetensors` payload. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation size, rank, header, or operand resource limit exceeded. |
| <a name="con-backendfailure"></a>`BackendFailure` |  | Pluggable native BLAS/LAPACK backend reported a failure. |

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, message : string}
```

Structured error payload carried by [`Error`](#exn-error) and [`TensorError`](#exn-tensorerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform exception raised on all tensor domain, shape, dtype, format, and limit errors.

### <a name="exn-tensorerror"></a>`TensorError`

```sml
exception TensorError of info
```

Backwards-compatible alias for [`Error`](#exn-error).

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxRank : int,
  maxElements : IntInf.int,
  maxBytes : IntInf.int,
  maxHeaderBytes : int,
  maxEntries : int,
  maxEinsumOperands : int,
  maxLapackIter : int
}
```

Pre-allocation resource bounds for untrusted `.npy`/`.npz`/`.safetensors`
and `asStrided` / `einsum` operations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxrank"></a>`maxRank` | `int` |  |
| <a name="fld-limits.maxelements"></a>`maxElements` | `IntInf.int` |  |
| <a name="fld-limits.maxbytes"></a>`maxBytes` | `IntInf.int` |  |
| <a name="fld-limits.maxheaderbytes"></a>`maxHeaderBytes` | `int` |  |
| <a name="fld-limits.maxentries"></a>`maxEntries` | `int` |  |
| <a name="fld-limits.maxeinsumoperands"></a>`maxEinsumOperands` | `int` |  |
| <a name="fld-limits.maxlapackiter"></a>`maxLapackIter` | `int` |  |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds rejecting shape-overflow bombs while allowing large arrays.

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

`fail (code, msg)` raises `TensorError {code = code, message = msg}`.

**Raises** [`TensorError`](#exn-tensorerror) unconditionally.

---

<sub>Generated by runedoc from lib/tensor/tensor\_error\_sig.sml; do not edit.</sub>
