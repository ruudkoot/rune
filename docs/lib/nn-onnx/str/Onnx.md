# structure Onnx

[ONNX Codec and Graph Optimizer](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; [Structures](../structures.md) &rsaquo; **Onnx**

|  |  |
| --- | --- |
| Signature | [`ONNX`](../sig/ONNX.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/nn/onnx/onnx.sml](../../../../lib/nn/onnx/onnx.sml) |

## Synopsis

```sml
structure Onnx :> ONNX
```

Pure Standard ML ONNX IR v3-v10 protobuf codec, bounded streaming inspector,
canonical external-data resolver, graph validator, and [`DynTensor.t`](../../tensor/sig/DYN_TENSOR.md#type-t) bridge.

## Members

What each means is on [`ONNX`](../sig/ONNX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`attr_value`](../sig/ONNX.md#type-attr_value) | `AttrFloat` &#124; `AttrInt` &#124; `AttrString` &#124; `AttrTensor` &#124; `AttrGraph` &#124; `AttrFloats` &#124; `AttrInts` &#124; `AttrStrings` &#124; `AttrTensors` &#124; `AttrGraphs` &#124; `AttrTypeProto` &#124; `AttrTypeProtos` |
| type | [`attribute`](../sig/ONNX.md#type-attribute) | `{docString : string, name : string, value : attr_value}` |
| datatype | [`data_location`](../sig/ONNX.md#type-data_location) | `LOC_DEFAULT` &#124; `LOC_EXTERNAL` |
| datatype | [`data_type`](../sig/ONNX.md#type-data_type) | `DT_UNDEFINED` &#124; `DT_FLOAT` &#124; `DT_UINT8` &#124; `DT_INT8` &#124; `DT_UINT16` &#124; `DT_INT16` &#124; `DT_INT32` &#124; `DT_INT64` &#124; `DT_STRING` &#124; `DT_BOOL` &#124; `DT_FLOAT16` &#124; `DT_DOUBLE` &#124; `DT_UINT32` &#124; `DT_UINT64` &#124; `DT_COMPLEX64` &#124; `DT_COMPLEX128` &#124; `DT_BFLOAT16` |
| datatype | [`dim`](../sig/ONNX.md#type-dim) | `DimValue` &#124; `DimParam` &#124; `DimUnknown` |
| type | [`graph`](../sig/ONNX.md#type-graph) | `{docString : string, initializer : tensor_proto list, input : value_info list, name : string, node : node list, output : value_info list, valueInfo : value_info list}` |
| type | [`model`](../sig/ONNX.md#type-model) | `{docString : string, domain : string, graph : graph option, irVersion : IntInf.int, metadataProps : (string * string) list, modelVersion : IntInf.int, opsetImport : opset_id list, producerName : string, producerVersion : string}` |
| type | [`model_summary`](../sig/ONNX.md#type-model_summary) | `{docString : string, domain : string, graphName : string, initializers : tensor_summary list, inputs : value_info list, irVersion : IntInf.int, metadataProps : (string * string) list, modelVersion : IntInf.int, nodeCount : int, ops : string list, opsetImport : opset_id list, outputs : value_info list, producerName : string, producerVersion : string}` |
| type | [`node`](../sig/ONNX.md#type-node) | `{attribute : attribute list, docString : string, domain : string, input : string list, name : string, opType : string, output : string list}` |
| type | [`opset_id`](../sig/ONNX.md#type-opset_id) | `{domain : string, version : IntInf.int}` |
| type | [`tensor_proto`](../sig/ONNX.md#type-tensor_proto) | `{dataLocation : data_location, dataType : data_type, dims : IntInf.int list, docString : string, doubleData : real list, externalData : (string * string) list, floatData : real list, int32Data : int list, int64Data : IntInf.int list, name : string, rawData : Word8Vector.vector option, stringData : Word8Vector.vector list, uint64Data : IntInf.int list}` |
| type | [`tensor_shape`](../sig/ONNX.md#type-tensor_shape) | `dim list` |
| type | [`tensor_summary`](../sig/ONNX.md#type-tensor_summary) | `{byteSize : IntInf.int, dataLocation : data_location, dataType : data_type, dims : IntInf.int list, name : string}` |
| datatype | [`type_kind`](../sig/ONNX.md#type-type_kind) | `TypeUndefined` &#124; `TypeTensor` &#124; `TypeSequence` &#124; `TypeMap` &#124; `TypeOptional` |
| type | [`type_proto`](../sig/ONNX.md#type-type_proto) | `{denotation : string, kind : type_kind}` |
| type | [`value_info`](../sig/ONNX.md#type-value_info) | `{docString : string, name : string, typeProto : type_proto option}` |
| val | [`dataTypeByteSize`](../sig/ONNX.md#val-datatypebytesize) | `data_type -> int option` |
| val | [`dataTypeFromInt`](../sig/ONNX.md#val-datatypefromint) | `int -> data_type` |
| val | [`dataTypeToInt`](../sig/ONNX.md#val-datatypetoint) | `data_type -> int` |
| val | [`dataTypeToString`](../sig/ONNX.md#val-datatypetostring) | `data_type -> string` |
| val | [`decode`](../sig/ONNX.md#val-decode) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> Word8Vector.vector -> model` |
| val | [`decodeSource`](../sig/ONNX.md#val-decodesource) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> ByteSource.source -> model` |
| val | [`emptyGraph`](../sig/ONNX.md#val-emptygraph) | `graph` |
| val | [`emptyModel`](../sig/ONNX.md#val-emptymodel) | `model` |
| val | [`emptyTensor`](../sig/ONNX.md#val-emptytensor) | `tensor_proto` |
| val | [`encode`](../sig/ONNX.md#val-encode) | `model -> Word8Vector.vector` |
| val | [`fromDynTensor`](../sig/ONNX.md#val-fromdyntensor) | `string -> DynTensor.t -> tensor_proto` |
| val | [`inspectSource`](../sig/ONNX.md#val-inspectsource) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> ByteSource.source -> model_summary` |
| val | [`readFile`](../sig/ONNX.md#val-readfile) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> string -> model` |
| val | [`resolveExternalData`](../sig/ONNX.md#val-resolveexternaldata) | `{baseDir : string, limits : {maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int}} -> tensor_proto -> Word8Vector.vector` |
| val | [`toDynTensor`](../sig/ONNX.md#val-todyntensor) | `tensor_proto -> DynTensor.t` |
| val | [`validate`](../sig/ONNX.md#val-validate) | `{maxArrayLen : int, maxElements : IntInf.int, maxEntries : int, maxHeaderBytes : int, maxKvSeqLen : int, maxMerges : int, maxMetadataDepth : int, maxNodes : int, maxProtoDepth : int, maxRank : int, maxStringBytes : int, maxTensorBytes : IntInf.int, maxTokens : int} -> model -> unit` |
| val | [`writeFile`](../sig/ONNX.md#val-writefile) | `string * model -> unit` |

---

<sub>Generated by runedoc from lib/nn/onnx/onnx.sml; do not edit.</sub>
