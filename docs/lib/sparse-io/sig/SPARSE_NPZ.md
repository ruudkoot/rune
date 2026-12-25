# signature SPARSE_NPZ

[Sparse I/O &amp; Compressed Archives](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_NPZ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/sparse/io/sparse\_npz\_sig.sml](../../../../lib/sparse/io/sparse_npz_sig.sml) |

## Synopsis

```sml
signature SPARSE_NPZ
structure SparseNpz :> SPARSE_NPZ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseNpz`](../str/SparseNpz.md) | SciPy-compatible `.npz` sparse matrix and N-D sparse tensor archive codec built directly over `lib/zip` and `TensorNpy`, with zero-decompression header inspection and pre-allocation bomb limits. | [lib/sparse/io/sparse\_npz.sml](../../../../lib/sparse/io/sparse_npz.sml) |

SciPy-compatible `.npz` sparse matrix and N-D sparse tensor archive codec
built directly over `lib/zip` and [`TensorNpy`](../../tensor-io/str/TensorNpy.md), with zero-decompression
header inspection and pre-allocation bomb limits.

External equivalents: SciPy save\_npz and load\_npz, NumPy NPZ format.

## Interface

<pre>
signature SPARSE_NPZ =
sig
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.format">format</a> : string,
    <a href="#fld-header.shape">shape</a> : int list,
    <a href="#fld-header.nnz">nnz</a> : int,
    <a href="#fld-header.dtypename">dtypeName</a> : string
  }
  val <a href="#val-inspectheader">inspectHeader</a> : SparseError.limits -&gt; Word8Vector.vector -&gt; header
  val <a href="#val-decode">decode</a> : SparseError.limits -&gt; Word8Vector.vector -&gt; DynSparse.t
  val <a href="#val-encode">encode</a> : {<a href="#fld-encode.compress">compress</a> : bool} -&gt; DynSparse.t -&gt; Word8Vector.vector
  val <a href="#val-readfile">readFile</a> : SparseError.limits -&gt; string -&gt; DynSparse.t
  val <a href="#val-writefile">writeFile</a> : {<a href="#fld-writefile.compress">compress</a> : bool} -&gt; string * DynSparse.t -&gt; unit
  val <a href="#val-encodetensor">encodeTensor</a> : {<a href="#fld-encodetensor.compress">compress</a> : bool} -&gt; 'a SparseTensor.t -&gt; Word8Vector.vector
  val <a href="#val-decodetensor">decodeTensor</a> : SparseError.limits -&gt; 'a TensorDtype.dtype -&gt; Word8Vector.vector -&gt; 'a SparseTensor.t
end
</pre>

### <a name="type-header"></a>`header`

```sml
type header = {
  format : string,
  shape : int list,
  nnz : int,
  dtypeName : string
}
```

Metadata header extracted from a sparse `.npz` archive without decompressing array payloads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.format"></a>`format` | `string` | Format tag (`"csr"`, `"csc"`, `"coo"`, `"bsr"`, `"dia"`, `"sparse_tensor_coo"`, or `"sparse_tensor_csf"`). |
| <a name="fld-header.shape"></a>`shape` | `int list` | Matrix or tensor dimension extents. |
| <a name="fld-header.nnz"></a>`nnz` | `int` | Stored entry or element count inferred from header metadata. |
| <a name="fld-header.dtypename"></a>`dtypeName` | `string` | Canonical scalar dtype name (e.g. `"float64"`, `"complex128"`). |

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : SparseError.limits -> Word8Vector.vector -> header
```

`inspectHeader lim bytes` inspects `.npz` metadata enforcing `lim` without decompressing data or index payloads.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`, `InvalidDtype`, or `LimitExceeded`).

### <a name="val-decode"></a>`decode`

```sml
val decode : SparseError.limits -> Word8Vector.vector -> DynSparse.t
```

`decode lim bytes` decodes a SciPy-compatible sparse `.npz` buffer into [`DynSparse.t`](../../sparse/sig/DYN_SPARSE.md#type-t).

Accepts CSR, CSC, COO, BSR (`[nblocks, br, bc]` array data), and DIA formats
with `<i4` or `<i8` index and shape arrays while preserving explicit zeros.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`, `InvalidDtype`, `DimensionMismatch`,
`IndexOutOfBounds`, or `LimitExceeded`).

### <a name="val-encode"></a>`encode`

```sml
val encode : {compress : bool} -> DynSparse.t -> Word8Vector.vector
```

`encode {compress} dyn` serializes `dyn` into a SciPy-compatible `.npz` byte vector.

Uses Deflate when `compress = true` and Store otherwise. Converts `Bsc` to
`Csc` before serialization.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `InvalidFormat`) for exact/boxed dtypes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode.compress"></a>`compress` | `bool` |  |

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : SparseError.limits -> string -> DynSparse.t
```

`readFile lim path` reads and decodes a sparse `.npz` file at `path` enforcing `lim`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, format, or limit errors.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : {compress : bool} -> string * DynSparse.t -> unit
```

`writeFile {compress} (path, dyn)` writes `dyn` as a SciPy-compatible `.npz` file at `path`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write or dtype errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefile.compress"></a>`compress` | `bool` |  |

### <a name="val-encodetensor"></a>`encodeTensor`

```sml
val encodeTensor : {compress : bool} -> 'a SparseTensor.t -> Word8Vector.vector
```

`encodeTensor {compress} t` serializes an N-D [`SparseTensor.t`](../../sparse/sig/SPARSE_TENSOR.md#type-t) (`Coo` or `Csf`) into `.npz` bytes.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype` or `InvalidFormat`) for exact/boxed dtypes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodetensor.compress"></a>`compress` | `bool` |  |

### <a name="val-decodetensor"></a>`decodeTensor`

```sml
val decodeTensor : SparseError.limits -> 'a TensorDtype.dtype -> Word8Vector.vector -> 'a SparseTensor.t
```

`decodeTensor lim dt bytes` decodes an N-D sparse tensor `.npz` archive and checks dtype `dt`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidFormat`, `InvalidDtype`, `DimensionMismatch`,
`IndexOutOfBounds`, or `LimitExceeded`).

---

<sub>Generated by runedoc from lib/sparse/io/sparse\_npz\_sig.sml; do not edit.</sub>
