(* XZ File Format v1.1.0 compression and bounded streaming decompression.

   Composes `Lzma2`, `Bcj`, `Crc32`, `Crc64`, and `Sha256`, supporting
   single-stream and concatenated multi-stream `.xz` files, all four XZ
   integrity check types (`None`, `Crc32`, `Crc64`, `Sha256`), chained filter
   pipelines (up to 4 filters: BCJ/Delta + LZMA2), Stream Padding, strict Index
   verification, and pre-allocation `maxDictSize` + `maxOutput` bomb caps.

   Area: Compression and archives *)
signature XZ =
sig
  (* Mutable constant-memory streaming XZ decoder state. *)
  type inflater

  (* Mutable constant-memory streaming XZ encoder state. *)
  type deflater

  (* XZ integrity check type (`Stream Flags` byte 1, bits 0..3). *)
  datatype check =
      CheckNone    (* 0x00 *)
    | CheckCrc32   (* 0x01 *)
    | CheckCrc64   (* 0x04, default matching `xz` *)
    | CheckSha256  (* 0x0A *)

  (* Byte counters and completion status of a streaming XZ codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for XZ compression. *)
  type encode_options = {
    lzma2 : Lzma2.encode_options,
    filters : Bcj.filter list,
    check : check,
    blockSize : int option
  }

  (* Default XZ encode options: `Lzma2.defaultEncodeOptions`, no pre-filters, `CheckCrc64`, single block (`NONE`). *)
  val defaultEncodeOptions : encode_options

  (* Options for bounded XZ decompression. *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxDictSize : int option,
    verifyCheck : bool,
    concatenated : bool
  }

  (* Default XZ decode options (`maxOutput = defaultMaxOutput`, `maxDictSize = defaultMaxDictSize`, verified, concatenated). *)
  val defaultDecodeOptions : decode_options

  (* `isXz data` is `true` iff `data` starts with the 6-byte XZ magic `FD 37 7A 58 5A 00`.

     Example: `isXz (compress defaultEncodeOptions (Byte.stringToBytes "hello xz"))` *)
  val isXz : Word8Vector.vector -> bool

  (* `compress opts data` encodes `data` into a complete XZ v1.1.0 stream.

     Example: `decompress (compress defaultEncodeOptions (Byte.stringToBytes "hello xz world!")) = Byte.stringToBytes "hello xz world!"` *)
  val compress : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes an XZ stream under `defaultDecodeOptions`.

     Raises: `Deflate.CompressError` on invalid headers, `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, `"XZ-CHECK"`, `"XZ-INDEX"`, or truncated streams. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes an XZ stream under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `newInflater opts` allocates a constant-memory streaming XZ decoder configured by `opts`. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` ended cleanly after a verified Stream Footer and optional 4-byte Stream Padding. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater opts` allocates a streaming XZ encoder configured by `opts`. *)
  val newDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns emitted XZ bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the final Block, writes the Check, Index, and Stream Footer, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
