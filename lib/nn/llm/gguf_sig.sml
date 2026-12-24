(* Pure Standard ML GGUF v2/v3 binary format codec with O(header) streaming
   inspection, pre-allocation bomb limits, endianness handling, and typed
   metadata/tensor queries.

   External equivalents: llama.cpp / `gguf-py` (`GGUFReader`, `GGUFWriter`),
   `candle-core::quantized::gguf_file`.

   Area: Machine learning, NLP, and vision *)
signature GGUF =
sig
  (* GGML tensor storage and quantization format tag shared with `GgufQuant.ggml_type`. *)
  datatype ggml_type = datatype GgufQuant.ggml_type

  (* GGUF metadata value type tag corresponding to enum IDs 0..12. *)
  datatype kv_type =
      KvTypeUInt8   (* Unsigned 8-bit integer (ID 0). *)
    | KvTypeInt8    (* Signed 8-bit integer (ID 1). *)
    | KvTypeUInt16  (* Unsigned 16-bit integer (ID 2). *)
    | KvTypeInt16   (* Signed 16-bit integer (ID 3). *)
    | KvTypeUInt32  (* Unsigned 32-bit integer (ID 4). *)
    | KvTypeInt32   (* Signed 32-bit integer (ID 5). *)
    | KvTypeFloat32 (* IEEE 754 binary32 float (ID 6). *)
    | KvTypeBool    (* Boolean value stored as 0 or 1 byte (ID 7). *)
    | KvTypeString  (* Length-prefixed UTF-8 string (ID 8). *)
    | KvTypeArray   (* Homogeneous typed metadata array (ID 9). *)
    | KvTypeUInt64  (* Unsigned 64-bit integer (ID 10). *)
    | KvTypeInt64   (* Signed 64-bit integer (ID 11). *)
    | KvTypeFloat64 (* IEEE 754 binary64 float (ID 12). *)

  (* Typed GGUF metadata value covering all 13 GGUF scalar, string, and array kinds. *)
  datatype kv_value =
      KvUInt8 of int                                         (* Unsigned 8-bit integer `[0, 255]`. *)
    | KvInt8 of int                                          (* Signed 8-bit integer `[~128, 127]`. *)
    | KvUInt16 of int                                        (* Unsigned 16-bit integer `[0, 65535]`. *)
    | KvInt16 of int                                         (* Signed 16-bit integer `[~32768, 32767]`. *)
    | KvUInt32 of Word32.word                                (* Unsigned 32-bit integer. *)
    | KvInt32 of Int32.int                                   (* Signed 32-bit integer. *)
    | KvFloat32 of Real32.real                               (* 32-bit IEEE binary32 float. *)
    | KvBool of bool                                         (* Boolean flag. *)
    | KvString of string                                     (* UTF-8 string value. *)
    | KvArray of {elemType : kv_type, items : kv_value list} (* Homogeneous array of `elemType`. *)
    | KvUInt64 of IntInf.int                                 (* Unsigned 64-bit integer `[0, 2^64 - 1]`. *)
    | KvInt64 of IntInf.int                                  (* Signed 64-bit integer `[~2^63, 2^63 - 1]`. *)
    | KvFloat64 of real                                      (* 64-bit IEEE binary64 float. *)

  (* Descriptor for a single tensor in a GGUF file. *)
  type tensor_info = {
    name : string,         (* Tensor name. *)
    dims : int list,       (* Row-major logical shape (reversed from GGUF on-disk order). *)
    ggmlType : ggml_type,  (* Quantization or scalar element format. *)
    offset : IntInf.int    (* Byte offset relative to `dataOffset`. *)
  }

  (* Parsed GGUF v2/v3 file header, metadata KV pairs, and tensor table. *)
  type header = {
    version : int,                        (* GGUF format version (`2` or `3`). *)
    order : Binary.order,                 (* File byte order (`LittleEndian` or `BigEndian` in v3). *)
    alignment : int,                      (* Tensor data alignment in bytes (default `32`). *)
    dataOffset : IntInf.int,              (* Byte offset where tensor data begins. *)
    metadata : (string * kv_value) list,  (* Ordered metadata key-value pairs. *)
    tensors : tensor_info list            (* Tensor descriptors in file order. *)
  }

  (* Serialization options for GGUF encoding and file writing. *)
  type encode_opts = {
    version : int,        (* GGUF format version (`2` or `3`). *)
    order : Binary.order, (* Byte order (`LittleEndian`, or `BigEndian` for v3). *)
    alignment : int       (* Power-of-two byte alignment (e.g. `32`). *)
  }

  (* Default GGUF encoding options (`{version = 3, order = Binary.LittleEndian, alignment = 32}`). *)
  val defaultEncodeOpts : encode_opts

  (* ---- Metadata Value Type Helpers ---- *)

  (* `kvTypeToId t` returns the canonical GGUF metadata type ID (`0..12`). *)
  val kvTypeToId : kv_type -> int

  (* `idToKvType id` decodes a GGUF metadata type ID (`0..12`) into `kv_type`.

     Raises: `NnError` with `FormatError` if `id` is outside `0..12`. *)
  val idToKvType : int -> kv_type

  (* `kvTypeName t` returns the canonical GGUF type name of `t`. *)
  val kvTypeName : kv_type -> string

  (* `kvValueType v` returns the `kv_type` tag of metadata value `v`. *)
  val kvValueType : kv_value -> kv_type

  (* ---- Streaming Inspection & Reading ---- *)

  (* `inspectSource lim src` streams and validates only the GGUF header, metadata, and tensor table from `src`.

     Runs in O(header) memory without reading tensor payloads and enforces `lim`
     before allocating string, array, entry, or dimension buffers.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`. *)
  val inspectSource : NnLimits.limits -> ByteSource.source -> header

  (* `readHeaderFile lim path` opens `path`, inspects its GGUF header under `lim`, and closes it.

     Raises: `NnError` with `FormatError`, `LimitExceeded`, `UnsupportedOp`, or `IoError`. *)
  val readHeaderFile : NnLimits.limits -> string -> header

  (* `readTensorBytes lim src hdr name` reads the raw payload bytes of tensor `name` from `src`.

     Enforces `lim` (`maxTensorBytes`) and header offset bounds before reading.

     Raises: `NnError` with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`. *)
  val readTensorBytes : NnLimits.limits -> ByteSource.source -> header -> string -> Word8Vector.vector

  (* `readTensorBytesFile lim path hdr name` reads raw bytes of tensor `name` from file `path`.

     Raises: `NnError` with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`. *)
  val readTensorBytesFile : NnLimits.limits -> string -> header -> string -> Word8Vector.vector

  (* `decodeTensorQuant lim src hdr name` loads tensor `name` as a `GgufQuant.qtensor` (swapping BE payloads to LE).

     Raises: `NnError` with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`. *)
  val decodeTensorQuant : NnLimits.limits -> ByteSource.source -> header -> string -> GgufQuant.qtensor

  (* `decodeTensorF32 lim src hdr name` reads and dequantizes tensor `name` into `Tensor.f32`.

     Raises: `NnError` with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`. *)
  val decodeTensorF32 : NnLimits.limits -> ByteSource.source -> header -> string -> Tensor.f32

  (* `decodeTensorF64 lim src hdr name` reads and dequantizes tensor `name` into `Tensor.f64`.

     Raises: `NnError` with `MissingParameter`, `LimitExceeded`, `FormatError`, or `IoError`. *)
  val decodeTensorF64 : NnLimits.limits -> ByteSource.source -> header -> string -> Tensor.f64

  (* ---- Encoding & Writing ---- *)

  (* `encodeWith opts payload` encodes metadata and quantized tensors into a GGUF byte vector.

     Raises: `NnError` with `InvalidArgument`, `FormatError`, or `ShapeMismatch`. *)
  val encodeWith : encode_opts -> {
    metadata : (string * kv_value) list,
    tensors : (string * GgufQuant.qtensor) list
  } -> Word8Vector.vector

  (* `encode payload` encodes metadata and tensors using `defaultEncodeOpts`.

     Raises: `NnError` with `InvalidArgument`, `FormatError`, or `ShapeMismatch`. *)
  val encode : {
    metadata : (string * kv_value) list,
    tensors : (string * GgufQuant.qtensor) list
  } -> Word8Vector.vector

  (* `writeFileWith opts (path, payload)` streams metadata and tensors to `path` atomically.

     Raises: `NnError` with `InvalidArgument`, `FormatError`, `ShapeMismatch`, or `IoError`. *)
  val writeFileWith : encode_opts -> string * {
    metadata : (string * kv_value) list,
    tensors : (string * GgufQuant.qtensor) list
  } -> unit

  (* `writeFile (path, payload)` writes a GGUF v3 file atomically using `defaultEncodeOpts`.

     Raises: `NnError` with `InvalidArgument`, `FormatError`, `ShapeMismatch`, or `IoError`. *)
  val writeFile : string * {
    metadata : (string * kv_value) list,
    tensors : (string * GgufQuant.qtensor) list
  } -> unit

  (* ---- Typed Metadata & Tensor Query Helpers ---- *)

  (* `findMetadata hdr key` looks up metadata entry `key` in `hdr`. *)
  val findMetadata : header -> string -> kv_value option

  (* `getString hdr key` returns `SOME s` if `key` is bound to `KvString s`, else `NONE`. *)
  val getString : header -> string -> string option

  (* `getInt hdr key` returns `SOME n` if `key` is an integer KV value fitting in `int`, else `NONE`. *)
  val getInt : header -> string -> int option

  (* `getIntInf hdr key` returns `SOME n` if `key` is any integer KV value, else `NONE`. *)
  val getIntInf : header -> string -> IntInf.int option

  (* `getReal hdr key` returns `SOME r` if `key` is a float or integer KV value, else `NONE`. *)
  val getReal : header -> string -> real option

  (* `getBool hdr key` returns `SOME b` if `key` is bound to `KvBool b`, else `NONE`. *)
  val getBool : header -> string -> bool option

  (* `getStringArray hdr key` returns `SOME ss` if `key` is a string array, else `NONE`. *)
  val getStringArray : header -> string -> string list option

  (* `getIntArray hdr key` returns `SOME ns` if `key` is an integer array fitting in `int`, else `NONE`. *)
  val getIntArray : header -> string -> int list option

  (* `getRealArray hdr key` returns `SOME rs` if `key` is a numeric array, else `NONE`. *)
  val getRealArray : header -> string -> real list option

  (* `findTensor hdr name` finds the descriptor for tensor `name` in `hdr`. *)
  val findTensor : header -> string -> tensor_info option
end
