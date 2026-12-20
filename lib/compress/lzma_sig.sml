(* LZMA1 compression and bounded decompression for raw streams, standalone
   `.lzma` (`LZMA_Alone`), and PKWARE APPNOTE section 5.8 ZIP Method 14.

   Enforces both `maxDictSize` (checked prior to dictionary allocation) and
   `maxOutput` (checked during every literal and match copy) against LZMA
   decompression and allocation bombs.

   Area: Compression and archives *)
signature LZMA =
sig
  (* Mutable streaming LZMA1 decoder state. *)
  type inflater

  (* Mutable streaming LZMA1 encoder state. *)
  type deflater

  (* Byte counters and completion status of a streaming LZMA1 codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* LZMA1 model parameters (`0 <= lc <= 8`, `0 <= lp <= 4`, `0 <= pb <= 4`, `dictSize >= 4096`). *)
  type props = {
    lc : int,
    lp : int,
    pb : int,
    dictSize : int
  }

  (* Default LZMA1 parameters: `lc = 3`, `lp = 0`, `pb = 2`, `dictSize = 1048576` (1 MiB).

     Example: `#lc defaultProps = 3 andalso #lp defaultProps = 0 andalso #pb defaultProps = 2` *)
  val defaultProps : props

  (* Default dictionary allocation cap (`67108864` = 64 MiB) against crafted LZMA header OOM bombs.

     Example: `defaultMaxDictSize = 67108864` *)
  val defaultMaxDictSize : int

  (* Compression options for LZMA1 encoding. *)
  type encode_options = {
    props : props,
    level : Deflate.level,
    writeEndMarker : bool
  }

  (* Default encode options: `defaultProps`, `Deflate.Default`, `writeEndMarker = true`. *)
  val defaultEncodeOptions : encode_options

  (* Decompression options for LZMA1 decoding.

     `maxOutput` caps decoded output bytes; `maxDictSize` caps the allocated
     sliding dictionary (`SOME n` or `NONE`); `uncompressedSize` specifies an
     exact expected output length when the stream omits the EOPM marker (e.g.
     ZIP Method 14 with General Purpose Bit Flag bit 1 = 0). *)
  type decode_options = {
    maxOutput : IntInf.int option,
    maxDictSize : int option,
    uncompressedSize : IntInf.int option
  }

  (* Default decode options: `maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput)`, `maxDictSize = SOME defaultMaxDictSize`, `uncompressedSize = NONE`. *)
  val defaultDecodeOptions : decode_options

  (* `encodePropsByte {lc, lp, pb}` packs `(lc, lp, pb)` into the 1-byte LZMA property code (`0..224`).

     Raises: `Deflate.CompressError` with `"LZMA-PARAM"` if parameters are out of range.

     Example: `encodePropsByte {lc = 3, lp = 0, pb = 2} = 0wx5D` *)
  val encodePropsByte : {lc : int, lp : int, pb : int} -> Word8.word

  (* `decodePropsByte b` unpacks 1-byte LZMA property code `b` (`0..224`) into `{lc, lp, pb}`.

     Raises: `Deflate.CompressError` with `"LZMA-HEADER"` if `b >= 225`.

     Example: `decodePropsByte 0wx5D = {lc = 3, lp = 0, pb = 2}` *)
  val decodePropsByte : Word8.word -> {lc : int, lp : int, pb : int}

  (* `encodeProps5 props` encodes `{lc, lp, pb, dictSize}` into the 5-byte 7z / `.lzma` property header. *)
  val encodeProps5 : props -> Word8Vector.vector

  (* `decodeProps5 v` decodes a 5-byte 7z / `.lzma` property header into `props`.

     Raises: `Deflate.CompressError` with `"LZMA-HEADER"` if length <> 5 or property byte >= 225. *)
  val decodeProps5 : Word8Vector.vector -> props

  (* ---- Standalone `.lzma` (LZMA_Alone, 13-byte header) ---- *)

  (* `compressAlone opts data` encodes `data` into the standalone 13-byte-header `.lzma` format.

     Example: `decompressAlone (compressAlone defaultEncodeOptions (Byte.stringToBytes "lzma test test test")) = Byte.stringToBytes "lzma test test test"` *)
  val compressAlone : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressAlone data` decodes a standalone `.lzma` buffer under `defaultDecodeOptions`.

     Raises: `Deflate.CompressError` on malformed headers, `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, or corrupt streams. *)
  val decompressAlone : Word8Vector.vector -> Word8Vector.vector

  (* `decompressAloneWith opts data` decodes a standalone `.lzma` buffer under `opts`. *)
  val decompressAloneWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes a standalone `.lzma` buffer under `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* ---- ZIP Method 14 (4-byte ZIP LZMA header + 5-byte props + stream) ---- *)

  (* `compressZip opts data` encodes `data` into PKWARE APPNOTE section 5.8 ZIP Method 14 format.

     Emits the 4-byte ZIP LZMA header (`major=19, minor=0, propSize=5`), 5-byte
     LZMA properties, and range-coded LZMA1 stream (with EOPM when `#writeEndMarker opts`).

     Example: `#data (decompressZipSlice defaultDecodeOptions (Word8VectorSlice.full (compressZip defaultEncodeOptions (Byte.stringToBytes "zip method 14")))) = Byte.stringToBytes "zip method 14"` *)
  val compressZip : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressZipSlice opts sl` decodes one ZIP Method 14 stream from `sl`, returning `{data, consumed}`.

     Handles both EOPM-terminated streams (bit 1 = 1) and known-size streams
     (bit 1 = 0, passing `uncompressedSize = SOME n` in `opts`).

     Raises: `Deflate.CompressError` on invalid ZIP LZMA header (`"LZMA-HEADER"`),
     `"LZMA-DICT-LIMIT"`, `"OUTPUT-LIMIT"`, or corrupt streams. *)
  val decompressZipSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* ---- Raw LZMA1 & Streaming Codecs ---- *)

  (* `compressRaw opts data` encodes `data` into a raw LZMA1 stream (no header). *)
  val compressRaw : encode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressRawSlice (props, opts) sl` decodes a raw LZMA1 stream given explicit `props`. *)
  val decompressRawSlice :
    props * decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newZipInflater opts` allocates a streaming decoder for ZIP Method 14 streams. *)
  val newZipInflater : decode_options -> inflater

  (* `newAloneInflater opts` allocates a streaming decoder for standalone `.lzma` streams. *)
  val newAloneInflater : decode_options -> inflater

  (* `newRawInflater (props, opts)` allocates a streaming decoder for raw LZMA1 streams. *)
  val newRawInflater : props * decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes available output from `sl`, returning emitted bytes, bytes consumed, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` verifies that `inf` reached EOPM or exact expected `uncompressedSize`. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newZipDeflater opts` allocates a streaming ZIP Method 14 encoder. *)
  val newZipDeflater : encode_options -> deflater

  (* `newAloneDeflater opts` allocates a streaming standalone `.lzma` encoder (writes unknown-size header + EOPM). *)
  val newAloneDeflater : encode_options -> deflater

  (* `newRawDeflater opts` allocates a streaming raw LZMA1 encoder (no container header, suitable for 7z Method `03 01 01`). *)
  val newRawDeflater : encode_options -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted compressed bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the LZMA1 range coder (with EOPM if configured) and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats
end
