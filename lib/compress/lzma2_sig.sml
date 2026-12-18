(* Pure Standard ML LZMA2 framing codec (7z Method `21` and XZ LZMA2 filter).

   Shares the underlying LZMA1 engine with `Lzma` via internal `LzmaCore`,
   supporting all five LZMA2 chunk control types (end-of-payload `0x00`,
   uncompressed chunks `0x01`/`0x02`, and LZMA1 chunks `0x80..0xFF` with
   dictionary-preserving state and property resets), bounded dictionary
   allocation (`maxDictSize`), and bounded output (`maxOutput`).

   Area: Compression and archives *)
signature LZMA2 =
sig
  (* Mutable streaming LZMA2 decoder state. *)
  type inflater

  (* Mutable streaming LZMA2 encoder state. *)
  type deflater

  (* Byte counters and completion status of a streaming LZMA2 codec. *)
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  (* Options for LZMA2 compression. *)
  type encode_options = {
    props : Lzma.props,
    level : Deflate.level
  }

  (* Default LZMA2 encode options: `Lzma.defaultProps` (`lc=3, lp=0, pb=2, dictSize=1 MiB`), `Deflate.Default`. *)
  val defaultEncodeOptions : encode_options

  (* Options for bounded LZMA2 decompression. *)
  type decode_options = {
    dictProp : Word8.word,
    maxOutput : IntInf.int option,
    maxDictSize : int option
  }

  (* `encodeDictSizeProp dictSize` encodes `dictSize` into the 1-byte LZMA2 dictionary size property (`0..40`).

     Example: `decodeDictSizeProp (encodeDictSizeProp 1048576) = IntInf.fromInt 1048576` *)
  val encodeDictSizeProp : int -> Word8.word

  (* `decodeDictSizeProp propByte` decodes 1-byte LZMA2 property `0..40` into exact dictionary byte size (`4096 .. 4294967295`).

     Raises: `Deflate.CompressError` with `"LZMA2-HEADER"` if `propByte > 0wx28`.

     Example: `decodeDictSizeProp 0w0 = IntInf.fromInt 4096 andalso decodeDictSizeProp 0w40 = Option.valOf (IntInf.fromString "4294967295")` *)
  val decodeDictSizeProp : Word8.word -> IntInf.int

  (* `defaultDecodeOptions dictProp` builds safe default decode options for 1-byte `dictProp`. *)
  val defaultDecodeOptions : Word8.word -> decode_options

  (* `compress opts data` compresses `data` into a complete LZMA2 stream terminated by `0x00`, returning `{data, dictProp}`.

     Example: `let val {data, dictProp} = compress defaultEncodeOptions (Byte.stringToBytes "lzma2 test lzma2 test") in decompress dictProp data = Byte.stringToBytes "lzma2 test lzma2 test" end` *)
  val compress : encode_options -> Word8Vector.vector -> {data : Word8Vector.vector, dictProp : Word8.word}

  (* `decompress dictProp data` decompresses an LZMA2 stream under `defaultDecodeOptions dictProp`. *)
  val decompress : Word8.word -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressWith opts data` decompresses an LZMA2 stream under explicit `opts`. *)
  val decompressWith : decode_options -> Word8Vector.vector -> Word8Vector.vector

  (* `decompressSlice opts sl` decompresses one LZMA2 stream from `sl`, returning `{data, consumed}`. *)
  val decompressSlice :
    decode_options -> Word8VectorSlice.slice -> {data : Word8Vector.vector, consumed : int}

  (* `newInflater opts` allocates a constant-memory streaming LZMA2 decoder, checking `maxDictSize` BEFORE allocation. *)
  val newInflater : decode_options -> inflater

  (* `inflateChunk (inf, sl)` decodes compressed slice `sl`, returning emitted bytes, consumed input, and completion flag. *)
  val inflateChunk :
    inflater * Word8VectorSlice.slice -> {out : Word8Vector.vector, consumed : int, finished : bool}

  (* `inflateInto (inf, sl, emit)` streams decoded slices directly to `emit`. *)
  val inflateInto :
    inflater * Word8VectorSlice.slice * (Word8VectorSlice.slice -> unit) -> {consumed : int, finished : bool}

  (* `finishInflate inf` asserts that `inf` reached the `0x00` end-of-payload marker cleanly. *)
  val finishInflate : inflater -> unit

  (* `inflaterStats inf` returns input/output byte counts and completion flag of `inf`. *)
  val inflaterStats : inflater -> stats

  (* `newDeflater opts` allocates a constant-memory streaming LZMA2 encoder and returns `(def, dictProp)`. *)
  val newDeflater : encode_options -> deflater * Word8.word

  (* `deflateChunk (def, sl)` feeds uncompressed bytes `sl` into `def` and returns completed LZMA2 chunks. *)
  val deflateChunk : deflater * Word8VectorSlice.slice -> Word8Vector.vector

  (* `finishDeflate def` flushes buffered bytes, emits the `0x00` terminator, and seals `def`. *)
  val finishDeflate : deflater -> Word8Vector.vector

  (* `deflaterStats def` returns input/output byte counts and completion flag of `def`. *)
  val deflaterStats : deflater -> stats
end
