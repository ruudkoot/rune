(* Pure Standard ML ONNX IR v3-v10 protobuf codec, bounded streaming inspector,
   canonical external-data resolver, graph validator, and `DynTensor.t` bridge.

   External equivalents: ONNX Python onnx.ModelProto / onnx.load /
   onnx.save / onnx.checker, Rust `tract-onnx` / `ort`.

   Area: Machine learning, NLP, and vision *)
signature ONNX =
sig
  (* ---- ONNX IR Types & Schema AST ---- *)

  (* ONNX TensorProto.DataType element type tags. *)
  datatype data_type =
      DT_UNDEFINED  (* Unspecified element type (`0`). *)
    | DT_FLOAT      (* 32-bit IEEE binary32 float (`1`). *)
    | DT_UINT8      (* 8-bit unsigned integer (`2`). *)
    | DT_INT8       (* 8-bit signed integer (`3`). *)
    | DT_UINT16     (* 16-bit unsigned integer (`4`). *)
    | DT_INT16      (* 16-bit signed integer (`5`). *)
    | DT_INT32      (* 32-bit signed integer (`6`). *)
    | DT_INT64      (* 64-bit signed integer (`7`). *)
    | DT_STRING     (* Variable-length UTF-8/byte string (`8`). *)
    | DT_BOOL       (* Boolean stored as 1 byte (`9`). *)
    | DT_FLOAT16    (* 16-bit IEEE binary16 float (`10`). *)
    | DT_DOUBLE     (* 64-bit IEEE binary64 double (`11`). *)
    | DT_UINT32     (* 32-bit unsigned integer (`12`). *)
    | DT_UINT64     (* 64-bit unsigned integer (`13`). *)
    | DT_COMPLEX64  (* 64-bit interleaved binary32 complex (`14`). *)
    | DT_COMPLEX128 (* 128-bit interleaved binary64 complex (`15`). *)
    | DT_BFLOAT16   (* 16-bit brain float (`16`). *)

  (* ONNX TensorProto.DataLocation storage tag. *)
  datatype data_location =
      LOC_DEFAULT  (* Tensor payload stored inline in the protobuf message. *)
    | LOC_EXTERNAL (* Tensor payload stored in an external file via `externalData`. *)

  (* Symbolic or static dimension in TensorShapeProto.Dimension. *)
  datatype dim =
      DimValue of IntInf.int (* Static integer extent. *)
    | DimParam of string     (* Named symbolic dimension (e.g. `"batch"`). *)
    | DimUnknown             (* Unspecified dimension (`?`). *)

  (* Ranked shape composed of static, symbolic, or unknown dimensions. *)
  type tensor_shape = dim list

  (* Value type payload in `TypeProto`, supporting tensors, sequences, maps, and optionals. *)
  datatype type_kind =
      TypeUndefined                                                  (* Unspecified type. *)
    | TypeTensor of {elemType : data_type, shape : tensor_shape option} (* Dense tensor type. *)
    | TypeSequence of {kind : type_kind, denotation : string}        (* Homogeneous sequence type. *)
    | TypeMap of {keyType : data_type, valueType : {kind : type_kind, denotation : string}} (* Key-value map type. *)
    | TypeOptional of {kind : type_kind, denotation : string}        (* Optional wrapper type. *)

  (* ONNX `TypeProto` pairing a `type_kind` with an optional semantic denotation. *)
  type type_proto = {
    kind : type_kind,  (* Structural type variant. *)
    denotation : string (* Optional ONNX type denotation string. *)
  }

  (* ONNX `ValueInfoProto` describing a graph input, output, or intermediate value. *)
  type value_info = {
    name : string,              (* SSA tensor value name. *)
    typeProto : type_proto option, (* Optional static type and shape annotation. *)
    docString : string          (* Optional documentation comment. *)
  }

  (* ONNX `OperatorSetIdProto` identifying an operator domain and version. *)
  type opset_id = {
    domain : string,      (* Operator domain (`""` or `"ai.onnx"` for standard ONNX). *)
    version : IntInf.int  (* Domain opset version (11-21 for standard ONNX). *)
  }

  (* ONNX `TensorProto` carrying inline raw bytes, typed repeated data, or external refs. *)
  type tensor_proto = {
    dims : IntInf.int list,                 (* Tensor dimensions. *)
    dataType : data_type,                   (* Element data type. *)
    name : string,                          (* Optional initializer or tensor name. *)
    rawData : Word8Vector.vector option,    (* Little-endian packed payload bytes. *)
    floatData : real list,                  (* Repeated `float` elements. *)
    doubleData : real list,                 (* Repeated `double` elements. *)
    int32Data : int list,                   (* Repeated `int32`/small-int/half-bits elements. *)
    int64Data : IntInf.int list,            (* Repeated `int64` elements. *)
    uint64Data : IntInf.int list,           (* Repeated `uint64` elements. *)
    stringData : Word8Vector.vector list,   (* Repeated raw string elements. *)
    dataLocation : data_location,           (* Inline vs external storage location. *)
    externalData : (string * string) list,  (* External key-value entries (`location`, `offset`, `length`). *)
    docString : string                      (* Optional documentation comment. *)
  }

  (* All 12 ONNX `AttributeProto` value kinds including nested graphs and type protos. *)
  datatype attr_value =
      AttrFloat of real                   (* Scalar 32-bit float attribute (`FLOAT`). *)
    | AttrInt of IntInf.int               (* Scalar 64-bit integer attribute (`INT`). *)
    | AttrString of string                (* Byte-string attribute (`STRING`). *)
    | AttrTensor of tensor_proto          (* Embedded `TensorProto` (`TENSOR`). *)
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
      }                  (* Nested control-flow `GraphProto` (`GRAPH`). *)
    | AttrFloats of real list             (* List of floats (`FLOATS`). *)
    | AttrInts of IntInf.int list         (* List of 64-bit integers (`INTS`). *)
    | AttrStrings of string list          (* List of byte strings (`STRINGS`). *)
    | AttrTensors of tensor_proto list    (* List of tensors (`TENSORS`). *)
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
      } list            (* List of nested graphs (`GRAPHS`). *)
    | AttrTypeProto of type_proto         (* Embedded `TypeProto` (`TYPE_PROTO`). *)
    | AttrTypeProtos of type_proto list   (* List of `TypeProto`s (`TYPE_PROTOS`). *)

  (* ONNX `AttributeProto` record binding an attribute name, value, and doc string. *)
  type attribute = {
    name : string,       (* Attribute key name. *)
    value : attr_value,  (* Typed attribute payload. *)
    docString : string   (* Optional documentation comment. *)
  }

  (* ONNX `NodeProto` operator invocation record. *)
  type node = {
    input : string list,        (* Input SSA value names (`""` for omitted optional inputs). *)
    output : string list,       (* Output SSA value names (`""` for omitted optional outputs). *)
    name : string,              (* Optional node identifier. *)
    opType : string,            (* Operator type name (e.g. `"Conv"`, `"MatMul"`). *)
    domain : string,            (* Operator domain (`""` for standard ONNX). *)
    attribute : attribute list, (* Node attributes. *)
    docString : string          (* Optional documentation comment. *)
  }

  (* ONNX `GraphProto` record holding computation nodes, initializers, and value infos. *)
  type graph = {
    name : string,                       (* Graph name. *)
    node : node list,                    (* Topologically ordered computation nodes. *)
    initializer : tensor_proto list,     (* Constant parameter initializers. *)
    input : value_info list,             (* Graph inputs. *)
    output : value_info list,            (* Graph outputs. *)
    valueInfo : value_info list,         (* Inferred intermediate value infos. *)
    docString : string                   (* Optional documentation comment. *)
  }

  (* ONNX `ModelProto` top-level container record. *)
  type model = {
    irVersion : IntInf.int,             (* ONNX IR version (3-10). *)
    opsetImport : opset_id list,        (* Imported operator set versions. *)
    producerName : string,              (* Producer tool name. *)
    producerVersion : string,           (* Producer tool version. *)
    domain : string,                    (* Reverse-DNS model domain. *)
    modelVersion : IntInf.int,          (* Model version number. *)
    docString : string,                 (* Optional model documentation. *)
    graph : graph option,               (* Primary computation graph. *)
    metadataProps : (string * string) list (* User metadata key-value pairs. *)
  }

  (* Lightweight tensor metadata summary returned by `inspectSource`. *)
  type tensor_summary = {
    name : string,               (* Tensor name. *)
    dataType : data_type,        (* Element data type. *)
    dims : IntInf.int list,      (* Tensor dimensions. *)
    dataLocation : data_location, (* Storage location. *)
    byteSize : IntInf.int        (* Declared or raw payload byte size. *)
  }

  (* Bounded-memory model summary returned by streaming `inspectSource`. *)
  type model_summary = {
    irVersion : IntInf.int,               (* ONNX IR version. *)
    opsetImport : opset_id list,          (* Imported opsets. *)
    producerName : string,                (* Producer tool name. *)
    producerVersion : string,             (* Producer tool version. *)
    domain : string,                      (* Model domain. *)
    modelVersion : IntInf.int,            (* Model version. *)
    docString : string,                   (* Model doc string. *)
    metadataProps : (string * string) list, (* Metadata properties. *)
    graphName : string,                   (* Primary graph name. *)
    nodeCount : int,                      (* Node count in primary graph. *)
    ops : string list,                    (* Distinct operator names used. *)
    inputs : value_info list,             (* Graph input value infos. *)
    outputs : value_info list,            (* Graph output value infos. *)
    initializers : tensor_summary list    (* Initializer summaries without payload bytes. *)
  }

  (* ---- Data Type Utilities & Empty Builders ---- *)

  (* `dataTypeToInt dt` returns the wire enum integer code for `dt`. *)
  val dataTypeToInt : data_type -> int

  (* `dataTypeFromInt code` decodes an ONNX wire enum integer code into `data_type`.

     Raises: `NnError` with `FormatError` if `code` is negative or unrecognized. *)
  val dataTypeFromInt : int -> data_type

  (* `dataTypeToString dt` returns the canonical ONNX enum name of `dt`. *)
  val dataTypeToString : data_type -> string

  (* `dataTypeByteSize dt` returns `SOME n` bytes per element for fixed-width numeric/bool types. *)
  val dataTypeByteSize : data_type -> int option

  (* Empty default `tensor_proto` record with `DT_FLOAT` and `LOC_DEFAULT`. *)
  val emptyTensor : tensor_proto

  (* Empty default `graph` record. *)
  val emptyGraph : graph

  (* Empty default `model` record (`irVersion = 9`, standard opset `17`). *)
  val emptyModel : model

  (* ---- Bounded Streaming Inspection, Decoding, Encoding & Validation ---- *)

  (* `inspectSource lim src` streams model and graph structure in O(metadata) memory without loading tensor payloads.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, or `IoError`. *)
  val inspectSource : NnLimits.limits -> ByteSource.source -> model_summary

  (* `decode lim bytes` decodes an in-memory `.onnx` protobuf payload enforcing `lim`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, or `UnsupportedOp`. *)
  val decode : NnLimits.limits -> Word8Vector.vector -> model

  (* `decodeSource lim src` decodes a `.onnx` model from `ByteSource.source` enforcing `lim`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`. *)
  val decodeSource : NnLimits.limits -> ByteSource.source -> model

  (* `encode m` serializes `model` `m` to standard ONNX binary protobuf bytes.

     Raises: `NnError` with `FormatError` if a value exceeds 64-bit wire bounds. *)
  val encode : model -> Word8Vector.vector

  (* `readFile lim path` reads and decodes `.onnx` file `path` under resource limits `lim`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`. *)
  val readFile : NnLimits.limits -> string -> model

  (* `writeFile (path, m)` atomically encodes and writes `model` `m` to `path`.

     Raises: `NnError` with `FormatError` or `IoError`. *)
  val writeFile : string * model -> unit

  (* `resolveExternalData {baseDir, limits} tp` loads `LOC_EXTERNAL` tensor bytes with strict path-traversal rejection.

     Rejects `..`, absolute paths, NUL bytes, non-empty volumes, and symlinks or
     prefixes escaping `baseDir` with `NnError.FormatError`, and oversized spans with `NnError.LimitExceeded`.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, or `IoError`. *)
  val resolveExternalData : {baseDir : string, limits : NnLimits.limits} -> tensor_proto -> Word8Vector.vector

  (* `validate lim m` verifies IR/opset ranges, nesting depth, tensor byte counts, and graph acyclicity.

     Raises: `NnError` with `FormatError` or `LimitExceeded`. *)
  val validate : NnLimits.limits -> model -> unit

  (* ---- DynTensor.t Conversion ---- *)

  (* `toDynTensor tp` converts an inline `tensor_proto` (`rawData` or typed data) into `DynTensor.t`.

     Raises: `NnError` with `FormatError`, `UnsupportedOp`, or `LimitExceeded`. *)
  val toDynTensor : tensor_proto -> DynTensor.t

  (* `fromDynTensor name dyn` encodes a `DynTensor.t` into a little-endian `rawData` `tensor_proto`.

     Raises: `NnError` with `UnsupportedOp` for non-unboxed dtypes (`IntInf`, `Rational`, `Boxed`). *)
  val fromDynTensor : string -> DynTensor.t -> tensor_proto
end
