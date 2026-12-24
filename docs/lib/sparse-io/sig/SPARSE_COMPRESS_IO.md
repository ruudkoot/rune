# signature SPARSE_COMPRESS_IO

[Sparse I/O &amp; Compressed Archives](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_COMPRESS_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/sparse/io/sparse\_compress\_io\_sig.sml](../../../../lib/sparse/io/sparse_compress_io_sig.sml) |

## Synopsis

```sml
signature SPARSE_COMPRESS_IO
structure SparseCompressIo :> SPARSE_COMPRESS_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseCompressIo`](../str/SparseCompressIo.md) | Streaming Gzip and Zstandard compressed Matrix Market (`.mtx.gz`/`.mtx.zst`), Harwell-Boeing (`.hb.gz`), and FROSTT (`.tns.gz`/`.tns.zst`) sparse matrix and tensor readers and writers with decompressed-byte bomb limits. | [lib/sparse/io/sparse\_compress\_io.sml](../../../../lib/sparse/io/sparse_compress_io.sml) |

Streaming Gzip and Zstandard compressed Matrix Market (`.mtx.gz`/`.mtx.zst`),
Harwell-Boeing (`.hb.gz`), and FROSTT (`.tns.gz`/`.tns.zst`) sparse matrix
and tensor readers and writers with decompressed-byte bomb limits.

## Interface

<pre>
signature SPARSE_COMPRESS_IO =
sig
  val <a href="#val-readmtxgzip">readMtxGzip</a> : SparseError.limits -&gt; {<a href="#fld-readmtxgzip.expandsymmetry">expandSymmetry</a> : bool} -&gt; string -&gt; SparseMtx.header * DynSparse.t
  val <a href="#val-writemtxgzip">writeMtxGzip</a> : {<a href="#fld-writemtxgzip.symmetry">symmetry</a> : SparseMtx.mtx_symmetry, <a href="#fld-writemtxgzip.comments">comments</a> : string list} -&gt; string * DynSparse.t -&gt; unit
  val <a href="#val-readmtxzstd">readMtxZstd</a> : SparseError.limits -&gt; {<a href="#fld-readmtxzstd.expandsymmetry">expandSymmetry</a> : bool} -&gt; string -&gt; SparseMtx.header * DynSparse.t
  val <a href="#val-writemtxzstd">writeMtxZstd</a> : {<a href="#fld-writemtxzstd.symmetry">symmetry</a> : SparseMtx.mtx_symmetry, <a href="#fld-writemtxzstd.comments">comments</a> : string list} -&gt; string * DynSparse.t -&gt; unit
  val <a href="#val-readhbgzip">readHbGzip</a> : SparseError.limits -&gt; {<a href="#fld-readhbgzip.expandsymmetry">expandSymmetry</a> : bool} -&gt; string -&gt; {
    header : SparseHb.header,
    mat : DynSparse.t,
    rhs : DynTensor.t option
  }
  val <a href="#val-writehbgzip">writeHbGzip</a> : {<a href="#fld-writehbgzip.title">title</a> : string, <a href="#fld-writehbgzip.key">key</a> : string, <a href="#fld-writehbgzip.symmetry">symmetry</a> : SparseHb.hb_symmetry} -&gt; string * DynSparse.t * DynTensor.t option -&gt; unit
  val <a href="#val-readtnsgzip">readTnsGzip</a> : SparseError.limits -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-readtnsgzip.shape">shape</a> : int list option} -&gt; string -&gt; 'a SparseTensor.t
  val <a href="#val-writetnsgzip">writeTnsGzip</a> : string * 'a SparseTensor.t -&gt; unit
  val <a href="#val-readtnszstd">readTnsZstd</a> : SparseError.limits -&gt; 'a TensorDtype.dtype -&gt; {<a href="#fld-readtnszstd.shape">shape</a> : int list option} -&gt; string -&gt; 'a SparseTensor.t
  val <a href="#val-writetnszstd">writeTnsZstd</a> : string * 'a SparseTensor.t -&gt; unit
  val <a href="#val-readauto">readAuto</a> : SparseError.limits -&gt; {<a href="#fld-readauto.expandsymmetry">expandSymmetry</a> : bool} -&gt; string -&gt; DynSparse.t
end
</pre>

### <a name="val-readmtxgzip"></a>`readMtxGzip`

```sml
val readMtxGzip : SparseError.limits -> {expandSymmetry : bool} -> string -> SparseMtx.header * DynSparse.t
```

`readMtxGzip lim {expandSymmetry} path` streams and decompresses a `.mtx.gz` file enforcing `lim`.

Enforces `#maxFormatBytes lim` on the decompressed byte stream before parsing.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, compression, limit, format, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readmtxgzip.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

### <a name="val-writemtxgzip"></a>`writeMtxGzip`

```sml
val writeMtxGzip : {symmetry : SparseMtx.mtx_symmetry, comments : string list} -> string * DynSparse.t -> unit
```

`writeMtxGzip {symmetry, comments} (path, dyn)` writes `dyn` as Gzip-compressed Matrix Market to `path`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write, dtype, symmetry, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writemtxgzip.symmetry"></a>`symmetry` | `SparseMtx.mtx_symmetry` |  |
| <a name="fld-writemtxgzip.comments"></a>`comments` | `string list` |  |

### <a name="val-readmtxzstd"></a>`readMtxZstd`

```sml
val readMtxZstd : SparseError.limits -> {expandSymmetry : bool} -> string -> SparseMtx.header * DynSparse.t
```

`readMtxZstd lim {expandSymmetry} path` streams and decompresses a `.mtx.zst` file enforcing `lim`.

Enforces `#maxFormatBytes lim` on the decompressed byte stream before parsing.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, compression, limit, format, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readmtxzstd.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

### <a name="val-writemtxzstd"></a>`writeMtxZstd`

```sml
val writeMtxZstd : {symmetry : SparseMtx.mtx_symmetry, comments : string list} -> string * DynSparse.t -> unit
```

`writeMtxZstd {symmetry, comments} (path, dyn)` writes `dyn` as Zstandard-compressed Matrix Market to `path`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write, dtype, symmetry, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writemtxzstd.symmetry"></a>`symmetry` | `SparseMtx.mtx_symmetry` |  |
| <a name="fld-writemtxzstd.comments"></a>`comments` | `string list` |  |

### <a name="val-readhbgzip"></a>`readHbGzip`

```sml
val readHbGzip : SparseError.limits -> {expandSymmetry : bool} -> string -> {
  header : SparseHb.header,
  mat : DynSparse.t,
  rhs : DynTensor.t option
}
```

`readHbGzip lim {expandSymmetry} path` streams and decompresses a `.hb.gz` file enforcing `lim`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, compression, limit, format, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readhbgzip.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

### <a name="val-writehbgzip"></a>`writeHbGzip`

```sml
val writeHbGzip : {title : string, key : string, symmetry : SparseHb.hb_symmetry} -> string * DynSparse.t * DynTensor.t option -> unit
```

`writeHbGzip {title, key, symmetry} (path, dyn, rhsOpt)` writes Gzip-compressed Harwell-Boeing output to `path`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write, dtype, symmetry, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writehbgzip.title"></a>`title` | `string` |  |
| <a name="fld-writehbgzip.key"></a>`key` | `string` |  |
| <a name="fld-writehbgzip.symmetry"></a>`symmetry` | `SparseHb.hb_symmetry` |  |

### <a name="val-readtnsgzip"></a>`readTnsGzip`

```sml
val readTnsGzip : SparseError.limits -> 'a TensorDtype.dtype -> {shape : int list option} -> string -> 'a SparseTensor.t
```

`readTnsGzip lim dt {shape} path` streams and decompresses a `.tns.gz` file into a canonical [`SparseTensor.t`](../../sparse/sig/SPARSE_TENSOR.md#type-t).

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, compression, limit, format, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readtnsgzip.shape"></a>`shape` | `int list option` |  |

### <a name="val-writetnsgzip"></a>`writeTnsGzip`

```sml
val writeTnsGzip : string * 'a SparseTensor.t -> unit
```

`writeTnsGzip (path, t)` writes `t` as Gzip-compressed FROSTT `.tns.gz` to `path`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write, format, or non-finite errors.

### <a name="val-readtnszstd"></a>`readTnsZstd`

```sml
val readTnsZstd : SparseError.limits -> 'a TensorDtype.dtype -> {shape : int list option} -> string -> 'a SparseTensor.t
```

`readTnsZstd lim dt {shape} path` streams and decompresses a `.tns.zst` file into a canonical [`SparseTensor.t`](../../sparse/sig/SPARSE_TENSOR.md#type-t).

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on file, compression, limit, format, or non-finite errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readtnszstd.shape"></a>`shape` | `int list option` |  |

### <a name="val-writetnszstd"></a>`writeTnsZstd`

```sml
val writeTnsZstd : string * 'a SparseTensor.t -> unit
```

`writeTnsZstd (path, t)` writes `t` as Zstandard-compressed FROSTT `.tns.zst` to `path`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on write, format, or non-finite errors.

### <a name="val-readauto"></a>`readAuto`

```sml
val readAuto : SparseError.limits -> {expandSymmetry : bool} -> string -> DynSparse.t
```

`readAuto lim {expandSymmetry} path` dispatches by file extension to read `.mtx`, `.mtx.gz`, `.mtx.zst`, `.hb`, `.hb.gz`, `.rb`, `.rb.gz`, or `.npz`.

**Raises** [`SparseError.SparseError`](../../sparse/sig/SPARSE_ERROR.md#exn-sparseerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io) on unsupported extensions, limits, or format errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readauto.expandsymmetry"></a>`expandSymmetry` | `bool` |  |

---

<sub>Generated by runedoc from lib/sparse/io/sparse\_compress\_io\_sig.sml; do not edit.</sub>
