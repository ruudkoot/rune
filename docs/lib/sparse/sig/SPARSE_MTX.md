# signature SPARSE_MTX

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_MTX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_mtx\_sig.sml](../../../../lib/sparse/sparse_mtx_sig.sml) |

## Synopsis

```sml
signature SPARSE_MTX
structure SparseMtx :> SPARSE_MTX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseMtx`](../str/SparseMtx.md) | Streaming NIST Matrix Market (`.mtx`) reader and writer with O(1) header inspection, pre-allocation resource limits (`maxFormatBytes`, `maxDim`, `maxNnz`, `maxDenseBytes`), symmetry validation, and explicit zero preservation. | [lib/sparse/sparse\_mtx.sml](../../../../lib/sparse/sparse_mtx.sml) |

Streaming NIST Matrix Market (`.mtx`) reader and writer with O(1) header
inspection, pre-allocation resource limits (`maxFormatBytes`, `maxDim`,
`maxNnz`, `maxDenseBytes`), symmetry validation, and explicit zero
preservation.

External equivalents: SciPy mmread and mmwrite, NIST Matrix Market format,
R Matrix readMM and writeMM, Julia MatrixMarket.

## Interface

<pre>
signature SPARSE_MTX =
sig
  datatype <a href="#type-mtx_format">mtx_format</a> =
      <a href="#con-coordinate">Coordinate</a>
    | <a href="#con-array">Array</a>
  datatype <a href="#type-mtx_field">mtx_field</a> =
      <a href="#con-realfield">RealField</a>
    | <a href="#con-complexfield">ComplexField</a>
    | <a href="#con-integerfield">IntegerField</a>
    | <a href="#con-patternfield">PatternField</a>
  datatype <a href="#type-mtx_symmetry">mtx_symmetry</a> =
      <a href="#con-general">General</a>
    | <a href="#con-symmetric">Symmetric</a>
    | <a href="#con-skewsymmetric">SkewSymmetric</a>
    | <a href="#con-hermitian">Hermitian</a>
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.format">format</a> : mtx_format,
    <a href="#fld-header.field">field</a> : mtx_field,
    <a href="#fld-header.symmetry">symmetry</a> : mtx_symmetry,
    <a href="#fld-header.rows">rows</a> : int,
    <a href="#fld-header.cols">cols</a> : int,
    <a href="#fld-header.nnz">nnz</a> : int,
    <a href="#fld-header.comments">comments</a> : string list
  }
  val <a href="#val-inspectsource">inspectSource</a> : SparseError.limits -&gt; ByteSource.source -&gt; header
  val <a href="#val-readsource">readSource</a> : SparseError.limits -&gt; {<a href="#fld-readsource.expandsymmetry">expandSymmetry</a> : bool} -&gt; ByteSource.source -&gt; header * DynSparse.t
  val <a href="#val-readfile">readFile</a> : SparseError.limits -&gt; {<a href="#fld-readfile.expandsymmetry">expandSymmetry</a> : bool} -&gt; string -&gt; header * DynSparse.t
  val <a href="#val-writesink">writeSink</a> : {<a href="#fld-writesink.symmetry">symmetry</a> : mtx_symmetry, <a href="#fld-writesink.comments">comments</a> : string list} -&gt; ByteSink.sink * DynSparse.t -&gt; unit
  val <a href="#val-writefile">writeFile</a> : {<a href="#fld-writefile.symmetry">symmetry</a> : mtx_symmetry, <a href="#fld-writefile.comments">comments</a> : string list} -&gt; string * DynSparse.t -&gt; unit
end
</pre>

### <a name="type-mtx_format"></a>`mtx_format`

```sml
datatype mtx_format =
    Coordinate
  | Array
```

Matrix Market data organization format.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coordinate"></a>`Coordinate` |  | Sparse coordinate triplet format (`i j val`). |
| <a name="con-array"></a>`Array` |  | Dense column-major array format. |

### <a name="type-mtx_field"></a>`mtx_field`

```sml
datatype mtx_field =
    RealField
  | ComplexField
  | IntegerField
  | PatternField
```

Matrix Market scalar value field type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-realfield"></a>`RealField` |  | Floating-point real values (`F64`). |
| <a name="con-complexfield"></a>`ComplexField` |  | Floating-point complex pairs `re im` (`C128`). |
| <a name="con-integerfield"></a>`IntegerField` |  | Signed integer values (`I64`). |
| <a name="con-patternfield"></a>`PatternField` |  | Structural nonzero pattern without numeric values (`Bool`). |

### <a name="type-mtx_symmetry"></a>`mtx_symmetry`

```sml
datatype mtx_symmetry =
    General
  | Symmetric
  | SkewSymmetric
  | Hermitian
```

Matrix Market matrix symmetry qualifier.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-general"></a>`General` |  | General rectangular or unsymmetric square matrix. |
| <a name="con-symmetric"></a>`Symmetric` |  | Square symmetric matrix (`A[i, j] = A[j, i]`), lower triangle stored. |
| <a name="con-skewsymmetric"></a>`SkewSymmetric` |  | Square skew-symmetric matrix (`A[i, j] = -A[j, i]`), strictly lower triangle stored. |
| <a name="con-hermitian"></a>`Hermitian` |  | Square Hermitian complex matrix (`A[i, j] = conj(A[j, i])`), lower triangle stored. |

### <a name="type-header"></a>`header`

```sml
type header = {
  format : mtx_format,
  field : mtx_field,
  symmetry : mtx_symmetry,
  rows : int,
  cols : int,
  nnz : int,
  comments : string list
}
```

Parsed Matrix Market banner, comment lines, and dimension metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.format"></a>`format` | `mtx_format` | Coordinate or Array layout. |
| <a name="fld-header.field"></a>`field` | `mtx_field` | Scalar value field kind. |
| <a name="fld-header.symmetry"></a>`symmetry` | `mtx_symmetry` | Symmetry qualifier. |
| <a name="fld-header.rows"></a>`rows` | `int` | Number of matrix rows. |
| <a name="fld-header.cols"></a>`cols` | `int` | Number of matrix columns. |
| <a name="fld-header.nnz"></a>`nnz` | `int` | Stored entry count (or `rows * cols` for general Array). |
| <a name="fld-header.comments"></a>`comments` | `string list` | Header `%` comment lines following the banner. |

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : SparseError.limits -> ByteSource.source -> header
```

`inspectSource lim src` streams the Matrix Market banner and size line in O(1) entry memory.

Enforces `maxFormatBytes`, `maxDim`, `maxNnz`, and for [`Array`](#con-array) format checks
`rows * cols <= maxNnz` and `rows * cols <= maxDenseBytes` without allocating matrix arrays.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`, `InvalidFormat`, or `NotSquare`).

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : SparseError.limits -> {expandSymmetry : bool} -> ByteSource.source -> header * DynSparse.t
```

`readSource lim {expandSymmetry} src` streams a Matrix Market source into `header * DynSparse.t`.

Preserves explicit structural zeros, enforces square shape and lower-triangle
entries (`row >= col`) for symmetric/skew-symmetric/Hermitian inputs, enforces
`2 * nnz <= maxNnz` when `expandSymmetry = true`, checks skew-symmetric zero diagonal
and Hermitian real diagonal, and rejects `NaN`/`+/-Inf` with `NonFiniteInput`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`, `InvalidFormat`, `IndexOutOfBounds`,
`NotSquare`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readsource.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : SparseError.limits -> {expandSymmetry : bool} -> string -> header * DynSparse.t
```

`readFile lim {expandSymmetry} path` reads a Matrix Market `.mtx` file enforcing limits `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, format, limit, or non-finite value errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readfile.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

### <a name="val-writesink"></a>`writeSink`

```sml
val writeSink : {symmetry : mtx_symmetry, comments : string list} -> ByteSink.sink * DynSparse.t -> unit
```

`writeSink {symmetry, comments} (sink, dyn)` writes `dyn` in Matrix Market coordinate format to `sink`.

Validates square shape and symmetry/skew-symmetry/Hermitian consistency when
`symmetry <> General` and emits only the lower triangle (`row >= col`).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, `NotSquare`,
`NotSymmetric`, `NotHermitian`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesink.symmetry"></a>`symmetry` | `mtx_symmetry` |  |
| <a name="fld-writesink.comments"></a>`comments` | `string list` |  |

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : {symmetry : mtx_symmetry, comments : string list} -> string * DynSparse.t -> unit
```

`writeFile {symmetry, comments} (path, dyn)` atomically writes `dyn` in Matrix Market format to `path`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write, dtype, symmetry, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefile.symmetry"></a>`symmetry` | `mtx_symmetry` |  |
| <a name="fld-writefile.comments"></a>`comments` | `string list` |  |

---

<sub>Generated by runedoc from lib/sparse/sparse\_mtx\_sig.sml; do not edit.</sub>
