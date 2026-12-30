(* Pure Standard ML ARJ Methods 1-4 compression and bounded decompression codecs.

   Implements ARJ Methods 1-3 (LH6/LH7-family LZSS with block-adaptive 3-tree
   MSB-first canonical Huffman coding) and ARJ Method 4 (`encode_f` / `decode_f`
   fast LZSS with truncated unary+binary length and distance codes).

   Maintains a fixed sliding window with constant-memory streaming, 1-byte
   chunk invariance, strict output caps, and Huffman/distance validation
   against decompression bombs.

   Area: Compression and archives *)
signature ARJ_LZ =
sig
  (* Mutable streaming ARJ decoder state. *)
  type inflater

  (* Mutable streaming ARJ encoder state. *)
  type deflater

  (* ARJ compression method and effort selector.

     `Method1` ("Compressed Most", 26,622-byte window, lazy deep search),
     `Method2` ("Compressed", 20,480-byte window, lazy medium search),
     `Method3` ("Compressed Faster", 8,192-byte window, greedy search),
     `Method4` ("Compressed Fastest", 15,800-byte window, no Huffman tables). *)
  datatype method =
      Method1
    | Method2
    | Method3
    | Method4

  (* Byte counters and completion status of a streaming ARJ codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for bounded ARJ decompression.

     `method` selects the wire algorithm (`Method1`/`Method2`/`Method3` share
     the 3-tree Huffman decoder; `Method4` selects `decode_f`).
     `expectedSize` is the exact uncompressed byte count from the ARJ file
     header (ARJ streams carry no EOF marker).
     `maxOutput` caps decoded output bytes (`SOME n` or `NONE`).
     `windowSize` selects the dictionary ring size (`26624` standard, `32750`
     for open-source ARJ `-hdd32750`, up to `65536` for ARJZ `ver=51`).
     `strictDistances` rejects LZSS distances referencing bytes prior to stream
     start when `true` (default), or zero-fills them when `false`.
     `oldMethod4` enables the legacy ARJ `0.13-0.14` (`archiverVer = 1`)
     Method 4 extra-zero-bit quirk when `true`. *)
  type decode_options = {
    method : method,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option,
    windowSize : int,
    strictDistances : bool,
    oldMethod4 : bool
  }

  (* Standard ARJ Methods 1-3 dictionary size (`26624` bytes).

     Example: `defaultWindowSize = 26624` *)
  val defaultWindowSize : int

  (* Extended ARJ dictionary size for open-source ARJ `-hdd32750` (`32750` bytes). *)
  val extendedWindowSize : int

  (* ARJZ LH7-compatible dictionary size (`65536` bytes). *)
  val arjzWindowSize : int

  (* `defaultDecodeOptions (m, expectedSize)` builds safe default decode options for method `m` and exact output length `expectedSize`.

     Example: `#windowSize (defaultDecodeOptions (Method1, IntInf.fromInt 100)) = 26624` *)
  val defaultDecodeOptions : method * IntInf.int -> decode_options

  (* `compress m data` compresses `data` using ARJ method `m` (`Method1`..`Method4`).

     Example: `decompress (Method1, IntInf.fromInt 19) (compress Method1 (Byte.stringToBytes "hello arj hello arj")) = Byte.stringToBytes "hello arj hello arj"` *)
  val compress : method -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress (m, expectedSize) data` decompresses one ARJ stream using `defaultDecodeOptions (m, expectedSize)`.

     Raises: `Deflate.CompressError` on malformed trees/bitstreams, `"ARJ-BAD-TABLE"`,
     `"ARJ-BAD-DISTANCE"`, `"TRUNCATED"`, or `"OUTPUT-LIMIT"`. *)
  val decompress : method * IntInf.int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decompresses `data` under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decompresses one ARJ stream from `sl`, returning `{data, consumed}`. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a constant-memory streaming ARJ decoder configured by `opts`.

     Raises: `Deflate.CompressError` with `"INVALID-LIMIT"` if `expectedSize < 0`,
     `maxOutput` is negative, or `windowSize < 16384 orelse windowSize > 65536`. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` feeds compressed slice `sl` into `inf`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` inflates `sl` while streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` produced exactly `expectedSize` bytes.

     Raises: `Deflate.CompressError` with `"TRUNCATED"` if fewer bytes were produced. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns total input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater m` allocates a constant-memory streaming ARJ encoder for method `m`. *)
  val newDeflater : method -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed compressed output bytes.

     Raises: `Deflate.CompressError` with `"ARJ-FINISHED"` if called after `finishDeflate`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any buffered tokens, zero-pads the final byte, and seals `def`.

     Example: `let val d = newDeflater Method4 val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "fast arj fast arj")) val b = finishDeflate d in decompress (Method4, IntInf.fromInt 17) (Word8Vector.concat [a, b]) = Byte.stringToBytes "fast arj fast arj" end` *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
