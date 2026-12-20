(* Pure Standard ML Dmitry Shkarin PPMd Variant H (`PPMd7`, 7z Method `03 04 01`)
   context-modeling compression and bounded decompression.

   Enforces both `maxMemBytes` (checked prior to allocating the PPMd7 arena)
   and `maxOutput` (checked on every emitted symbol).

   Area: Compression and archives *)
signature PPMD =
sig
  (* Mutable streaming PPMd7 decoder state. *)
  type inflater

  (* Mutable streaming PPMd7 encoder state. *)
  type deflater

  (* Byte counters and completion status of a streaming PPMd7 codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* PPMd7 parameters (`2 <= order <= 64`, `2048 <= memSize <= 2147483647`). *)
  type params = {
    order : int,
    memSize : int
  }

  (* Default PPMd7 parameters: `order = 6`, `memSize = 4194304` (4 MiB). *)
  val defaultParams : params

  (* Default PPMd7 memory allocation cap (`67108864` = 64 MiB) against crafted OOM headers. *)
  val defaultMaxMemBytes : int

  (* Options for bounded PPMd7 decompression. *)
  type decode_options = {
    params : params,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    maxMemBytes : int option
  }

  (* `encodeProps5 p` encodes `{order, memSize}` into the 5-byte 7z PPMd property block `[order: u8][memSize: u32LE]`.

     Example: `decodeProps5 (encodeProps5 defaultParams) = defaultParams` *)
  val encodeProps5 : params -> Word8Vector.vector

  (* `decodeProps5 v` decodes a 5-byte 7z PPMd property block into `params`.

     Raises: `Deflate.CompressError` with `"PPMD-HEADER"` on invalid length, order, or memSize. *)
  val decodeProps5 : Word8Vector.vector -> params

  (* `defaultDecodeOptions (p, expectedSize)` builds safe default PPMd7 decode options. *)
  val defaultDecodeOptions : params * IntInf.int -> decode_options

  (* `compress7z p data` compresses `data` with PPMd Variant H (`PPMd7`) under parameters `p`.

     Example: `decompress7z (defaultParams, IntInf.fromInt 25) (compress7z defaultParams (Byte.stringToBytes "ppmd text ppmd text ppmd!")) = Byte.stringToBytes "ppmd text ppmd text ppmd!"` *)
  val compress7z : params -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress7z (p, expectedSize) data` decompresses a PPMd7 stream under `defaultDecodeOptions (p, expectedSize)`. *)
  val decompress7z : params * IntInf.int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress7zWith opts data` decompresses a PPMd7 stream under explicit `opts`. *)
  val decompress7zWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decompresses a PPMd7 stream under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `new7zInflater opts` allocates a bounded streaming PPMd7 decoder, checking `maxMemBytes` BEFORE allocation. *)
  val new7zInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` feeds compressed slice `sl` into `inf`, returning newly decoded bytes, consumed count, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` emitted exactly `expectedSize` bytes. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `new7zDeflater p` allocates a streaming PPMd7 encoder under parameters `p`. *)
  val new7zDeflater : params -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the PPMd7 range coder and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
