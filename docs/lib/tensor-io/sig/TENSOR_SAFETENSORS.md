# signature TENSOR_SAFETENSORS

[Tensor I/O &amp; Containers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **TENSOR_SAFETENSORS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/tensor/io/tensor\_safetensors\_sig.sml](../../../../lib/tensor/io/tensor_safetensors_sig.sml) |

## Synopsis

```sml
signature TENSOR_SAFETENSORS
structure TensorSafetensors :> TENSOR_SAFETENSORS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorSafetensors`](../str/TensorSafetensors.md) | Pure-SML HuggingFace `.safetensors` codec with strict JSON header validation, zero-overlap/no-hole span verification, and pre-allocation bomb bounds. | [lib/tensor/io/tensor\_safetensors.sml](../../../../lib/tensor/io/tensor_safetensors.sml) |

Pure-SML HuggingFace `.safetensors` codec with strict JSON header validation,
zero-overlap/no-hole span verification, and pre-allocation bomb bounds
supporting `F64`, `F32`, `F16`, `BF16`, `I64`..`I8`, `U64`..`U8`, and [`BOOL`](../../basis/sig/BOOL.md).

External equivalents: HuggingFace `safetensors` (`safe_open`/`save_file`/`load`).

## Interface

<pre>
signature TENSOR_SAFETENSORS =
sig
  type <a href="#type-entry_info">entry_info</a> = {
    <a href="#fld-entry_info.name">name</a> : string,
    <a href="#fld-entry_info.dtype">dtype</a> : TensorDtype.dtype_id,
    <a href="#fld-entry_info.shape">shape</a> : int list,
    <a href="#fld-entry_info.startoffset">startOffset</a> : IntInf.int,
    <a href="#fld-entry_info.endoffset">endOffset</a> : IntInf.int
  }
  type <a href="#type-file_header">file_header</a> = {
    <a href="#fld-file_header.metadata">metadata</a> : (string * string) list,
    <a href="#fld-file_header.entries">entries</a> : entry_info list
  }
  val <a href="#val-inspectheader">inspectHeader</a> : TensorError.limits -&gt; Word8Vector.vector -&gt; file_header
  val <a href="#val-inspectsource">inspectSource</a> : TensorError.limits -&gt; ByteSource.source -&gt; file_header
  val <a href="#val-decode">decode</a> : TensorError.limits -&gt; Word8Vector.vector -&gt; {
    <a href="#fld-decode.metadata">metadata</a> : (string * string) list,
    <a href="#fld-decode.tensors">tensors</a> : (string * DynTensor.t) list
  }
  val <a href="#val-encode">encode</a> : {
    <a href="#fld-encode.metadata">metadata</a> : (string * string) list,
    <a href="#fld-encode.tensors">tensors</a> : (string * DynTensor.t) list
  } -&gt; Word8Vector.vector
  val <a href="#val-readfile">readFile</a> : TensorError.limits -&gt; string -&gt; {
    <a href="#fld-readfile.metadata">metadata</a> : (string * string) list,
    <a href="#fld-readfile.tensors">tensors</a> : (string * DynTensor.t) list
  }
  val <a href="#val-writefile">writeFile</a> : string * {
    <a href="#fld-writefile.metadata">metadata</a> : (string * string) list,
    <a href="#fld-writefile.tensors">tensors</a> : (string * DynTensor.t) list
  } -&gt; unit
end
</pre>

### <a name="type-entry_info"></a>`entry_info`

```sml
type entry_info = {
  name : string,
  dtype : TensorDtype.dtype_id,
  shape : int list,
  startOffset : IntInf.int,
  endOffset : IntInf.int
}
```

Metadata for a single tensor entry inside a `.safetensors` header.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-entry_info.name"></a>`name` | `string` |  |
| <a name="fld-entry_info.dtype"></a>`dtype` | `TensorDtype.dtype_id` |  |
| <a name="fld-entry_info.shape"></a>`shape` | `int list` |  |
| <a name="fld-entry_info.startoffset"></a>`startOffset` | `IntInf.int` |  |
| <a name="fld-entry_info.endoffset"></a>`endOffset` | `IntInf.int` |  |

### <a name="type-file_header"></a>`file_header`

```sml
type file_header = {
  metadata : (string * string) list,
  entries : entry_info list
}
```

Parsed `.safetensors` header containing optional string metadata and tensor descriptors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-file_header.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-file_header.entries"></a>`entries` | `entry_info list` |  |

### <a name="val-inspectheader"></a>`inspectHeader`

```sml
val inspectHeader : TensorError.limits -> Word8Vector.vector -> file_header
```

`inspectHeader lim bytes` parses and validates the `.safetensors` header of `bytes`.

Enforces `lim` (`maxHeaderBytes`, `maxEntries`, `maxRank`, `maxElements`,
`maxBytes`) and verifies non-overlapping, gap-free `data_offsets` without
decoding tensor data.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : TensorError.limits -> ByteSource.source -> file_header
```

`inspectSource lim src` inspects the `.safetensors` header from `src` in O(header) memory.

Reads only the 8-byte header size and JSON header from `src` without loading
tensor payload bytes.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

### <a name="val-decode"></a>`decode`

```sml
val decode : TensorError.limits -> Word8Vector.vector -> {
  metadata : (string * string) list,
  tensors : (string * DynTensor.t) list
}
```

`decode lim bytes` decodes metadata and all tensors from `.safetensors` `bytes`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-decode.tensors"></a>`tensors` | `(string * DynTensor.t) list` |  |

### <a name="val-encode"></a>`encode`

```sml
val encode : {
  metadata : (string * string) list,
  tensors : (string * DynTensor.t) list
} -> Word8Vector.vector
```

`encode {metadata, tensors}` serializes `metadata` and `tensors` in `.safetensors` format.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) with `InvalidFormat` or `UnsupportedDtype`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-encode.tensors"></a>`tensors` | `(string * DynTensor.t) list` |  |

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : TensorError.limits -> string -> {
  metadata : (string * string) list,
  tensors : (string * DynTensor.t) list
}
```

`readFile lim path` reads and decodes `.safetensors` file `path` under limits `lim`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) or [`IO.Io`](../../basis/sig/IO.md#exn-io) if the file cannot be opened.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readfile.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-readfile.tensors"></a>`tensors` | `(string * DynTensor.t) list` |  |

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * {
  metadata : (string * string) list,
  tensors : (string * DynTensor.t) list
} -> unit
```

`writeFile (path, {metadata, tensors})` encodes and writes `.safetensors` data to `path`.

**Raises** [`TensorError`](../../tensor/str/TensorError.md) or [`IO.Io`](../../basis/sig/IO.md#exn-io) if the file cannot be written.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefile.metadata"></a>`metadata` | `(string * string) list` |  |
| <a name="fld-writefile.tensors"></a>`tensors` | `(string * DynTensor.t) list` |  |

---

<sub>Generated by runedoc from lib/tensor/io/tensor\_safetensors\_sig.sml; do not edit.</sub>
