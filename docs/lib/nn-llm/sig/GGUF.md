# signature GGUF

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **GGUF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/nn/llm/gguf\_sig.sml](../../../../lib/nn/llm/gguf_sig.sml) |

## Synopsis

```sml
signature GGUF
structure Gguf :> GGUF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Gguf`](../str/Gguf.md) | Pure Standard ML GGUF v2/v3 binary format codec with O(header) streaming inspection, pre-allocation bomb limits, endianness handling, and typed metadata/tensor queries. | [lib/nn/llm/gguf.sml](../../../../lib/nn/llm/gguf.sml) |

Pure Standard ML GGUF v2/v3 binary format codec with O(header) streaming
inspection, pre-allocation bomb limits, endianness handling, and typed
metadata/tensor queries.

External equivalents: llama.cpp / `gguf-py` (`GGUFReader`, `GGUFWriter`),
`candle-core::quantized::gguf_file`.

## Contents

[Metadata Value Type Helpers](#metadata-value-type-helpers) &middot;
[Streaming Inspection &amp; Reading](#streaming-inspection--reading) &middot;
[Encoding &amp; Writing](#encoding--writing) &middot;
[Typed Metadata &amp; Tensor Query Helpers](#typed-metadata--tensor-query-helpers)

## Interface

<pre>
signature GGUF =
sig
  datatype <a href="#type-ggml_type">ggml_type</a> = datatype GgufQuant.ggml_type
  datatype <a href="#type-kv_type">kv_type</a> =
      <a href="#con-kvtypeuint8">KvTypeUInt8</a>
    | <a href="#con-kvtypeint8">KvTypeInt8</a>
    | <a href="#con-kvtypeuint16">KvTypeUInt16</a>
    | <a href="#con-kvtypeint16">KvTypeInt16</a>
    | <a href="#con-kvtypeuint32">KvTypeUInt32</a>
    | <a href="#con-kvtypeint32">KvTypeInt32</a>
    | <a href="#con-kvtypefloat32">KvTypeFloat32</a>
    | <a href="#con-kvtypebool">KvTypeBool</a>
    | <a href="#con-kvtypestring">KvTypeString</a>
    | <a href="#con-kvtypearray">KvTypeArray</a>
    | <a href="#con-kvtypeuint64">KvTypeUInt64</a>
    | <a href="#con-kvtypeint64">KvTypeInt64</a>
    | <a href="#con-kvtypefloat64">KvTypeFloat64</a>
  datatype <a href="#type-kv_value">kv_value</a> =
      <a href="#con-kvuint8">KvUInt8</a> of int
    | <a href="#con-kvint8">KvInt8</a> of int
    | <a href="#con-kvuint16">KvUInt16</a> of int
    | <a href="#con-kvint16">KvInt16</a> of int
    | <a href="#con-kvuint32">KvUInt32</a> of Word32.word
    | <a href="#con-kvint32">KvInt32</a> of Int32.int
    | <a href="#con-kvfloat32">KvFloat32</a> of Real32.real
    | <a href="#con-kvbool">KvBool</a> of bool
    | <a href="#con-kvstring">KvString</a> of string
    | <a href="#con-kvarray">KvArray</a> of {<a href="#fld-kvarray.elemtype">elemType</a> : kv_type, <a href="#fld-kvarray.items">items</a> : kv_value list}
    | <a href="#con-kvuint64">KvUInt64</a> of IntInf.int
    | <a href="#con-kvint64">KvInt64</a> of IntInf.int
    | <a href="#con-kvfloat64">KvFloat64</a> of real
  type <a href="#type-tensor_info">tensor_info</a> = {
    <a href="#fld-tensor_info.name">name</a> : string,
    <a href="#fld-tensor_info.dims">dims</a> : int list,
    <a href="#fld-tensor_info.ggmltype">ggmlType</a> : ggml_type,
    <a href="#fld-tensor_info.offset">offset</a> : IntInf.int
  }
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.version">version</a> : int,
    <a href="#fld-header.order">order</a> : Binary.order,
    <a href="#fld-header.alignment">alignment</a> : int,
    <a href="#fld-header.dataoffset">dataOffset</a> : IntInf.int,
    <a href="#fld-header.metadata">metadata</a> : (string * kv_value) list,
    <a href="#fld-header.tensors">tensors</a> : tensor_info list
  }
  type <a href="#type-encode_opts">encode_opts</a> = {
    <a href="#fld-encode_opts.version">version</a> : int,
    <a href="#fld-encode_opts.order">order</a> : Binary.order,
    <a href="#fld-encode_opts.alignment">alignment</a> : int
  }
  val <a href="#val-defaultencodeopts">defaultEncodeOpts</a> : encode_opts
  val <a href="#val-kvtypetoid">kvTypeToId</a> : kv_type -&gt; int
  val <a href="#val-idtokvtype">idToKvType</a> : int -&gt; kv_type
  val <a href="#val-kvtypename">kvTypeName</a> : kv_type -&gt; string
  val <a href="#val-kvvaluetype">kvValueType</a> : kv_value -&gt; kv_type
  val <a href="#val-inspectsource">inspectSource</a> : NnLimits.limits -&gt; ByteSource.source -&gt; header
  val <a href="#val-readheaderfile">readHeaderFile</a> : NnLimits.limits -&gt; string -&gt; header
  val <a href="#val-readtensorbytes">readTensorBytes</a> : NnLimits.limits -&gt; ByteSource.source -&gt; header -&gt; string -&gt; Word8Vector.vector
  val <a href="#val-readtensorbytesfile">readTensorBytesFile</a> : NnLimits.limits -&gt; string -&gt; header -&gt; string -&gt; Word8Vector.vector
  val <a href="#val-decodetensorquant">decodeTensorQuant</a> : NnLimits.limits -&gt; ByteSource.source -&gt; header -&gt; string -&gt; GgufQuant.qtensor
  val <a href="#val-decodetensorf32">decodeTensorF32</a> : NnLimits.limits -&gt; ByteSource.source -&gt; header -&gt; string -&gt; Tensor.f32
  val <a href="#val-decodetensorf64">decodeTensorF64</a> : NnLimits.limits -&gt; ByteSource.source -&gt; header -&gt; string -&gt; Tensor.f64
  val <a href="#val-encodewith">encodeWith</a> : encode_opts -&gt; {
    <a href="#fld-encodewith.metadata">metadata</a> : (string * kv_value) list,
    <a href="#fld-encodewith.tensors">tensors</a> : (string * GgufQuant.qtensor) list
  } -&gt; Word8Vector.vector
  val <a href="#val-encode">encode</a> : {
    <a href="#fld-encode.metadata">metadata</a> : (string * kv_value) list,
    <a href="#fld-encode.tensors">tensors</a> : (string * GgufQuant.qtensor) list
  } -&gt; Word8Vector.vector
  val <a href="#val-writefilewith">writeFileWith</a> : encode_opts -&gt; string * {
    <a href="#fld-writefilewith.metadata">metadata</a> : (string * kv_value) list,
    <a href="#fld-writefilewith.tensors">tensors</a> : (string * GgufQuant.qtensor) list
  } -&gt; unit
  val <a href="#val-writefile">writeFile</a> : string * {
    <a href="#fld-writefile.metadata">metadata</a> : (string * kv_value) list,
    <a href="#fld-writefile.tensors">tensors</a> : (string * GgufQuant.qtensor) list
  } -&gt; unit
  val <a href="#val-findmetadata">findMetadata</a> : header -&gt; string -&gt; kv_value option
  val <a href="#val-getstring">getString</a> : header -&gt; string -&gt; string option
  val <a href="#val-getint">getInt</a> : header -&gt; string -&gt; int option
  val <a href="#val-getintinf">getIntInf</a> : header -&gt; string -&gt; IntInf.int option
  val <a href="#val-getreal">getReal</a> : header -&gt; string -&gt; real option
  val <a href="#val-getbool">getBool</a> : header -&gt; string -&gt; bool option
  val <a href="#val-getstringarray">getStringArray</a> : header -&gt; string -&gt; string list option
  val <a href="#val-getintarray">getIntArray</a> : header -&gt; string -&gt; int list option
  val <a href="#val-getrealarray">getRealArray</a> : header -&gt; string -&gt; real list option
  val <a href="#val-findtensor">findTensor</a> : header -&gt; string -&gt; tensor_info option
end
</pre>

### <a name="type-ggml_type"></a>`ggml_type`

```sml
datatype ggml_type = datatype GgufQuant.ggml_type
```

GGML tensor storage and quantization format tag shared with [`GgufQuant.ggml_type`](../sig/GGUF_QUANT.md#type-ggml_type).

### <a name="type-kv_type"></a>`kv_type`

```sml
datatype kv_type =
    KvTypeUInt8
  | KvTypeInt8
  | KvTypeUInt16
  | KvTypeInt16
  | KvTypeUInt32
  | KvTypeInt32
  | KvTypeFloat32
  | KvTypeBool
  | KvTypeString
  | KvTypeArray
  | KvTypeUInt64
  | KvTypeInt64
  | KvTypeFloat64
```

GGUF metadata value type tag corresponding to enum IDs 0..12.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kvtypeuint8"></a>`KvTypeUInt8` |  | Unsigned 8-bit integer (ID 0). |
| <a name="con-kvtypeint8"></a>`KvTypeInt8` |  | Signed 8-bit integer (ID 1). |
| <a name="con-kvtypeuint16"></a>`KvTypeUInt16` |  | Unsigned 16-bit integer (ID 2). |
| <a name="con-kvtypeint16"></a>`KvTypeInt16` |  | Signed 16-bit integer (ID 3). |
| <a name="con-kvtypeuint32"></a>`KvTypeUInt32` |  | Unsigned 32-bit integer (ID 4). |
| <a name="con-kvtypeint32"></a>`KvTypeInt32` |  | Signed 32-bit integer (ID 5). |
| <a name="con-kvtypefloat32"></a>`KvTypeFloat32` |  | IEEE 754 binary32 float (ID 6). |
| <a name="con-kvtypebool"></a>`KvTypeBool` |  | Boolean value stored as 0 or 1 byte (ID 7). |
| <a name="con-kvtypestring"></a>`KvTypeString` |  | Length-prefixed UTF-8 string (ID 8). |
| <a name="con-kvtypearray"></a>`KvTypeArray` |  | Homogeneous typed metadata array (ID 9). |
| <a name="con-kvtypeuint64"></a>`KvTypeUInt64` |  | Unsigned 64-bit integer (ID 10). |
| <a name="con-kvtypeint64"></a>`KvTypeInt64` |  | Signed 64-bit integer (ID 11). |
| <a name="con-kvtypefloat64"></a>`KvTypeFloat64` |  | IEEE 754 binary64 float (ID 12). |

### <a name="type-kv_value"></a>`kv_value`

```sml
datatype kv_value =
    KvUInt8 of int
  | KvInt8 of int
  | KvUInt16 of int
  | KvInt16 of int
  | KvUInt32 of Word32.word
  | KvInt32 of Int32.int
  | KvFloat32 of Real32.real
  | KvBool of bool
  | KvString of string
  | KvArray of {elemType : kv_type, items : kv_value list}
  | KvUInt64 of IntInf.int
  | KvInt64 of IntInf.int
  | KvFloat64 of real
```

Typed GGUF metadata value covering all 13 GGUF scalar, string, and array kinds.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-kvuint8"></a>`KvUInt8` | `int` | Unsigned 8-bit integer `[0, 255]`. |
| <a name="con-kvint8"></a>`KvInt8` | `int` | Signed 8-bit integer `[~128, 127]`. |
| <a name="con-kvuint16"></a>`KvUInt16` | `int` | Unsigned 16-bit integer `[0, 65535]`. |
| <a name="con-kvint16"></a>`KvInt16` | `int` | Signed 16-bit integer `[~32768, 32767]`. |
| <a name="con-kvuint32"></a>`KvUInt32` | `Word32.word` | Unsigned 32-bit integer. |
| <a name="con-kvint32"></a>`KvInt32` | `Int32.int` | Signed 32-bit integer. |
| <a name="con-kvfloat32"></a>`KvFloat32` | `Real32.real` | 32-bit IEEE binary32 float. |
| <a name="con-kvbool"></a>`KvBool` | `bool` | Boolean flag. |
| <a name="con-kvstring"></a>`KvString` | `string` | UTF-8 string value. |
| <a name="con-kvarray"></a>`KvArray` | `{elemType : kv_type, items : kv_value list}` | Homogeneous array of `elemType`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kvarray.elemtype"></a>`elemType` | `kv_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-kvarray.items"></a>`items` | `kv_value list` |  |
| <a name="con-kvuint64"></a>`KvUInt64` | `IntInf.int` | Unsigned 64-bit integer `[0, 2^64 - 1]`. |
| <a name="con-kvint64"></a>`KvInt64` | `IntInf.int` | Signed 64-bit integer `[~2^63, 2^63 - 1]`. |
| <a name="con-kvfloat64"></a>`KvFloat64` | `real` | 64-bit IEEE binary64 float. |

### <a name="type-tensor_info"></a>`tensor_info`

```sml
type tensor_info = {
  name : string,
  dims : int list,
  ggmlType : ggml_type,
  offset : IntInf.int
}
```

Descriptor for a single tensor in a GGUF file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tensor_info.name"></a>`name` | `string` | Tensor name. |
| <a name="fld-tensor_info.dims"></a>`dims` | `int list` | Row-major logical shape (reversed from GGUF on-disk order). |
| <a name="fld-tensor_info.ggmltype"></a>`ggmlType` | `ggml_type` | Quantization or scalar element format. |
| <a name="fld-tensor_info.offset"></a>`offset` | `IntInf.int` | Byte offset relative to `dataOffset`. |

### <a name="type-header"></a>`header`

```sml
type header = {
  version : int,
  order : Binary.order,
  alignment : int,
  dataOffset : IntInf.int,
  metadata : (string * kv_value) list,
  tensors : tensor_info list
}
```

Parsed GGUF v2/v3 file header, metadata KV pairs, and tensor table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.version"></a>`version` | `int` | GGUF format version (`2` or `3`). |
| <a name="fld-header.order"></a>`order` | `Binary.order` | File byte order (`LittleEndian` or `BigEndian` in v3). |
| <a name="fld-header.alignment"></a>`alignment` | `int` | Tensor data alignment in bytes (default `32`). |
| <a name="fld-header.dataoffset"></a>`dataOffset` | `IntInf.int` | Byte offset where tensor data begins. |
| <a name="fld-header.metadata"></a>`metadata` | `(string * kv_value) list` | Ordered metadata key-value pairs. |
| <a name="fld-header.tensors"></a>`tensors` | `tensor_info list` | Tensor descriptors in file order. |

### <a name="type-encode_opts"></a>`encode_opts`

```sml
type encode_opts = {
  version : int,
  order : Binary.order,
  alignment : int
}
```

Serialization options for GGUF encoding and file writing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode_opts.version"></a>`version` | `int` | GGUF format version (`2` or `3`). |
| <a name="fld-encode_opts.order"></a>`order` | `Binary.order` | Byte order (`LittleEndian`, or `BigEndian` for v3). |
| <a name="fld-encode_opts.alignment"></a>`alignment` | `int` | Power-of-two byte alignment (e.g. `32`). |

### <a name="val-defaultencodeopts"></a>`defaultEncodeOpts`

```sml
val defaultEncodeOpts : encode_opts
```

Default GGUF encoding options (`{version = 3, order = Binary.LittleEndian, alignment = 32}`).

## Metadata Value Type Helpers

### <a name="val-kvtypetoid"></a>`kvTypeToId`

```sml
val kvTypeToId : kv_type -> int
```

`kvTypeToId t` returns the canonical GGUF metadata type ID (`0..12`).

### <a name="val-idtokvtype"></a>`idToKvType`

```sml
val idToKvType : int -> kv_type
```

`idToKvType id` decodes a GGUF metadata type ID (`0..12`) into [`kv_type`](#type-kv_type).

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` if `id` is outside `0..12`.

### <a name="val-kvtypename"></a>`kvTypeName`

```sml
val kvTypeName : kv_type -> string
```

`kvTypeName t` returns the canonical GGUF type name of `t`.

### <a name="val-kvvaluetype"></a>`kvValueType`

```sml
val kvValueType : kv_value -> kv_type
```

`kvValueType v` returns the [`kv_type`](#type-kv_type) tag of metadata value `v`.

## Streaming Inspection &amp; Reading

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : NnLimits.limits -> ByteSource.source -> header
```

`inspectSource lim src` streams and validates only the GGUF header, metadata, and tensor table from `src`.

Runs in O(header) memory without reading tensor payloads and enforces `lim`
before allocating string, array, entry, or dimension buffers.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`.

### <a name="val-readheaderfile"></a>`readHeaderFile`

```sml
val readHeaderFile : NnLimits.limits -> string -> header
```

`readHeaderFile lim path` opens `path`, inspects its GGUF header under `lim`, and closes it.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`.

### <a name="val-readtensorbytes"></a>`readTensorBytes`

```sml
val readTensorBytes : NnLimits.limits -> ByteSource.source -> header -> string -> Word8Vector.vector
```

`readTensorBytes lim src hdr name` reads the raw payload bytes of tensor `name` from `src`.

Enforces `lim` (`maxTensorBytes`) and header offset bounds before reading.

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`.

### <a name="val-readtensorbytesfile"></a>`readTensorBytesFile`

```sml
val readTensorBytesFile : NnLimits.limits -> string -> header -> string -> Word8Vector.vector
```

`readTensorBytesFile lim path hdr name` reads raw bytes of tensor `name` from file `path`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`.

### <a name="val-decodetensorquant"></a>`decodeTensorQuant`

```sml
val decodeTensorQuant : NnLimits.limits -> ByteSource.source -> header -> string -> GgufQuant.qtensor
```

`decodeTensorQuant lim src hdr name` loads tensor `name` as a [`GgufQuant.qtensor`](../sig/GGUF_QUANT.md#type-qtensor) (swapping BE payloads to LE).

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`.

### <a name="val-decodetensorf32"></a>`decodeTensorF32`

```sml
val decodeTensorF32 : NnLimits.limits -> ByteSource.source -> header -> string -> Tensor.f32
```

`decodeTensorF32 lim src hdr name` reads and dequantizes tensor `name` into [`Tensor.f32`](../../tensor/sig/TENSOR.md#type-f32).

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`.

### <a name="val-decodetensorf64"></a>`decodeTensorF64`

```sml
val decodeTensorF64 : NnLimits.limits -> ByteSource.source -> header -> string -> Tensor.f64
```

`decodeTensorF64 lim src hdr name` reads and dequantizes tensor `name` into [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64).

**Raises** [`NnError`](../../nn/str/NnError.md) with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`.

## Encoding &amp; Writing

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : encode_opts -> {
  metadata : (string * kv_value) list,
  tensors : (string * GgufQuant.qtensor) list
} -> Word8Vector.vector
```

`encodeWith opts payload` encodes metadata and quantized tensors into a GGUF byte vector.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `FormatError`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodewith.metadata"></a>`metadata` | `(string * kv_value) list` |  |
| <a name="fld-encodewith.tensors"></a>`tensors` | `(string * GgufQuant.qtensor) list` |  |

### <a name="val-encode"></a>`encode`

```sml
val encode : {
  metadata : (string * kv_value) list,
  tensors : (string * GgufQuant.qtensor) list
} -> Word8Vector.vector
```

`encode payload` encodes metadata and tensors using [`defaultEncodeOpts`](#val-defaultencodeopts).

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `FormatError`, or `ShapeMismatch`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encode.metadata"></a>`metadata` | `(string * kv_value) list` |  |
| <a name="fld-encode.tensors"></a>`tensors` | `(string * GgufQuant.qtensor) list` |  |

### <a name="val-writefilewith"></a>`writeFileWith`

```sml
val writeFileWith : encode_opts -> string * {
  metadata : (string * kv_value) list,
  tensors : (string * GgufQuant.qtensor) list
} -> unit
```

`writeFileWith opts (path, payload)` streams metadata and tensors to `path` atomically.

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `FormatError`, `ShapeMismatch`, or `IoError`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefilewith.metadata"></a>`metadata` | `(string * kv_value) list` |  |
| <a name="fld-writefilewith.tensors"></a>`tensors` | `(string * GgufQuant.qtensor) list` |  |

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * {
  metadata : (string * kv_value) list,
  tensors : (string * GgufQuant.qtensor) list
} -> unit
```

`writeFile (path, payload)` writes a GGUF v3 file atomically using [`defaultEncodeOpts`](#val-defaultencodeopts).

**Raises** [`NnError`](../../nn/str/NnError.md) with `InvalidArgument`, `FormatError`, `ShapeMismatch`, or `IoError`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefile.metadata"></a>`metadata` | `(string * kv_value) list` |  |
| <a name="fld-writefile.tensors"></a>`tensors` | `(string * GgufQuant.qtensor) list` |  |

## Typed Metadata &amp; Tensor Query Helpers

### <a name="val-findmetadata"></a>`findMetadata`

```sml
val findMetadata : header -> string -> kv_value option
```

`findMetadata hdr key` looks up metadata entry `key` in `hdr`.

### <a name="val-getstring"></a>`getString`

```sml
val getString : header -> string -> string option
```

`getString hdr key` returns `SOME s` if `key` is bound to `KvString s`, else `NONE`.

### <a name="val-getint"></a>`getInt`

```sml
val getInt : header -> string -> int option
```

`getInt hdr key` returns `SOME n` if `key` is an integer KV value fitting in `int`, else `NONE`.

### <a name="val-getintinf"></a>`getIntInf`

```sml
val getIntInf : header -> string -> IntInf.int option
```

`getIntInf hdr key` returns `SOME n` if `key` is any integer KV value, else `NONE`.

### <a name="val-getreal"></a>`getReal`

```sml
val getReal : header -> string -> real option
```

`getReal hdr key` returns `SOME r` if `key` is a float or integer KV value, else `NONE`.

### <a name="val-getbool"></a>`getBool`

```sml
val getBool : header -> string -> bool option
```

`getBool hdr key` returns `SOME b` if `key` is bound to `KvBool b`, else `NONE`.

### <a name="val-getstringarray"></a>`getStringArray`

```sml
val getStringArray : header -> string -> string list option
```

`getStringArray hdr key` returns `SOME ss` if `key` is a string array, else `NONE`.

### <a name="val-getintarray"></a>`getIntArray`

```sml
val getIntArray : header -> string -> int list option
```

`getIntArray hdr key` returns `SOME ns` if `key` is an integer array fitting in `int`, else `NONE`.

### <a name="val-getrealarray"></a>`getRealArray`

```sml
val getRealArray : header -> string -> real list option
```

`getRealArray hdr key` returns `SOME rs` if `key` is a numeric array, else `NONE`.

### <a name="val-findtensor"></a>`findTensor`

```sml
val findTensor : header -> string -> tensor_info option
```

`findTensor hdr name` finds the descriptor for tensor `name` in `hdr`.

---

<sub>Generated by runedoc from lib/nn/llm/gguf\_sig.sml; do not edit.</sub>
