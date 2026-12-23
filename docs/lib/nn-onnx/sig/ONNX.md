# signature ONNX

[ONNX Codec and Graph Optimizer](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **ONNX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/nn/onnx/onnx\_sig.sml](../../../../lib/nn/onnx/onnx_sig.sml) |

## Synopsis

```sml
signature ONNX
structure Onnx :> ONNX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Onnx`](../str/Onnx.md) | Pure Standard ML ONNX IR v3-v10 protobuf codec, bounded streaming inspector, canonical external-data resolver, graph validator, and `DynTensor.t` bridge. | [lib/nn/onnx/onnx.sml](../../../../lib/nn/onnx/onnx.sml) |

Pure Standard ML ONNX IR v3-v10 protobuf codec, bounded streaming inspector,
canonical external-data resolver, graph validator, and [`DynTensor.t`](../../tensor/sig/DYN_TENSOR.md#type-t) bridge.

External equivalents: ONNX Python onnx.ModelProto / onnx.load /
onnx.save / onnx.checker, Rust `tract-onnx` / `ort`.

## Contents

[ONNX IR Types &amp; Schema AST](#onnx-ir-types--schema-ast) &middot;
[Data Type Utilities &amp; Empty Builders](#data-type-utilities--empty-builders) &middot;
[Bounded Streaming Inspection, Decoding, Encoding &amp; Validation](#bounded-streaming-inspection-decoding-encoding--validation) &middot;
[DynTensor.t Conversion](#dyntensort-conversion)

## Interface

<pre>
signature ONNX =
sig
  datatype <a href="#type-data_type">data_type</a> =
      <a href="#con-dt_undefined">DT_UNDEFINED</a>
    | <a href="#con-dt_float">DT_FLOAT</a>
    | <a href="#con-dt_uint8">DT_UINT8</a>
    | <a href="#con-dt_int8">DT_INT8</a>
    | <a href="#con-dt_uint16">DT_UINT16</a>
    | <a href="#con-dt_int16">DT_INT16</a>
    | <a href="#con-dt_int32">DT_INT32</a>
    | <a href="#con-dt_int64">DT_INT64</a>
    | <a href="#con-dt_string">DT_STRING</a>
    | <a href="#con-dt_bool">DT_BOOL</a>
    | <a href="#con-dt_float16">DT_FLOAT16</a>
    | <a href="#con-dt_double">DT_DOUBLE</a>
    | <a href="#con-dt_uint32">DT_UINT32</a>
    | <a href="#con-dt_uint64">DT_UINT64</a>
    | <a href="#con-dt_complex64">DT_COMPLEX64</a>
    | <a href="#con-dt_complex128">DT_COMPLEX128</a>
    | <a href="#con-dt_bfloat16">DT_BFLOAT16</a>
  datatype <a href="#type-data_location">data_location</a> =
      <a href="#con-loc_default">LOC_DEFAULT</a>
    | <a href="#con-loc_external">LOC_EXTERNAL</a>
  datatype <a href="#type-dim">dim</a> =
      <a href="#con-dimvalue">DimValue</a> of IntInf.int
    | <a href="#con-dimparam">DimParam</a> of string
    | <a href="#con-dimunknown">DimUnknown</a>
  type <a href="#type-tensor_shape">tensor_shape</a> = dim list
  datatype <a href="#type-type_kind">type_kind</a> =
      <a href="#con-typeundefined">TypeUndefined</a>
    | <a href="#con-typetensor">TypeTensor</a> of {<a href="#fld-typetensor.elemtype">elemType</a> : data_type, <a href="#fld-typetensor.shape">shape</a> : tensor_shape option}
    | <a href="#con-typesequence">TypeSequence</a> of {<a href="#fld-typesequence.kind">kind</a> : type_kind, <a href="#fld-typesequence.denotation">denotation</a> : string}
    | <a href="#con-typemap">TypeMap</a> of {<a href="#fld-typemap.keytype">keyType</a> : data_type, <a href="#fld-typemap.valuetype">valueType</a> : {kind : type_kind, denotation : string}}
    | <a href="#con-typeoptional">TypeOptional</a> of {<a href="#fld-typeoptional.kind">kind</a> : type_kind, <a href="#fld-typeoptional.denotation">denotation</a> : string}
  type <a href="#type-type_proto">type_proto</a> = {
    <a href="#fld-type_proto.kind">kind</a> : type_kind,
    <a href="#fld-type_proto.denotation">denotation</a> : string
  }
  type <a href="#type-value_info">value_info</a> = {
    <a href="#fld-value_info.name">name</a> : string,
    <a href="#fld-value_info.typeproto">typeProto</a> : type_proto option,
    <a href="#fld-value_info.docstring">docString</a> : string
  }
  type <a href="#type-opset_id">opset_id</a> = {
    <a href="#fld-opset_id.domain">domain</a> : string,
    <a href="#fld-opset_id.version">version</a> : IntInf.int
  }
  type <a href="#type-tensor_proto">tensor_proto</a> = {
    <a href="#fld-tensor_proto.dims">dims</a> : IntInf.int list,
    <a href="#fld-tensor_proto.datatype">dataType</a> : data_type,
    <a href="#fld-tensor_proto.name">name</a> : string,
    <a href="#fld-tensor_proto.rawdata">rawData</a> : Word8Vector.vector option,
    <a href="#fld-tensor_proto.floatdata">floatData</a> : real list,
    <a href="#fld-tensor_proto.doubledata">doubleData</a> : real list,
    <a href="#fld-tensor_proto.int32data">int32Data</a> : int list,
    <a href="#fld-tensor_proto.int64data">int64Data</a> : IntInf.int list,
    <a href="#fld-tensor_proto.uint64data">uint64Data</a> : IntInf.int list,
    <a href="#fld-tensor_proto.stringdata">stringData</a> : Word8Vector.vector list,
    <a href="#fld-tensor_proto.datalocation">dataLocation</a> : data_location,
    <a href="#fld-tensor_proto.externaldata">externalData</a> : (string * string) list,
    <a href="#fld-tensor_proto.docstring">docString</a> : string
  }
  datatype <a href="#type-attr_value">attr_value</a> =
      <a href="#con-attrfloat">AttrFloat</a> of real
    | <a href="#con-attrint">AttrInt</a> of IntInf.int
    | <a href="#con-attrstring">AttrString</a> of string
    | <a href="#con-attrtensor">AttrTensor</a> of tensor_proto
    | <a href="#con-attrgraph">AttrGraph</a> of {
        <a href="#fld-attrgraph.name">name</a> : string,
        <a href="#fld-attrgraph.node">node</a> : {
          input : string list,
          output : string list,
          name : string,
          opType : string,
          domain : string,
          attribute : {name : string, value : attr_value, docString : string} list,
          docString : string
        } list,
        <a href="#fld-attrgraph.initializer">initializer</a> : tensor_proto list,
        <a href="#fld-attrgraph.input">input</a> : value_info list,
        <a href="#fld-attrgraph.output">output</a> : value_info list,
        <a href="#fld-attrgraph.valueinfo">valueInfo</a> : value_info list,
        <a href="#fld-attrgraph.docstring">docString</a> : string
      }
    | <a href="#con-attrfloats">AttrFloats</a> of real list
    | <a href="#con-attrints">AttrInts</a> of IntInf.int list
    | <a href="#con-attrstrings">AttrStrings</a> of string list
    | <a href="#con-attrtensors">AttrTensors</a> of tensor_proto list
    | <a href="#con-attrgraphs">AttrGraphs</a> of {
        name : string,
        node : {
          input : string list,
          output : string list,
          name : string,
          opType : string,
          domain : string,
          attribute : {name : string, value : attr_value, docString : string} list,
          docString : string
        } list,
        initializer : tensor_proto list,
        input : value_info list,
        output : value_info list,
        valueInfo : value_info list,
        docString : string
      } list
    | <a href="#con-attrtypeproto">AttrTypeProto</a> of type_proto
    | <a href="#con-attrtypeprotos">AttrTypeProtos</a> of type_proto list
  type <a href="#type-attribute">attribute</a> = {
    <a href="#fld-attribute.name">name</a> : string,
    <a href="#fld-attribute.value">value</a> : attr_value,
    <a href="#fld-attribute.docstring">docString</a> : string
  }
  type <a href="#type-node">node</a> = {
    <a href="#fld-node.input">input</a> : string list,
    <a href="#fld-node.output">output</a> : string list,
    <a href="#fld-node.name">name</a> : string,
    <a href="#fld-node.optype">opType</a> : string,
    <a href="#fld-node.domain">domain</a> : string,
    <a href="#fld-node.attribute">attribute</a> : attribute list,
    <a href="#fld-node.docstring">docString</a> : string
  }
  type <a href="#type-graph">graph</a> = {
    <a href="#fld-graph.name">name</a> : string,
    <a href="#fld-graph.node">node</a> : node list,
    <a href="#fld-graph.initializer">initializer</a> : tensor_proto list,
    <a href="#fld-graph.input">input</a> : value_info list,
    <a href="#fld-graph.output">output</a> : value_info list,
    <a href="#fld-graph.valueinfo">valueInfo</a> : value_info list,
    <a href="#fld-graph.docstring">docString</a> : string
  }
  type <a href="#type-model">model</a> = {
    <a href="#fld-model.irversion">irVersion</a> : IntInf.int,
    <a href="#fld-model.opsetimport">opsetImport</a> : opset_id list,
    <a href="#fld-model.producername">producerName</a> : string,
    <a href="#fld-model.producerversion">producerVersion</a> : string,
    <a href="#fld-model.domain">domain</a> : string,
    <a href="#fld-model.modelversion">modelVersion</a> : IntInf.int,
    <a href="#fld-model.docstring">docString</a> : string,
    <a href="#fld-model.graph">graph</a> : graph option,
    <a href="#fld-model.metadataprops">metadataProps</a> : (string * string) list
  }
  type <a href="#type-tensor_summary">tensor_summary</a> = {
    <a href="#fld-tensor_summary.name">name</a> : string,
    <a href="#fld-tensor_summary.datatype">dataType</a> : data_type,
    <a href="#fld-tensor_summary.dims">dims</a> : IntInf.int list,
    <a href="#fld-tensor_summary.datalocation">dataLocation</a> : data_location,
    <a href="#fld-tensor_summary.bytesize">byteSize</a> : IntInf.int
  }
  type <a href="#type-model_summary">model_summary</a> = {
    <a href="#fld-model_summary.irversion">irVersion</a> : IntInf.int,
    <a href="#fld-model_summary.opsetimport">opsetImport</a> : opset_id list,
    <a href="#fld-model_summary.producername">producerName</a> : string,
    <a href="#fld-model_summary.producerversion">producerVersion</a> : string,
    <a href="#fld-model_summary.domain">domain</a> : string,
    <a href="#fld-model_summary.modelversion">modelVersion</a> : IntInf.int,
    <a href="#fld-model_summary.docstring">docString</a> : string,
    <a href="#fld-model_summary.metadataprops">metadataProps</a> : (string * string) list,
    <a href="#fld-model_summary.graphname">graphName</a> : string,
    <a href="#fld-model_summary.nodecount">nodeCount</a> : int,
    <a href="#fld-model_summary.ops">ops</a> : string list,
    <a href="#fld-model_summary.inputs">inputs</a> : value_info list,
    <a href="#fld-model_summary.outputs">outputs</a> : value_info list,
    <a href="#fld-model_summary.initializers">initializers</a> : tensor_summary list
  }
  val <a href="#val-datatypetoint">dataTypeToInt</a> : data_type -&gt; int
  val <a href="#val-datatypefromint">dataTypeFromInt</a> : int -&gt; data_type
  val <a href="#val-datatypetostring">dataTypeToString</a> : data_type -&gt; string
  val <a href="#val-datatypebytesize">dataTypeByteSize</a> : data_type -&gt; int option
  val <a href="#val-emptytensor">emptyTensor</a> : tensor_proto
  val <a href="#val-emptygraph">emptyGraph</a> : graph
  val <a href="#val-emptymodel">emptyModel</a> : model
  val <a href="#val-inspectsource">inspectSource</a> : NnLimits.limits -&gt; ByteSource.source -&gt; model_summary
  val <a href="#val-decode">decode</a> : NnLimits.limits -&gt; Word8Vector.vector -&gt; model
  val <a href="#val-decodesource">decodeSource</a> : NnLimits.limits -&gt; ByteSource.source -&gt; model
  val <a href="#val-encode">encode</a> : model -&gt; Word8Vector.vector
  val <a href="#val-readfile">readFile</a> : NnLimits.limits -&gt; string -&gt; model
  val <a href="#val-writefile">writeFile</a> : string * model -&gt; unit
  val <a href="#val-resolveexternaldata">resolveExternalData</a> : {<a href="#fld-resolveexternaldata.basedir">baseDir</a> : string, <a href="#fld-resolveexternaldata.limits">limits</a> : NnLimits.limits} -&gt; tensor_proto -&gt; Word8Vector.vector
  val <a href="#val-validate">validate</a> : NnLimits.limits -&gt; model -&gt; unit
  val <a href="#val-todyntensor">toDynTensor</a> : tensor_proto -&gt; DynTensor.t
  val <a href="#val-fromdyntensor">fromDynTensor</a> : string -&gt; DynTensor.t -&gt; tensor_proto
end
</pre>

## ONNX IR Types &amp; Schema AST

### <a name="type-data_type"></a>`data_type`

```sml
datatype data_type =
    DT_UNDEFINED
  | DT_FLOAT
  | DT_UINT8
  | DT_INT8
  | DT_UINT16
  | DT_INT16
  | DT_INT32
  | DT_INT64
  | DT_STRING
  | DT_BOOL
  | DT_FLOAT16
  | DT_DOUBLE
  | DT_UINT32
  | DT_UINT64
  | DT_COMPLEX64
  | DT_COMPLEX128
  | DT_BFLOAT16
```

ONNX TensorProto.DataType element type tags.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dt_undefined"></a>`DT_UNDEFINED` |  | Unspecified element type (`0`). |
| <a name="con-dt_float"></a>`DT_FLOAT` |  | 32-bit IEEE binary32 float (`1`). |
| <a name="con-dt_uint8"></a>`DT_UINT8` |  | 8-bit unsigned integer (`2`). |
| <a name="con-dt_int8"></a>`DT_INT8` |  | 8-bit signed integer (`3`). |
| <a name="con-dt_uint16"></a>`DT_UINT16` |  | 16-bit unsigned integer (`4`). |
| <a name="con-dt_int16"></a>`DT_INT16` |  | 16-bit signed integer (`5`). |
| <a name="con-dt_int32"></a>`DT_INT32` |  | 32-bit signed integer (`6`). |
| <a name="con-dt_int64"></a>`DT_INT64` |  | 64-bit signed integer (`7`). |
| <a name="con-dt_string"></a>`DT_STRING` |  | Variable-length UTF-8/byte string (`8`). |
| <a name="con-dt_bool"></a>`DT_BOOL` |  | Boolean stored as 1 byte (`9`). |
| <a name="con-dt_float16"></a>`DT_FLOAT16` |  | 16-bit IEEE binary16 float (`10`). |
| <a name="con-dt_double"></a>`DT_DOUBLE` |  | 64-bit IEEE binary64 double (`11`). |
| <a name="con-dt_uint32"></a>`DT_UINT32` |  | 32-bit unsigned integer (`12`). |
| <a name="con-dt_uint64"></a>`DT_UINT64` |  | 64-bit unsigned integer (`13`). |
| <a name="con-dt_complex64"></a>`DT_COMPLEX64` |  | 64-bit interleaved binary32 complex (`14`). |
| <a name="con-dt_complex128"></a>`DT_COMPLEX128` |  | 128-bit interleaved binary64 complex (`15`). |
| <a name="con-dt_bfloat16"></a>`DT_BFLOAT16` |  | 16-bit brain float (`16`). |

### <a name="type-data_location"></a>`data_location`

```sml
datatype data_location =
    LOC_DEFAULT
  | LOC_EXTERNAL
```

ONNX TensorProto.DataLocation storage tag.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-loc_default"></a>`LOC_DEFAULT` |  | Tensor payload stored inline in the protobuf message. |
| <a name="con-loc_external"></a>`LOC_EXTERNAL` |  | Tensor payload stored in an external file via `externalData`. |

### <a name="type-dim"></a>`dim`

```sml
datatype dim =
    DimValue of IntInf.int
  | DimParam of string
  | DimUnknown
```

Symbolic or static dimension in TensorShapeProto.Dimension.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dimvalue"></a>`DimValue` | `IntInf.int` | Static integer extent. |
| <a name="con-dimparam"></a>`DimParam` | `string` | Named symbolic dimension (e.g. `"batch"`). |
| <a name="con-dimunknown"></a>`DimUnknown` |  | Unspecified dimension (`?`). |

### <a name="type-tensor_shape"></a>`tensor_shape`

```sml
type tensor_shape = dim list
```

Ranked shape composed of static, symbolic, or unknown dimensions.

### <a name="type-type_kind"></a>`type_kind`

```sml
datatype type_kind =
    TypeUndefined
  | TypeTensor of {elemType : data_type, shape : tensor_shape option}
  | TypeSequence of {kind : type_kind, denotation : string}
  | TypeMap of {keyType : data_type, valueType : {kind : type_kind, denotation : string}}
  | TypeOptional of {kind : type_kind, denotation : string}
```

Value type payload in `TypeProto`, supporting tensors, sequences, maps, and optionals.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-typeundefined"></a>`TypeUndefined` |  | Unspecified type. |
| <a name="con-typetensor"></a>`TypeTensor` | `{elemType : data_type, shape : tensor_shape option}` | Dense tensor type. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typetensor.elemtype"></a>`elemType` | `data_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typetensor.shape"></a>`shape` | `tensor_shape option` |  |
| <a name="con-typesequence"></a>`TypeSequence` | `{kind : type_kind, denotation : string}` | Homogeneous sequence type. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typesequence.kind"></a>`kind` | `type_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typesequence.denotation"></a>`denotation` | `string` |  |
| <a name="con-typemap"></a>`TypeMap` | `{keyType : data_type, valueType : {kind : type_kind, denotation : string}}` | Key-value map type. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typemap.keytype"></a>`keyType` | `data_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typemap.valuetype"></a>`valueType` | `{kind : type_kind, denotation : string}` |  |
| <a name="con-typeoptional"></a>`TypeOptional` | `{kind : type_kind, denotation : string}` | Optional wrapper type. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typeoptional.kind"></a>`kind` | `type_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-typeoptional.denotation"></a>`denotation` | `string` |  |

### <a name="type-type_proto"></a>`type_proto`

```sml
type type_proto = {
  kind : type_kind,
  denotation : string
}
```

ONNX `TypeProto` pairing a [`type_kind`](#type-type_kind) with an optional semantic denotation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-type_proto.kind"></a>`kind` | `type_kind` | Structural type variant. |
| <a name="fld-type_proto.denotation"></a>`denotation` | `string` | Optional ONNX type denotation string. |

### <a name="type-value_info"></a>`value_info`

```sml
type value_info = {
  name : string,
  typeProto : type_proto option,
  docString : string
}
```

ONNX `ValueInfoProto` describing a graph input, output, or intermediate value.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-value_info.name"></a>`name` | `string` | SSA tensor value name. |
| <a name="fld-value_info.typeproto"></a>`typeProto` | `type_proto option` | Optional static type and shape annotation. |
| <a name="fld-value_info.docstring"></a>`docString` | `string` | Optional documentation comment. |

### <a name="type-opset_id"></a>`opset_id`

```sml
type opset_id = {
  domain : string,
  version : IntInf.int
}
```

ONNX `OperatorSetIdProto` identifying an operator domain and version.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opset_id.domain"></a>`domain` | `string` | Operator domain (`""` or `"ai.onnx"` for standard ONNX). |
| <a name="fld-opset_id.version"></a>`version` | `IntInf.int` | Domain opset version (11-21 for standard ONNX). |

### <a name="type-tensor_proto"></a>`tensor_proto`

```sml
type tensor_proto = {
  dims : IntInf.int list,
  dataType : data_type,
  name : string,
  rawData : Word8Vector.vector option,
  floatData : real list,
  doubleData : real list,
  int32Data : int list,
  int64Data : IntInf.int list,
  uint64Data : IntInf.int list,
  stringData : Word8Vector.vector list,
  dataLocation : data_location,
  externalData : (string * string) list,
  docString : string
}
```

ONNX `TensorProto` carrying inline raw bytes, typed repeated data, or external refs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tensor_proto.dims"></a>`dims` | `IntInf.int list` | Tensor dimensions. |
| <a name="fld-tensor_proto.datatype"></a>`dataType` | `data_type` | Element data type. |
| <a name="fld-tensor_proto.name"></a>`name` | `string` | Optional initializer or tensor name. |
| <a name="fld-tensor_proto.rawdata"></a>`rawData` | `Word8Vector.vector option` | Little-endian packed payload bytes. |
| <a name="fld-tensor_proto.floatdata"></a>`floatData` | `real list` | Repeated `float` elements. |
| <a name="fld-tensor_proto.doubledata"></a>`doubleData` | `real list` | Repeated `double` elements. |
| <a name="fld-tensor_proto.int32data"></a>`int32Data` | `int list` | Repeated `int32`/small-int/half-bits elements. |
| <a name="fld-tensor_proto.int64data"></a>`int64Data` | `IntInf.int list` | Repeated `int64` elements. |
| <a name="fld-tensor_proto.uint64data"></a>`uint64Data` | `IntInf.int list` | Repeated `uint64` elements. |
| <a name="fld-tensor_proto.stringdata"></a>`stringData` | `Word8Vector.vector list` | Repeated raw string elements. |
| <a name="fld-tensor_proto.datalocation"></a>`dataLocation` | `data_location` | Inline vs external storage location. |
| <a name="fld-tensor_proto.externaldata"></a>`externalData` | `(string * string) list` | External key-value entries (`location`, `offset`, `length`). |
| <a name="fld-tensor_proto.docstring"></a>`docString` | `string` | Optional documentation comment. |

### <a name="type-attr_value"></a>`attr_value`

```sml
datatype attr_value =
    AttrFloat of real
  | AttrInt of IntInf.int
  | AttrString of string
  | AttrTensor of tensor_proto
  | AttrGraph of {
      name : string,
      node : {
        input : string list,
        output : string list,
        name : string,
        opType : string,
        domain : string,
        attribute : {name : string, value : attr_value, docString : string} list,
        docString : string
      } list,
      initializer : tensor_proto list,
      input : value_info list,
      output : value_info list,
      valueInfo : value_info list,
      docString : string
    }
  | AttrFloats of real list
  | AttrInts of IntInf.int list
  | AttrStrings of string list
  | AttrTensors of tensor_proto list
  | AttrGraphs of {
      name : string,
      node : {
        input : string list,
        output : string list,
        name : string,
        opType : string,
        domain : string,
        attribute : {name : string, value : attr_value, docString : string} list,
        docString : string
      } list,
      initializer : tensor_proto list,
      input : value_info list,
      output : value_info list,
      valueInfo : value_info list,
      docString : string
    } list
  | AttrTypeProto of type_proto
  | AttrTypeProtos of type_proto list
```

All 12 ONNX `AttributeProto` value kinds including nested graphs and type protos.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-attrfloat"></a>`AttrFloat` | `real` | Scalar 32-bit float attribute (`FLOAT`). |
| <a name="con-attrint"></a>`AttrInt` | `IntInf.int` | Scalar 64-bit integer attribute (`INT`). |
| <a name="con-attrstring"></a>`AttrString` | `string` | Byte-string attribute (`STRING`). |
| <a name="con-attrtensor"></a>`AttrTensor` | `tensor_proto` | Embedded `TensorProto` (`TENSOR`). |
| <a name="con-attrgraph"></a>`AttrGraph` | `{ name : string, node : { input : string list, output : string list, name : string, opType : string, domain : string, attribute : {name : string, value : attr_value, docString : string} list, docString : string } list, initializer : tensor_proto list, input : value_info list, output : value_info list, valueInfo : value_info list, docString : string }` | Nested control-flow `GraphProto` (`GRAPH`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrgraph.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrgraph.node"></a>`node` | `{ input : string list, output : string list, name : string, opType : string, domain : string, attribute : {name : string, value : attr_value, docString : string} list, docString : string } list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrgraph.initializer"></a>`initializer` | `tensor_proto list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrgraph.input"></a>`input` | `value_info list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrgraph.output"></a>`output` | `value_info list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrgraph.valueinfo"></a>`valueInfo` | `value_info list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-attrgraph.docstring"></a>`docString` | `string` |  |
| <a name="con-attrfloats"></a>`AttrFloats` | `real list` | List of floats (`FLOATS`). |
| <a name="con-attrints"></a>`AttrInts` | `IntInf.int list` | List of 64-bit integers (`INTS`). |
| <a name="con-attrstrings"></a>`AttrStrings` | `string list` | List of byte strings (`STRINGS`). |
| <a name="con-attrtensors"></a>`AttrTensors` | `tensor_proto list` | List of tensors (`TENSORS`). |
| <a name="con-attrgraphs"></a>`AttrGraphs` | `{ name : string, node : { input : string list, output : string list, name : string, opType : string, domain : string, attribute : {name : string, value : attr_value, docString : string} list, docString : string } list, initializer : tensor_proto list, input : value_info list, output : value_info list, valueInfo : value_info list, docString : string } list` | List of nested graphs (`GRAPHS`). |
| <a name="con-attrtypeproto"></a>`AttrTypeProto` | `type_proto` | Embedded `TypeProto` (`TYPE_PROTO`). |
| <a name="con-attrtypeprotos"></a>`AttrTypeProtos` | `type_proto list` | List of `TypeProto`s (`TYPE_PROTOS`). |

### <a name="type-attribute"></a>`attribute`

```sml
type attribute = {
  name : string,
  value : attr_value,
  docString : string
}
```

ONNX `AttributeProto` record binding an attribute name, value, and doc string.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-attribute.name"></a>`name` | `string` | Attribute key name. |
| <a name="fld-attribute.value"></a>`value` | `attr_value` | Typed attribute payload. |
| <a name="fld-attribute.docstring"></a>`docString` | `string` | Optional documentation comment. |

### <a name="type-node"></a>`node`

```sml
type node = {
  input : string list,
  output : string list,
  name : string,
  opType : string,
  domain : string,
  attribute : attribute list,
  docString : string
}
```

ONNX `NodeProto` operator invocation record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node.input"></a>`input` | `string list` | Input SSA value names (`""` for omitted optional inputs). |
| <a name="fld-node.output"></a>`output` | `string list` | Output SSA value names (`""` for omitted optional outputs). |
| <a name="fld-node.name"></a>`name` | `string` | Optional node identifier. |
| <a name="fld-node.optype"></a>`opType` | `string` | Operator type name (e.g. `"Conv"`, `"MatMul"`). |
| <a name="fld-node.domain"></a>`domain` | `string` | Operator domain (`""` for standard ONNX). |
| <a name="fld-node.attribute"></a>`attribute` | `attribute list` | Node attributes. |
| <a name="fld-node.docstring"></a>`docString` | `string` | Optional documentation comment. |

### <a name="type-graph"></a>`graph`

```sml
type graph = {
  name : string,
  node : node list,
  initializer : tensor_proto list,
  input : value_info list,
  output : value_info list,
  valueInfo : value_info list,
  docString : string
}
```

ONNX `GraphProto` record holding computation nodes, initializers, and value infos.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-graph.name"></a>`name` | `string` | Graph name. |
| <a name="fld-graph.node"></a>`node` | `node list` | Topologically ordered computation nodes. |
| <a name="fld-graph.initializer"></a>`initializer` | `tensor_proto list` | Constant parameter initializers. |
| <a name="fld-graph.input"></a>`input` | `value_info list` | Graph inputs. |
| <a name="fld-graph.output"></a>`output` | `value_info list` | Graph outputs. |
| <a name="fld-graph.valueinfo"></a>`valueInfo` | `value_info list` | Inferred intermediate value infos. |
| <a name="fld-graph.docstring"></a>`docString` | `string` | Optional documentation comment. |

### <a name="type-model"></a>`model`

```sml
type model = {
  irVersion : IntInf.int,
  opsetImport : opset_id list,
  producerName : string,
  producerVersion : string,
  domain : string,
  modelVersion : IntInf.int,
  docString : string,
  graph : graph option,
  metadataProps : (string * string) list
}
```

ONNX `ModelProto` top-level container record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model.irversion"></a>`irVersion` | `IntInf.int` | ONNX IR version (3-10). |
| <a name="fld-model.opsetimport"></a>`opsetImport` | `opset_id list` | Imported operator set versions. |
| <a name="fld-model.producername"></a>`producerName` | `string` | Producer tool name. |
| <a name="fld-model.producerversion"></a>`producerVersion` | `string` | Producer tool version. |
| <a name="fld-model.domain"></a>`domain` | `string` | Reverse-DNS model domain. |
| <a name="fld-model.modelversion"></a>`modelVersion` | `IntInf.int` | Model version number. |
| <a name="fld-model.docstring"></a>`docString` | `string` | Optional model documentation. |
| <a name="fld-model.graph"></a>`graph` | `graph option` | Primary computation graph. |
| <a name="fld-model.metadataprops"></a>`metadataProps` | `(string * string) list` | User metadata key-value pairs. |

### <a name="type-tensor_summary"></a>`tensor_summary`

```sml
type tensor_summary = {
  name : string,
  dataType : data_type,
  dims : IntInf.int list,
  dataLocation : data_location,
  byteSize : IntInf.int
}
```

Lightweight tensor metadata summary returned by [`inspectSource`](#val-inspectsource).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tensor_summary.name"></a>`name` | `string` | Tensor name. |
| <a name="fld-tensor_summary.datatype"></a>`dataType` | `data_type` | Element data type. |
| <a name="fld-tensor_summary.dims"></a>`dims` | `IntInf.int list` | Tensor dimensions. |
| <a name="fld-tensor_summary.datalocation"></a>`dataLocation` | `data_location` | Storage location. |
| <a name="fld-tensor_summary.bytesize"></a>`byteSize` | `IntInf.int` | Declared or raw payload byte size. |

### <a name="type-model_summary"></a>`model_summary`

```sml
type model_summary = {
  irVersion : IntInf.int,
  opsetImport : opset_id list,
  producerName : string,
  producerVersion : string,
  domain : string,
  modelVersion : IntInf.int,
  docString : string,
  metadataProps : (string * string) list,
  graphName : string,
  nodeCount : int,
  ops : string list,
  inputs : value_info list,
  outputs : value_info list,
  initializers : tensor_summary list
}
```

Bounded-memory model summary returned by streaming [`inspectSource`](#val-inspectsource).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model_summary.irversion"></a>`irVersion` | `IntInf.int` | ONNX IR version. |
| <a name="fld-model_summary.opsetimport"></a>`opsetImport` | `opset_id list` | Imported opsets. |
| <a name="fld-model_summary.producername"></a>`producerName` | `string` | Producer tool name. |
| <a name="fld-model_summary.producerversion"></a>`producerVersion` | `string` | Producer tool version. |
| <a name="fld-model_summary.domain"></a>`domain` | `string` | Model domain. |
| <a name="fld-model_summary.modelversion"></a>`modelVersion` | `IntInf.int` | Model version. |
| <a name="fld-model_summary.docstring"></a>`docString` | `string` | Model doc string. |
| <a name="fld-model_summary.metadataprops"></a>`metadataProps` | `(string * string) list` | Metadata properties. |
| <a name="fld-model_summary.graphname"></a>`graphName` | `string` | Primary graph name. |
| <a name="fld-model_summary.nodecount"></a>`nodeCount` | `int` | Node count in primary graph. |
| <a name="fld-model_summary.ops"></a>`ops` | `string list` | Distinct operator names used. |
| <a name="fld-model_summary.inputs"></a>`inputs` | `value_info list` | Graph input value infos. |
| <a name="fld-model_summary.outputs"></a>`outputs` | `value_info list` | Graph output value infos. |
| <a name="fld-model_summary.initializers"></a>`initializers` | `tensor_summary list` | Initializer summaries without payload bytes. |

## Data Type Utilities &amp; Empty Builders

### <a name="val-datatypetoint"></a>`dataTypeToInt`

```sml
val dataTypeToInt : data_type -> int
```

`dataTypeToInt dt` returns the wire enum integer code for `dt`.

### <a name="val-datatypefromint"></a>`dataTypeFromInt`

```sml
val dataTypeFromInt : int -> data_type
```

`dataTypeFromInt code` decodes an ONNX wire enum integer code into [`data_type`](#type-data_type).

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` if `code` is negative or unrecognized.

### <a name="val-datatypetostring"></a>`dataTypeToString`

```sml
val dataTypeToString : data_type -> string
```

`dataTypeToString dt` returns the canonical ONNX enum name of `dt`.

### <a name="val-datatypebytesize"></a>`dataTypeByteSize`

```sml
val dataTypeByteSize : data_type -> int option
```

`dataTypeByteSize dt` returns `SOME n` bytes per element for fixed-width numeric/bool types.

### <a name="val-emptytensor"></a>`emptyTensor`

```sml
val emptyTensor : tensor_proto
```

Empty default [`tensor_proto`](#type-tensor_proto) record with [`DT_FLOAT`](#con-dt_float) and [`LOC_DEFAULT`](#con-loc_default).

### <a name="val-emptygraph"></a>`emptyGraph`

```sml
val emptyGraph : graph
```

Empty default [`graph`](#type-graph) record.

### <a name="val-emptymodel"></a>`emptyModel`

```sml
val emptyModel : model
```

Empty default [`model`](#type-model) record (`irVersion = 9`, standard opset `17`).

## Bounded Streaming Inspection, Decoding, Encoding &amp; Validation

### <a name="val-inspectsource"></a>`inspectSource`

```sml
val inspectSource : NnLimits.limits -> ByteSource.source -> model_summary
```

`inspectSource lim src` streams model and graph structure in O(metadata) memory without loading tensor payloads.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, or `IoError`.

### <a name="val-decode"></a>`decode`

```sml
val decode : NnLimits.limits -> Word8Vector.vector -> model
```

`decode lim bytes` decodes an in-memory `.onnx` protobuf payload enforcing `lim`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, or `UnsupportedOp`.

### <a name="val-decodesource"></a>`decodeSource`

```sml
val decodeSource : NnLimits.limits -> ByteSource.source -> model
```

`decodeSource lim src` decodes a `.onnx` model from [`ByteSource.source`](../../io/sig/BYTE_SOURCE.md#type-source) enforcing `lim`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`.

### <a name="val-encode"></a>`encode`

```sml
val encode : model -> Word8Vector.vector
```

`encode m` serializes [`model`](#type-model) `m` to standard ONNX binary protobuf bytes.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` if a value exceeds 64-bit wire bounds.

### <a name="val-readfile"></a>`readFile`

```sml
val readFile : NnLimits.limits -> string -> model
```

`readFile lim path` reads and decodes `.onnx` file `path` under resource limits `lim`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * model -> unit
```

`writeFile (path, m)` atomically encodes and writes [`model`](#type-model) `m` to `path`.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` or `IoError`.

### <a name="val-resolveexternaldata"></a>`resolveExternalData`

```sml
val resolveExternalData : {baseDir : string, limits : NnLimits.limits} -> tensor_proto -> Word8Vector.vector
```

`resolveExternalData {baseDir, limits} tp` loads [`LOC_EXTERNAL`](#con-loc_external) tensor bytes with strict path-traversal rejection.

Rejects `..`, absolute paths, NUL bytes, non-empty volumes, and symlinks or
prefixes escaping `baseDir` with [`NnError.FormatError`](../../nn/sig/NN_ERROR.md#con-formaterror), and oversized spans with [`NnError.LimitExceeded`](../../nn/sig/NN_ERROR.md#con-limitexceeded).

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `LimitExceeded`, or `IoError`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolveexternaldata.basedir"></a>`baseDir` | `string` |  |
| <a name="fld-resolveexternaldata.limits"></a>`limits` | `NnLimits.limits` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : NnLimits.limits -> model -> unit
```

`validate lim m` verifies IR/opset ranges, nesting depth, tensor byte counts, and graph acyclicity.

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError` or `LimitExceeded`.

## DynTensor.t Conversion

### <a name="val-todyntensor"></a>`toDynTensor`

```sml
val toDynTensor : tensor_proto -> DynTensor.t
```

`toDynTensor tp` converts an inline [`tensor_proto`](#type-tensor_proto) (`rawData` or typed data) into [`DynTensor.t`](../../tensor/sig/DYN_TENSOR.md#type-t).

**Raises** [`NnError`](../../nn/str/NnError.md) with `FormatError`, `UnsupportedOp`, or `LimitExceeded`.

### <a name="val-fromdyntensor"></a>`fromDynTensor`

```sml
val fromDynTensor : string -> DynTensor.t -> tensor_proto
```

`fromDynTensor name dyn` encodes a [`DynTensor.t`](../../tensor/sig/DYN_TENSOR.md#type-t) into a little-endian `rawData` [`tensor_proto`](#type-tensor_proto).

**Raises** [`NnError`](../../nn/str/NnError.md) with `UnsupportedOp` for non-unboxed dtypes ([`IntInf`](../../basis/str/IntInf.md), `Rational`, `Boxed`).

---

<sub>Generated by runedoc from lib/nn/onnx/onnx\_sig.sml; do not edit.</sub>
