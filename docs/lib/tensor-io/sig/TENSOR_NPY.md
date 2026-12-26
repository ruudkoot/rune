# signature TENSOR_NPY

[Tensor I/O &amp; Containers](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **TENSOR_NPY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/tensor/io/tensor\_npy\_sig.sml](../../../../lib/tensor/io/tensor_npy_sig.sml) |

## Synopsis

```sml
signature TENSOR_NPY
structure TensorNpy :> TENSOR_NPY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorNpy`](../str/TensorNpy.md) | Pure-SML NumPy `.npy` v1.0/v2.0/v3.0 codec with pre-allocation resource bomb protection, big/little-endian byte swapping, and C/Fortran order preservation across all 15 unboxed dtypes. | [lib/tensor/io/tensor\_npy.sml](../../../../lib/tensor/io/tensor_npy.sml) |

Pure-SML NumPy `.npy` v1.0/v2.0/v3.0 codec with pre-allocation resource
bomb protection, big/little-endian byte swapping, and C/Fortran order
preservation across all 15 unboxed dtypes.

**Equivalents** NumPy `numpy.save` / `numpy.load` / `numpy.lib.format`.

## Interface

<pre>
signature TENSOR_NPY =
sig
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.version">version</a> : int * int,
    <a href="#fld-header.dtype">dtype</a> : TensorDtype.dtype_id,
    <a href="#fld-header.fortranorder">fortranOrder</a> : bool,
    <a href="#fld-header.byteorder">byteOrder</a> : Binary.order,
    <a href="#fld-header.shape">shape</a> : int list,
    <a href="#fld-header.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-header.databytes">dataBytes</a> : IntInf.int
  }
  val <a href="#val-inspectheader">inspectHeader</a> : TensorError.limits -&gt; Word8Vector.vector -&gt; header
  val <a href="#val-inspectsource">inspectSource</a> : TensorError.limits -&gt; ByteSource.source -&gt; header
  val <a href="#val-decode">decode</a> : TensorError.limits -&gt; Word8Vector.vector -&gt; DynTensor.t
  val <a href="#val-decodeas">decodeAs</a> : TensorError.limits -&gt; 'a TensorDtype.dtype -&gt; Word8Vector.vector -&gt; 'a Tensor.t
  val <a href="#val-encode">encode</a> : DynTensor.t -&gt; Word8Vector.vector
  val <a href="#val-encodetyped">encodeTyped</a> : 'a Tensor.t -&gt; Word8Vector.vector
  val <a href="#val-readfile">readFile</a> : TensorError.limits -&gt; string -&gt; DynTensor.t
  val <a href="#val-writefile">writeFile</a> : string * DynTensor.t -&gt; unit
  val <a href="#val-readsource">readSource</a> : TensorError.limits -&gt; ByteSource.source -&gt; DynTensor.t
  val <a href="#val-writesink">writeSink</a> : ByteSink.sink * DynTensor.t -&gt; unit
end
</pre>

### <a name="type-header"></a>`header`

```sml
type header = {
  version : int * int,
  dtype : TensorDtype.dtype_id,
  fortranOrder : bool,
  byteOrder : Binary.order,
  shape : int list,
  dataOffset : IntInf.int,
  dataBytes : IntInf.int
}
```

Parsed `.npy` header metadata without allocating payload data.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.version"></a>`version` | `int * int` |  |
| <a name="fld-header.dtype"></a>`dtype` | `TensorDtype.dtype_id` |  |
| <a name="fld-header.fortranorder"></a>`fortranOrder` | `bool` |  |
| <a name="fld-header.byteorder"></a>`byteOrder` | `Binary.order` |  |
| <a name="fld-header.shape"></a>`shape` | `int list` |  |
| <a name="fld-header.dataoffset"></a>`dataOffset` | `IntInf.int` |  |
| <a name="fld-header.databytes"></a>`dataBytes` | `IntInf.int` |  |

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : TensorError.limits -> Word8Vector.vector -> header
```

`inspectHeader lim bytes` parses and validates the `.npy` header of `bytes`.

Enforces `lim` (`maxHeaderBytes`, `maxRank`, `maxElements`, `maxBytes`)
and checks payload completeness without copying tensor data.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : TensorError.limits -> ByteSource.source -> header
```

`inspectSource lim src` inspects the `.npy` header from `src` in O(header) memory.

Reads only the preamble and header dictionary from `src` without loading
payload bytes.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

### <a name="val-decode"></a>`decode`

```sml
val decode : TensorError.limits -> Word8Vector.vector -> DynTensor.t
```

`decode lim bytes` parses an `.npy` payload from `bytes` into a [`DynTensor.t`](../../tensor/sig/DYN_TENSOR.md#type-t).

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

### <a name="val-decodeas"></a>`decodeAs`

```sml
val decodeAs : TensorError.limits -> 'a TensorDtype.dtype -> Word8Vector.vector -> 'a Tensor.t
```

`decodeAs lim dt bytes` decodes `bytes` and validates that its dtype matches `dt`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `DtypeMismatch`, `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

### <a name="val-encode"></a>`encode`

```sml
val encode : DynTensor.t -> Word8Vector.vector
```

`encode dyn` serializes unboxed `dyn` as a NumPy `.npy` byte vector.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `UnsupportedDtype` for [`IntInf`](../../basis/str/IntInf.md), `Rational`, or `Boxed`.

### <a name="val-encodetyped"></a>`encodeTyped`

```sml
val encodeTyped : 'a Tensor.t -> Word8Vector.vector
```

`encodeTyped t` serializes statically-typed unboxed tensor `t` as `.npy` bytes.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `UnsupportedDtype` for boxed dtypes.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : TensorError.limits -> string -> DynTensor.t
```

`readFile lim path` reads and decodes an `.npy` file at `path` under limits `lim`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) or [`IO.Io`](../../basis/sig/IO.md#exn-io) if the file cannot be opened.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * DynTensor.t -> unit
```

`writeFile (path, dyn)` encodes and writes `dyn` to `.npy` file `path`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) or [`IO.Io`](../../basis/sig/IO.md#exn-io) if the file cannot be written.

### <a name="val-readsource"></a>`readSource`

```sml
val readSource : TensorError.limits -> ByteSource.source -> DynTensor.t
```

`readSource lim src` reads and decodes an `.npy` stream from `src` under `lim`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

### <a name="val-writesink"></a>`writeSink`

```sml
val writeSink : ByteSink.sink * DynTensor.t -> unit
```

`writeSink (sink, dyn)` encodes and writes `dyn` in `.npy` format into `sink`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `UnsupportedDtype` for boxed dtypes.

---

<sub>Generated by runedoc from lib/tensor/io/tensor\_npy\_sig.sml; do not edit.</sub>
