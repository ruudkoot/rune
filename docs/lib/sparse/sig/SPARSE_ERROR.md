# signature SPARSE_ERROR

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_error\_sig.sml](../../../../lib/sparse/sparse_error_sig.sml) |

## Synopsis

```sml
signature SPARSE_ERROR
structure SparseError :> SPARSE_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseError`](../str/SparseError.md) | Structured diagnostic error codes, exception, and pre-allocation resource limits shared across `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`. | [lib/sparse/sparse\_error.sml](../../../../lib/sparse/sparse_error.sml) |

Structured diagnostic error codes, exception, and pre-allocation resource
limits shared across `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

## Interface

<pre>
signature SPARSE_ERROR =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-dimensionmismatch">DimensionMismatch</a>
    | <a href="#con-indexoutofbounds">IndexOutOfBounds</a>
    | <a href="#con-invalidformat">InvalidFormat</a>
    | <a href="#con-invaliddtype">InvalidDtype</a>
    | <a href="#con-invalidoption">InvalidOption</a>
    | <a href="#con-nonfiniteinput">NonFiniteInput</a>
    | <a href="#con-singularmatrix">SingularMatrix</a>
    | <a href="#con-notpositivedefinite">NotPositiveDefinite</a>
    | <a href="#con-notsymmetric">NotSymmetric</a>
    | <a href="#con-nothermitian">NotHermitian</a>
    | <a href="#con-notsquare">NotSquare</a>
    | <a href="#con-breakdown">Breakdown</a>
    | <a href="#con-convergencefailure">ConvergenceFailure</a>
    | <a href="#con-patternmismatch">PatternMismatch</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-filllimitexceeded">FillLimitExceeded</a>
    | <a href="#con-unsupportedoperation">UnsupportedOperation</a>
  type <a href="#type-info">info</a> = {<a href="#fld-info.code">code</a> : error_code, <a href="#fld-info.message">message</a> : string}
  exception <a href="#exn-sparseerror">SparseError</a> of {<a href="#fld-sparseerror.code">code</a> : error_code, <a href="#fld-sparseerror.message">message</a> : string}
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxdim">maxDim</a> : int,
    <a href="#fld-limits.maxnnz">maxNnz</a> : int,
    <a href="#fld-limits.maxfactornnz">maxFactorNnz</a> : int,
    <a href="#fld-limits.maxdensebytes">maxDenseBytes</a> : IntInf.int,
    <a href="#fld-limits.maxformatbytes">maxFormatBytes</a> : IntInf.int,
    <a href="#fld-limits.maxtensorrank">maxTensorRank</a> : int,
    <a href="#fld-limits.maxblocksize">maxBlockSize</a> : int
  }
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-strictlimits">strictLimits</a> : limits
  val <a href="#val-codename">codeName</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : {<a href="#fld-format.code">code</a> : error_code, <a href="#fld-format.message">message</a> : string} -&gt; string
  val <a href="#val-fail">fail</a> : error_code -&gt; string -&gt; 'a
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    DimensionMismatch
  | IndexOutOfBounds
  | InvalidFormat
  | InvalidDtype
  | InvalidOption
  | NonFiniteInput
  | SingularMatrix
  | NotPositiveDefinite
  | NotSymmetric
  | NotHermitian
  | NotSquare
  | Breakdown
  | ConvergenceFailure
  | PatternMismatch
  | LimitExceeded
  | FillLimitExceeded
  | UnsupportedOperation
```

Diagnostic error classification for sparse operations, solvers, and codecs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dimensionmismatch"></a>`DimensionMismatch` |  | Matrix or vector dimensions are incompatible for the operation. |
| <a name="con-indexoutofbounds"></a>`IndexOutOfBounds` |  | Row, column, coordinate, or permutation index is out of bounds. |
| <a name="con-invalidformat"></a>`InvalidFormat` |  | Malformed sparse layout, invalid pointer array, or mismatched format. |
| <a name="con-invaliddtype"></a>`InvalidDtype` |  | Unsupported or mismatched scalar dtype witness for the operation. |
| <a name="con-invalidoption"></a>`InvalidOption` |  | Invalid solver tolerance, block size, iteration count, or parameter. |
| <a name="con-nonfiniteinput"></a>`NonFiniteInput` |  | Input matrix, vector, or tolerance contains `NaN` or `+/-Inf`. |
| <a name="con-singularmatrix"></a>`SingularMatrix` |  | Matrix is structurally or numerically singular or rank-deficient. |
| <a name="con-notpositivedefinite"></a>`NotPositiveDefinite` |  | Matrix failed Cholesky positive-definiteness check. |
| <a name="con-notsymmetric"></a>`NotSymmetric` |  | Matrix failed symmetry check where symmetry is required. |
| <a name="con-nothermitian"></a>`NotHermitian` |  | Matrix failed Hermitian check where Hermitian symmetry is required. |
| <a name="con-notsquare"></a>`NotSquare` |  | Operation requires a square matrix. |
| <a name="con-breakdown"></a>`Breakdown` |  | Iterative solver or factorization encountered a numerical breakdown. |
| <a name="con-convergencefailure"></a>`ConvergenceFailure` |  | Iterative solver or eigensolver failed to converge within iteration limit. |
| <a name="con-patternmismatch"></a>`PatternMismatch` |  | Numeric refactorization input does not match symbolic sparsity pattern. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Pre-allocation dimension, nnz, byte, block, or rank resource limit exceeded. |
| <a name="con-filllimitexceeded"></a>`FillLimitExceeded` |  | Symbolic or numeric factorization fill-in exceeded `maxFactorNnz`. |
| <a name="con-unsupportedoperation"></a>`UnsupportedOperation` |  | Operation is not supported for the given combination of arguments. |

### <a name="type-info"></a>`info`

```sml
type info = {code : error_code, message : string}
```

Structured error payload carried by [`SparseError`](#exn-sparseerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-sparseerror"></a>`SparseError`

```sml
exception SparseError of {code : error_code, message : string}
```

Exception raised on all sparse domain, dimension, format, limit, and solver errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sparseerror.code"></a>`code` | `error_code` |  |
| <a name="fld-sparseerror.message"></a>`message` | `string` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxDim : int,
  maxNnz : int,
  maxFactorNnz : int,
  maxDenseBytes : IntInf.int,
  maxFormatBytes : IntInf.int,
  maxTensorRank : int,
  maxBlockSize : int
}
```

Pre-allocation and factorization resource bounds guarding against adversarial inputs and runaway fill.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxdim"></a>`maxDim` | `int` | Maximum allowed matrix or tensor dimension extent. |
| <a name="fld-limits.maxnnz"></a>`maxNnz` | `int` | Maximum allowed stored non-zeros in a sparse matrix or tensor. |
| <a name="fld-limits.maxfactornnz"></a>`maxFactorNnz` | `int` | Maximum allowed non-zeros in a direct factorization. |
| <a name="fld-limits.maxdensebytes"></a>`maxDenseBytes` | `IntInf.int` | Maximum dense materialization byte count. |
| <a name="fld-limits.maxformatbytes"></a>`maxFormatBytes` | `IntInf.int` | Maximum decompressed or parsed file payload byte count. |
| <a name="fld-limits.maxtensorrank"></a>`maxTensorRank` | `int` | Maximum allowed sparse tensor rank. |
| <a name="fld-limits.maxblocksize"></a>`maxBlockSize` | `int` | Maximum allowed BSR/BSC block dimension. |

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource bounds allowing large scientific problems while rejecting shape/fill bombs.

### <a name="val-strictlimits"></a>`strictLimits`

```sml
val strictLimits : limits
```

Conservative resource bounds suitable for untrusted file ingestion under tight memory limits.

### <a name="val-codename"></a>`codeName`

```sml
val codeName : error_code -> string
```

`codeName c` returns the canonical human-readable name of error code `c`.

### <a name="val-format"></a>`format`

```sml
val format : {code : error_code, message : string} -> string
```

`format info` formats `info` as `"[<codeName>] <message>"`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format.code"></a>`code` | `error_code` |  |
| <a name="fld-format.message"></a>`message` | `string` |  |

### <a name="val-fail"></a>`fail`

```sml
val fail : error_code -> string -> 'a
```

`fail code msg` raises `SparseError {code = code, message = msg}`.

**Raises** [`SparseError`](#exn-sparseerror) unconditionally.

---

<sub>Generated by runedoc from lib/sparse/sparse\_error\_sig.sml; do not edit.</sub>
