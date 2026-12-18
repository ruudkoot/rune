(* Pure Standard ML LZ4 Frame Format v1.6.4 (`.lz4` and `.tar.lz4`) and raw
   LZ4 block compression and bounded streaming decompression.

   Supports independent and dependent (linked 64 KiB history) blocks up to
   4 MiB, XXH32 header/block/content checksums, optional 64-bit content size,
   skippable frames (`0x184D2A50..0x184D2A5F`), concatenated multi-frame `.lz4`
   streams, and `maxBlockSize` + `maxOutput` bomb caps.

   Area: Compression and archives *)
signature LZ4 =
sig
  (* Mutable constant-memory streaming LZ4 Frame decoder state. *)
  type inflater

  (* Mutable constant-memory streaming LZ4 Frame encoder state. *)
  type deflater

  (* LZ4 Frame maximum block size selector (`BD` bits 4..6). *)
  datatype block_max_size =
      Block64K
    | Block256K
    | Block1M
    | Block4M

  (* Byte counters and completion status of a streaming LZ4 codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for LZ4 Frame compression. *)
  type encode_options = {
    blockMaxSize : block_max_size,
    blockIndependent : bool,
    blockChecksum : bool,
    contentChecksum : bool
  }

  (* Default LZ4 Frame encode options: `Block4M`, independent blocks, `contentChecksum = true`. *)
  val defaultEncodeOptions : encode_options

  (* Options for bounded LZ4 Frame decompression. *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxBlockSize : int option,
    verifyChecksums : bool
  }

  (* Default LZ4 Frame decode options: `maxOutput = SOME Deflate.defaultMaxOutput`, `maxBlockSize = SOME 4194304`, `verifyChecksums = true`. *)
  val defaultDecodeOptions : decode_options

  (* `isLz4 data` is `true` iff `data` starts with LZ4 Frame magic `04 22 4D 18` or a skippable frame magic.

     Example: `isLz4 (compress defaultEncodeOptions (Byte.stringToBytes "hello lz4"))` *)
  val isLz4 : Word8Vector.vector -> bool

  (* `compressBlock data` encodes `data` as a single raw LZ4 block (no frame header). *)
  val compressBlock : Word8Vector.vector -> Word8Vector.vector

  (* `decompressBlock {data, maxOutput}` decodes a single raw LZ4 block bounded by `maxOutput`.

     Example: `decompressBlock {data = compressBlock (Byte.stringToBytes "lz4 block lz4 block"), maxOutput = SOME 64} = Byte.stringToBytes "lz4 block lz4 block"` *)
  val decompressBlock : {data : Word8Vector.vector, maxOutput : int option} -> Word8Vector.vector

  (* `compress opts data` compresses `data` into a complete LZ4 Frame v1.6.4 stream.

     Example: `decompress (compress defaultEncodeOptions (Byte.stringToBytes "hello lz4 frame!")) = Byte.stringToBytes "hello lz4 frame!"` *)
  val compress : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a single- or multi-frame LZ4 stream under `defaultDecodeOptions`. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes an LZ4 stream under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `newInflater opts` allocates a constant-memory streaming LZ4 Frame decoder. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` ended cleanly on a verified LZ4 frame EndMark + optional content checksum. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion flag of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater opts` allocates a constant-memory streaming LZ4 Frame encoder. *)
  val newDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed LZ4 blocks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any partial block, emits EndMark + optional XXH32 content checksum, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion flag of `def`. *)
  val deflaterStats : deflater -> stats
end
