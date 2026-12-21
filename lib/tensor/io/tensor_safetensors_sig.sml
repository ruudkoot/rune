(* Pure-SML HuggingFace `.safetensors` codec with strict JSON header validation,
   zero-overlap/no-hole span verification, and pre-allocation bomb bounds
   supporting `F64`, `F32`, `F16`, `BF16`, `I64`..`I8`, `U64`..`U8`, and `BOOL`.

   External equivalents: HuggingFace `safetensors` (`safe_open`/`save_file`/`load`).

   Area: Mathematics, time, and finance *)
signature TENSOR_SAFETENSORS =
sig
  (* Metadata for a single tensor entry inside a `.safetensors` header. *)
  type entry_info = {
    name : string,
    dtype : TensorDtype.dtype_id,
    shape : int list,
    startOffset : IntInf.int,
    endOffset : IntInf.int
  }

  (* Parsed `.safetensors` header containing optional string metadata and tensor descriptors. *)
  type file_header = {
    metadata : (string * string) list,
    entries : entry_info list
  }

  (* `inspectHeader lim bytes` parses and validates the `.safetensors` header of `bytes`.

     Enforces `lim` (`maxHeaderBytes`, `maxEntries`, `maxRank`, `maxElements`,
     `maxBytes`) and verifies non-overlapping, gap-free `data_offsets` without
     decoding tensor data.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val inspectHeader : TensorError.limits -> Word8Vector.vector -> file_header

  (* `inspectSource lim src` inspects the `.safetensors` header from `src` in O(header) memory.

     Reads only the 8-byte header size and JSON header from `src` without loading
     tensor payload bytes.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val inspectSource : TensorError.limits -> ByteSource.source -> file_header

  (* `decode lim bytes` decodes metadata and all tensors from `.safetensors` `bytes`.

     Raises: `TensorError` with `InvalidFormat`, `UnsupportedDtype`, or `LimitExceeded`. *)
  val decode : TensorError.limits -> Word8Vector.vector -> {
    metadata : (string * string) list,
    tensors : (string * DynTensor.t) list
  }

  (* `encode {metadata, tensors}` serializes `metadata` and `tensors` in `.safetensors` format.

     Raises: `TensorError` with `InvalidFormat` or `UnsupportedDtype`. *)
  val encode : {
    metadata : (string * string) list,
    tensors : (string * DynTensor.t) list
  } -> Word8Vector.vector

  (* `readFile lim path` reads and decodes `.safetensors` file `path` under limits `lim`.

     Raises: `TensorError` or `IO.Io` if the file cannot be opened. *)
  val readFile : TensorError.limits -> string -> {
    metadata : (string * string) list,
    tensors : (string * DynTensor.t) list
  }

  (* `writeFile (path, {metadata, tensors})` encodes and writes `.safetensors` data to `path`.

     Raises: `TensorError` or `IO.Io` if the file cannot be written. *)
  val writeFile : string * {
    metadata : (string * string) list,
    tensors : (string * DynTensor.t) list
  } -> unit
end
