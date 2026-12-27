(* Bomb-bounded single-file JSON + `.safetensors` model container codec with a
   fixed 24-byte header (`4-byte magic | u32 version | u64 jsonLen | u64 safetensorsLen`),
   RFC 8785 JCS canonical JSON metadata, and streaming header inspection.

   Shared by `MlPersist` (`"RML1"`), `StatsPersist` (`"RST1"`), and `NnCheckpoint`
   (`"RNN1"`).

   Area: Numerical computing and statistics

   Equivalents: HuggingFace `safetensors` + JSON config bundles; ONNX external
   model containers; PyTorch checkpoint archives. *)
signature TENSOR_BUNDLE =
sig
  (* Container magic and version descriptor identifying a domain persistence format. *)
  type format_spec = {
    magic : string,     (* Exact 4-byte ASCII magic tag, e.g. `"RML1"`, `"RST1"`, `"RNN1"`. *)
    version : int,      (* Unsigned 32-bit container format version (`>= 1`). *)
    formatName : string (* Human-readable format name used in diagnostic messages. *)
  }

  (* Decoded container header metadata inspected in O(header) memory. *)
  type header = {
    magic : string,
    version : int,
    jsonBytes : IntInf.int,
    safetensorsBytes : IntInf.int
  }

  (* Decoded JSON document and named tensor payload from a bundle. *)
  type payload = {
    meta : Json.value,
    tensors : (string * DynTensor.t) list
  }

  (* `encode spec payload` encodes `payload` with JCS canonical JSON and `.safetensors` under `spec`.

     Raises: `TensorError.TensorError` with `InvalidFormat` if `#magic spec` is not 4 ASCII bytes or `#version spec <= 0`. *)
  val encode : format_spec -> payload -> Word8Vector.vector

  (* `decode spec lim bytes` validates the 24-byte header, enforces `lim`, and decodes `meta` and `tensors`.

     Raises: `TensorError.TensorError` with `InvalidFormat` or `LimitExceeded`. *)
  val decode : format_spec -> TensorError.limits -> Word8Vector.vector -> payload

  (* `inspectSource spec lim src` validates the 24-byte header from `src` in O(1) memory without reading payloads.

     Raises: `TensorError.TensorError` with `InvalidFormat` or `LimitExceeded`. *)
  val inspectSource : format_spec -> TensorError.limits -> ByteSource.source -> header

  (* `readFile spec lim path` reads and decodes bundle file `path` under `lim` using bounded I/O.

     Raises: `TensorError.TensorError` or `IO.Io`. *)
  val readFile : format_spec -> TensorError.limits -> string -> payload

  (* `writeAtomic spec (path, payload)` atomically encodes and writes `payload` to `path` via `FileIo`.

     Raises: `TensorError.TensorError` or `IO.Io`. *)
  val writeAtomic : format_spec -> string * payload -> unit
end
