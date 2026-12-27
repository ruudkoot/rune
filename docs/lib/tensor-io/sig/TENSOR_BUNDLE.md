# signature TENSOR_BUNDLE

[Tensor I/O &amp; Containers](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **TENSOR_BUNDLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/tensor/io/tensor\_bundle\_sig.sml](../../../../lib/tensor/io/tensor_bundle_sig.sml) |

## Synopsis

```sml
signature TENSOR_BUNDLE
structure TensorBundle :> TENSOR_BUNDLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TensorBundle`](../str/TensorBundle.md) | Bomb-bounded single-file JSON + `.safetensors` model container codec with a fixed 24-byte header (`4-byte magic \| u32 version \| u64 jsonLen \| u64 safetensorsLen`), RFC 8785 JCS canonical JSON metadata, and streaming header inspection. | [lib/tensor/io/tensor\_bundle.sml](../../../../lib/tensor/io/tensor_bundle.sml) |

Bomb-bounded single-file JSON + `.safetensors` model container codec with a
fixed 24-byte header (`4-byte magic | u32 version | u64 jsonLen | u64 safetensorsLen`),
RFC 8785 JCS canonical JSON metadata, and streaming header inspection.

Shared by `MlPersist` (`"RML1"`), `StatsPersist` (`"RST1"`), and `NnCheckpoint`
(`"RNN1"`).

**Equivalents** HuggingFace `safetensors` \+ JSON config bundles; ONNX external
model containers; PyTorch checkpoint archives.

## Interface

<pre>
signature TENSOR_BUNDLE =
sig
  type <a href="#type-format_spec">format_spec</a> = {
    <a href="#fld-format_spec.magic">magic</a> : string,
    <a href="#fld-format_spec.version">version</a> : int,
    <a href="#fld-format_spec.formatname">formatName</a> : string
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.magic">magic</a> : string,
    <a href="#fld-header.version">version</a> : int,
    <a href="#fld-header.jsonbytes">jsonBytes</a> : IntInf.int,
    <a href="#fld-header.safetensorsbytes">safetensorsBytes</a> : IntInf.int
  }
  type <a href="#type-payload">payload</a> = {
    <a href="#fld-payload.meta">meta</a> : Json.value,
    <a href="#fld-payload.tensors">tensors</a> : (string * DynTensor.t) list
  }
  val <a href="#val-encode">encode</a> : format_spec -&gt; payload -&gt; Word8Vector.vector
  val <a href="#val-decode">decode</a> : format_spec -&gt; TensorError.limits -&gt; Word8Vector.vector -&gt; payload
  val <a href="#val-inspectsource">inspectSource</a> : format_spec -&gt; TensorError.limits -&gt; ByteSource.source -&gt; header
  val <a href="#val-readfile">readFile</a> : format_spec -&gt; TensorError.limits -&gt; string -&gt; payload
  val <a href="#val-writeatomic">writeAtomic</a> : format_spec -&gt; string * payload -&gt; unit
end
</pre>

### <a name="type-format_spec"></a>`format_spec`

```sml
type format_spec = {
  magic : string,
  version : int,
  formatName : string
}
```

Container magic and version descriptor identifying a domain persistence format.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-format_spec.magic"></a>`magic` | `string` | Exact 4-byte ASCII magic tag, e.g. `"RML1"`, `"RST1"`, `"RNN1"`. |
| <a name="fld-format_spec.version"></a>`version` | `int` | Unsigned 32-bit container format version (`>= 1`). |
| <a name="fld-format_spec.formatname"></a>`formatName` | `string` | Human-readable format name used in diagnostic messages. |

### <a name="type-header"></a>`header`

```sml
type header = {
  magic : string,
  version : int,
  jsonBytes : IntInf.int,
  safetensorsBytes : IntInf.int
}
```

Decoded container header metadata inspected in O(header) memory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.magic"></a>`magic` | `string` |  |
| <a name="fld-header.version"></a>`version` | `int` |  |
| <a name="fld-header.jsonbytes"></a>`jsonBytes` | `IntInf.int` |  |
| <a name="fld-header.safetensorsbytes"></a>`safetensorsBytes` | `IntInf.int` |  |

### <a name="type-payload"></a>`payload`

```sml
type payload = {
  meta : Json.value,
  tensors : (string * DynTensor.t) list
}
```

Decoded JSON document and named tensor payload from a bundle.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-payload.meta"></a>`meta` | `Json.value` |  |
| <a name="fld-payload.tensors"></a>`tensors` | `(string * DynTensor.t) list` |  |

### <a name="val-encode"></a>`encode`

```sml
val encode : format_spec -> payload -> Word8Vector.vector
```

`encode spec payload` encodes `payload` with JCS canonical JSON and `.safetensors` under `spec`.

**Raises** [`TensorError.TensorError`](../../tensor/sig/TENSOR_ERROR.md#exn-tensorerror) with `InvalidFormat` if `#magic spec` is not 4 ASCII bytes or `#version spec <= 0`.

### <a name="val-decode"></a>`decode`

```sml
val decode : format_spec -> TensorError.limits -> Word8Vector.vector -> payload
```

`decode spec lim bytes` validates the 24-byte header, enforces `lim`, and decodes `meta` and `tensors`.

**Raises** [`TensorError.TensorError`](../../tensor/sig/TENSOR_ERROR.md#exn-tensorerror) with `InvalidFormat` or `LimitExceeded`.

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : format_spec -> TensorError.limits -> ByteSource.source -> header
```

`inspectSource spec lim src` validates the 24-byte header from `src` in O(1) memory without reading payloads.

**Raises** [`TensorError.TensorError`](../../tensor/sig/TENSOR_ERROR.md#exn-tensorerror) with `InvalidFormat` or `LimitExceeded`.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : format_spec -> TensorError.limits -> string -> payload
```

`readFile spec lim path` reads and decodes bundle file `path` under `lim` using bounded I/O.

**Raises** [`TensorError.TensorError`](../../tensor/sig/TENSOR_ERROR.md#exn-tensorerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io).

### <a name="val-writeatomic"></a>`writeAtomic`

```sml
val writeAtomic : format_spec -> string * payload -> unit
```

`writeAtomic spec (path, payload)` atomically encodes and writes `payload` to `path` via [`FileIo`](../../io/str/FileIo.md).

**Raises** [`TensorError.TensorError`](../../tensor/sig/TENSOR_ERROR.md#exn-tensorerror) or [`IO.Io`](../../basis/sig/IO.md#exn-io).

---

<sub>Generated by runedoc from lib/tensor/io/tensor\_bundle\_sig.sml; do not edit.</sub>
