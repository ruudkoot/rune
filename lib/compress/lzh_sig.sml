(* Pure Standard ML LHA / LHarc / LArc / PMarc byte-stream compression and
   bounded decompression codecs.

   Supports encoding and bounded streaming decompression for `-lh4-` (4 KiB),
   `-lh5-` (8 KiB), `-lh6-` (32 KiB), `-lh7-` (64 KiB), `-lhx-` (512 KiB),
   `-lh1-` (classic LHarc 4 KiB adaptive Huffman), `-lzs-` (LArc 2 KiB), and
   `-lz5-` (LArc 4 KiB), plus bounded streaming decompression for `-pm2-`
   (PMarc2 8 KiB) and `-lk7-` (LHARK 64 KiB).

   Area: Compression and archives *)
signature LZH =
sig
  (* Mutable streaming LZH decoder state. *)
  type inflater

  (* Mutable streaming LZH encoder state. *)
  type deflater

  (* LHA / LHarc / LArc / PMarc byte-stream compression algorithm. *)
  datatype method =
      Lh1    (* -lh1-: 4 KiB LZSS + 314-symbol dynamic/adaptive Huffman *)
    | Lh4    (* -lh4-: 4 KiB LZSS + 3-tree block canonical Huffman *)
    | Lh5    (* -lh5-: 8 KiB LZSS + 3-tree block canonical Huffman (standard default) *)
    | Lh6    (* -lh6-: 32 KiB LZSS + 3-tree block canonical Huffman *)
    | Lh7    (* -lh7-: 64 KiB LZSS + 3-tree block canonical Huffman *)
    | Lhx    (* -lhx-: 512 KiB UNLHA32 LZSS + 3-tree block canonical Huffman *)
    | Lk7    (* -lk7-: 64 KiB LHARK variant (decode) *)
    | Lzs    (* -lzs-: 2 KiB LArc LZSS *)
    | Lz5    (* -lz5-: 4 KiB LArc 3.x LZSS *)
    | Pm2    (* -pm2-: 8 KiB MSX PMarc2 (decode) *)

  (* Byte counters and completion status of a streaming LZH codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for bounded LZH decompression.

     `method` selects the codec algorithm.
     `expectedSize` is the exact uncompressed byte count from the LHA header
     (LZH streams carry no EOF symbol).
     `maxOutput` bounds decoded output bytes (`SOME n` or `NONE`). *)
  type decode_options = {
    method : method,
    expectedSize : IntInf.int,
    maxOutput : IntInf.int option
  }

  (* `defaultDecodeOptions (m, expectedSize)` builds safe default decode options for `m` and `expectedSize`.

     Example: `#method (defaultDecodeOptions (Lh5, IntInf.fromInt 64)) = Lh5` *)
  val defaultDecodeOptions : method * IntInf.int -> decode_options

  (* `canEncode m` is `true` iff `Lzh` supports encoding for method `m`.

     Example: `canEncode Lh5 andalso canEncode Lh1 andalso not (canEncode Pm2)` *)
  val canEncode : method -> bool

  (* `compress m data` compresses `data` using LZH method `m`.

     Raises: `Deflate.CompressError` with `"LZH-UNSUPPORTED"` if `not (canEncode m)`.

     Example: `decompress (Lh5, IntInf.fromInt 19) (compress Lh5 (Byte.stringToBytes "hello lha hello lha")) = Byte.stringToBytes "hello lha hello lha"` *)
  val compress : method -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress (m, expectedSize) data` decompresses one LZH stream under `defaultDecodeOptions (m, expectedSize)`.

     Raises: `Deflate.CompressError` on malformed trees/bitstreams, `"LZH-BAD-TABLE"`,
     `"LZH-BAD-STREAM"`, `"TRUNCATED"`, or `"OUTPUT-LIMIT"`. *)
  val decompress : method * IntInf.int -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decompresses `data` under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decompresses one LZH stream from `sl`, returning `{data, consumed}`. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a constant-memory streaming LZH decoder configured by `opts`.

     Raises: `Deflate.CompressError` with `"INVALID-LIMIT"` if `expectedSize < 0` or `maxOutput` is negative. *)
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

  (* `newDeflater m` allocates a constant-memory streaming LZH encoder for method `m`.

     Raises: `Deflate.CompressError` with `"LZH-UNSUPPORTED"` if `not (canEncode m)`. *)
  val newDeflater : method -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed slice `sl` into `def` and returns completed compressed bytes.

     Raises: `Deflate.CompressError` with `"LZH-FINISHED"` if called after `finishDeflate`. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes any buffered tokens, byte-aligns, and seals `def`.

     Example: `let val d = newDeflater Lz5 val a = deflateChunk (d, Word8VectorSlice.full (Byte.stringToBytes "larc lz5 larc lz5")) val b = finishDeflate d in decompress (Lz5, IntInf.fromInt 17) (Word8Vector.concat [a, b]) = Byte.stringToBytes "larc lz5 larc lz5" end` *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
