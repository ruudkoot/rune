(* BZip2 (`.bz2` and ZIP Method 12) compression and bounded decompression.

   Implements the full BZip2 bitstream format: `"BZh1"`..`"BZh9"` streams
   (100..900 KiB blocks), concatenated multi-stream decoding, worst-case O(N)
   SA-IS Burrows-Wheeler Transform on encode, Move-To-Front and bijective
   RUNA/RUNB coding, 2..6 canonical Huffman tables, legacy randomized-block
   decoding, MSB-first block and combined stream CRC-32 verification, and
   strict output caps enforced during RLE1 expansion against bzip2 bombs.

   Area: Compression and archives *)
signature BZIP2 =
sig
  (* Mutable streaming BZip2 decoder state. *)
  type inflater

  (* Mutable streaming BZip2 encoder state. *)
  type deflater

  (* Byte counters and completion status of a streaming BZip2 codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Default BZip2 block size factor (`9`, i.e., 900,000 bytes per block).

     Example: `defaultBlockSize = 9` *)
  val defaultBlockSize : int

  (* `isBzip2 data` is `true` when `data` begins with `"BZh"` followed by `'1'..'9'`.

     Example: `isBzip2 (compress defaultBlockSize (Byte.stringToBytes "hello"))` *)
  val isBzip2 : Word8Vector.vector -> bool

  (* `compress blockSize100k data` compresses `data` as a BZip2 stream with block size `1..9`.

     Raises: `Deflate.CompressError` with `"BZIP2-PARAM"` if `blockSize100k < 1` or `> 9`.

     Example: `decompress (compress 1 (Byte.stringToBytes "banana bandana banana")) = Byte.stringToBytes "banana bandana banana"` *)
  val compress : int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a single- or multi-stream BZip2 buffer using `Deflate.defaultMaxOutput`.

     Raises: `Deflate.CompressError` on invalid headers, corrupt BWT/Huffman
     data, CRC mismatch, truncated input, or `"OUTPUT-LIMIT"`. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWithLimit maxOut data` decodes BZip2 `data` capped at `maxOut` output bytes.

     Raises: `Deflate.CompressError` on malformed streams or `"OUTPUT-LIMIT"`. *)
  val decompressWithLimit : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith maxOut data` decodes BZip2 `data` capped at `IntInf.int option` `maxOut` bytes. *)
  val decompressWith : IntInf.int option -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice maxOut sl` decodes one BZip2 stream from `sl`, returning `{data, consumed}`.

     Stops after the first complete BZip2 end-of-stream marker so framed
     containers (such as ZIP Method 12 with Data Descriptors) obtain the exact
     compressed byte length.

     Raises: `Deflate.CompressError` on malformed streams or `"OUTPUT-LIMIT"`. *)
  val decompressSlice :
    IntInf.int option -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater {maxOutput, multiStream}` allocates a streaming BZip2 decoder.

     Pass `multiStream = false` for a single ZIP Method 12 member (stopping at
     the first end-of-stream marker) or `multiStream = true` for concatenated
     `.bz2` files. *)
  val newInflater : {maxOutput : IntInf.int option, multiStream : bool} -> inflater

  (* `inflateChunk (inf, sl)` decodes available blocks from `sl`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` reached a valid BZip2 end-of-stream marker and combined CRC. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater blockSize100k` allocates a streaming BZip2 encoder with block size `1..9`. *)
  val newDeflater : int -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def`, emitting any completed BZip2 blocks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the final BZip2 block, writes the end-of-stream marker and combined CRC, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
