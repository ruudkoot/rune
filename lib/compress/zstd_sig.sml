(* RFC 8878 Zstandard (`.zst` and ZIP Method 93) compression and bounded
   decompression.

   Implements the complete RFC 8878 frame and block specification: Zstandard
   magic `0xFD2FB528`, skippable frames (`0x184D2A50..0x184D2A5F`), Raw/RLE/
   Compressed blocks, 1- and 4-stream canonical Huffman and treeless literals,
   FSE/tANS sequence tables (predefined, RLE, FSE-compressed, repeat modes),
   repeat offsets, 32-bit XXH64 content checksums, concatenated multi-frame
   decoding, and pre-allocation window & output caps against Zstd bombs.

   Area: Compression and archives *)
signature ZSTD =
sig
  (* Mutable streaming Zstandard decoder state. *)
  type inflater

  (* Mutable streaming Zstandard encoder state. *)
  type deflater

  (* Byte counters and completion status of a streaming Zstandard codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Parsed RFC 8878 Zstandard frame header metadata. *)
  type frame_header = {
    windowSize : IntInf.int,
    contentSize : IntInf.int option,
    dictId : Word32.word option,
    hasChecksum : bool,
    singleSegment : bool
  }

  (* Default window allocation cap (`134217728` = 128 MiB, per RFC 8878 section 3.1.1.1.2).

     Example: `defaultMaxWindowBytes = IntInf.fromInt 134217728` *)
  val defaultMaxWindowBytes : IntInf.int

  (* Encoding options for Zstandard compression.

     `level` selects compression effort (`Store` emits raw/RLE blocks;
     `Fast`/`Default`/`Best` run hash-chain LZ77 with repeat offsets, Huffman
     literals, and FSE sequences). `checksum` enables the 4-byte XXH64 content
     checksum trailer (default `true`). `windowLog` selects window size
     `2^windowLog` (`10..22`, default `18` = 256 KiB). *)
  type encode_options = {
    level : Deflate.level,
    checksum : bool,
    windowLog : int
  }

  (* Default encode options: `level = Deflate.Default`, `checksum = true`, `windowLog = 18` (256 KiB). *)
  val defaultEncodeOptions : encode_options

  (* Decompression options for Zstandard decoding.

     `maxOutput` caps total decoded output bytes; `maxWindowBytes` caps window
     buffer allocation prior to decoding; `multiFrame` selects whether
     concatenated frames and skippable frames are consumed (`true` for `.zst`
     files, `false` to stop after one frame for ZIP Method 93 Data Descriptors). *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxWindowBytes : IntInf.int option,
    multiFrame : bool
  }

  (* Default decode options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)`, `maxWindowBytes = SOME defaultMaxWindowBytes`, `multiFrame = true`. *)
  val defaultDecodeOptions : decode_options

  (* `isZstd data` is `true` when `data` begins with Zstandard magic `0xFD2FB528` or a skippable frame magic `0x184D2A50..0x184D2A5F`.

     Example: `isZstd (compress Deflate.Default (Byte.stringToBytes "hello zstd"))` *)
  val isZstd : Word8Vector.vector -> bool

  (* `inspectHeader data` parses the leading Zstandard frame header, or `NONE` if not a valid Zstandard frame header. *)
  val inspectHeader : Word8Vector.vector -> frame_header option

  (* `compress level data` compresses `data` into a single RFC 8878 Zstandard frame with XXH64 checksum and exact content size.

     Example: `decompress (compress Deflate.Default (Byte.stringToBytes "zstd zstd zstd")) = Byte.stringToBytes "zstd zstd zstd"` *)
  val compress : Deflate.level -> Word8Vector.vector -> Word8Vector.vector

  (* `compressWith opts data` compresses `data` according to `opts`. *)
  val compressWith : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress data` decodes a single- or multi-frame Zstandard buffer under `defaultDecodeOptions`.

     Raises: `Deflate.CompressError` on invalid headers, `"ZSTD-WINDOW-LIMIT"`,
     `"ZSTD-DICT"`, `"ZSTD-CHECKSUM"`, `"OUTPUT-LIMIT"`, or corrupt blocks/FSE/Huffman. *)
  val decompress : Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes Zstandard `data` according to `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decodes one Zstandard frame from `sl` (skipping any leading skippable frames), returning `{data, consumed}`.

     Stops cleanly at the exact end of the frame (after its optional 4-byte
     XXH64 checksum) for ZIP Method 93 Data Descriptors. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a streaming Zstandard decoder configured by `opts`. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes available blocks from `sl`, returning emitted output, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies frame completion and trailing XXH64 checksum. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater opts` allocates a streaming Zstandard encoder emitting <= 128 KiB blocks. *)
  val newDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns completed compressed blocks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` emits the final block (`Last_Block = 1`), writes the optional XXH64 checksum, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
