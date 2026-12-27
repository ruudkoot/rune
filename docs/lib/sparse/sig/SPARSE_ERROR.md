# signature SPARSE_ERROR

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SPARSE_ERROR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_error\_sig.sml](../../../../lib/sparse/sparse_error_sig.sml) |

## Synopsis

```sml
signature SPARSE_ERROR
structure SparseError :> SPARSE_ERROR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseError`](../str/SparseError.md) | Structured diagnostic error codes and exception shared across `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`. | [lib/sparse/sparse\_error.sml](../../../../lib/sparse/sparse_error.sml) |

Structured diagnostic error codes and exception shared across
`lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

**Equivalents** SciPy `scipy.sparse` exceptions (`SparseEfficiencyWarning`,
`LinAlgError`, `ValueError`); SuiteSparse status codes; [`TensorError`](../../tensor/str/TensorError.md).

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
  exception <a href="#exn-error">Error</a> of info
  exception <a href="#exn-sparseerror">SparseError</a> of info
  val <a href="#val-codetostring">codeToString</a> : error_code -&gt; string
  val <a href="#val-format">format</a> : info -&gt; string
  val <a href="#val-fail">fail</a> : error_code * string -&gt; 'a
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

Structured error payload carried by [`Error`](#exn-error) and [`SparseError`](#exn-sparseerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-info.code"></a>`code` | `error_code` |  |
| <a name="fld-info.message"></a>`message` | `string` |  |

### <a name="exn-error"></a>`Error`

```sml
exception Error of info
```

Uniform exception raised on all sparse domain, dimension, format, limit, and solver errors.

### <a name="exn-sparseerror"></a>`SparseError`

```sml
exception SparseError of info
```

Backwards-compatible alias for [`Error`](#exn-error).

### <a name="val-codetostring"></a>`codeToString`

```sml
val codeToString : error_code -> string
```

`codeToString c` returns the canonical human-readable name of error code `c`.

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

<sub>Generated by runedoc from lib/sparse/sparse\_error\_sig.sml; do not edit.</sub>
