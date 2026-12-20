(* MSB-first 9..12-bit variable-width LZW codec for TIFF and PDF streams,
   plus Unix `compress` `.Z` decompression/compression.

   Implements TIFF 6.0 (Tag 5) and PDF LZWDecode (ISO 32000-2 section 7.4.4)
   with configurable `earlyChange` width transitions, Clear (256), EOI (257),
   KwKwK handling, constant-memory streaming encode/decode, and bounded output
   against decompression bombs.

   Area: Compression and archives *)
signature LZW =
sig
  (* Decompression options for MSB-first LZW streams (legacy `int option` limit).

     `earlyChange` selects whether bit widths increase one code early (`true`
     for TIFF 6.0 and PDF default `/EarlyChange 1`, `false` for PDF
     `/EarlyChange 0`). `maxOutput` caps decoded output bytes (`SOME n`) or
     disables the cap (`NONE`). *)
  type options = {earlyChange : bool, maxOutput : int option}

  (* Decompression options with `IntInf.int option` output bound. *)
  type decode_options = {earlyChange : bool, maxOutput : IntInf.int option}

  (* Byte counters and completion status of a streaming LZW codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Mutable constant-memory streaming MSB-first LZW decoder. *)
  type inflater

  (* Mutable constant-memory streaming MSB-first LZW encoder. *)
  type deflater

  (* Default LZW options: `earlyChange = true` and `maxOutput = SOME Deflate.defaultMaxOutput`.

     Example: `#earlyChange defaultOptions andalso #maxOutput defaultOptions = SOME Deflate.defaultMaxOutput` *)
  val defaultOptions : options

  (* Default bounded LZW decode options using `IntInf.int option` output limit. *)
  val defaultDecodeOptions : decode_options

  (* `compress {earlyChange} data` encodes `data` as an MSB-first 9..12-bit LZW stream.

     Emits a leading Clear code (256), clears the dictionary when full, and
     terminates with EOI (257).

     Example: `decompress defaultOptions (compress {earlyChange = true} (Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT")) = Byte.stringToBytes "TOBEORNOTTOBEORTOBEORNOT"` *)
  val compress : {earlyChange : bool} -> Word8Vector.vector -> Word8Vector.vector

  (* `decompress opts data` decodes an MSB-first 9..12-bit LZW stream under `opts`.

     Tolerates streams ending cleanly without a trailing EOI code as well as
     explicit EOI and multiple Clear codes.

     Raises: `Deflate.CompressError` on negative `maxOutput` (`"INVALID-LIMIT"`),
     invalid codes (`"LZW-CODE"`), or exceeded `maxOutput` (`"OUTPUT-LIMIT"`).

     Example: `decompress {earlyChange = false, maxOutput = SOME 64} (compress {earlyChange = false} (Byte.stringToBytes "ABABABABAB")) = Byte.stringToBytes "ABABABABAB"` *)
  val decompress : options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decodes an MSB-first 9..12-bit LZW stream under `IntInf.int option` output bound.

     Raises: `Deflate.CompressError` on negative `maxOutput` (`"INVALID-LIMIT"`),
     invalid codes (`"LZW-CODE"`), or exceeded `maxOutput` (`"OUTPUT-LIMIT"`). *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `newInflater opts` allocates a constant-memory streaming MSB-first LZW decoder.

     Raises: `Deflate.CompressError` with `"INVALID-LIMIT"` if `maxOutput` is negative. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted output, consumed bytes, and EOI status. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` decodes `sl` while streaming output slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` marks the streaming LZW decoder complete. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns total input/output byte counts and completion status of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater {earlyChange}` allocates a constant-memory streaming MSB-first LZW encoder. *)
  val newDeflater : {earlyChange : bool} -> deflater

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns emitted LZW bytes. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes the pending symbol, writes EOI, byte-aligns, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns total input/output byte counts and completion status of `def`. *)
  val deflaterStats : deflater -> stats

  (* ---- Unix `compress` `.Z` (`1F 9D` LSB-First 9..16-Bit LZW) ---- *)

  (* `isUnixCompress data` is `true` iff `data` begins with Unix `compress` `.Z` magic `1F 9D`. *)
  val isUnixCompress : Word8Vector.vector -> bool

  (* `compressUnix {maxBits} data` encodes `data` in Unix `compress` `.Z` (`1F 9D` LSB-first 9..16-bit block-mode LZW) format.

     Raises: `Deflate.CompressError` with `"LZW-PARAM"` if `maxBits < 9` or `maxBits > 16`.

     Example: `decompressUnix {maxOutput = SOME (IntInf.fromInt 1024)} (compressUnix {maxBits = 16} (Byte.stringToBytes "unix compress .Z unix compress .Z")) = Byte.stringToBytes "unix compress .Z unix compress .Z"` *)
  val compressUnix : {maxBits : int} -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressUnix {maxOutput} data` decodes a Unix `compress` `.Z` (`1F 9D`) stream bounded by `maxOutput`.

     Raises: `Deflate.CompressError` on invalid headers (`"LZW-HEADER"`),
     invalid codes (`"LZW-CODE"`), negative limit (`"INVALID-LIMIT"`), or
     `"OUTPUT-LIMIT"`. *)
  val decompressUnix : {maxOutput : IntInf.int option} -> Word8Vector.vector -> Word8Vector.vector
end
