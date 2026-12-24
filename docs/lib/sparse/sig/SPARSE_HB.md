# signature SPARSE_HB

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_HB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_hb\_sig.sml](../../../../lib/sparse/sparse_hb_sig.sml) |

## Synopsis

```sml
signature SPARSE_HB
structure SparseHb :> SPARSE_HB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseHb`](../str/SparseHb.md) | Streaming Harwell-Boeing and Rutherford-Boeing (`.hb` / `.rb`) sparse matrix reader and writer with Fortran `I`/`E`/`D`/`F` format descriptors, pre-allocation resource limits, pointer/index validation, finite-input checks, and optional dense right-hand side support. | [lib/sparse/sparse\_hb.sml](../../../../lib/sparse/sparse_hb.sml) |

Streaming Harwell-Boeing and Rutherford-Boeing (`.hb` / `.rb`) sparse
matrix reader and writer with Fortran `I`/`E`/`D`/`F` format descriptors,
pre-allocation resource limits, pointer/index validation, finite-input
checks, and optional dense right-hand side support.

External equivalents: SciPy hb\_read and hb\_write, Harwell-Boeing /
Rutherford-Boeing format, Julia HarwellRutherfordBoeing.

## Interface

<pre>
signature SPARSE_HB =
sig
  datatype <a href="#type-hb_value_type">hb_value_type</a> =
      <a href="#con-hbreal">HbReal</a>
    | <a href="#con-hbcomplex">HbComplex</a>
    | <a href="#con-hbpattern">HbPattern</a>
    | <a href="#con-hbinteger">HbInteger</a>
  datatype <a href="#type-hb_symmetry">hb_symmetry</a> =
      <a href="#con-hbunsymmetric">HbUnsymmetric</a>
    | <a href="#con-hbsymmetric">HbSymmetric</a>
    | <a href="#con-hbhermitian">HbHermitian</a>
    | <a href="#con-hbskew">HbSkew</a>
    | <a href="#con-hbrectangular">HbRectangular</a>
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.title">title</a> : string,
    <a href="#fld-header.key">key</a> : string,
    <a href="#fld-header.valuetype">valueType</a> : hb_value_type,
    <a href="#fld-header.symmetry">symmetry</a> : hb_symmetry,
    <a href="#fld-header.rows">rows</a> : int,
    <a href="#fld-header.cols">cols</a> : int,
    <a href="#fld-header.nnz">nnz</a> : int,
    <a href="#fld-header.nrhs">nrhs</a> : int
  }
  val <a href="#val-inspectsource">inspectSource</a> : SparseError.limits -&gt; ByteSource.source -&gt; header
  val <a href="#val-readsource">readSource</a> : SparseError.limits -&gt; {<a href="#fld-readsource.expandsymmetry">expandSymmetry</a> : bool} -&gt; ByteSource.source -&gt; {
    header : header,
    mat : DynSparse.t,
    rhs : DynTensor.t option
  }
  val <a href="#val-readfile">readFile</a> : SparseError.limits -&gt; {<a href="#fld-readfile.expandsymmetry">expandSymmetry</a> : bool} -&gt; string -&gt; {
    header : header,
    mat : DynSparse.t,
    rhs : DynTensor.t option
  }
  val <a href="#val-writesink">writeSink</a> : {<a href="#fld-writesink.title">title</a> : string, <a href="#fld-writesink.key">key</a> : string, <a href="#fld-writesink.symmetry">symmetry</a> : hb_symmetry} -&gt; ByteSink.sink * DynSparse.t * DynTensor.t option -&gt; unit
  val <a href="#val-writefile">writeFile</a> : {<a href="#fld-writefile.title">title</a> : string, <a href="#fld-writefile.key">key</a> : string, <a href="#fld-writefile.symmetry">symmetry</a> : hb_symmetry} -&gt; string * DynSparse.t * DynTensor.t option -&gt; unit
end
</pre>

### <a name="type-hb_value_type"></a>`hb_value_type`

```sml
datatype hb_value_type =
    HbReal
  | HbComplex
  | HbPattern
  | HbInteger
```

Harwell-Boeing scalar value classification from `MXTYPE[0]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hbreal"></a>`HbReal` |  | Real floating-point entries (`R`, `F64`). |
| <a name="con-hbcomplex"></a>`HbComplex` |  | Complex floating-point pairs (`C`, `C128`). |
| <a name="con-hbpattern"></a>`HbPattern` |  | Structural pattern entries without values (`P`, `Bool`). |
| <a name="con-hbinteger"></a>`HbInteger` |  | Signed integer entries (`I`, `I64`). |

### <a name="type-hb_symmetry"></a>`hb_symmetry`

```sml
datatype hb_symmetry =
    HbUnsymmetric
  | HbSymmetric
  | HbHermitian
  | HbSkew
  | HbRectangular
```

Harwell-Boeing structural symmetry classification from `MXTYPE[1]`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hbunsymmetric"></a>`HbUnsymmetric` |  | Square unsymmetric matrix (`U`). |
| <a name="con-hbsymmetric"></a>`HbSymmetric` |  | Square symmetric matrix (`S`). |
| <a name="con-hbhermitian"></a>`HbHermitian` |  | Square Hermitian complex matrix (`H`). |
| <a name="con-hbskew"></a>`HbSkew` |  | Square skew-symmetric matrix (`Z`). |
| <a name="con-hbrectangular"></a>`HbRectangular` |  | General rectangular matrix (`R`). |

### <a name="type-header"></a>`header`

```sml
type header = {
  title : string,
  key : string,
  valueType : hb_value_type,
  symmetry : hb_symmetry,
  rows : int,
  cols : int,
  nnz : int,
  nrhs : int
}
```

Parsed 4-line or 5-line Harwell-Boeing / Rutherford-Boeing header metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.title"></a>`title` | `string` | Matrix title from line 1 (up to 72 characters). |
| <a name="fld-header.key"></a>`key` | `string` | Matrix identifier key from line 1 (up to 8 characters). |
| <a name="fld-header.valuetype"></a>`valueType` | `hb_value_type` | Scalar value classification. |
| <a name="fld-header.symmetry"></a>`symmetry` | `hb_symmetry` | Matrix symmetry classification. |
| <a name="fld-header.rows"></a>`rows` | `int` | Number of matrix rows (`NROW`). |
| <a name="fld-header.cols"></a>`cols` | `int` | Number of matrix columns (`NCOL`). |
| <a name="fld-header.nnz"></a>`nnz` | `int` | Number of stored entries in the file (`NNZERO`). |
| <a name="fld-header.nrhs"></a>`nrhs` | `int` | Number of right-hand side columns (`0` if absent). |

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : SparseError.limits -> ByteSource.source -> header
```

`inspectSource lim src` reads and validates the 4-line/5-line Harwell-Boeing header in O(1) entry memory.

Enforces `maxFormatBytes`, `maxDim`, `maxNnz`, Fortran format width bounds,
and square shape for symmetric/Hermitian/skew matrices before allocating arrays.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`, `InvalidFormat`, `NotSquare`,
or `UnsupportedOperation`).

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : SparseError.limits -> {expandSymmetry : bool} -> ByteSource.source -> {
  header : header,
  mat : DynSparse.t,
  rhs : DynTensor.t option
}
```

`readSource lim {expandSymmetry} src` parses a Harwell-Boeing source into `{header, mat, rhs}`.

Validates 1-based monotonic column pointers, in-bounds row indices, and
finite scalar values, optionally expanding symmetric/Hermitian/skew triangles.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`LimitExceeded`, `InvalidFormat`, `IndexOutOfBounds`,
`NotSquare`, `NonFiniteInput`, or `UnsupportedOperation`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readsource.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : SparseError.limits -> {expandSymmetry : bool} -> string -> {
  header : header,
  mat : DynSparse.t,
  rhs : DynTensor.t option
}
```

`readFile lim {expandSymmetry} path` reads a Harwell-Boeing `.hb`/`.rb` file enforcing `lim`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, format, limit, or non-finite value errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readfile.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

### <a name="val-writesink"></a>`writeSink`

```sml
val writeSink : {title : string, key : string, symmetry : hb_symmetry} -> ByteSink.sink * DynSparse.t * DynTensor.t option -> unit
```

`writeSink {title, key, symmetry} (sink, mat, rhsOpt)` writes `mat` and optional `rhsOpt` in HB format.

Emits assembled CSC storage with 1-based Fortran `(8I10)` pointers/indices
and `(3E26.18)` or `(4I20)` numeric data.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `InvalidOption`, `NotSquare`,
`NotSymmetric`, `NotHermitian`, `DimensionMismatch`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesink.title"></a>`title` | `string` |  |
| <a name="fld-writesink.key"></a>`key` | `string` |  |
| <a name="fld-writesink.symmetry"></a>`symmetry` | `hb_symmetry` |  |

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : {title : string, key : string, symmetry : hb_symmetry} -> string * DynSparse.t * DynTensor.t option -> unit
```

`writeFile {title, key, symmetry} (path, mat, rhsOpt)` atomically writes HB output to `path`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write, dtype, symmetry, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefile.title"></a>`title` | `string` |  |
| <a name="fld-writefile.key"></a>`key` | `string` |  |
| <a name="fld-writefile.symmetry"></a>`symmetry` | `hb_symmetry` |  |

---

<sub>Generated by runedoc from lib/sparse/sparse\_hb\_sig.sml; do not edit.</sub>
