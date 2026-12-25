(* Pure Standard ML '97 `EXT_meshopt_compression` (meshoptimizer v0/v1) vertex,
   triangle-index, index-sequence, and octahedral/quaternion/exponential filter
   encoder and decoder for bit-exact glTF 2.0 buffer-view compression.

   Area: Graphics *)
signature MESH_OPT_CODEC =
sig
  (* ---- Types ---- *)

  (* `EXT_meshopt_compression` buffer coding mode. *)
  datatype mode =
      ModeAttributes (* Interleaved fixed-stride vertex attribute delta/zigzag/bit-packed coding. *)
    | ModeTriangles  (* High-watermark edge-FIFO triangle index buffer coding. *)
    | ModeIndices    (* General index-sequence delta/zigzag coding. *)

  (* Optional reversible post-decode / pre-encode attribute filter. *)
  datatype filter =
      FilterNone        (* Raw byte-stream pass-through. *)
    | FilterOctahedral  (* Octahedral unit-vector decoding (`4` or `8` byte stride). *)
    | FilterQuaternion  (* Compact 8-byte `(x, y, z, maxIdx)` unit-quaternion decoding. *)
    | FilterExponential (* Shared-exponent floating-point decoding (`4*k` byte stride). *)

  (* ---- Decoding and encoding ---- *)

  (* `decodeBuffer cfg bytes` decompresses a meshopt buffer view into `count * byteStride` bytes, enforcing `limits`. *)
  val decodeBuffer : {
    limits : MeshIoLimits.limits,
    count : int,
    byteStride : int,
    mode : mode,
    filter : filter
  } -> Word8Vector.vector -> Word8Vector.vector

  (* `encodeBuffer cfg bytes` compresses raw `count * byteStride` bytes using `mode` and `filter`. *)
  val encodeBuffer : {
    count : int,
    byteStride : int,
    mode : mode,
    filter : filter,
    version : int
  } -> Word8Vector.vector -> Word8Vector.vector

  (* `decodeVertexBuffer {limits, count, byteStride} bytes` decodes a `ModeAttributes` stream without filter. *)
  val decodeVertexBuffer : {limits : MeshIoLimits.limits, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `encodeVertexBuffer {count, byteStride} bytes` encodes a `ModeAttributes` stream without filter. *)
  val encodeVertexBuffer : {count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `decodeIndexBuffer {limits, indexCount, indexSize} bytes` decodes a `ModeTriangles` stream (`indexSize` = 2 or 4). *)
  val decodeIndexBuffer : {limits : MeshIoLimits.limits, indexCount : int, indexSize : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `encodeIndexBuffer {indexCount, indexSize} bytes` encodes a `ModeTriangles` stream (`indexSize` = 2 or 4). *)
  val encodeIndexBuffer : {indexCount : int, indexSize : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `applyFilter {filter, count, byteStride} bytes` applies the forward meshopt filter in place into a fresh vector. *)
  val applyFilter : {filter : filter, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `unapplyFilter {filter, count, byteStride} bytes` applies the inverse meshopt filter returning decoded attributes. *)
  val unapplyFilter : {filter : filter, count : int, byteStride : int} -> Word8Vector.vector -> Word8Vector.vector
end
