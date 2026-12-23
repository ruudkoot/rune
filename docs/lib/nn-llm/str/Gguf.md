# structure Gguf

[Quantized GGUF &amp; LLM Inference](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **Gguf**

|  |  |
| --- | --- |
| Signature | [`GGUF`](../sig/GGUF.md) |
| Status | required |
| Members | 32 |
| Tests | not listed |
| Source | [lib/nn/llm/gguf.sml](../../../../lib/nn/llm/gguf.sml) |

## Synopsis

```sml
structure Gguf :> GGUF
```

Pure Standard ML GGUF v2/v3 binary format codec with O(header) streaming
inspection, pre-allocation bomb limits, endianness handling, and typed
metadata/tensor queries.

## Members

What each means is on [`GGUF`](../sig/GGUF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`encode_opts`](../sig/GGUF.md#type-encode_opts) | `{alignment : int, order : Binary.order, version : int}` |
| datatype | [`ggml_type`](../sig/GGUF.md#type-ggml_type) | `F32` &#124; `F16` &#124; `Q4_0` &#124; `Q4_1` &#124; `Q5_0` &#124; `Q5_1` &#124; `Q8_0` &#124; `Q8_1` &#124; `Q2_K` &#124; `Q3_K` &#124; `Q4_K` &#124; `Q5_K` &#124; `Q6_K` &#124; `Q8_K` &#124; `IQ4_NL` &#124; `IQ4_XS` &#124; `TQ1_0` &#124; `TQ2_0` &#124; `I8` &#124; `I16` &#124; `I32` &#124; `I64` &#124; `F64` &#124; `BF16` |
| type | [`header`](../sig/GGUF.md#type-header) | `{alignment : int, dataOffset : IntInf.int, metadata : (string * kv_value) list, order : Binary.order, tensors : tensor_info list, version : int}` |
| datatype | [`kv_type`](../sig/GGUF.md#type-kv_type) | `KvTypeUInt8` &#124; `KvTypeInt8` &#124; `KvTypeUInt16` &#124; `KvTypeInt16` &#124; `KvTypeUInt32` &#124; `KvTypeInt32` &#124; `KvTypeFloat32` &#124; `KvTypeBool` &#124; `KvTypeString` &#124; `KvTypeArray` &#124; `KvTypeUInt64` &#124; `KvTypeInt64` &#124; `KvTypeFloat64` |
| datatype | [`kv_value`](../sig/GGUF.md#type-kv_value) | `KvUInt8` &#124; `KvInt8` &#124; `KvUInt16` &#124; `KvInt16` &#124; `KvUInt32` &#124; `KvInt32` &#124; `KvFloat32` &#124; `KvBool` &#124; `KvString` &#124; `KvArray` &#124; `KvUInt64` &#124; `KvInt64` &#124; `KvFloat64` |
| type | [`tensor_info`](../sig/GGUF.md#type-tensor_info) | `{dims : int list, ggmlType : ggml_type, name : string, offset : IntInf.int}` |
| val | [`decodeTensorF32`](../sig/GGUF.md#val-decodetensorf32) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> ByteSource.source -> header -> string -> Real32.real Tensor.t` |
| val | [`decodeTensorF64`](../sig/GGUF.md#val-decodetensorf64) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> ByteSource.source -> header -> string -> real Tensor.t` |
| val | [`decodeTensorQuant`](../sig/GGUF.md#val-decodetensorquant) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> ByteSource.source -> header -> string -> {bytes : Word8Vector.vector, qtype : ggml_type, shape : int list}` |
| val | [`defaultEncodeOpts`](../sig/GGUF.md#val-defaultencodeopts) | `encode_opts` |
| val | [`encode`](../sig/GGUF.md#val-encode) | `{metadata : (string * kv_value) list, tensors : (string * {bytes : Word8Vector.vector, qtype : ggml_type, shape : int list}) list} -> Word8Vector.vector` |
| val | [`encodeWith`](../sig/GGUF.md#val-encodewith) | `encode_opts -> {metadata : (string * kv_value) list, tensors : (string * {bytes : Word8Vector.vector, qtype : ggml_type, shape : int list}) list} -> Word8Vector.vector` |
| val | [`findMetadata`](../sig/GGUF.md#val-findmetadata) | `header -> string -> kv_value option` |
| val | [`findTensor`](../sig/GGUF.md#val-findtensor) | `header -> string -> tensor_info option` |
| val | [`getBool`](../sig/GGUF.md#val-getbool) | `header -> string -> bool option` |
| val | [`getInt`](../sig/GGUF.md#val-getint) | `header -> string -> int option` |
| val | [`getIntArray`](../sig/GGUF.md#val-getintarray) | `header -> string -> int list option` |
| val | [`getIntInf`](../sig/GGUF.md#val-getintinf) | `header -> string -> IntInf.int option` |
| val | [`getReal`](../sig/GGUF.md#val-getreal) | `header -> string -> real option` |
| val | [`getRealArray`](../sig/GGUF.md#val-getrealarray) | `header -> string -> real list option` |
| val | [`getString`](../sig/GGUF.md#val-getstring) | `header -> string -> string option` |
| val | [`getStringArray`](../sig/GGUF.md#val-getstringarray) | `header -> string -> string list option` |
| val | [`idToKvType`](../sig/GGUF.md#val-idtokvtype) | `int -> kv_type` |
| val | [`inspectSource`](../sig/GGUF.md#val-inspectsource) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> ByteSource.source -> header` |
| val | [`kvTypeName`](../sig/GGUF.md#val-kvtypename) | `kv_type -> string` |
| val | [`kvTypeToId`](../sig/GGUF.md#val-kvtypetoid) | `kv_type -> int` |
| val | [`kvValueType`](../sig/GGUF.md#val-kvvaluetype) | `kv_value -> kv_type` |
| val | [`readHeaderFile`](../sig/GGUF.md#val-readheaderfile) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> string -> header` |
| val | [`readTensorBytes`](../sig/GGUF.md#val-readtensorbytes) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> ByteSource.source -> header -> string -> Word8Vector.vector` |
| val | [`readTensorBytesFile`](../sig/GGUF.md#val-readtensorbytesfile) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> string -> header -> string -> Word8Vector.vector` |
| val | [`writeFile`](../sig/GGUF.md#val-writefile) | `string * {metadata : (string * kv_value) list, tensors : (string * {bytes : Word8Vector.vector, qtype : ggml_type, shape : int list}) list} -> unit` |
| val | [`writeFileWith`](../sig/GGUF.md#val-writefilewith) | `encode_opts -> string * {metadata : (string * kv_value) list, tensors : (string * {bytes : Word8Vector.vector, qtype : ggml_type, shape : int list}) list} -> unit` |

---

<sub>Generated by runedoc from lib/nn/llm/gguf.sml; do not edit.</sub>
